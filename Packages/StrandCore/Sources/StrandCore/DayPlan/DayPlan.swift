import Foundation
import WhoopStore

/// What the wearer plans for a day themselves: once or on weekdays, with a reminder, and ticked off. Trainings the coach or
/// the training plan set, planned meals and medicines have their own plans and are not in here.
///
/// Pure rules with the clock and the time zone passed in, the store glue at the end. The iPhone calls it directly, Android
/// through `dayplan.*`. A plan that was not done is never counted, judged or shown on a past day.
///
/// Analysis migration required: no.
public enum DayPlan {
    public enum State: String, Codable, Sendable { case done, removed }

    /// A plan on one day.
    public struct Occurrence: Equatable, Codable, Sendable, Identifiable {
        public var id: String { "\(planId)|\(day)" }
        public let planId: String
        public let title: String
        public let day: String
        public let minute: Int
        /// When that is where the phone is now.
        public let at: Int
        public let durationMin: Int?
        public let done: Bool
        public let repeats: Bool
        /// When its reminder comes; nil without one.
        public let remindAt: Int?

        public init(planId: String, title: String, day: String, minute: Int, at: Int, durationMin: Int?, done: Bool, repeats: Bool, remindAt: Int?) {
            self.planId = planId
            self.title = title
            self.day = day
            self.minute = minute
            self.at = at
            self.durationMin = durationMin
            self.done = done
            self.repeats = repeats
            self.remindAt = remindAt
        }
    }

    public enum Refusal: String, Error, Codable, Sendable { case titleMissing, time, dates, notFound }

    /// What the wearer enters.
    public struct Entry: Equatable, Codable, Sendable {
        public var title: String
        public var day: String
        public var minute: Int
        public var durationMin: Int?
        /// 1 Sunday to 7 Saturday; empty: once.
        public var weekdays: [Int]
        public var endDay: String?
        public var remindBefore: Int?

        public init(title: String, day: String, minute: Int, durationMin: Int? = nil, weekdays: [Int] = [], endDay: String? = nil, remindBefore: Int? = nil) {
            self.title = title
            self.day = day
            self.minute = minute
            self.durationMin = durationMin
            self.weekdays = weekdays
            self.endDay = endDay
            self.remindBefore = remindBefore
        }
    }

    // MARK: Which days

    static func falls(_ p: DayPlanRow, on day: String) -> Bool {
        guard !p.weekdays.isEmpty else { return day == p.startDay }
        guard let weekday = WallClock.weekday(day) else { return false }
        return day >= p.startDay && (p.endDay.map { day <= $0 } ?? true) && p.weekdays.contains(weekday)
    }

    /// The plans of the days `from` through `to`, by time. What was removed for a day is not among them.
    public static func occurrences(from: String, to: String, plans: [DayPlanRow], ticks: [DayPlanTick], timeZone: TimeZone) -> [Occurrence] {
        guard let first = WallClock.number(from), let last = WallClock.number(to), first <= last else { return [] }
        let states = Dictionary(ticks.map { ("\($0.planId)|\($0.day)", $0.state) }, uniquingKeysWith: { _, b in b })
        var out: [Occurrence] = []
        for offset in 0...(last - first) {
            let day = WallClock.shift(from, by: offset)
            for p in plans where falls(p, on: day) {
                let state = states["\(p.id)|\(day)"]
                guard state != State.removed.rawValue, let at = WallClock.moment(day: day, minute: p.minute, timeZone: timeZone) else { continue }
                out.append(Occurrence(planId: p.id, title: p.title, day: day, minute: p.minute, at: at, durationMin: p.durationMin,
                                      done: state == State.done.rawValue, repeats: !p.weekdays.isEmpty, remindAt: p.remindBefore.map { at - $0 * 60 }))
            }
        }
        return out.sorted { ($0.at, $0.title, $0.planId) < ($1.at, $1.title, $1.planId) }
    }

    /// How far ahead the list of what comes next and the reminders look.
    public static let horizonDays = 14

    /// What is still open after today, soonest first. A plan that repeats stands there once, with its next day.
    public static func upcoming(_ all: [Occurrence], after today: String) -> [Occurrence] {
        var seen = Set<String>()
        return all.filter { $0.day > today && !$0.done && seen.insert($0.planId).inserted }
    }

    // MARK: Reminders

    /// A reminder that comes later than this after its plan's time is of no use any more.
    static let lateBy = 3_600

    /// Open plans whose reminder comes after `after`, soonest first. One that was due before `now` is only among them
    /// while it still helps, for a phone that was off.
    public static func reminders(_ all: [Occurrence], after: Int, now: Int) -> [Occurrence] {
        all.filter { o in
            guard let at = o.remindAt, !o.done, at > after else { return false }
            return at > now || now - o.at <= lateBy
        }
        .sorted { ($0.remindAt ?? 0, $0.at, $0.planId) < ($1.remindAt ?? 0, $1.at, $1.planId) }
    }

    // MARK: What the wearer does

    static let longestMinutes = 1_440, earliestReminder = 1_440

