import Foundation

/// A figure as it stands in a text: one number with its unit, or with the units it could have.
struct CoachFigureMention {
    struct Reading { var dimension: CoachDimension, value: Double, half: Double }
    var readings: [Reading]
    /// Token range.
    var first: Int, last: Int
    var hasUnit: Bool
    /// The number stands in front of a word the checker does not know, so it may count something.
    var countsUnknown = false
    var sign = 0
    /// A named unit that is a speed, a pace or a price per something: nothing to compare with.
    var composite = false
    /// Repetitions, a list number, a day of the month: never a figure to check.
    var isCount = false
    var rangeWithNext = false
    var zone: Int?
    /// The unit is not written but taken from the figure before.
    var borrowed = false
}

enum CoachFigureReader {
    typealias Tag = CoachFigureWords.Tag
    typealias Token = CoachFigureText.Token

    static let unitTags: Set<Tag> = [.uMin, .uH, .uSec, .uKm, .uMi, .uM, .uKg, .uG, .uLb, .uMs, .uBpm, .uKcal, .uKj, .uL, .uMl, .uPct, .uPt, .uC, .uStep, .uBr,
                                     .uDay, .uWeek, .uMonth, .uNight, .uYear, .uTimes, .uConc, .uRep, .uSet, .uPerKg]
    static let measureTags: Set<Tag> = [.charge, .effort, .sleep, .deep, .rem, .light, .eff, .hrv, .rhr, .hr, .hrmax, .spo2, .resp, .skin, .steps, .water, .weight,
                                        .protein, .carbs, .fat, .fibre, .food, .burn, .foodNote, .debt, .need, .bed, .wake, .breaks, .zone, .e1rm, .volume, .load,
                                        .training, .vo2, .stress, .sleepScore, .caffeine, .basal, .lift, .run, .ride, .swim, .walk, .hike, .row, .yoga, .strength]
    static let sportTags: Set<Tag> = [.run, .ride, .swim, .walk, .hike, .row, .yoga]
    static let countTags: Set<Tag> = [.uDay, .uWeek, .uMonth, .uNight, .uYear, .uTimes, .uRep, .uSet]

    static func unit(_ tag: Tag, _ v: Double) -> (CoachDimension, Double)? {
        switch tag {
        case .uMin: return (.time, 1)
        case .uH: return (.time, 60)
        case .uSec: return (.time, 1 / 60)
        case .uKm: return (.distance, 1)
        case .uMi: return (.distance, 1.609344)
        case .uM: return (.distance, 0.001)
        case .uKg: return (.mass, 1000)
        case .uG: return (.mass, 1)
        case .uLb: return (.mass, 453.592)
        case .uMs: return (.ms, 1)
        case .uBpm: return (.bpm, 1)
        case .uKcal: return (.energy, 1)
        case .uKj: return (.energy, 1 / 4.184)
        case .uL: return (.volume, 1000)
        case .uMl: return (.volume, 1)
        case .uPct: return (.percent, 1)
        case .uPt: return (.score, 1)
        case .uC: return (.temperature, 1)
        case .uStep: return (.steps, 1)
        case .uBr: return (.perMinute, 1)
        case .uConc: return (.lab, 1)
        case .uPerKg: return (.perKg, 1)
        case .uDay, .uNight: return (.days, 1)
        case .uWeek: return (.days, 7)
        case .uMonth: return (.days, 30)
        case .uYear, .uTimes, .uRep, .uSet: return (.count, 1)
        default: return nil
        }
    }

    /// Half of the last written digit; a round number written without decimals is round on purpose (1,800 for 1,828).
    static func half(_ value: Double, decimals: Int) -> Double {
        if decimals > 0 { return 0.5 / pow(10, Double(decimals)) }
        var step = 1.0
        while value >= 100, value.truncatingRemainder(dividingBy: step * 10) == 0, step < 1000 { step *= 10 }
        return max(0.5, min(step / 2, value * 0.03))
    }

