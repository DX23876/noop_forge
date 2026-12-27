import Foundation

/// What a figure can be about.
enum CoachMeasure: Hashable {
    case charge, effort, sleep, sleepScore, deep, rem, light, efficiency, hrv, restingHR, maxHR, spo2, respiration, skinTemp, steps
    case workoutTime, workoutDistance, workoutHR, workoutEnergy
    case weight, weightChange, water, foodEnergy, protein, carbs, fat, fibre, foodNote, itemMass
    case burned, basal, active
    case liftWeight, e1rm, volume, reps, meal
    case zoneTime, zoneHR, need, debt, breaks, bed, wake, loadChange, effect, tolerance, stress, vo2, midpoint
    case lab(String), other
}

enum CoachDimension: Hashable { case time, distance, mass, energy, percent, bpm, ms, score, volume, temperature, perMinute, steps, clock, lab, count, days, perKg }

/// One figure the model was given, with what it is about and which day or window it stands for.
struct CoachFact {
    enum Scope: Equatable { case day(Int), average(Int?), window(Int, Int), goal, none }
    var measure: CoachMeasure, dimension: CoachDimension
    var value: Double
    /// Half of the last printed digit, in the base unit.
    var half: Double
    var scope: Scope
    var name: String?
    var line: Int
}

/// Reads the context block and the tool results in the form the coach gets them (English, written by code) into facts.
/// Lines it does not know are read with the English word list, so a new tool line still counts as evidence.
struct CoachEvidenceIndex {
    private(set) var facts: [CoachFact] = []
    private(set) var lines: [String] = []
    private(set) var byMeasure: [CoachMeasure: [Int]] = [:]
    private(set) var byDimension: [CoachDimension: [Int]] = [:]
    /// Every date named anywhere in the evidence.
    private(set) var dates: Set<Int> = []
    private(set) var today: Int?
    private var section = Section.none
    private var history: CoachMeasure?
    private var strengthDay: Int?
    private var year = 2026

    private enum Section { case none, average(Int), range, zones, strength, food, water, labs }

    // MARK: Days

    /// Days since 1970 of a civil date.
    static func day(_ y: Int, _ m: Int, _ d: Int) -> Int {
        let y2 = m <= 2 ? y - 1 : y, era = (y2 >= 0 ? y2 : y2 - 399) / 400, yoe = y2 - era * 400
        let doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1, doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }
    /// 1 Monday … 7 Sunday.
    static func weekday(_ day: Int) -> Int { ((day + 3) % 7 + 7) % 7 + 1 }
    static func civil(_ day: Int) -> (y: Int, m: Int, d: Int) {
        let z = day + 719_468, era = (z >= 0 ? z : z - 146_096) / 146_097, doe = z - era * 146_097
        let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365, doy = doe - (365 * yoe + yoe / 4 - yoe / 100), mp = (5 * doy + 2) / 153
        let m = mp < 10 ? mp + 3 : mp - 9
        return (yoe + era * 400 + (m <= 2 ? 1 : 0), m, doy - (153 * mp + 2) / 5 + 1)
    }
    static func key(_ text: Substring) -> Int? {
        let u = Array(text.utf8.prefix(10))
        guard u.count == 10, u[4] == 45, u[7] == 45 else { return nil }
        func n(_ a: Int, _ b: Int) -> Int? { var v = 0; for i in a..<b { guard u[i] >= 48, u[i] <= 57 else { return nil }; v = v * 10 + Int(u[i] - 48) }; return v }
        guard let y = n(0, 4), let m = n(5, 7), let d = n(8, 10), (1...12).contains(m), (1...31).contains(d) else { return nil }
        return day(y, m, d)
    }

    // MARK: Building

    init(texts: [String], today given: Int?) {
        today = given
        for text in texts {
            section = .none; history = nil; strengthDay = nil
            for raw in text.split(separator: "\n", omittingEmptySubsequences: false) { read(raw) }
        }
        for (i, fact) in facts.enumerated() {
            byMeasure[fact.measure, default: []].append(i)
            byDimension[fact.dimension, default: []].append(i)
        }
    }

