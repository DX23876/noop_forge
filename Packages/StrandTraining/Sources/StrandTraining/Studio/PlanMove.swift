import Foundation

// MARK: - Moving a day of the plan, for this week only
//
// Before anything is saved the wearer sees each way it can be done and what follows: which session changes places, whether
// two hard days end up next to each other, whether a long session lands beside a race. It is their plan: what follows is told,
// not forbidden. A Training Studio plan keeps the change in the one week (`StudioPlan.overrides`), so the weeks after it go on
// as they were.
//
// The rules work on plain entries (`Item`), so a Studio plan and the dated entries of the run and walk plan read the same ones.
//
// Analysis migration required: no. The wearer's plan changes, nothing derived does.

public enum PlanMove {
    /// A session as the rules see it.
    public struct Item: Codable, Equatable, Sendable {
        public var id: String
        public var day: String
        public var isHard = false, isLong = false, isRace = false, isKeyEndurance = false, isHeavyLegs = false
        /// Belongs to a day of its own: a race, a club training, something already done.
        public var isFixed = false
        /// Counts toward the sessions of a day; a short mobility block does not.
        public var counts = true
        public var minutes = 0
        public init(id: String, day: String) { self.id = id; self.day = day }
    }

    public enum Way: String, Codable, CaseIterable, Sendable {
        /// To a day that is free.
        case move
        /// The two days change places.
        case swap
        /// What stands from that day on goes one day later, until a free day takes it up.
        case push
        /// Beside what is already there.
        case join
    }

    public struct Warning: Codable, Equatable, Hashable, Sendable {
        public enum Kind: String, Codable, CaseIterable, Sendable {
            case hardBackToBack, twoHardOnOneDay, longBesideRace, legsBeforeKey, onRaceDay, twoSessions, moreTimeThanUsual, noTrainingDay
        }
        public var kind: Kind
        /// The one or two days it is about.
        public var days: [String]
    }

    public struct Step: Codable, Equatable, Sendable { public var id: String; public var from: String; public var to: String }

    public struct Option: Codable, Equatable, Sendable {
        public var way: Way
        /// Every session that changes its day, the moved ones first.
        public var steps: [Step]
        /// What was not so before.
        public var warnings: [Warning]
    }

    public enum Refusal: String, Error, Codable, CaseIterable, Sendable {
        case nothingToMove
        /// Everything on the day is a race, a fixed appointment or already done.
        case fixed
        case past
        /// Another week: the plan would lose a session here and get one too many there.
        case otherWeek
    }

    /// A day the wearer trains on: the minutes they gave it, and whether two sessions are fine.
    public struct Room: Equatable, Sendable {
        public var minutes: Int; public var allowsDouble: Bool
        public init(minutes: Int, allowsDouble: Bool) { self.minutes = minutes; self.allowsDouble = allowsDouble }
    }

    /// Days before a race in which a long session is told: legs need more than two days after one. Assumption.
    static let daysBeforeRace = 3
    /// Days after a race. Assumption.
    static let daysAfterRace = 2

    /// The ways to move `ids` (nil: the whole day) from one day to another. `items` hold the week and the days around it, so a hard
    /// Sunday before this week counts. `week` are the days a session may move within. `room` is empty for a plan without days of
    /// its own; a day missing in it is no training day. The ways with the fewest consequences come first.
    public static func options(_ items: [Item], from: String, to: String, ids: Set<String>? = nil, week: ClosedRange<String>, today: String, room: [String: Room] = [:]) throws -> [Option] {
        guard from != to else { throw Refusal.nothingToMove }
        guard week.contains(from), week.contains(to) else { throw Refusal.otherWeek }
        guard to >= today else { throw Refusal.past }
        let wanted = items.filter { $0.day == from && (ids?.contains($0.id) ?? true) }
        guard !wanted.isEmpty else { throw Refusal.nothingToMove }
        let moving = wanted.filter { !$0.isFixed }
        guard !moving.isEmpty else { throw Refusal.fixed }

        let there = items.filter { $0.day == to }, partners = there.filter { !$0.isFixed }
        let steps = moving.map { Step(id: $0.id, from: from, to: to) }
        var ways: [(Way, [Step])] = []
        if there.contains(where: \.counts) { ways.append((.join, steps)) } else { ways.append((.move, steps)) }
        if partners.contains(where: \.counts) {
            // Back to a day that is over would lose the session.
            if from >= today { ways.append((.swap, steps + partners.map { Step(id: $0.id, from: to, to: from) })) }
            if let pushed = push(items, from: to, week: week, leaving: from) { ways.append((.push, steps + pushed)) }
        }
        let before = Set(warnings(items, room: room))
        func result(_ steps: [Step]) -> [Warning] {
            let days = Dictionary(steps.map { ($0.id, $0.to) }) { a, _ in a }
            return warnings(items.map { i in var i = i; if let d = days[i.id] { i.day = d }; return i }, room: room).filter { !before.contains($0) }
        }
        let order: [Way] = [.move, .swap, .push, .join]
        return ways.map { Option(way: $0.0, steps: $0.1, warnings: result($0.1)) }
            .sorted { (weight($0.warnings), $0.steps.count, order.firstIndex(of: $0.way)!) < (weight($1.warnings), $1.steps.count, order.firstIndex(of: $1.way)!) }
    }