    static func isMark(_ t: Token, _ v: UInt32) -> Bool { if case .mark(let m) = t.kind { return m == v }; return false }

    private static func isCountOfZone(_ out: [CoachFigureMention]) -> Bool { out.last?.zone != nil }
    static func isTimes(_ t: Token) -> Bool { if case .mark(let m) = t.kind { return m == 0xD7 || m == 0x2715 }; return false }

    /// "per kg", "pro Kilo", "на кг", "每公斤": the words between a figure and what it is counted against.
    static let perWords: Set<String> = ["per", "pro", "je", "par", "por", "na", "на", "每", "a", "al", "ogni", "к", "/"]
    static func raw(_ t: Token, _ text: CoachFigureText) -> String { String(String.UnicodeScalarView(text.scalars[t.start..<t.end].compactMap(Unicode.Scalar.init))) }

    static func figures(in text: CoachFigureText) -> [CoachFigureMention] {
        let t = text.tokens
        var out: [CoachFigureMention] = []
        var i = 0
        func unitAt(_ j: Int) -> Token? {
            guard j < t.count, case .term = t[j].kind, t[j].hasAny(unitTags), t[j].start - t[j - 1].end <= 1 || isGap(j) else { return nil }
            return t[j]
        }
        func isGap(_ j: Int) -> Bool { t[j].start - t[j - 1].end <= 2 }
        func plain(_ j: Int) -> (Double, Int, Bool)? {
            guard j < t.count, case .number(let v, let d, let spelled, _) = t[j].kind else { return nil }
            return (v[0], d, spelled)
        }
        func oclock(_ j: Int) -> Bool { j < t.count && t[j].hasAny([.uOclock, .am, .pm]) }
        /// Where a clock time ends and whether it is before or after noon, seen from its last token.
        func meridiem(_ first: Int, _ last: Int) -> (end: Int, pm: Bool?) {
            var end = last, pm: Bool?
            for j in [last + 1, last + 2] where j < t.count {
                if t[j].has(.uOclock), j == last + 1 { end = j }
                if t[j].has(.am), j == end + 1 { end = j; pm = false } else if t[j].has(.pm), j == end + 1 { end = j; pm = true }
            }
            if pm == nil, first > 0, text.language == "zh" { if t[first - 1].has(.pm) { pm = true } else if t[first - 1].has(.am) { pm = false } }
            return (end, pm)
        }
        func clockReadings(_ h: Int, _ m: Int, _ pm: Bool?) -> [CoachFigureMention.Reading] {
            guard h <= 24, m < 60 else { return [] }
            let base = (h % 24) * 60 + m
            var values = [base]
            if pm == true, h < 12 { values = [base + 720] } else if pm == false, h == 12 { values = [m] } else if pm == nil, h <= 12 { values.append((base + 720) % 1440) }
            return values.map { .init(dimension: .clock, value: Double($0), half: 0.5) }
        }

        while i < t.count {
            switch t[i].kind {
            case .hourMinute(let h, let m):
                var figure = CoachFigureMention(readings: [], first: i, last: i, hasUnit: true)
                if let u = unitAt(i + 1), u.has(.uH) || u.has(.uMin), !u.has(.uOclock) {
                    figure.last = i + 1
                    figure.readings = [.init(dimension: .time, value: Double(h * 60 + m), half: 0.5)]
                    if u.has(.uMin) { figure.readings = [.init(dimension: .time, value: Double(h) + Double(m) / 60, half: 0.1)] }
                    if i + 2 < t.count, isMark(t[i + 2], 47) { figure.composite = true }
                } else {
                    let (end, pm) = meridiem(i, i)
                    figure.last = end
                    figure.readings = clockReadings(h, m, pm)
                    if end == i { figure.readings.append(.init(dimension: .time, value: Double(h * 60 + m), half: 0.5)) }
                    if i + 1 < t.count, isMark(t[i + 1], 47) || t[i + 1].has(.perDay) { figure.composite = true }
                    // A pace: 4:53 per kilometre, and the one it is compared with
                    if let next = t[(i + 1)...].prefix(4).first(where: { $0.hasAny([.uKm, .uMi, .uM]) }), next.start - t[i].end < 16 { figure.composite = true }
                    if let last = out.last, last.composite, case .hourMinute = t[last.first].kind { figure.composite = true }
                }
                out.append(figure); i = figure.last + 1; continue

            case .number(let values, let decimals, let spelled, let sign):
                // "3." and "2)" at the start of a line number a list.
                let lineStart = i == 0 || { if case .line = t[i - 1].kind { return true }; return isMark(t[i - 1], 35) }()
                if lineStart, i + 1 < t.count, decimals == 0, isMark(t[i + 1], 46) || isMark(t[i + 1], 41) { i += 2; continue }
                var figure = CoachFigureMention(readings: [], first: i, last: i, hasUnit: false, sign: sign)
                let value = values[0]
                // "Du 17 au 21", "dal 17 al 21": days of the month without the month.
                if decimals == 0, value >= 1, value <= 31, i > 0, i + 2 < t.count, ["du", "dal", "dall'", "del", "vom", "de", "do"].contains(raw(t[i - 1], text)), ["au", "al", "bis", "ao"].contains(raw(t[i + 1], text)),
                   case let (end, 0, _)? = plain(i + 2), end > value, end <= 31, unitAt(i + 3) == nil { i += 3; continue }
                if t[i].has(.uPct) { // 百分之九
                    figure.readings = [.init(dimension: .percent, value: value, half: 0.5)]; figure.hasUnit = true
                    out.append(figure); i += 1; continue
                }
                // Clock times in words of their own: 22.30 Uhr, 10 pm, 22h30, 十点半, 10点30分
                if value < 25, decimals == 0 || decimals == 2 {
                    let h = Int(value), m = decimals == 2 ? Int(((value - Double(h)) * 100).rounded()) : 0
                    if oclock(i + 1), !(t[i + 1].has(.uH)), !(text.language == "zh" && !t[i + 1].has(.uOclock)) || (text.language == "zh" && t[i + 1].has(.uOclock)) {
                        var last = i + 1, minute = m
                        if text.language == "zh" || t[i + 1].has(.uOclock) {
                            if case let (v, 0, _)? = plain(i + 2), v < 60, t[i + 2].start - t[i + 1].end <= 1 { minute = Int(v); last = i + 2; if i + 3 < t.count, t[i + 3].has(.uMin), text.language == "zh" { last = i + 3 } }
                            else if i + 2 < t.count, t[i + 2].has(.half), text.language == "zh" { minute = 30; last = i + 2 }
                        }
                        let isPoint = text.language == "zh" && t[i + 1].has(.uPt) && last == i + 1 && !(i > 0 && t[i - 1].hasAny([.am, .pm, .today, .lastNight, .tomorrow, .yesterday]))
                        if isPoint { figure.readings.append(.init(dimension: .score, value: value, half: 0.5)) }
                        let (end, pm) = t[i + 1].has(.uOclock) ? meridiem(i, last) : meridiem(i, i)
                        figure.last = max(last, end); figure.hasUnit = true
                        var hour = h
                        if text.language == "de", i > 0, t[i - 1].has(.half), minute == 0 { hour = h - 1; minute = 30 }
                        figure.readings += clockReadings(hour, minute, pm)
                        out.append(figure); i = figure.last + 1; continue
                    }
                }
                // "siedem i pół godziny", "шесть с половиной часов", "sieben und eine halbe Stunde"
                if decimals == 0, value < 25 {
                    var j = i + 1
                    while j < t.count, j < i + 3, t[j].has(.and) || t[j].article || ["с", "with"].contains(raw(t[j], text)) { j += 1 }
                    let whole = j < t.count && ["pół godziny", "полчаса"].contains(raw(t[j], text))
                    if j > i + 1, j < t.count, t[j].has(.half), let (dim, factor) = whole ? (.time, 60) : unitAt(j + 1)?.tags.compactMap({ unit($0, 1) }).first, dim == .time || dim == .volume || dim == .distance {
                        if whole { j -= 1 }
                        figure.last = j + 1; figure.hasUnit = true
                        figure.readings = [.init(dimension: dim, value: (value + 0.5) * factor, half: 0.1 * factor)]
                        out.append(figure); i = j + 2; continue
                    }
                }
                if let u = unitAt(i + 1) {
                    figure.last = i + 1; figure.hasUnit = true
                                        if u.hasAny([.uH]), decimals == 0 {
                        // 6 h 06, 7 Stunden (und) 12 Minuten, 1h28, 22h30
                        var j = i + 2
                        if j < t.count, t[j].has(.and) { j += 1 }
                        if case let (minutes, 0, _)? = plain(j), minutes < 60 {
                            let withUnit = unitAt(j + 1)?.has(.uMin) == true, digits = t[j].end - t[j].start
                            if withUnit || (j == i + 2 && digits == 2 && !t[j].article && unitAt(j + 1) == nil) || (j == i + 3 && value <= 5 && digits == 2 && unitAt(j + 1) == nil && ["it", "es", "pt", "fr"].contains(text.language)) {
                                figure.last = withUnit ? j + 1 : j
                                figure.readings = [.init(dimension: .time, value: value * 60 + minutes, half: 0.5)]
                                if !withUnit, value < 24, text.language == "fr" || text.language == "pt" || text.language == "es" || text.language == "it" {
                                    figure.readings += clockReadings(Int(value), Int(minutes), meridiem(i, j).pm) }
                                out.append(figure); i = figure.last + 1; continue
                            }
                        }
                        if j < t.count, t[j].has(.half), j > i + 2 || text.language == "zh" || text.language == "en" {
                            figure.last = j; figure.readings = [.init(dimension: .time, value: value * 60 + 30, half: 5)]
                            out.append(figure); i = j + 1; continue
                        }
                        if value <= 24, ["fr", "pt"].contains(text.language) { figure.readings += clockReadings(Int(value), 0, meridiem(i, i + 1).pm); if meridiem(i, i + 1).end > i + 1 { figure.last = meridiem(i, i + 1).end } }
                    }
                    if text.language == "zh", u.has(.uH), text.scalars[u.start..<u.end].contains(0x591A) { // 一个多小时
                        figure.readings = [.init(dimension: .time, value: value * 60 + 15, half: 25)]
                        out.append(figure); i = figure.last + 1; continue
                    }
                    if u.has(.uMin), case let (seconds, 0, _)? = plain(i + 2), seconds < 60, let s = unitAt(i + 3), s.has(.uSec) {
                        figure.last = i + 3; figure.composite = true
                        figure.readings = [.init(dimension: .time, value: value + seconds / 60, half: 0.1)]
                        out.append(figure); i += 4; continue
                    }
                    for tag in u.tags {
                        for v in values {
                            if let (dim, factor) = unit(tag, v) {
                                let half = spelled && value == 1.5 ? 0.1 : self.half(v, decimals: decimals)
                                figure.readings.append(.init(dimension: dim, value: v * factor, half: half * factor))
                            }
                        }
                    }
                    if i + 2 < t.count, isMark(t[i + 2], 47), i + 3 < t.count, t[i + 3].start == t[i + 2].end, !t[i + 3].hasAny([.uDay, .uNight, .perDay, .uMin]) { figure.composite = true }
                    if u.hasAny([.uG, .uKcal, .uMin, .uH]) {
                        let after = i + 3 < t.count && perWords.contains(raw(t[i + 2], text)) && t[i + 3].hasAny([.uKg, .uKm, .uMi, .uM])
                        let ahead = text.language == "zh" && i > 0 && t[i - 1].hasAny([.uKg, .uKm]) && !(i > 1 && { if case .number = t[i - 2].kind { return true }; return false }())
                        if after || ahead { figure.composite = true }
                    }
                    // "9 kcal na minutę", "每分钟9大卡": a price per minute; "2:42 per 500 m": what a pace is counted against; "8 × 50 m", "4组1500米": sets.
                    func said(_ j: Int, _ words: Set<String>) -> Bool { j >= 0 && j < t.count && words.contains(raw(t[j], text)) }
                    if u.hasAny([.uKcal, .uKj, .uM]) {
                        if i + 3 < t.count, perWords.contains(raw(t[i + 2], text)), t[i + 3].has(.uMin) { figure.composite = true }
                        for j in stride(from: i - 1, through: max(0, i - 4), by: -1) where text.language == "zh" && t[j].has(.uMin) && j > 0 {
                            if case .number = t[j - 1].kind { continue }
                            figure.composite = true
                        }
                    }
                    if u.has(.uM), [100, 500, 1000].contains(value), i > 0, perWords.contains(raw(t[i - 1], text)) || (said(i - 1, ["cada", "chaque", "каждые", "każde"])) { figure.composite = true }
                    if i > 0, isTimes(t[i - 1]) { figure.composite = true }
                    if i > 1, t[i - 1].has(.uSet), case .number = t[i - 2].kind { figure.composite = true }
                    out.append(figure); i = figure.last + 1; continue
                }
                // "30-day average", "30-Tage-Schnitt"
                if i + 2 < t.count, isMark(t[i + 1], 45), t[i + 2].hasAny([.uDay, .uNight, .uWeek, .uMonth]) { i += 3; continue }
                // 3 x 8, 85 kg × 9: repetitions and sets
                if (i > 0 && isTimes(t[i - 1])) || (i + 1 < t.count && isTimes(t[i + 1])) { figure.isCount = true; out.append(figure); i += 1; continue }
                // 68/100, 13.2/21, 6/10
                if i + 2 < t.count, isMark(t[i + 1], 47), case let (scale, 0, _)? = plain(i + 2), [5, 10, 21, 100].contains(scale), !spelled {
                    figure.last = i + 2; figure.hasUnit = true
                    figure.readings = [.init(dimension: .score, value: scale == 21 ? value * 100 / 21 : value, half: self.half(value, decimals: decimals) * (scale == 21 ? 100 / 21 : 1))]
                    out.append(figure); i += 3; continue
                }
                if spelled { figure.isCount = true }
                // "zone 2", "第二区": which zone, not how much
                if decimals == 0, value >= 1, value <= 5, (i > 0 && t[i - 1].has(.zone)) || (text.language == "zh" && i + 1 < t.count && t[i + 1].has(.zone)) || (i > 1 && t[i - 1].has(.and) && isCountOfZone(out)) { figure.isCount = true; figure.zone = Int(value); out.append(figure); i += 1; continue }
                if i + 1 < t.count {
                    switch t[i + 1].kind {
                    case .word: figure.countsUnknown = true
                    case .term: if t[i + 1].hasAny(measureTags), !t[i + 1].hasAny([.today, .yesterday]) { figure.countsUnknown = spelled }
                    default: break
                    }
                }
                for v in values { figure.readings.append(.init(dimension: .score, value: v, half: self.half(v, decimals: decimals))) }
                out.append(figure); i += 1; continue

            // "godzinę i 12 minut", "за час и восемь минут", "an hour and 12 minutes": one hour without a number in front.
            case .term where t[i].has(.uH) && i + 2 < t.count && t[i + 1].has(.and) && !t[i].has(.half) && !(i > 0 && { if case .number = t[i - 1].kind { return true }; return false }()):
                guard case let (minutes, 0, _)? = plain(i + 2), minutes < 60 else { i += 1; continue }
                let withUnit = unitAt(i + 3)?.has(.uMin) == true
                guard withUnit || (minutes >= 5 && unitAt(i + 3) == nil) else { i += 1; continue }
                out.append(CoachFigureMention(readings: [.init(dimension: .time, value: 60 + minutes, half: 0.5)], first: i, last: withUnit ? i + 3 : i + 2, hasUnit: true))
                i += withUnit ? 4 : 3

            case .term where t[i].has(.half) && !t[i].has(.avg):
                // "half an hour", "une demi-heure", "полчаса": a figure without digits.
                let raw = String(String.UnicodeScalarView(text.scalars[t[i].start..<t[i].end].compactMap(Unicode.Scalar.init)))
                let whole = ["half an hour", "halbe stunde", "media hora", "demi-heure", "mezz'ora", "meia hora", "pół godziny", "полчаса", "半小时", "半个小时", "半小時", "半個小時"].contains(raw)
                let hour = unitAt(i + 1)?.has(.uH) == true
                if whole || hour {
                    out.append(CoachFigureMention(readings: [.init(dimension: .time, value: 30, half: 3)], first: i, last: hour ? i + 1 : i, hasUnit: true))
                    i += hour ? 2 : 1; continue
                }
                i += 1
            default: i += 1
            }
        }
        // "82.5 × 7": the weight in front of the sign; "from 7.2 to 7.7 h" and "2.5 kg, about 0.6 a week" borrow the unit beside them.
        // "Калорий вчера вышло 1828": the unit stands in front, with nothing of its own.
        for k in out.indices where !out[k].hasUnit && !out[k].isCount && (out[k].readings.first?.value ?? 0) >= 100 && !out[k].countsUnknown {
            var j = out[k].first - 1, steps = 0
            while j >= 0, steps < 6 {
                if case .number = t[j].kind { break }; if case .line = t[j].kind { break }
                if t[j].has(.uKcal), let r = out[k].readings.first, !out[k].readings.contains(where: { $0.dimension == .energy }) { out[k].readings.append(.init(dimension: .energy, value: r.value, half: r.half)); out[k].borrowed = true; break }
                j -= 1; steps += 1
            }
        }
        for k in out.indices.reversed() where !out[k].hasUnit && !(out[k].isCount && !{ if case .number(_, _, let s, _) = t[out[k].first].kind { return s }; return false }()) && !t[out[k].first].article {
            guard let r = out[k].readings.first else { continue }
            func lend(_ other: CoachFigureMention) -> Bool {
                guard other.hasUnit || other.borrowed, !other.composite else { return false }
                if other.borrowed, !other.hasUnit { let more = other.readings.dropFirst().compactMap { o -> CoachFigureMention.Reading? in guard let base = other.readings.first, base.value > 0 else { return nil }; let factor = o.value / base.value; return .init(dimension: o.dimension, value: r.value * factor, half: r.half * factor) }; out[k].readings += more; out[k].borrowed = !more.isEmpty; return out[k].borrowed }
                for tag in t[other.last].tags { if let (dim, factor) = unit(tag, 1), dim != .days, dim != .count, dim != .percent { out[k].readings.append(.init(dimension: dim, value: r.value * factor, half: r.half * factor)); out[k].borrowed = true } }
                return out[k].borrowed
            }
            for back in stride(from: k - 1, through: max(0, k - 5), by: -1) { if lend(out[back]) { break } }
            if !out[k].borrowed, k + 1 < out.count { _ = lend(out[k + 1]) }
        }
        // "7 to 9 hours", "7–8 h": the first number takes the unit of the second.
        for k in out.indices.dropLast() where !out[k].hasUnit && out[k + 1].hasUnit && out[k + 1].first - out[k].last <= 2 {
            let between = t[(out[k].last + 1)..<out[k + 1].first]
            guard between.allSatisfy({ $0.has(.to) || isMark($0, 0x2013) || isMark($0, 45) || isMark($0, 0x2014) || isMark($0, 0x2192) || isMark($0, 0x7E) || isMark($0, 0x3001) }) else { continue }
            let next = out[k + 1]
            var unitTags = t[next.last].tags.compactMap { unit($0, 1) }
            if unitTags.isEmpty { continue }
            if next.readings.contains(where: { $0.dimension == .clock }) { unitTags = [] }
            if let r = out[k].readings.first {
                if unitTags.isEmpty { out[k].readings = clockReadings(Int(r.value), 0, nil) }
                else { out[k].readings = unitTags.map { .init(dimension: $0.0, value: r.value * $0.1, half: r.half * $0.1) } }
                out[k].hasUnit = true; out[k].rangeWithNext = true
            }
        }
        againstOne(&out, text)
        return out
    }