    private mutating func add(_ m: CoachMeasure, _ dim: CoachDimension, _ n: Num, _ factor: Double = 1, _ scope: CoachFact.Scope, name: String? = nil) {
        facts.append(CoachFact(measure: m, dimension: dim, value: abs(n.value) * factor, half: n.half * factor, scope: scope, name: name, line: lines.count - 1))
    }

    struct Num { var value: Double, half: Double, after: Substring, before: Substring }

    /// Numbers of a piece of an evidence line, with what follows each.
    static func numbers(_ s: Substring) -> [Num] {
        var out: [Num] = []
        let u = s.utf8
        var i = u.startIndex, last = u.startIndex
        while i < u.endIndex {
            let c = u[i]
            guard c >= 48, c <= 57 else { i = u.index(after: i); continue }
            if i > u.startIndex { let p = u[u.index(before: i)]; if (p >= 97 && p <= 122) || (p >= 65 && p <= 90) {
                while i < u.endIndex, (u[i] >= 48 && u[i] <= 57) || u[i] == 46 { i = u.index(after: i) }; continue } }
            var value = 0.0, decimals = 0, dot = false, j = i
            while j < u.endIndex {
                let d = u[j]
                if d >= 48, d <= 57 { value = value * 10 + Double(d - 48); if dot { decimals += 1 } }
                else if d == 46, !dot, let k = u.index(j, offsetBy: 1, limitedBy: u.endIndex), k < u.endIndex, u[k] >= 48, u[k] <= 57 { dot = true }
                else if d == 44, !dot, let k = u.index(j, offsetBy: 3, limitedBy: u.endIndex), k < u.endIndex, u[k] >= 48, u[k] <= 57,
                        u[u.index(j, offsetBy: 1)] >= 48, u[u.index(j, offsetBy: 1)] <= 57 { /* 1,065 */ }
                else if d == 44, !dot, let k = u.index(j, offsetBy: 1, limitedBy: u.endIndex), k < u.endIndex, u[k] >= 48, u[k] <= 57 { dot = true /* 11,2 as a phone set to Germany writes it */ }
                else { break }
                j = u.index(after: j)
            }
            let scale = pow(10, Double(decimals))
            out.append(Num(value: value / scale, half: 0.5 / scale, after: s[j...], before: s[last..<i]))
            last = j; i = j
        }
        return out
    }

    private static let labels: [(String, CoachMeasure, CoachDimension, Double)] = [
        ("charge", .charge, .score, 1), ("recovery", .charge, .score, 1), ("effort", .effort, .score, 1), ("strain", .effort, .score, 1),
        ("rest ", .sleep, .time, 60), ("slept", .sleep, .time, 60), ("sleep", .sleep, .time, 60), ("deep", .deep, .time, 60), ("rem ", .rem, .time, 60), ("light", .light, .time, 60),
        ("eff ", .efficiency, .percent, 1), ("hrv", .hrv, .ms, 1), ("resting hr", .restingHR, .bpm, 1), ("rhr", .restingHR, .bpm, 1), ("avg hr", .workoutHR, .bpm, 1),
        ("spo2", .spo2, .percent, 1), ("respirat", .respiration, .perMinute, 1), ("skin", .skinTemp, .temperature, 1), ("steps", .steps, .steps, 1),
        ("active energy", .active, .energy, 1), ("disturbances", .breaks, .count, 1), ("hydration", .water, .volume, 1), ("weight", .weight, .mass, 1000),
        ("resting_hr", .restingHR, .bpm, 1), ("sleep_total", .sleep, .time, 1), ("respiratory", .respiration, .perMinute, 1), ("oxygen", .spo2, .percent, 1),
    ]
    private static func label(_ text: String) -> (CoachMeasure, CoachDimension, Double)? {
        for l in labels where text.hasPrefix(l.0) || text == l.0.trimmingCharacters(in: .whitespaces) { return (l.1, l.2, l.3) }
        return nil
    }