    /// The rows to write for a new plan, or for `existing` changed from `day` on. The days of a series before `day` keep
    /// what they were: the old series ends the day before and a new one begins.
    public static func save(_ e: Entry, existing: DayPlanRow? = nil, from day: String? = nil, now: Int) -> Result<[DayPlanRow], Refusal> {
        let title = e.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return .failure(.titleMissing) }
        guard (0..<1_440).contains(e.minute), e.durationMin.map({ (1...longestMinutes).contains($0) }) ?? true,
              e.remindBefore.map({ (0...earliestReminder).contains($0) }) ?? true else { return .failure(.time) }
        func normal(_ day: String) -> String? { WallClock.number(day).map { _ in WallClock.shift(day, by: 0) } }
        guard var start = normal(e.day) else { return .failure(.dates) }
        let weekdays = Set(e.weekdays.filter { (1...7).contains($0) }).sorted()
        // A series changed from `day` on begins there at the earliest: its days before are the old series' own.
        if !weekdays.isEmpty, let existing, !existing.weekdays.isEmpty, let day = day.flatMap(normal), day > existing.startDay {
            start = max(start, day)
        }
        var end: String?
        if !weekdays.isEmpty, let wanted = e.endDay {
            guard let last = normal(wanted), last >= start else { return .failure(.dates) }
            end = last
            // No chosen weekday between the two: a plan nobody would ever see again.
            let length = (WallClock.number(last) ?? 0) - (WallClock.number(start) ?? 0)
            guard length >= 6 || (0...length).contains(where: { WallClock.weekday(WallClock.shift(start, by: $0)).map(weekdays.contains) ?? false })
            else { return .failure(.dates) }
        }
        func row(_ id: String, _ createdTs: Int) -> DayPlanRow {
            DayPlanRow(id: id, title: title, startDay: start, endDay: end, minute: e.minute, durationMin: e.durationMin, weekdays: weekdays,
                       remindBefore: e.remindBefore, createdTs: createdTs)
        }
        guard let existing else { return .success([row(UUID().uuidString, now)]) }
        guard !existing.weekdays.isEmpty, let day = day.flatMap(normal), day > existing.startDay else { return .success([row(existing.id, existing.createdTs)]) }
        var old = existing
        old.endDay = WallClock.shift(day, by: -1)
        return .success([old, row(UUID().uuidString, now)])
    }

    // MARK: The store

    public static func occurrences(from: String, to: String, store: WhoopStore, timeZone: TimeZone) async throws -> [Occurrence] {
        let plans = try await store.dayPlans(from: from, to: to)
        guard !plans.isEmpty else { return [] }
        return occurrences(from: from, to: to, plans: plans, ticks: try await store.dayPlanTicks(from: from, to: to), timeZone: timeZone)
    }

    public static func upcoming(after today: String, store: WhoopStore, timeZone: TimeZone) async throws -> [Occurrence] {
        upcoming(try await occurrences(from: WallClock.shift(today, by: 1), to: WallClock.shift(today, by: horizonDays), store: store, timeZone: timeZone), after: today)
    }

    public static func reminders(after: Int, now: Int, store: WhoopStore, timeZone: TimeZone) async throws -> [Occurrence] {
        let today = WallClock.reading(now, timeZone: timeZone).day
        let all = try await occurrences(from: WallClock.shift(today, by: -1), to: WallClock.shift(today, by: horizonDays), store: store, timeZone: timeZone)
        return reminders(all, after: after, now: now)
    }

    /// Writes a new plan, or the plan `id` as it is changed on `day`. Answers the plan that holds from then on.
    @discardableResult
    public static func save(_ e: Entry, id: String? = nil, from day: String? = nil, store: WhoopStore, now: Int) async throws -> DayPlanRow {
        var existing: DayPlanRow?
        if let id {
            existing = try await store.dayPlan(id: id)
            if existing == nil { throw Refusal.notFound }
        }
        let rows = try save(e, existing: existing, from: day, now: now).get()
        let new = rows[rows.count - 1]
        // The day of a series that was changed may already be ticked off or taken out: that stays so.
        let moved = rows.count > 1 ? (from: rows[0].id, to: new.id, day: WallClock.shift(rows[0].endDay ?? new.startDay, by: 1)) : nil
        try await store.saveDayPlans(rows, movingTicks: moved)
        return new
    }

    public static func setDone(_ done: Bool, planId: String, day: String, store: WhoopStore, now: Int) async throws {
        guard let plan = try await store.dayPlan(id: planId), falls(plan, on: day) else { throw Refusal.notFound }
        try await store.setDayPlanTick(planId: planId, day: day, state: done ? State.done.rawValue : nil, at: now)
    }

    /// Takes a plan away: `onlyThisDay` leaves the rest of a series; otherwise a series ends the day before, so the days it was
    /// done on stay as they were, and one that would have no day left goes with everything.
    public static func remove(planId: String, day: String, onlyThisDay: Bool, store: WhoopStore, now: Int) async throws {
        guard var plan = try await store.dayPlan(id: planId) else { throw Refusal.notFound }
        if !plan.weekdays.isEmpty, onlyThisDay {
            try await store.setDayPlanTick(planId: planId, day: day, state: State.removed.rawValue, at: now)
        } else if plan.weekdays.isEmpty || day <= plan.startDay {
            try await store.deleteDayPlan(id: planId)
        } else {
            plan.endDay = WallClock.shift(day, by: -1)
            try await store.saveDayPlans([plan])
        }
    }
}