    /// "5:38 gegen 5:45 auf den Kilometer", "1,5 g de proteína por quilo": counted against one kilometre or kilo, wherever it stands
    /// in the line. Such a figure is not in the evidence as it is and is never called wrong.
    private static func againstOne(_ out: inout [CoachFigureMention], _ text: CoachFigureText) {
        let t = text.tokens
        func single(_ j: Int) -> Bool {
            guard j > 0, t[j].hasAny([.uKm, .uMi, .uKg]) else { return false }
            if case .number(_, _, let spelled, _) = t[j - 1].kind { return spelled && t[j - 1].article }
            return true
        }
        for k in out.indices where !out[k].composite && !out[k].isCount {
            let small = out[k].readings.contains { $0.dimension == .time && $0.value < 20 }, light = out[k].readings.contains { $0.dimension == .mass && $0.value < 8 }
            guard small || light else { continue }
            var found = false
            for step in [1, -1] {
                var j = step > 0 ? out[k].last + 1 : out[k].first - 1, n = 0
                while !found, j >= 0, j < t.count, n < 9 {
                    if case .line = t[j].kind { break }
                    if single(j), t[j].has(.uKg) == light || t[j].has(.uKg) != small { found = true }
                    j += step; n += 1
                }
            }
            if found { out[k].composite = true }
        }
    }