    /// "charge 68", "HRV 59ms", "sleep: 7.2h", "deep 74m".
    private mutating func labelled(_ piece: Substring, _ scope: CoachFact.Scope) {
        let text = piece.drop { $0 == " " }
        let lower = text.lowercased()
        guard let (measure, dim, factor) = Self.label(lower), let n = Self.numbers(text).first else { return }
        var f = factor
        if dim == .time { let unit = n.after.drop { $0 == " " }.first; f = unit == "m" ? 1 : unit == "h" ? 60 : factor }
        add(measure, dim, n, f, scope)
    }

    private func date(in s: Substring) -> Int? {
        var i = s.startIndex
        while let r = s[i...].firstIndex(where: { $0 == "2" }) {
            if let d = Self.key(s[r...]) { return d }
            i = s.index(after: r)
        }
        return nil
    }

    private mutating func read(_ raw: Substring) {
        lines.append(String(raw))
        let line = raw.drop { $0 == " " || $0 == "•" || $0 == "-" || $0 == "\t" }
        guard !line.isEmpty else { if case .average = section { section = .none }; return }
        if raw.utf8.count > 4000 { return }
        if line.hasPrefix("Right now:") { if let d = date(in: line) { if today == nil { today = d }; dates.insert(d) }; return }

        // Section heads
        if line.hasPrefix("30-day averages") { section = .average(30); return }
        if line.hasPrefix("7-day averages") { for p in line.dropFirst(15).components(separatedBy: ",") { labelled(p[...], .average(7)) }; return }
        if line.hasPrefix("Per metric") || line.hasPrefix("RANGE REPORT") { section = .range; year = today ?? 0; rangeWindow = window(in: line) ?? rangeWindow; return }
        if line.hasPrefix("LOCAL METRIC HISTORY") { // i18n: ignore a heading of the prompt block, read here
            let name = line.components(separatedBy: "— ").last?.lowercased() ?? ""
            history = (name.hasPrefix("resting") ? .restingHR : Self.label(name)?.0) ?? .other
            section = .none; return
        }
        if line.hasPrefix("HYDRATION LOG") { section = .water
            if let r = line.range(of: "goal "), let n = Self.numbers(line[r.upperBound...]).first { add(.water, .volume, n, 1, .goal) }; return }
        if line.hasPrefix("LAB BOOK") { section = .labs; return }
        if line.hasPrefix("TIME IN ZONE") { section = .zones; return } // i18n: ignore a heading of the prompt block, read here
        if line.hasPrefix("STRENGTH HISTORY") { section = .strength; loose(line); return }
        if line.hasPrefix("HR ZONES") { zoneBands(line); return }
        if line.hasPrefix("NOTES are") || line.hasPrefix("How to read") || line.hasPrefix("SCORE NAMES") || line.hasPrefix("Recent days") { return } // i18n: ignore a heading of the prompt block, read here

        // Dated rows
        if let d = Self.key(line) {
            dates.insert(d)
            let rest = line.dropFirst(10)
            if case .water = section, let n = Self.numbers(rest).first { add(.water, .volume, n, 1, .day(d)); return }
            if rest.hasPrefix(":") {
                if rest.contains("·") { foodDay(rest, d) }
                else if let r = rest.range(of: "target effort "), let n = Self.numbers(rest[r.upperBound...]).first { add(.effort, .score, n, 1, .day(d), name: rest.lowercased()) }
                else { dayRow(rest, d) }
                return
            }
            if rest.contains(" kcal, P ") { foodEntry(rest, d); return }
            if rest.contains("kg volume") {
                strengthDay = d
                for n in Self.numbers(rest) where n.after.hasPrefix(" kg volume") { add(.volume, .mass, n, 1000, .day(d)) }
                return
            }
            if rest.contains(" min") || rest.contains("avg HR") || rest.contains(" km") || rest.contains(" kcal") { workout(rest, d); return }
            loose(line); return
        }

        switch section {
        case .average(let days):
            for p in line.components(separatedBy: ", ") { labelled(p[...], .average(days)) }
            return
        case .range where line.contains("mean "):
            rangeRow(line); return
        case .zones:
            if line.hasPrefix("Zone "), let r = line.range(of: ": "), let n = Self.numbers(line[r.upperBound...]).first {
                add(.zoneTime, .time, n, 1, .none, name: String(line.dropFirst(5).prefix(1))); return }
        case .labs:
            if line.contains(":") || line.contains(",") { labs(line); return }
        default: break
        }
        if let day = strengthDay, line.contains(" kg × ") { sets(line, day); return }
        if line.contains("first e1RM") { lift(line); return }
        if let measure = history, let n = Self.numbers(line).first(where: { $0.before.hasSuffix("mean ") }) {
            let (dim, factor) = Self.dimension(measure, n.after)
            if line.hasPrefix("Summary") { add(measure, dim, n, factor, .average(nil)); return }
            let head = line.prefix(7)
            if head.count == 7, let y = Int(head.prefix(4)), let m = Int(head.suffix(2)), (1...12).contains(m) {
                add(measure, dim, n, factor, .window(Self.day(y, m, 1), Self.day(m == 12 ? y + 1 : y, m == 12 ? 1 : m + 1, 1) - 1)); return
            }
            add(measure, dim, n, factor, .average(nil)); return
        }
        loose(line)
    }

