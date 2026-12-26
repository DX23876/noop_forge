import Foundation

/// Whether one figure of the reply is given by the evidence. See `CoachFigureCheck` for the rule.
extension CoachFigureCheck.Checker {
    typealias Verdict = CoachFigureCheck.Verdict
    typealias DayRef = CoachFigureCheck.DayRef
    typealias Reading = CoachFigureMention.Reading

    /// What stands around a figure.
    struct Place {
        var clause: Range<Int>, sentence: Range<Int>
        var near: Set<CoachFigureWords.Tag>, wide: Set<CoachFigureWords.Tag>
        /// Measure words, nearest first group, then all of the sentence.
        var nearest: [CoachFigureWords.Tag], all: [CoachFigureWords.Tag], measureNamedHere: Bool
        /// Measure words of the lines before and of the question.
        var context: [CoachFigureWords.Tag]
        /// The day beside the figure stands behind it, so it may already belong to the next statement.
        var dayFollows: Bool
        /// The days of the closest earlier line that names one.
        var lastSpoken: [DayRef]
        /// The figure stands in a list or table under a line that proposes something.
        var plan: Bool
        var zones: Set<Int>
        /// Days beside the figure, in the sentence, and carried over from the lines before.
        var day: [DayRef], sentenceDays: [DayRef], carried: [DayRef]
        var neighbours: [Reading]
        var before: [Reading]
        var isList: Bool
    }