    // MARK: Measures

    /// What a word can be about when the figure beside it has this unit; empty when the two do not go together.
    static func measures(_ tag: Tag, _ dim: CoachDimension) -> [CoachMeasure] {
        switch (tag, dim) {
        case (.charge, .score), (.charge, .percent): return [.charge]
        case (.effort, .score), (.effort, .percent): return [.effort]
        case (.load, .score): return [.effort]
        case (.sleep, .time): return [.sleep]
        case (.sleepScore, .percent), (.sleepScore, .score): return [.sleepScore]
        case (.deep, .time), (.deep, .percent): return [.deep]
        case (.rem, .time), (.rem, .percent): return [.rem]
        case (.light, .time), (.light, .percent): return [.light]
        case (.eff, .percent), (.eff, .score): return [.efficiency]
        case (.hrv, .ms), (.hrv, .score): return [.hrv]
        case (.rhr, .bpm), (.rhr, .score), (.rhr, .perMinute): return [.restingHR]
        case (.hr, .bpm), (.hr, .score), (.hr, .perMinute): return [.workoutHR, .restingHR]
        case (.hrmax, .bpm), (.hrmax, .score): return [.maxHR]
        case (.spo2, .percent), (.spo2, .score): return [.spo2]
        case (.resp, .perMinute), (.resp, .score), (.resp, .bpm): return [.respiration]
        case (.skin, .temperature), (.skin, .score): return [.skinTemp]
        case (.steps, .steps), (.steps, .score): return [.steps]
        case (.water, .volume): return [.water]
        case (.weight, .mass): return [.weight, .weightChange]
        case (.weight, .score): return [.weight]
        case (.protein, .mass): return [.protein]
        case (.carbs, .mass): return [.carbs]
        case (.fat, .mass): return [.fat]
        case (.fibre, .mass): return [.fibre]
        case (.food, .energy), (.food, .score): return [.foodEnergy]
        case (.food, .volume): return [.water]
        case (.burn, .energy): return [.workoutEnergy, .burned, .basal, .active]
        case (.basal, .energy): return [.basal]
        case (.foodNote, .score): return [.foodNote]
        case (.debt, .time): return [.debt]
        case (.need, .time): return [.need]
        case (.bed, .clock): return [.bed]
        case (.wake, .clock): return [.wake]
        case (.food, .clock): return [.meal]
        case (.bed, .time): return [.other]
        case (.breaks, .count), (.breaks, .score): return [.breaks]
        case (.zone, .time): return [.zoneTime]
        case (.zone, .bpm): return [.zoneHR]
        case (.e1rm, .mass): return [.e1rm]
        case (.volume, .mass): return [.volume]
        case (.lift, .mass): return [.liftWeight, .e1rm]
        case (.strength, .mass): return [.liftWeight, .e1rm, .volume]
        case (.training, .time), (.run, .time), (.ride, .time), (.swim, .time), (.walk, .time), (.hike, .time), (.row, .time), (.yoga, .time): return [.workoutTime]
        case (.training, .distance), (.run, .distance), (.ride, .distance), (.swim, .distance), (.walk, .distance), (.hike, .distance), (.row, .distance): return [.workoutDistance]
        case (.training, .energy), (.run, .energy), (.ride, .energy), (.swim, .energy), (.walk, .energy), (.hike, .energy), (.row, .energy), (.yoga, .energy): return [.workoutEnergy]
        case (.training, .bpm), (.run, .bpm), (.ride, .bpm), (.swim, .bpm), (.walk, .bpm), (.hike, .bpm), (.row, .bpm), (.yoga, .bpm): return [.workoutHR]
        case (.stress, .score): return [.stress]
        case (.vo2, .score): return [.vo2]
        default: return []
        }
    }