    private static func dimension(_ m: CoachMeasure, _ after: Substring) -> (CoachDimension, Double) {
        let unit = after.drop { $0 == " " }
        switch m {
        case .hrv: return (.ms, 1)
        case .restingHR, .workoutHR: return (.bpm, 1)
        case .weight: return (.mass, unit.hasPrefix("lb") ? 453.592 : 1000)
        case .sleep, .deep, .rem, .light: return (.time, unit.hasPrefix("m") ? 1 : 60)
        case .steps: return (.steps, 1)
        case .water: return (.volume, 1)
        case .spo2, .efficiency: return (.percent, 1)
        case .respiration: return (.perMinute, 1)
        case .skinTemp: return (.temperature, 1)
        default:
            if unit.hasPrefix("kcal") { return (.energy, 1) }
            if unit.hasPrefix("km") { return (.distance, 1) }
            if unit.hasPrefix("kg") { return (.mass, 1000) }
            if unit.hasPrefix("bpm") { return (.bpm, 1) }
            if unit.hasPrefix("ms") { return (.ms, 1) }
            if unit.hasPrefix("%") { return (.percent, 1) }
            return (.score, 1)
        }
    }

    private mutating func dayRow(_ rest: Substring, _ d: Int) {
        let slept = rest.contains("slept")
        for piece in rest.dropFirst().components(separatedBy: ", ") {
            let p = piece.trimmingCharacters(in: .whitespaces)
            if slept, let arrow = p.range(of: "→"), let a = Self.clock(p[..<arrow.lowerBound].suffix(5)), let b = Self.clock(p[arrow.upperBound...].prefix(5)) {
                facts.append(CoachFact(measure: .bed, dimension: .clock, value: Double(a), half: 0.5, scope: .day(d), line: lines.count - 1))
                facts.append(CoachFact(measure: .wake, dimension: .clock, value: Double(b), half: 0.5, scope: .day(d), line: lines.count - 1))
                facts.append(CoachFact(measure: .other, dimension: .time, value: Double((b - a + 1440) % 1440), half: 1, scope: .day(d), name: "in bed", line: lines.count - 1))
                continue
            }
            labelled(p[...], .day(d))
        }
    }
    private static func clock(_ s: Substring) -> Int? {
        let p = s.split(separator: ":"); guard p.count == 2, let h = Int(p[0]), let m = Int(p[1]) else { return nil }
        return h * 60 + m
    }