    struct Operand { var value: Double, half: Double }
    enum Fit { case covered(Int?), loose(CoachFigureCheck.Reason?, Int = #line), miss(CoachFigureCheck.Reason) }

    func tags(_ r: Range<Int>) -> Set<CoachFigureWords.Tag> { var out = Set<CoachFigureWords.Tag>(); for i in r { out.formUnion(text.tokens[i].tags) }; return out }

    private func place(_ k: Int) -> Place {
        let f = figures[k]
        let s = range(sentences, holding: f.first), sentence = sentences[s]
        let clause = clauses[range(clauses, holding: f.first)].clamped(to: sentence)
        let heading = headings[s]
        var nearest: [CoachFigureWords.Tag] = [], here = true
        if let column = columns[f.first] { nearest = CoachFigureReader.nearestMeasures(f, in: text, range: column) }
        if nearest.isEmpty, let row = rowHeads[f.first] { nearest = CoachFigureReader.nearestMeasures(f, in: text, range: row) }
        if nearest.isEmpty { nearest = CoachFigureReader.nearestMeasures(f, in: text, range: clause) }
        if nearest.isEmpty { nearest = CoachFigureReader.nearestMeasures(f, in: text, range: sentence) }
        var all = Array(tags(sentence)).filter { CoachFigureReader.measureTags.contains($0) }
        var context: [CoachFigureWords.Tag] = []
        do {
            var seen = Set<CoachFigureWords.Tag>()
            if let heading { seen.formUnion(tags(heading)) }
            for back in max(0, s - 4)..<max(0, s) { seen.formUnion(tags(sentences[back])) }
            seen.formUnion(questionTags)
            if !seen.isDisjoint(with: [.night, .uNight, .lastNight, .nightBefore]) { seen.insert(.sleep) }
            context = seen.filter { CoachFigureReader.measureTags.contains($0) }.sorted { $0.rawValue < $1.rawValue }
        }
        if nearest.isEmpty {
            here = false
            nearest = context.filter { tag in f.readings.contains { !CoachFigureReader.measures(tag, $0.dimension).isEmpty } }
        }
        let sentenceDays: [DayRef]
        var day: [DayRef] = []
        if let row = rowHeads[f.first], case let d = days(in: row) + (columns[f.first].map { days(in: $0) } ?? []), !d.isEmpty { day = d; sentenceDays = d } else {
            sentenceDays = days(in: sentence)
            let daysHere = sentenceDays.filter { clause.contains($0.at) }
            if let close = daysHere.min(by: { distance($0.at, f) < distance($1.at, f) }) { day = [close] }
            else if let close = sentenceDays.last(where: { $0.at < f.first }) { day = [close] }
        }
        var carried: [DayRef] = heading.map { days(in: $0) } ?? []
        var nearDays: [DayRef] = carried
        var back = s - 1
        while back >= 0, back >= s - 6 { let d = days(in: sentences[back]); if nearDays.isEmpty { nearDays = d }; carried += d; back -= 1 }
        if nearDays.isEmpty { nearDays = questionDays }
        carried += questionDays
        var plan = false
        if let heading { plan = !tags(heading).isDisjoint(with: [.propose, .tomorrow, .gentle]) }
        else if rowHeads[f.first] != nil || columns[f.first] != nil {
            var top = s; while top > 0, rowHeads[sentences[top].lowerBound + 1] != nil || columns[sentences[top].lowerBound + 1] != nil { top -= 1 }
            plan = tags(sentences[top]).contains(.propose) || (top > 0 && tags(sentences[top - 1]).contains(.propose))
        }
        // The zone named in front of the figure, or all of the clause.
        var zones = Set<Int>()
        var behind = Set<Int>()
        for j in (rowHeads[f.first] ?? clause) where text.tokens[j].has(.zone) {
            let last = text.scalars[text.tokens[j].end - 1]
            if last >= 49, last <= 53 { if j < f.first { zones.insert(Int(last - 48)) } else { behind.insert(Int(last - 48)) } }
        }
        for other in figures where other.zone != nil && clause.contains(other.first) { if other.first < f.first { zones.insert(other.zone!) } else { behind.insert(other.zone!) } }
        if zones.isEmpty { zones = behind }
        var neighbours: [Reading] = [], before: [Reading] = []
        for (j, other) in figures.enumerated() where j != k {
            if sentence.contains(other.first) { neighbours += other.readings }
            else if other.first < f.first, other.first >= (s >= 6 ? sentences[s - 6].lowerBound : 0) { before += other.readings }
        }
        return Place(clause: clause, sentence: sentence, near: tags(clause), wide: tags(sentence), nearest: nearest, all: all, measureNamedHere: here, context: context, dayFollows: (day.first?.at ?? 0) > f.first, lastSpoken: nearDays, plan: plan, zones: zones,
                     day: day, sentenceDays: sentenceDays, carried: carried, neighbours: neighbours, before: before, isList: heading != nil)
    }

    private func distance(_ at: Int, _ f: CoachFigureMention) -> Double {
        // A day in front of the figure is a little nearer than one behind it.
        at < f.first ? Double(f.first - at) : Double(at - f.last) + 0.5
    }

    // MARK: The verdict

    func judge(_ k: Int) -> Verdict? {
        let f = figures[k], p = place(k)
        // Repetitions: "67.5 公斤 9 下"
        if f.last > f.first, text.tokens[f.last].has(.uRep), Set(p.context).union(p.wide).contains(.lift) || p.neighbours.contains(where: { $0.dimension == .mass && $0.value >= 1000 }) { return nil }
        // The word right in front says what a bare number is; the unit of its neighbour does not.
        let titled = !f.hasUnit && f.borrowed && f.readings.contains { $0.dimension == .score } && isTitled(f, p)
        if f.composite { return Verdict(status: .unclear, reason: nil, line: nil) }
        let approx = roundness(f)
        var best: Fit?
        let isClock = f.readings.contains { $0.dimension == .clock } && (p.wide.contains(.bed) || p.wide.contains(.wake) || p.near.contains(.clock))
        for reading in f.readings where !(titled && reading.dimension != .score) && reading.dimension != .count && reading.dimension != .days {
            guard let fit = fit(reading, f, p, approx) else { continue }
            // Beside "in bed" or "up" it is a time of day; the reading as a length only helps.
            if isClock, reading.dimension == .time, case .miss = fit { continue }
            switch (fit, best) {
            case (.covered, _): best = fit
            case (.loose, .covered?): break
            case (.loose, _): best = fit
            case (.miss, nil): best = fit
            default: break
            }
            if case .covered = fit { break }
        }
        switch best {
        case nil: return f.hasUnit ? Verdict(status: isProposal(f, p) ? .leftAlone : .unclear, reason: isProposal(f, p) ? .proposal : nil, line: nil) : nil
        case .covered(let line)?: return Verdict(status: .covered, reason: nil, line: line)
        case .loose(let reason, let at)?: return Verdict(status: .unclear, reason: reason, line: nil, note: at)
        case .miss(let reason)?:
            if isGeneral(p) { return Verdict(status: .leftAlone, reason: .general, line: nil) }
            if isProposal(f, p) { return Verdict(status: .leftAlone, reason: .proposal, line: nil) }
            // Weight times repetitions over several sets: the evidence has it for whole sessions only.
            if f.readings.contains(where: { $0.dimension == .mass && $0.value >= 400_000 }) { return Verdict(status: .unclear, reason: nil, line: nil, note: 6) }
            if f.countsUnknown, !(p.measureNamedHere && f.first > p.clause.lowerBound && (f.readings.first?.value ?? 0) >= 20 && text.tokens[p.clause.lowerBound..<f.first].contains { $0.hasAny(Set(p.nearest)) }) { return Verdict(status: .unclear, reason: nil, line: nil, note: 1) }
            if !f.hasUnit && !f.borrowed && !p.measureNamedHere, !(p.day.contains(where: \.isDay) && Set(p.context).intersection([.charge, .effort, .hrv, .rhr, .hr, .steps]).count == 1) { return Verdict(status: .unclear, reason: nil, line: nil, note: 2) }
            if !f.hasUnit, !f.borrowed, p.nearest.allSatisfy({ tag in Self.sports.contains { $0.0 == tag } || tag == .training }) { return Verdict(status: .unclear, reason: nil, line: nil, note: 5) }
            if isSoft(f, p) { return Verdict(status: .unclear, reason: nil, line: nil, note: 3) }
            if !speaksOfData(f, p) { return Verdict(status: .unclear, reason: nil, line: nil, note: 4) }
            let bound = f.hasUnit || titled || f.borrowed
            let certain = bound && !f.countsUnknown && p.measureNamedHere && reason != .doesNotFollow && (!p.sentenceDays.isEmpty || p.near.contains(.avg))
            return Verdict(status: .notCovered, reason: reason, line: nil, certain: certain)
        }
    }

    private func isTitled(_ f: CoachFigureMention, _ p: Place) -> Bool {
        var j = f.first - 1, steps = 0
        while j >= p.clause.lowerBound, steps < 4 {
            if case .number = text.tokens[j].kind { return false }
            if text.tokens[j].tags.contains(where: { !CoachFigureReader.measures($0, .score).isEmpty && $0 != .food && $0 != .weight }) { return true }
            j -= 1; steps += 1
        }
        return false
    }

    // MARK: Statement, proposal, general knowledge

    private func hasPastDay(_ days: [DayRef]) -> Bool { days.contains { $0.lo <= today } }
    private func hasFutureDay(_ days: [DayRef]) -> Bool { days.contains { $0.lo > today } }

    /// A sentence about people in general, with nothing of the wearer's in the clause.
    private func isGeneral(_ p: Place) -> Bool {
        p.wide.contains(.general) && !p.sentenceDays.contains { p.clause.contains($0.at) && $0.lo <= today }
    }
    /// Advice, a plan, a target. A past day beside the figure makes it a statement after all ("after 78 ms yesterday I would …").
    private func isProposal(_ f: CoachFigureMention, _ p: Place) -> Bool {
        if hasFutureDay(p.day) { return true }
        if p.plan, !p.wide.contains(.past) { return true }
        // "Esta noche, en la cama a las 22:45": tonight, when nothing in the sentence is past.
        if f.readings.contains(where: { $0.dimension == .clock && $0.value >= 1200 }), !p.wide.contains(.past), !p.near.contains(.past), !p.sentenceDays.contains(where: { $0.lo < today }) { return true }
        if p.near.contains(.propose) { return !(hasPastDay(p.sentenceDays.filter { p.clause.contains($0.at) && $0.isDay && !($0.lo == today && (!$0.night || !p.near.contains(.past))) })) }
        if !p.near.contains(.past), !hasPastDay(p.sentenceDays.filter { p.clause.contains($0.at) && !($0.lo == today && $0.isDay) }) {
            // The advice opened earlier in the sentence and runs on: "try two eggs at lunch, and you get to 130".
            if text.tokens[p.sentence.lowerBound..<f.first].contains(where: { $0.has(.propose) }) { return true }
            // A target of training: "aim for 67 to 86".
            if p.near.contains(.goal), p.all.allSatisfy({ [.effort, .charge, .training, .run, .ride, .swim, .goal].contains($0) }), f.readings.first?.dimension == .score { return true }
        }
        return false
    }
    private static let bodyMeasures: Set<CoachFigureWords.Tag> = [.charge, .hrv, .rhr, .spo2, .resp, .eff, .deep, .rem, .light, .sleep, .debt, .weight, .skin, .steps, .protein, .carbs,
                                                                  .fat, .fibre, .food, .water, .breaks, .bed, .wake, .sleepScore, .zone, .effort, .basal]
    /// What was trained, lifted or drunk is as often proposed as reported: it needs a past day, or "today" with a past verb.
    private func isSoft(_ f: CoachFigureMention, _ p: Place) -> Bool {
        if f.readings.contains(where: { $0.dimension == .lab }) { return false }
        let own: Set<CoachFigureWords.Tag> = [.training, .run, .ride, .swim, .walk, .hike, .row, .yoga, .strength, .lift, .water, .zone, .e1rm, .volume]
        let drink = f.readings.contains { $0.dimension == .volume }
        if !drink, p.measureNamedHere, p.nearest.contains(where: { !own.contains($0) }) { return false }
        let pastDay = p.sentenceDays.contains { ($0.lo < today || $0.night) && !$0.month && $0.lo <= today }
        let said = !p.near.isDisjoint(with: [.past]) || (drink && p.near.contains(.goal))
        if p.wide.contains(.propose), !said { return true }
        if p.wide.contains(.gentle), !said, !pastDay, p.lastSpoken.count != 1 { return true }
        if pastDay || said || p.wide.contains(.past) { return false }
        // "Together that makes 17 km", or a list under "In the last 14 days".
        if p.wide.contains(.sum), !p.wide.isDisjoint(with: [.last, .latest]) { return false }
        return !(p.carried.contains { $0.lo < today && !$0.month } && (p.wide.contains(.sum) || p.isList || p.lastSpoken.count == 1))
    }
    /// The sentence itself has to say that it reports: a day that is over, "last night", "your average is", a past verb, or a measure
    /// that is said to be so high or to have moved. A measure and a number alone ("8 hours of sleep, a dark room") may be advice.
    private func speaksOfData(_ f: CoachFigureMention, _ p: Place) -> Bool {
        let past = !p.near.isDisjoint(with: [.past])
        let days = p.sentenceDays.filter(\.isDay)
        if hasPastDay(days.filter { $0.lo < today || $0.night }) || (p.measureNamedHere && hasPastDay(days)) { return true }
        if hasPastDay(p.sentenceDays), !p.wide.isDisjoint(with: [.past, .poss, .avg, .sum, .best]) { return true }
        if p.wide.contains(.propose), !past { return false }
        if past || !p.near.isDisjoint(with: [.avg]) || (p.near.contains(.poss) && p.measureNamedHere) { return true }
        if p.measureNamedHere, !p.wide.isDisjoint(with: [.past, .poss, .avg, .debt]) { return true }
        if p.wide.contains(.sum), hasPastDay(p.carried) || p.wide.contains(.last) { return true }
        // A list or table under a line that names a day or a stretch of days.
        return p.isList && !p.plan && hasPastDay(p.lastSpoken) && (p.measureNamedHere || rowHeads[f.first] != nil)
    }

    // MARK: How exact a figure means to be

    struct Roundness { var below = 0.0, above = 0.0; var isApprox = false }
    /// "about", "almost", "a good": how far the true value may lie under and over the written one, as a share.
    private func roundness(_ f: CoachFigureMention) -> Roundness {
        let t = text.tokens
        var r = Roundness()
        var near: Set<CoachFigureWords.Tag> = []
        for j in max(0, f.first - 3)..<f.first { if case .number = t[j].kind { near = []; continue }; near.formUnion(t[j].tags) }
        if f.last + 1 < t.count, f.last + 1 <= f.last + 2 { for j in (f.last + 1)..<min(t.count, f.last + 3) { if case .number = t[j].kind { break }; if t[j].has(.approx) || (text.language == "zh" && t[j].has(.over)) || t[j].has(.over) && text.language == "ru" { near.formUnion(t[j].tags) } } }
        if near.contains(.approx) { r.below = 0.05; r.above = 0.05; r.isApprox = true }
        if near.contains(.under) { r.below = max(r.below, 0.1); r.above = max(r.above, 0.01); r.isApprox = true }
        if near.contains(.over) { r.above = max(r.above, 0.12); r.below = max(r.below, 0.01); r.isApprox = true }
        return r
    }

    private func matches(_ r: Reading, _ value: Double, _ half: Double, _ a: Roundness, exact: Bool = true) -> Bool {
        let round = isRound(r)
        let below = round ? a.below : min(a.below, 0.025), above = round ? a.above : min(a.above, 0.025)
        let slack = exact ? max(r.half, half) : r.half + half
        let bump = a.isApprox && r.dimension != .clock ? r.half : 0
        if r.dimension == .clock {
            let d = abs(r.value - value), wrapped = min(d, 1440 - d)
            return wrapped <= (a.isApprox ? 16 : r.value.truncatingRemainder(dividingBy: 30) == 0 ? 5 : 1.01)
        }
        return value >= abs(r.value) - max(slack, abs(r.value) * below + bump) - 1e-6 && value <= abs(r.value) + max(slack, abs(r.value) * above + bump) + 1e-6
    }
    private func isRound(_ r: Reading) -> Bool {
        switch r.dimension {
        case .time: return r.value.truncatingRemainder(dividingBy: 5) == 0
        case .mass: return r.value.truncatingRemainder(dividingBy: 500) == 0 || (r.value < 1000 && r.value.truncatingRemainder(dividingBy: 5) == 0)
        default: return r.value.truncatingRemainder(dividingBy: 5) == 0 || r.value < 10
        }
    }

    /// "two hours less than", "5 ms por encima de": the words that round a figure when they stand before it compare it when they stand behind.
    private func isMoreOrLess(_ f: CoachFigureMention, _ p: Place) -> Bool {
        var j = f.last + 1, steps = 0
        while j < p.sentence.upperBound, steps < 3 {
            if case .number = text.tokens[j].kind { return false }
            if case .mark(let c) = text.tokens[j].kind, [44, 0x3001, 0xFF0C, 59, 0x2013, 0x2014].contains(c) { return false }
            if text.tokens[j].hasAny([.over, .under, .up, .down]) { return true }
            j += 1; steps += 1
        }
        return false
    }

    // MARK: Matching

    private func defaults(_ d: CoachDimension) -> [CoachMeasure] {
        switch d {
        case .ms: return [.hrv]
        case .bpm: return [.restingHR, .workoutHR]
        case .distance: return [.workoutDistance]
        case .volume: return [.water]
        case .clock: return [.bed, .wake]
        case .energy: return [.workoutEnergy, .foodEnergy, .burned, .basal, .active]
        default: return []
        }
    }
    static let sports: [(CoachFigureWords.Tag, [String])] = [(.run, ["run", "jog"]), (.ride, ["cycl", "bik", "rid", "spin"]), (.swim, ["swim"]), (.walk, ["walk"]), (.hike, ["hik"]),
                                                             (.row, ["row"]), (.yoga, ["yoga"])]

    private func fits(_ fact: CoachFact, sport names: [String]) -> Bool {
        guard !names.isEmpty, let name = fact.name else { return true }
        return names.contains { name.contains($0) }
    }

    private func fit(_ r: Reading, _ f: CoachFigureMention, _ p: Place, _ a: Roundness) -> Fit? {
        let dim = r.dimension
        if dim == .lab { return lab(r, p, a) }
        if dim == .perKg { return nil }
        var measures: [CoachMeasure] = []
        for tag in p.nearest { for m in CoachFigureReader.measures(tag, dim) where !measures.contains(m) { measures.append(m) } }
        var wide: [CoachMeasure] = []
        for tag in p.all { for m in CoachFigureReader.measures(tag, dim) where !measures.contains(m) && !wide.contains(m) { wide.append(m) } }
        // "Bei deinen letzten sieben Läufen lag er zwischen 139 und 153", after a line about the pulse.
        if dim == .score, p.context.contains(.hr), !p.near.contains(.effort), p.nearest.allSatisfy({ tag in Self.sports.contains { $0.0 == tag } || tag == .training }), !measures.contains(.workoutHR) { measures.append(.workoutHR) }
        if measures == [.maxHR], !matches(r, (index.byMeasure[.maxHR] ?? []).first.map { index.facts[$0].value } ?? 0, 0.5, a) { measures.append(.workoutHR) }
        let known = !measures.isEmpty
        if !known { measures = defaults(dim) }
        if !known, dim == .mass, r.value >= 100, !p.near.isDisjoint(with: [.up, .down]), Set(p.context).union(p.wide).isDisjoint(with: [.lift, .strength, .food, .protein]) { measures = [.weightChange, .weight] }
        if dim == .clock, measures == [.bed], f.first > 0, text.tokens[f.first - 1].has(.to) || CoachFigureReader.isMark(text.tokens[f.first - 1], 0x2013) || CoachFigureReader.isMark(text.tokens[f.first - 1], 45) || CoachFigureReader.isMark(text.tokens[f.first - 1], 0x2192) { measures.append(.wake) }
        if dim == .percent, let fit = percent(r, p, a, measures, f) { return fit }
        // A weight next to repetitions or a lift is not the wearer's own.
        if dim == .mass, r.value >= 1000, !p.wide.isDisjoint(with: [.uRep, .uSet, .lift, .e1rm]) || (measures.contains(.weight) && !Set(p.context).isDisjoint(with: [.lift, .strength, .e1rm])) {
            for m in [CoachMeasure.liftWeight, .e1rm, .volume] where !measures.contains(m) { measures.append(m) }
        }
        if dim == .time, !p.wide.isDisjoint(with: [.lastNight, .night, .uNight, .nightBefore]), !measures.contains(.sleep) { measures.append(.sleep) }
        if measures.isEmpty {
            // Something with a unit and no name: it counts as placed when it stands in the evidence for the day named.
            guard f.hasUnit, dim != .score else { return nil }
            let list = (index.byDimension[dim] ?? []).map { index.facts[$0] }
            let on = expand(p.day + (p.day.isEmpty ? p.carried : []))
            if list.contains(where: { matches(r, $0.value, $0.half, a) && inDays($0, on) }) { return .loose(nil) }
            if dim == .time, derived(r, measuresForTime(p), p, a) != nil { return .loose(nil) }
            return nil
        }

        var sportNames: [String] = []
        for (tag, names) in Self.sports where p.wide.contains(tag) { sportNames += names }
        // The sport may stand in the lines before.
        var spokenSports: [String] = []
        for (tag, names) in Self.sports where p.context.contains(tag) { spokenSports += names }
        func facts(_ m: CoachMeasure) -> [CoachFact] { (index.byMeasure[m] ?? []).lazy.map { index.facts[$0] }.filter { $0.dimension == dim || ($0.dimension == .score && dim == .percent) || (dim == .score && Self.unitless.contains($0.dimension)) || (dim == .perMinute && $0.dimension == .bpm) || (dim == .bpm && $0.dimension == .perMinute) } }
        let own = measures.flatMap(facts)
        let named = own.filter { fits($0, sport: sportNames) }
        var pool = named.isEmpty ? own : named
        if measures.contains(.zoneTime), !p.zones.isEmpty { pool = pool.filter { $0.measure != .zoneTime || p.zones.contains(Int($0.name ?? "") ?? 0) } }
        let compare = f.sign != 0 || !p.near.isDisjoint(with: [.up, .down, .than]) || isMoreOrLess(f, p)
        // What moved the score, in points.
        if dim == .score, f.hasUnit || f.sign != 0, let hit = (index.byMeasure[.effect] ?? []).first(where: { matches(r, index.facts[$0].value, index.facts[$0].half, a) }) { return .covered(index.facts[hit].line) }
        let average = p.near.contains(.avg), summed = p.wide.contains(.sum)
        let dayRefs = p.day
        let strict = expand(dayRefs)

        // 1. The value itself, on the day beside it.
        if !dayRefs.isEmpty {
            if let hit = pool.first(where: { inDays($0, strict) && matches(r, $0.value, $0.half, a) }) { return .covered(hit.line) }
            if let hit = pool.first(where: { inWindow($0, dayRefs) && matches(r, $0.value, $0.half, a) }) { return .covered(hit.line) }
            if dayRefs.allSatisfy({ !$0.isDay }), let hit = pool.first(where: { ($0.scope == .none || $0.scope == .goal) && $0.name != "loose" && matches(r, $0.value, $0.half, a) }) { return .covered(hit.line) }
        }
        if p.wide.contains(.avg) || !dayRefs.contains(where: \.isDay), let hit = pool.first(where: { isAverage($0, dayRefs) && matches(r, $0.value, $0.half, a) }) { return .covered(hit.line) }
        // 2. A difference, a sum or a mean the sentence announces.
        if compare || (dim == .mass && measures.contains(.weight)), derived(r, measures, p, a) != nil { return .covered(nil) }
        if summed || average || dayRefs.contains(where: { !$0.isDay }) || p.carried.contains(where: { !$0.isDay }) {
            if aggregate(r, measures, p, a, sportNames.isEmpty ? spokenSports : sportNames) { return .covered(nil) }
        }
        // 3. No day beside it: the day the lines before speak of, today, then a value without a day.
        let sentenceStrict = expand(p.sentenceDays)
        if dayRefs.isEmpty {
            let carried = expand(p.carried)
            if let hit = pool.first(where: { (inDays($0, carried) || inDays($0, [today]) || !isDay($0)) && matches(r, $0.value, $0.half, a) }) { return .covered(hit.line) }
        }

        // The day behind the figure may open the next statement: "Charge is 36 and yesterday it was 54".
        if p.dayFollows || compare || p.wide.contains(.than) {
            let before = expand(p.carried).union([today])
            if let hit = pool.first(where: { inDays($0, before) && matches(r, $0.value, $0.half, a) }) { return .covered(hit.line) }
        }
        // What the lines before speak of: "Monday was the best day with 116 g".
        let spoken = p.context.flatMap { CoachFigureReader.measures($0, dim) }.flatMap(facts)
        let spokenDays = dayRefs.isEmpty ? expand(p.carried).union([today]) : strict
        if let hit = spoken.first(where: { (inDays($0, spokenDays) || (dayRefs.isEmpty && !isDay($0)) || (p.wide.contains(.avg) && isAverage($0, dayRefs))) && matches(r, $0.value, $0.half, a) }) { return .covered(hit.line) }

        // Looser readings: not marked, not called covered.
        if r.value == 0 { return .loose(nil) }
        if dim == .time {
            if let hit = ((index.byMeasure[.debt] ?? []) + (index.byMeasure[.need] ?? [])).first(where: { matches(r, index.facts[$0].value, index.facts[$0].half, a) }) {
                return p.wide.isDisjoint(with: [.debt, .need, .down, .sum, .goal]) ? .loose(nil) : .covered(index.facts[hit].line)
            }
            // "In bed almost two hours earlier": the time between two bedtimes, or two mornings.
            if !p.wide.isDisjoint(with: [.bed, .wake, .night, .uNight, .lastNight, .nightBefore]) { for m in [CoachMeasure.bed, .wake, .midpoint] {
                let clocks = (index.byMeasure[m] ?? []).map { index.facts[$0] }.filter { inDays($0, Set((today - 14)...today)) }.map(\.value)
                for i in clocks.indices { for j in clocks.indices where j > i { let d = abs(clocks[i] - clocks[j]), wrapped = min(d, 1440 - d); if wrapped > 0, matches(r, wrapped, 1, a) { return .loose(nil) } } }
            } }
        }
        if dim == .clock, p.day.isEmpty, p.neighbours.contains(where: { $0.dimension == .clock }) || !p.wide.isDisjoint(with: [.latest, .last, .best]),
           own.contains(where: { inDays($0, Set((today - 14)...today)) && matches(r, $0.value, $0.half, a) }) { return .loose(nil) }
        if dim == .energy {
            // Eaten against burned, and the day's usual burn beside what was eaten.
            let flat = (index.byDimension[.energy] ?? []).map { index.facts[$0] }.filter { !isDay($0) && $0.value >= 500 }
            if flat.contains(where: { matches(r, $0.value, $0.half, a) }) { return .loose(nil) }
            var eaten = (index.byMeasure[.foodEnergy] ?? []).map { index.facts[$0] }.filter { inDays($0, strict.union(sentenceStrict).union(expand(p.carried)).union([today, today - 1])) }.map(\.value)
            for back in [6, 13, 29] { let v = perDay(.foodEnergy, (today - back)...today, []); if !v.isEmpty { eaten.append(v.reduce(0, +) / Double(v.count)) } }
            for x in eaten { if flat.contains(where: { matches(r, abs($0.value - x), 0, a) }) || eaten.contains(where: { $0 != x && matches(r, abs($0 - x), 0, a) }) { return .loose(nil) } }
        }
        // So many drinks at so many points each.
        if dim == .score { for k in index.byMeasure[.effect] ?? [] { for n in 2...6 where matches(r, abs(index.facts[k].value) * Double(n), 0, a) { return .loose(nil) } } }
        let wideFacts = wide.flatMap(facts)
        let zoneKnown = !p.zones.isEmpty
        let every = (own + wideFacts).filter { !(zoneKnown && $0.measure == .zoneTime) }
        // A window beside a day ("in the last two weeks the shortest was the 18th") does not open every day of it.
        let looseDays = p.sentenceDays.contains(where: \.isDay) ? expand(p.sentenceDays.filter(\.isDay)) : sentenceStrict
        let looseAlternatives = alternatives(p.sentenceDays.contains(where: \.isDay) ? p.sentenceDays.filter(\.isDay) : p.sentenceDays)
        if let _ = every.first(where: { fact in
            guard matches(r, fact.value, fact.half, a) else { return false }
            if !isDay(fact) { return true }
            if inDays(fact, looseDays) || inDays(fact, looseAlternatives) || inDays(fact, Set(p.sentenceDays.filter(\.isDay).map { $0.lo + 7 })) { return true }
            if Self.nightly.contains(fact.measure), inDays(fact, Set(looseDays.map { $0 + 1 })) { return true }
            // Between the days named: "Tuesday was highest with 40, then 39 and 37, today 33".
            if let lo = p.sentenceDays.map(\.lo).min(), let hi = p.sentenceDays.map(\.hi).max(), p.sentenceDays.count > 1, inDays(fact, Set(lo...max(lo, hi))) { return true }
            if dayRefs.isEmpty {
                // One day was just spoken of, or none at all in the whole reply: then the value of another day is a slip.
                if !p.wide.isDisjoint(with: [.best, .avg, .latest, .last, .sum]) { return true }
                let spoken = p.lastSpoken
                if !p.wide.isDisjoint(with: [.than, .up, .down]), inDays(fact, Set((today - 14)...today)) { return true }
                if Self.nightly.contains(fact.measure), inDays(fact, Set(spoken.map { $0.lo + 1 })) { return true }
                if spoken.count == 1, spoken[0].isDay { return false }
                return !(spoken.isEmpty && Self.daily.contains(fact.measure))
            }
            return false
        }) {
            return .loose(nil)
        }
        if !f.hasUnit, dim != .score || !p.measureNamedHere {
            // A bare number that stands there for the day, whatever it measures, is not called wrong.
            var on = strict.union(sentenceStrict).union(dayRefs.isEmpty ? expand(p.carried).union([today]) : [])
            if dayRefs.isEmpty, !p.wide.isDisjoint(with: [.last, .latest]) { on.formUnion((today - 14)...today) }
            if p.wide.contains(.than) { on.formUnion(expand(p.carried)); on.formUnion([today - 1, today]) }
            for reading in f.readings { if index.facts.contains(where: { (inDays($0, on) || !isDay($0)) && matches(reading, $0.value, $0.half, a) }) { return .loose(nil) } }
        }
        if dim == .bpm || dim == .score, let hit = ((index.byMeasure[.zoneHR] ?? []) + (index.byMeasure[.maxHR] ?? [])).first(where: { matches(r, index.facts[$0].value, index.facts[$0].half, a) }) { return p.wide.contains(.zone) ? .covered(index.facts[hit].line) : .loose(nil) }
        if (index.byMeasure[.other] ?? []).contains(where: { index.facts[$0].dimension == dim && dim != .score && (!isDay(index.facts[$0]) || (p.wide.contains(.bed) && inDays(index.facts[$0], strict.union([today])))) && matches(r, index.facts[$0].value, index.facts[$0].half, a) }) { return .loose(nil) }
        if dim == .mass, r.value < 1000, (index.byMeasure[.itemMass] ?? []).contains(where: { matches(r, index.facts[$0].value, index.facts[$0].half, a) && inDays(index.facts[$0], strict.union(expand(p.carried))) }) { return .loose(nil) }
        let comparesSomewhere = f.sign != 0 || !p.wide.isDisjoint(with: [.up, .down, .than])
        if comparesSomewhere || !p.measureNamedHere, derived(r, measures + wide, p, a) != nil { return .loose(nil) }
        if summed || p.wide.contains(.avg) || !p.measureNamedHere || !Self.sessionMeasures.isDisjoint(with: measures) || p.sentenceDays.contains(where: { !$0.isDay }), aggregate(r, measures + wide, p, a, sportNames.isEmpty ? spokenSports : sportNames) { return .loose(nil) }
        // "109.7 by bike and 38.9 running": each sport on its own.
        if sportNames.count > 1 || spokenSports.count > 1 { for (tag, names) in Self.sports where p.wide.contains(tag) || p.context.contains(tag) { if aggregate(r, measures, p, a, names) { return .loose(nil) } } }
        if !known, dim == .energy || dim == .bpm { if (index.byDimension[dim] ?? []).contains(where: { matches(r, index.facts[$0].value, index.facts[$0].half, a) && dayRefs.isEmpty }) { return .loose(nil) } }
        // Nothing about this measure in the evidence: only a day beside it makes that a finding.
        if own.isEmpty { return dayRefs.contains(where: \.isDay) && known ? .miss(.otherValue) : .loose(nil) }

        // 4. Why it is not covered.
        if compare || average || summed {
            // A difference needs something it is taken from.
            if compare, !average, !summed, p.sentenceDays.isEmpty, p.wide.isDisjoint(with: [.avg, .than, .goal]) { return .loose(nil) }
            return .miss(.doesNotFollow)
        }
        if own.contains(where: { matches(r, $0.value, $0.half, a) }) { return .miss(.otherDay) }
        let same = (index.byDimension[dim] ?? []).lazy.map { index.facts[$0] }
        if same.contains(where: { matches(r, $0.value, $0.half, a) && (dayRefs.isEmpty || inDays($0, strict)) }) {
            // Two amounts of one kind in a sentence, eaten and burned: which word goes with which figure is not certain.
            let kinds = Set(p.all.flatMap { CoachFigureReader.measures($0, dim) })
            return (dim == .mass && !p.measureNamedHere) || kinds.count > 1 && [.energy, .time, .mass].contains(dim) ? .loose(.otherMeasure) : .miss(.otherMeasure)
        }
        return .miss(.otherValue)
    }

    static let unitless: Set<CoachDimension> = [.score, .ms, .bpm, .percent, .steps, .perMinute, .count, .temperature, .mass]
    static let daily: Set<CoachMeasure> = [.charge, .effort, .hrv, .restingHR, .sleep, .deep, .rem, .light, .efficiency, .bed, .wake, .water, .breaks]
    static let nightly: Set<CoachMeasure> = [.sleep, .deep, .rem, .light, .efficiency, .bed, .wake, .breaks, .sleepScore]
    private func measuresForTime(_ p: Place) -> [CoachMeasure] { p.wide.contains(.sleep) ? [.sleep] : [.workoutTime, .sleep] }

    private func isDay(_ f: CoachFact) -> Bool { if case .day = f.scope { return true }; return false }
    private func inDays(_ f: CoachFact, _ days: Set<Int>) -> Bool { if case .day(let d) = f.scope { return days.contains(d) }; return false }
    /// A month's or a window's own figure.
    private func inWindow(_ f: CoachFact, _ refs: [DayRef]) -> Bool {
        guard case .window(let lo, let hi) = f.scope else { return false }
        return refs.contains { !$0.isDay && $0.lo >= lo - 1 && $0.lo <= hi && $0.hi >= lo }
    }
    private func isAverage(_ f: CoachFact, _ refs: [DayRef]) -> Bool {
        guard case .average(let length) = f.scope else { return f.name == "half" }
        guard let length, let named = refs.first(where: { !$0.isDay }) else { return true }
        return abs((named.hi - named.lo + 1) - length) <= 3
    }
    private func expand(_ refs: [DayRef]) -> Set<Int> {
        var out = Set<Int>()
        for ref in refs where ref.hi - ref.lo < 400 { for d in ref.lo...max(ref.lo, ref.hi) { out.insert(d) }; if !ref.isDay, let lo = ref.altLo, let hi = ref.altHi, hi >= lo { for d in lo...hi { out.insert(d) } } }
        return out
    }
    private func alternatives(_ refs: [DayRef]) -> Set<Int> {
        var out = Set<Int>()
        for ref in refs { if let lo = ref.altLo, let hi = ref.altHi, hi >= lo { for d in lo...hi { out.insert(d) } } }
        return out
    }

    // MARK: Differences

    /// The values a difference about one measure can be taken between: of the days named, of today, usual values and goals,
    /// and the figures written beside it. Never across measures.
    private func pairs(_ m: CoachMeasure, _ p: Place) -> [(Operand, Operand)] {
        var days = expand(p.sentenceDays.filter(\.isDay))
        if days.count < 2 { days.formUnion(expand(p.lastSpoken.filter(\.isDay))) }
        if p.wide.contains(.nightBefore) { days.formUnion(days.map { $0 - 1 }) }
        days.insert(today)
        var named: [Operand] = [], usual: [Operand] = [], halves: [Operand] = [], dimension: CoachDimension?
        let refs = p.sentenceDays + p.carried
        for k in index.byMeasure[m] ?? [] {
            let fact = index.facts[k]
            if fact.name == "loose" { continue }
            dimension = fact.dimension
            let operand = Operand(value: fact.value, half: fact.half)
            switch fact.scope {
            case .day(let d): if days.contains(d) { named.append(operand) }
            case .window: if inWindow(fact, refs) { halves.append(operand) }
            default: if fact.name == "half" { halves.append(operand) } else { usual.append(operand) }
            }
        }
        if refs.contains(where: { !$0.isDay }) {
            for ref in refs where !ref.isDay { let v = perDay(m, ref.lo...max(ref.lo, ref.hi), []); if v.count > 1 { usual.append(Operand(value: v.reduce(0, +) / Double(v.count), half: 0.05)) } }
        }
        if p.wide.contains(.avg) { for back in [6, 13, 29] { for end in [today, today - 1] { let v = perDay(m, (today - back)...end, []); if v.count > 1 { usual.append(Operand(value: v.reduce(0, +) / Double(v.count), half: 0.05)) } } } }
        let monday = today - (CoachEvidenceIndex.weekday(today) - 1)
        if !p.wide.isDisjoint(with: [.thisWeek, .lastWeek]) {
            for range in [monday...today, (monday - 7)...(monday - 1), (today - 6)...today, (today - 13)...(today - 7)] {
                let v = perDay(m, range, []); if !v.isEmpty { let total = v.reduce(0, +); halves.append(Operand(value: total / Double(v.count), half: 0.05)); if Self.sessionMeasures.contains(m), v.count > 1 { halves.append(Operand(value: total, half: 0.05)) } } }
        }
        let written = p.neighbours.filter { $0.dimension == dimension || ($0.dimension == .score && Self.unitless.contains(dimension ?? .count)) }.map { Operand(value: abs($0.value), half: 0) }
        let earlier = p.before.filter { $0.dimension == dimension }.suffix(6).map { Operand(value: abs($0.value), half: 0) }
        if m == .sleep { for k in index.byMeasure[.need] ?? [] { usual.append(Operand(value: index.facts[k].value, half: index.facts[k].half)) } }
        named = Array(named.prefix(24)); usual = Array(usual.suffix(20)); halves = Array(halves.prefix(16))
        var out: [(Operand, Operand)] = []
        func cross(_ a: [Operand], _ b: [Operand]) { for x in a { for y in b { out.append((x, y)) } } }
        func within(_ a: [Operand]) { for i in a.indices { for j in a.indices where j > i { out.append((a[i], a[j])) } } }
        within(named); cross(named, usual); within(halves); within(written); cross(written, named); cross(written, usual); cross(earlier, named); cross(earlier, written)
        if earlier.count <= 4 { within(earlier); cross(earlier, usual) }
        if p.wide.contains(.avg) { cross(halves, usual) }
        return out
    }

    private func derived(_ r: Reading, _ measures: [CoachMeasure], _ p: Place, _ a: Roundness) -> Bool? {
        for m in measures {
            guard let one = (index.byMeasure[m] ?? []).first, r.dimension == .score || index.facts[one].dimension == r.dimension || index.facts[one].dimension == .score else { continue }
            for (x, y) in pairs(m, p) {
                let d = abs(x.value - y.value)
                let half = [.time, .distance, .mass].contains(r.dimension) ? min(x.half + y.half, max(r.half, 6)) : 0
                if d > 0, matches(r, d, half, a, exact: r.dimension != .time) { return true }
            }
        }
        // From the best day to the weakest.
        if !p.sentenceDays.contains(where: \.isDay) {
            for m in measures { for back in [6, 13, 29] {
                let v = perDay(m, (today - back)...today, [])
                if v.count > 1, let lo = v.min(), let hi = v.max(), hi > lo, matches(r, hi - lo, 0, a) { return true }
            } }
        }
        return nil
    }

    // MARK: Percentages

    private func percent(_ r: Reading, _ p: Place, _ a: Roundness, _ measures: [CoachMeasure], _ f: CoachFigureMention? = nil) -> Fit? {
        // Efficiency, oxygen, a score: a percentage that stands there as it is.
        let direct = Set(p.nearest).isDisjoint(with: [.rem, .deep, .light]) && (p.near.contains(.eff) || Set(p.all).isDisjoint(with: [.rem, .deep, .light])) ? measures.filter { [.efficiency, .spo2, .sleepScore, .charge, .effort].contains($0) } : []
        let compare = !p.near.isDisjoint(with: [.up, .down]) || (p.near.contains(.than) && !p.near.contains(.goal)) || (f.map { isMoreOrLess($0, p) } ?? false)
        if !direct.isEmpty, !compare { return nil }
        let days = expand(p.day.isEmpty ? p.carried : p.day)
        for k in index.byDimension[.percent] ?? [] {
            let fact = index.facts[k]
            if matches(r, fact.value, fact.half, a), !isDay(fact) || inDays(fact, days) || inDays(fact, [today]) { return direct.isEmpty ? .covered(fact.line) : nil }
        }
        var named: [CoachMeasure] = []
        func collect(_ tags: [CoachFigureWords.Tag]) { for tag in tags { for d in [CoachDimension.score, .ms, .bpm, .time, .distance, .mass, .energy, .volume, .steps, .perMinute] { for m in CoachFigureReader.measures(tag, d) where !named.contains(m) { named.append(m) } } } }
        collect(p.all)
        // "89 ms, 14 % above your average": the unit beside it says the measure.
        if named.isEmpty { for n in p.neighbours { for m in defaults(n.dimension) where !named.contains(m) { named.append(m) } } }
        let here = !named.isEmpty
        if named.isEmpty { collect(p.context) }
        func ok(_ x: Double) -> Bool { matches(r, x, 0.6, a) }
        let onlyShare = !compare && !p.wide.isDisjoint(with: [.goal])
        for m in named { for (x, y) in pairs(m, p) {
            for (u, v) in [(x.value, y.value), (y.value, x.value)] where v > 0 {
                if !onlyShare, ok(abs(u / v * 100 - 100)) { return .covered(nil) }
                if !compare, u <= v * 1.6, ok(u / v * 100) { return .covered(nil) }
            }
        } }
        // A share: of the night, of all zones, of the day's energy.
        let chosen = expand(p.day.isEmpty ? p.lastSpoken : p.day).union(p.day.isEmpty ? [today] : [])
        func on(_ m: CoachMeasure) -> [Double] { (index.byMeasure[m] ?? []).map { index.facts[$0] }.filter { inDays($0, chosen) }.map(\.value) }
        var share = false
        var parts = [CoachMeasure.deep, .rem, .light].filter { named.contains($0) || measures.contains($0) }
        if parts.isEmpty, named.allSatisfy({ $0 == .sleep }) { for (tag, m) in [(CoachFigureWords.Tag.deep, CoachMeasure.deep), (.rem, .rem), (.light, .light)] where p.context.contains(tag) { parts.append(m) } }
        if !parts.isEmpty, !compare {
            share = true
            let whole = on(.sleep)
            for part in parts { for x in on(part) { for w in whole where w > 0 { if ok(x / w * 100) { return .covered(nil) } } } }
            if parts.count > 1 { let sum = parts.reduce(0.0) { $0 + (on($1).first ?? 0) }; for w in whole where w > 0 { if ok(sum / w * 100) { return .covered(nil) } } }
        }
        let zones = (index.byMeasure[.zoneTime] ?? []).map { index.facts[$0] }
        let total = zones.map(\.value).reduce(0, +)
        if total > 0, named.contains(.zoneTime) || !p.zones.isEmpty {
            share = true
            if !p.zones.isEmpty {
                let part = zones.filter { p.zones.contains(Int($0.name ?? "") ?? 0) }
                if ok(part.map(\.value).reduce(0, +) / total * 100) || part.contains(where: { ok($0.value / total * 100) }) { return .covered(nil) }
            } else { for lo in zones.indices { for hi in zones.indices where hi >= lo { if ok(zones[lo...hi].map(\.value).reduce(0, +) / total * 100) { return .covered(nil) } } } }
        }
        let food: [(CoachMeasure, Double)] = [(.protein, 4), (.carbs, 4), (.fat, 9)]
        for (m, per) in food where named.contains(m) { for x in on(m) { for e in on(.foodEnergy) where e > 0 { if ok(x * per / e * 100) { return .covered(nil) } } } }
        for m in named { let values = on(m); for x in values { for w in values where w > x { if ok(x / w * 100) { return .loose(nil) } } } }
        let known = named.contains { !(index.byMeasure[$0] ?? []).isEmpty }
        if known, here || share, compare || share || onlyShare { return .miss(.doesNotFollow) }
        return .loose(nil)
    }

    // MARK: Sums and means

    /// One value per day, or one per session, in a stretch of days, oldest first.
    private func perDay(_ m: CoachMeasure, _ days: ClosedRange<Int>, _ sport: [String]) -> [Double] {
        var out: [(Int, Double)] = []
        for k in index.byMeasure[m] ?? [] {
            let fact = index.facts[k]
            guard case .day(let d) = fact.scope, days.contains(d), fact.name != "loose" else { continue }
            if Self.sessionMeasures.contains(m) { if fits(fact, sport: sport) { out.append((d, fact.value)) } }
            else if fact.name == nil, !out.contains(where: { $0.0 == d }) { out.append((d, fact.value)) }
        }
        return out.sorted { $0.0 < $1.0 }.map(\.1)
    }
    static let sessionMeasures: Set<CoachMeasure> = [.workoutTime, .workoutDistance, .workoutHR, .workoutEnergy, .volume, .liftWeight]

    private func aggregate(_ r: Reading, _ measures: [CoachMeasure], _ p: Place, _ a: Roundness, _ sport: [String]) -> Bool {
        let monday = today - (CoachEvidenceIndex.weekday(today) - 1)
        var windows: [ClosedRange<Int>] = []
        // A mean needs a word for it, except where nothing else can be meant; a sum fits only what adds up.
        let adds = measures.contains { Self.sessionMeasures.contains($0) || [.water, .foodEnergy, .protein, .carbs, .fat, .fibre, .steps, .sleep].contains($0) }
        let means = !p.wide.isDisjoint(with: [.avg, .perDay]) || !p.wide.contains(.sum), sums = adds && (p.wide.contains(.sum) || !p.wide.contains(.avg))
        func add(_ refs: [DayRef]) { for ref in refs where !ref.isDay && ref.hi >= ref.lo { windows.append(ref.lo...ref.hi); if let lo = ref.altLo, let hi = ref.altHi, hi >= lo { windows.append(lo...hi) } } }
        add(p.sentenceDays)
        let explicit = !windows.isEmpty
        if !explicit { add(p.carried); windows += [monday...today, (today - 6)...today, (today - 13)...today, (today - 29)...today, (today - 400)...today] }
        for m in measures {
            for window in windows {
                for names in sport.isEmpty ? [[]] : [sport, []] {
                    var values = perDay(m, window, names)
                    if values.isEmpty { continue }
                    for _ in 0..<2 {
                        let total = values.reduce(0, +)
                        if (sums && matches(r, total, Double(values.count) * 0.05, a)) || (means && matches(r, total / Double(values.count), 0, a)) { return true }
                        if case .day(today)? = lastScope(m), values.count > 1 { values.removeLast() } else { break }
                    }
                }
            }
            // The last few sessions, or nights.
            for names in sport.isEmpty ? [[]] : [sport, []] {
                let values = perDay(m, (today - 60)...today, names).reversed().map { $0 }
                var total = 0.0
                for (n, v) in values.prefix(14).enumerated() { total += v
                    if n > 0, !explicit, (sums && matches(r, total, Double(n) * 0.05, a)) || (means && matches(r, total / Double(n + 1), 0, a)) { return true } }
            }
        }
        // The figures of the lines above, added up.
        for list in [p.neighbours, p.before] {
            let same = list.filter { $0.dimension == r.dimension }.map { abs($0.value) }
            if same.count >= 2, same.count <= 12 {
                var total = 0.0
                for (n, v) in same.reversed().enumerated() { total += v
                    if n > 0, matches(r, total, 0.5, a) || matches(r, total / Double(n + 1), 0, a) { return true } }
            }
        }
        let zones = measures.contains(.zoneTime) || r.dimension == .time ? (index.byMeasure[.zoneTime] ?? []).map { index.facts[$0].value } : []
        if zones.count > 1, zones.count <= 6 { for mask in 1..<(1 << zones.count) where mask.nonzeroBitCount > 1 {
            if matches(r, zones.indices.reduce(0.0) { $0 + ((mask >> $1) & 1 == 1 ? zones[$1] : 0) }, 0, a) { return true } } }
        return false
    }
    private func lastScope(_ m: CoachMeasure) -> CoachFact.Scope? { (index.byMeasure[m] ?? []).map { index.facts[$0].scope }.first { $0 == .day(today) } }

    // MARK: Lab values

    private func lab(_ r: Reading, _ p: Place, _ a: Roundness) -> Fit? {
        let all = index.facts.filter { $0.dimension == .lab }
        guard !all.isEmpty else { return nil }
        let words = String(String.UnicodeScalarView(text.scalars[text.tokens[p.sentence.lowerBound].start..<text.tokens[p.sentence.upperBound - 1].end].compactMap(Unicode.Scalar.init)))
        let named = all.filter { fact in
            guard case .lab(let name) = fact.measure, let head = name.split(whereSeparator: { $0 == " " || $0 == ":" }).first else { return false }
            return words.contains(head.prefix(5))
        }
        if let hit = named.first(where: { matches(r, $0.value, $0.half, a) }) { return .covered(hit.line) }
        if all.contains(where: { matches(r, $0.value, $0.half, a) }) { return .loose(nil) }
        return named.count == 1 ? .miss(.otherValue) : .loose(nil)
    }
}