    /// The measure words in `range` that fit the figure's unit, nearest first. A word on the far side of another figure, of an
    /// "and" or of a comma counts as farther away.
    static func nearestMeasures(_ figure: CoachFigureMention, in text: CoachFigureText, range: Range<Int>) -> [Tag] {
        let t = text.tokens
        var found: [(Double, Tag)] = []
        func look(_ order: [Int]) {
            var distance = 0.0
            for j in order {
                switch t[j].kind {
                case .number, .hourMinute: distance += 1.6
                case .mark(let m): distance += m == 44 || m == 40 || m == 41 || m == 0xFF0C || m == 0x3001 ? 1.5 : m == 124 ? 1 : 0.5
                case .line: distance += 3
                case .term, .word, .date:
                    distance += text.language == "zh" ? Double(t[j].end - t[j].start) * 0.6 : 1
                    if t[j].has(.and) { distance += 1 }
                }
                for tag in t[j].tags where measureTags.contains(tag) {
                    if figure.readings.contains(where: { !measures(tag, $0.dimension).isEmpty }) { found.append((distance, tag)) }
                }
            }
        }
        look(Array((range.lowerBound..<max(range.lowerBound, figure.first)).reversed()))
        // What follows is named a little less often than what goes before.
        let mark = found.count
        look(Array(min(range.upperBound, figure.last + 1)..<range.upperBound))
        for k in mark..<found.count { found[k].0 += 0.4 }
        // The unit itself may name the measure ("1,828 calories", "8 000 pas").
        for tag in t[figure.last].tags where measureTags.contains(tag) && figure.last > figure.first {
            if figure.readings.contains(where: { !measures(tag, $0.dimension).isEmpty }) { found.append((tag == .steps ? 0 : 6, tag)) }
        }
        let sorted = found.sorted { $0.0 < $1.0 }
        guard let best = sorted.first?.0 else { return [] }
        return sorted.filter { $0.0 <= best + 0.01 }.map(\.1)
    }
}