    private mutating func workout(_ rest: Substring, _ d: Int) {
        let parts = rest.components(separatedBy: ", ")
        let sport = parts[0].trimmingCharacters(in: .whitespaces).lowercased()
        for p in parts.dropFirst() {
            guard let n = Self.numbers(p[...]).first else { continue }
            let after = n.after.drop { $0 == " " }
            if p.hasPrefix("effort") { add(.effort, .score, n, 1, .day(d), name: sport) }
            else if p.hasPrefix("avg HR") { add(.workoutHR, .bpm, n, 1, .day(d), name: sport) }
            else if after.hasPrefix("min") { add(.workoutTime, .time, n, 1, .day(d), name: sport) }
            else if after.hasPrefix("kcal") { add(.workoutEnergy, .energy, n, 1, .day(d), name: sport) }
            else if after.hasPrefix("km") { add(.workoutDistance, .distance, n, 1, .day(d), name: sport) }
            else if after.hasPrefix("mi") { add(.workoutDistance, .distance, n, 1.609344, .day(d), name: sport) }
            else { add(.other, .score, n, 1, .day(d), name: sport) }
        }
    }

    private mutating func foodDay(_ rest: Substring, _ d: Int) {
        let map: [(String, CoachMeasure, CoachDimension)] = [("kcal ", .foodEnergy, .energy), ("protein ", .protein, .mass), ("carbs ", .carbs, .mass), ("fat ", .fat, .mass),
                                                             ("fibre ", .fibre, .mass), ("note ", .foodNote, .score)]
        for piece in rest.components(separatedBy: "·") {
            let p = piece.trimmingCharacters(in: .whitespaces)
            if let m = map.first(where: { p.hasPrefix($0.0) }), let n = Self.numbers(p[...]).first { add(m.1, m.2, n, 1, .day(d)) }
            else if p.hasPrefix("goal"), let n = Self.numbers(p[...]).first { add(.foodEnergy, .energy, n, 1, .goal) }
        }
    }

    private mutating func foodEntry(_ rest: Substring, _ d: Int) {
        guard let open = rest.lastIndex(of: "("), let close = rest[open...].firstIndex(of: ")") else { return }
        let name = rest[..<open].lowercased()
        if let colon = rest[..<open].firstIndex(of: ":"), let h = Int(rest[..<colon].suffix(2).trimmingCharacters(in: .whitespaces)), let m = Int(rest[colon...].dropFirst().prefix(2)) {
            let tail = rest[colon...].dropFirst(3).prefix(3), hour = tail.contains("PM") ? h % 12 + 12 : tail.contains("AM") ? h % 12 : h
            facts.append(CoachFact(measure: .meal, dimension: .clock, value: Double(hour * 60 + m), half: 0.5, scope: .day(d), name: name, line: lines.count - 1))
        }
        if let n = Self.numbers(rest[open..<close]).first { add(.itemMass, .mass, n, 1, .day(d), name: name) }
        for (i, piece) in rest[close...].dropFirst(2).components(separatedBy: ", ").enumerated() {
            guard let n = Self.numbers(piece[...]).first else { continue }
            let p = piece.trimmingCharacters(in: .whitespaces)
            if i == 0 { add(.foodEnergy, .energy, n, 1, .day(d), name: name) }
            else if p.hasPrefix("P ") { add(.protein, .mass, n, 1, .day(d), name: name) }
            else if p.hasPrefix("C ") { add(.carbs, .mass, n, 1, .day(d), name: name) }
            else if p.hasPrefix("F ") { add(.fat, .mass, n, 1, .day(d), name: name) }
        }
    }

    private mutating func sets(_ line: Substring, _ d: Int) {
        guard let colon = line.firstIndex(of: ":") else { return }
        let name = line[..<colon].lowercased()
        for n in Self.numbers(line[colon...]) {
            if n.after.hasPrefix(" kg") { add(.liftWeight, .mass, n, 1000, .day(d), name: name) }
            else if n.after.hasPrefix(" lb") { add(.liftWeight, .mass, n, 453.592, .day(d), name: name) }
            else if n.before.hasSuffix("× ") { add(.reps, .count, n, 1, .day(d), name: name) }
            else if n.before.hasSuffix("RPE ") { add(.other, .score, n, 1, .day(d), name: name) }
        }
    }