    /// Every session from `from` on goes one day later until a free day is reached, inside the week. nil when there is none, or
    /// a fixed session stands in the way. The day the moved session leaves counts as free.
    private static func push(_ items: [Item], from: String, week: ClosedRange<String>, leaving: String) -> [Step]? {
        var steps: [Step] = [], day = from
        while true {
            let here = items.filter { $0.day == day && $0.counts }
            if day != from, here.isEmpty || day == leaving { return steps }
            guard !here.contains(where: \.isFixed) else { return nil }
            let next = StudioDay.add(day, 1)
            guard week.contains(next) else { return nil }
            steps += here.map { Step(id: $0.id, from: day, to: next) }
            day = next
        }
    }

    private static func weight(_ w: [Warning]) -> Int {
        w.reduce(0) { sum, x in
            switch x.kind {
            case .onRaceDay: return sum + 6
            case .longBesideRace, .twoHardOnOneDay: return sum + 4
            case .hardBackToBack, .legsBeforeKey: return sum + 3
            case .noTrainingDay, .twoSessions: return sum + 2
            case .moreTimeThanUsual: return sum + 1
            }
        }
    }

    // MARK: What follows

    static func warnings(_ items: [Item], room: [String: Room]) -> [Warning] {
        var out: [Warning] = []
        let byDay = Dictionary(grouping: items, by: \.day), days = byDay.keys.sorted()
        let races = Set(items.filter(\.isRace).map(\.day))
        for day in days {
            let here = byDay[day]!, hard = here.filter(\.isHard), next = StudioDay.add(day, 1), tomorrow = byDay[next] ?? []
            // A race may have several legs; they are one effort.
            if hard.count > 1, !races.contains(day) { out.append(Warning(kind: .twoHardOnOneDay, days: [day])) }
            if !hard.isEmpty, tomorrow.contains(where: \.isHard) { out.append(Warning(kind: .hardBackToBack, days: [day, next])) }
            // Heavy squats the day before the week's key run or ride (`PlanScheduler`: 24 hours between them).
            if here.contains(where: \.isHeavyLegs), tomorrow.contains(where: \.isKeyEndurance) { out.append(Warning(kind: .legsBeforeKey, days: [day, next])) }
            if races.contains(day), here.contains(where: { !$0.isRace && $0.counts && !$0.isFixed }) { out.append(Warning(kind: .onRaceDay, days: [day])) }
            if here.contains(where: { $0.isLong && !$0.isRace }) {
                for r in races.sorted() {
                    guard let d = StudioDay.days(from: day, to: r), d != 0, d <= daysBeforeRace, d >= -daysAfterRace else { continue }
                    out.append(Warning(kind: .longBesideRace, days: [day, r].sorted()))
                }
            }
            let counted = here.filter { $0.counts && !$0.isFixed && !$0.isRace }
            guard !room.isEmpty, !counted.isEmpty else { continue }
            guard let r = room[day] else { out.append(Warning(kind: .noTrainingDay, days: [day])); continue }
            if counted.count > (r.allowsDouble ? 2 : 1) { out.append(Warning(kind: .twoSessions, days: [day])) }
            if counted.reduce(0, { $0 + $1.minutes }) > r.minutes { out.append(Warning(kind: .moreTimeThanUsual, days: [day])) }
        }
        return out
    }

    // MARK: Training Studio

    /// Minutes from which a session counts as long when the plan does not call it so. Assumption.
    static func isLong(_ family: PlannedDay.Family?, minutes: Int) -> Bool {
        switch family {
        case .running: return minutes >= 90
        case .cycling: return minutes >= 150
        case .walking, .hiking: return minutes >= 180
        default: return false
        }
    }

    static func items(_ plan: StudioPlan, week: Int, done: Set<String>, library: [String: TrainingExercise]) -> [Item] {
        (week - 1...week + 1).flatMap { i in
            plan.datedWeek(i).filter { !PlanScheduler.isRest($0.session) }.map { day, s in
                // An id comes back in every week of a phase; only this week's sessions can be meant.
                var x = Item(id: i == week ? s.id : "\(i)|\(s.id)", day: day)
                x.isRace = s.isRace; x.isHard = PlanScheduler.isHard(s) || s.isRace; x.isKeyEndurance = PlanScheduler.isKeyEndurance(s)
                x.isLong = s.reasons.contains(.keyLongSession) || isLong(s.family, minutes: s.minutes)
                x.isHeavyLegs = PlanScheduler.isHeavyLowerBody(s, library: library)
                x.isFixed = i != week || s.isRace || PlanScheduler.isFixed(s) || done.contains(s.id)
                x.counts = s.countsTowardDayLimit; x.minutes = s.minutes
                return x
            }
        }
    }