    private mutating func lift(_ line: Substring) {
        guard let colon = line.firstIndex(of: ":") else { return }
        let name = line[..<colon].lowercased()
        for n in Self.numbers(line[colon...]) where n.after.hasPrefix(" kg") || n.after.hasPrefix(" lb") {
            let factor = n.after.hasPrefix(" lb") ? 453.592 : 1000
            if n.after.dropFirst(3).hasPrefix("/week") { add(.other, .mass, n, factor, .average(nil), name: name) }
            else { add(n.before.contains("measured") ? .liftWeight : .e1rm, .mass, n, factor, .none, name: name) }
        }
    }

    private var rangeWindow: (Int, Int)?
    private func window(in s: Substring) -> (Int, Int)? {
        guard let arrow = s.range(of: "→"), let a = date(in: s[..<arrow.lowerBound]), let b = date(in: s[arrow.upperBound...]) else { return nil }
        return (a, b)
    }
    private mutating func rangeRow(_ line: Substring) {
        guard let colon = line.firstIndex(of: ":") else { return }
        let name = line[..<colon].lowercased()
        guard let (measure, dim, factor) = Self.label(name) else { return }
        let w = rangeWindow, length = w.map { $0.1 - $0.0 + 1 }
        let end = line.range(of: "(n=")?.lowerBound ?? line.endIndex
        var latest: Int?
        if let r = line.range(of: " on ") { latest = date(in: line[r.upperBound...]) }
        for n in Self.numbers(line[colon..<(line.range(of: " on ")?.lowerBound ?? end)]) {
            if n.before.hasSuffix("latest ") || n.before.hasSuffix("latest -") { add(measure, dim, n, factor, latest.map { .day($0) } ?? .none) }
            else if n.before.contains("mean") { add(measure, dim, n, factor, .average(length)) }
            else { add(measure, dim, n, factor, .none, name: "half") }
        }
    }

    private mutating func zoneBands(_ line: Substring) {
        for n in Self.numbers(line) {
            let tail = n.after.prefix(12)
            if n.before.hasSuffix("HRmax ") { add(.maxHR, .bpm, n, 1, .none) }
            else if tail.contains("%") { add(.other, .percent, n, 1, .none) }
            else { add(.zoneHR, .bpm, n, 1, .none) }
        }
    }

    private mutating func labs(_ line: Substring) {
        let day = date(in: line)
        if let day { dates.insert(day) }
        let pieces = line.contains(":") ? [String(line)] : line.components(separatedBy: ", ")
        for piece in pieces {
            // The name may hold digits (HbA1c): the value is the last number that has something in front of it.
            let body = piece.components(separatedBy: " (").first ?? piece
            guard let n = Self.numbers(body[...]).last(where: { $0.before.hasSuffix(" ") }) else { continue }
            let name = body.prefix { $0 != ":" }.lowercased()
            facts.append(CoachFact(measure: .lab(line.contains(":") ? name : String(name.prefix(while: { !$0.isNumber || name.hasPrefix("hba1c") })).trimmingCharacters(in: .whitespaces)),
                                   dimension: .lab, value: n.value, half: n.half, scope: day.map { .day($0) } ?? .none,
                                   name: n.after.trimmingCharacters(in: .whitespaces).lowercased(), line: lines.count - 1))
        }
    }

    // MARK: Lines without a fixed form

    /// Reads a line with the English word list; what stands beside a known measure becomes a fact of that measure.
    private mutating func loose(_ line: Substring) {
        guard line.utf8.contains(where: { $0 >= 48 && $0 <= 57 }) else { return }
        // Named lines whose words would mislead the general reading.
        if line.hasPrefix("Trend change") || line.hasPrefix("Rates:") {
            for n in Self.numbers(line) where !n.after.hasPrefix("d ") {
                let days = n.before.contains("30d") ? 30 : n.before.contains("7d") ? 7 : nil
                add(.weightChange, .mass, n, 1000, .average(n.before.contains("start") ? 3650 : days)) }
            return
        }
        if line.hasPrefix("Weight goal"), let n = Self.numbers(line).first {
            add(.weight, .mass, n, 1000, .goal); if let d = date(in: line) { dates.insert(d) }; return }
        if line.hasPrefix("Weight trend") || line.hasPrefix("Body: weight"), let t = today {
            for n in Self.numbers(line) where !n.after.hasPrefix("d ago") {
                add(.weight, .mass, n, 1000, n.before.contains("trend") ? .average(nil) : .day(t)) }
            return
        }
        if line.hasPrefix("Profile:") {
            for n in Self.numbers(line) {
                if n.after.hasPrefix(" kg") || n.after.hasPrefix(" lb") { add(.weight, .mass, n, n.after.hasPrefix(" kg") ? 1000 : 453.592, .none, name: "profile") }
                else if n.before.hasSuffix("HRmax ") { add(.maxHR, .bpm, n, 1, .none) } else { add(.other, .count, n, 1, .none) }
            }
            return
        }
        if line.hasPrefix("Sleep debt") || line.hasPrefix("Sleep need") {
            let numbers = Self.numbers(line)
            for (i, n) in numbers.enumerated() {
                let after = n.after.drop { $0 == " " }
                if after.hasPrefix("h need") { add(.need, .time, n, 60, .goal) }
                else if line.hasPrefix("Sleep need"), after.hasPrefix("h"), i + 1 < numbers.count {
                    add(.need, .time, Num(value: n.value * 60 + numbers[i + 1].value, half: 0.5, after: "", before: ""), 1, .goal); return }
                else if after.hasPrefix("h") { add(.debt, .time, n, 60, .none) }
            }
            return
        }
        if line.contains(" Charge lower") || line.contains(" Charge higher") { // "Alcohol: Each extra unit tends to line up with about 5.0 Charge lower"
            for n in Self.numbers(line) where n.after.hasPrefix(" Charge ") { add(.effect, .score, n, 1, .none, name: line.prefix { $0 != ":" }.lowercased()) }
            return
        }
        if line.contains(" pts"), line.contains(":") { // charge drivers
            let name = line.prefix { $0 != ":" }.lowercased()
            let measure: (CoachMeasure, CoachDimension)? = name.contains("variab") ? (.hrv, .ms) : name.contains("resting") ? (.restingHR, .bpm)
                : name.contains("respir") ? (.respiration, .perMinute) : name.contains("skin") ? (.skinTemp, .temperature) : name.contains("sleep") ? (.sleepScore, .percent) : nil
            for n in Self.numbers(line) {
                if n.after.hasPrefix(" pts") { add(.effect, .score, n, 1, .none, name: name) }
                else if let measure { add(measure.0, measure.1, n, 1, n.after.contains("baseline") && !n.after.contains("vs ") ? .average(nil) : today.map { .day($0) } ?? .none) }
            }
            return
        }
        let text = CoachFigureText(String(line), language: "en")
        for figure in CoachFigureReader.figures(in: text) {
            for reading in figure.readings where reading.dimension != .days {
                let near = CoachFigureReader.nearestMeasures(figure, in: text, range: 0..<text.tokens.count)
                let scope: CoachFact.Scope = line.lowercased().contains("goal") || line.contains("target") ? .goal : .none
                let measures = near.isEmpty ? [.other] : near.flatMap { CoachFigureReader.measures($0, reading.dimension) }
                for m in measures.isEmpty ? [.other] : measures {
                    facts.append(CoachFact(measure: m, dimension: reading.dimension, value: abs(reading.value), half: reading.half, scope: scope, name: "loose", line: lines.count - 1))
                }
            }
        }
        for token in text.tokens { if case .date(let y?, let m, let d) = token.kind { dates.insert(Self.day(y, m, d)) } }
    }
}