    /// The ways to move a day of the plan, or one session of it. `raceDays` are races the plan itself does not hold.
    public static func options(_ plan: StudioPlan, from: String, to: String, sessionId: String? = nil, today: String, done: Set<String> = [],
                               raceDays: Set<String> = [], library: [String: TrainingExercise] = [:]) throws -> [Option] {
        guard let week = plan.weekIndex(of: from), plan.weekIndex(of: to) == week else { throw Refusal.otherWeek }
        let start = plan.weekStart(week), days = (0..<7).map { StudioDay.add(start, $0) }
        var room: [String: Room] = [:]
        for d in days { if let a = StudioDay.weekday(d).flatMap(plan.availability.day), a.minutes > 0 { room[d] = Room(minutes: a.minutes, allowsDouble: a.allowsDouble) } }
        // Days of the weeks around are there for the neighbours only.
        for d in -7..<14 where !(0..<7).contains(d) { room[StudioDay.add(start, d)] = Room(minutes: .max, allowsDouble: true) }
        let ids = sessionId.map { id in Set([id] + StudioChain.followers(of: id, in: plan.week(week)).map(\.id)) }
        var all = items(plan, week: week, done: done, library: library)
        for d in raceDays.sorted() where !all.contains(where: { $0.day == d && $0.isRace }) {
            var race = Item(id: "race|\(d)", day: d)
            race.isRace = true; race.isHard = true; race.isFixed = true
            all.append(race)
        }
        return try options(all, from: from, to: to, ids: ids, week: days[0]...days[6], today: today, room: room)
    }

    /// The plan with one of the ways done, in this week alone. The clock times of what moved are dropped: they were for another day.
    public static func apply(_ option: Option, to plan: StudioPlan, now: Int) -> StudioPlan {
        guard let first = option.steps.first, let week = plan.weekIndex(of: first.from) else { return plan }
        let days = Dictionary(option.steps.map { ($0.id, $0.to) }) { a, _ in a }
        let chosen = Set(option.steps.filter { $0.from == first.from && $0.to == first.to }.map(\.id))
        var out = plan
        out.overrides[week] = plan.settled(plan.week(week).map { s in
            guard let day = days[s.id], let weekday = StudioDay.weekday(day) else { return s }
            // Its ride stays behind: a run of its own.
            var s = s.brickAfter.map { days[$0] == day } ?? true ? s : StudioChain.alone(s)
            s.weekday = weekday
            s.startMinute = nil
            // The validator leaves it there: what follows was shown, and the weeks after this one stay as they were.
            if !s.reasons.contains(.dayChosen) { s.reasons.append(.dayChosen) }
            if chosen.contains(s.id), !s.reasons.contains(.wantedByWearer) { s.reasons.append(.wantedByWearer) }
            return s
        }, week: week)
        out.updatedAt = now
        return out
    }

    // MARK: Dated entries

    /// The same for the entries of the run and walk plan. Only `movable` sources change their day; the others are there as neighbours.
    public static func options(_ entries: [PlannedDay], from: String, to: String, id: String? = nil, week: ClosedRange<String>, today: String,
                               movable: Set<PlannedDay.Source> = [.runPlan, .walkPlan]) throws -> [Option] {
        let items = entries.filter { $0.status.isOnPlan && $0.intent != .rest }.map { e in
            var x = Item(id: e.id, day: e.day)
            x.isHard = e.intent == .hard; x.isLong = isLong(e.family, minutes: e.durationMin ?? 0); x.minutes = e.durationMin ?? 0
            x.counts = e.intent != .mobility; x.isFixed = !movable.contains(e.source) || e.status == .done
            return x
        }
        return try options(items, from: from, to: to, ids: id.map { [$0] }, week: week, today: today)
    }

    /// The entries that change, as `PlannedDay.Status.moved` with the day each was first planned for.
    public static func apply(_ option: Option, to entries: [PlannedDay], now: Int) -> [PlannedDay] {
        option.steps.compactMap { step in
            guard var e = entries.first(where: { $0.id == step.id }) else { return nil }
            e.movedFrom = e.movedFrom ?? e.day
            e.day = step.to
            // Back where it began.
            if e.movedFrom == e.day { e.movedFrom = nil; e.status = .planned } else { e.status = .moved }
            e.updatedAt = now
            return e
        }
    }
}
