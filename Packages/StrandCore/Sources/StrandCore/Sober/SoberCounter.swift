import Foundation
import WhoopStore

/// The sober counter (round B, 2026-12-26): what the wearer stops or cuts down, how long they have been without it,
/// and what they logged on the way. Pure rules over `SoberRecord` with the clock and the time zone passed in; the
/// store glue is at the end of the file. One rule for both phones: the iPhone calls it directly, Android through
/// `sober.*`.
///
/// What it holds to: a relapse is one more entry and takes nothing away, so every stretch before it stays. It gives no
/// plan for drinking less alcohol (`SoberSafety`). Its data reaches no score, no baseline and not the body age.
/// Analysis migration required: no.
public enum SoberKind: String, CaseIterable, Codable, Sendable {
    case alcohol, nicotine, cannabis, caffeine, sugar
    /// One the wearer names.
    case custom

    /// Where "less instead of none" is offered. Never for alcohol: cutting down after heavy drinking belongs to a
    /// doctor, and the app must not look like a plan for it.
    public var allowsLess: Bool { self == .caffeine || self == .sugar }
}

public enum SoberGoal: String, CaseIterable, Codable, Sendable {
    case none, less
}

/// How a stretch ended.
public enum SoberStretchEnd: String, CaseIterable, Codable, Sendable {
    case relapse, pause, end
}

public enum SoberEntryKind: String, CaseIterable, Codable, Sendable {
    case urge, use, relapse
}

/// The triggers offered. Anything else is stored in the wearer's own words.
public enum SoberTrigger: String, CaseIterable, Codable, Sendable {
    case stress, boredom, company, celebration, meal, coffee, alcohol, tired, sad, angry, afterTraining, habit
}

/// What helped, as offered. Anything else is stored in the wearer's own words.
public enum SoberHelp: String, CaseIterable, Codable, Sendable {
    case waited, walk, water, breathing, talked, distraction, food, training, sleep
}

/// A habit with everything stored for it, oldest first.
public struct SoberRecord: Equatable, Codable, Sendable {
    public var habit: SoberHabit
    public var stretches: [SoberStretch]
    public var entries: [SoberEntry]

    public init(habit: SoberHabit, stretches: [SoberStretch], entries: [SoberEntry] = []) {
        self.habit = habit
        self.stretches = stretches.sorted { ($0.startTs, $0.id) < ($1.startTs, $1.id) }
        self.entries = entries.sorted { ($0.ts, $0.id) < ($1.ts, $1.id) }
    }

    public var kind: SoberKind { SoberKind(rawValue: habit.kind) ?? .custom }
    public var goal: SoberGoal { SoberGoal(rawValue: habit.goal) ?? .none }
    public var openStretch: SoberStretch? { stretches.last { $0.endTs == nil } }
}

public enum SoberCounter {

    // MARK: - What a screen draws

    public enum State: String, Codable, Sendable {
        case counting, paused, ended
    }

    /// What was not spent, from what the wearer entered.
    public struct Saved: Equatable, Codable, Sendable {
        public let money: Double?
        public let currency: String?
        public let minutes: Double?
    }

    /// "Less instead of none": the running week and the finished ones.
    public struct Less: Equatable, Codable, Sendable {
        /// First day of the running week, yyyy-MM-dd.
        public let weekStart: String
        public let used: Double
        public let limit: Double?
        public let usual: Double?
        /// What is left of the limit this week, never below 0; nil without a limit.
        public let left: Double?
        /// Finished whole weeks that were counted, and how many stayed within the limit. In total, not in a row.
        public let weeksCounted: Int
        public let weeksWithin: Int
    }

    public struct Milestone: Equatable, Codable, Sendable, Identifiable {
        public enum Unit: String, Codable, Sendable { case days, weeksWithinLimit }
        /// "days.30", "weeks.4": stable.
        public let id: String
        public let unit: Unit
        public let count: Int
        /// Reached at least once, in any stretch. A relapse does not take it back.
        public let reached: Bool
        /// When it was first reached; for one still ahead in the running stretch, when it will be. Nil for weeks.
        public let at: Int?
        /// Reached in the running stretch.
        public let inThisStretch: Bool
    }

    public struct Status: Equatable, Codable, Sendable {
        public let id: String
        public let kind: SoberKind
        public let customName: String?
        public let goal: SoberGoal
        public let state: State
        /// Start of the running stretch, or of the last one while paused or ended.
        public let since: Int
        /// The running (or last) stretch. Days are calendar steps, so a day with a clock change is still one day.
        public let seconds: Int
        public let days: Int
        public let longestSeconds: Int
        public let longestDays: Int
        /// The running stretch is the longest so far, and there was one before it.
        public let isLongestNow: Bool
        /// Every stretch together.
        public let totalSeconds: Int
        public let totalDays: Int
        public let relapses: Int
        public let urges: Int
        /// The last relapse can still be taken back (`undoRelapse`).
        public let canUndoRelapse: Bool
        public let saved: Saved?
        public let less: Less?
        public let milestones: [Milestone]
        public let next: Milestone?
    }

    /// Days a stretch is marked at.
    public static let milestoneDays = [1, 3, 7, 14, 30, 60, 90, 180, 365, 730, 1095, 1825, 3650]
    /// Weeks within the limit, in total, for "less instead of none".
    public static let milestoneWeeks = [1, 4, 12, 26, 52, 104]

    static func calendar(_ timeZone: TimeZone, firstWeekday: Int = 2) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = timeZone
        c.firstWeekday = firstWeekday
        return c
    }

    static func date(_ ts: Int) -> Date { Date(timeIntervalSince1970: TimeInterval(ts)) }

    /// Whole days from `from` to `to` on the wearer's calendar.
    public static func days(from: Int, to: Int, timeZone: TimeZone) -> Int {
        max(0, calendar(timeZone).dateComponents([.day], from: date(from), to: date(to)).day ?? 0)
    }

    /// - Parameter firstWeekday: 1 Sunday to 7 Saturday, as the app's setting has it; only "less" reads it.
    public static func status(_ record: SoberRecord, now: Int, timeZone: TimeZone, firstWeekday: Int = 2) -> Status {
        let habit = record.habit
        let last = record.openStretch ?? record.stretches.last
        let state: State = habit.endedTs != nil ? .ended : (record.openStretch != nil ? .counting : .paused)
        func length(_ s: SoberStretch) -> Int { max(0, (s.endTs ?? now) - s.startTs) }
        func dayCount(_ s: SoberStretch) -> Int { days(from: s.startTs, to: max(s.startTs, s.endTs ?? now), timeZone: timeZone) }
        let longest = record.stretches.max { length($0) < length($1) }
        let total = record.stretches.reduce(0) { $0 + length($1) }
        let less = record.goal == .less ? lessWeek(record, now: now, timeZone: timeZone, firstWeekday: firstWeekday) : nil
        let milestones = record.goal == .less
            ? weekMilestones(within: less?.info.weeksWithin ?? 0)
            : dayMilestones(record, now: now, timeZone: timeZone)
        return Status(
            id: habit.id, kind: record.kind, customName: habit.customName, goal: record.goal, state: state,
            since: last?.startTs ?? habit.createdTs, seconds: last.map(length) ?? 0, days: last.map(dayCount) ?? 0,
            longestSeconds: longest.map(length) ?? 0, longestDays: longest.map(dayCount) ?? 0,
            isLongestNow: record.stretches.count > 1 && record.openStretch != nil && longest?.id == record.openStretch?.id,
            totalSeconds: total, totalDays: record.stretches.reduce(0) { $0 + dayCount($1) },
            relapses: record.entries.filter { $0.kind == SoberEntryKind.relapse.rawValue }.count,
            urges: record.entries.filter { $0.kind == SoberEntryKind.urge.rawValue }.count,
            canUndoRelapse: undoRelapse(record) != nil,
            // "Less" saves against the usual week; without one there is nothing to count from, and 0 would be a false figure.
            saved: record.goal == .less && (habit.usualPerWeek ?? 0) <= 0 ? nil
                : saved(habit, weeks: record.goal == .less ? less?.savedWeeks ?? 0 : Double(total) / 604_800),
            less: less?.info, milestones: milestones, next: milestones.first { !($0.reached && $0.inThisStretch) })
    }

    /// `weeks` is how many usual weeks were not spent; nil when the wearer entered neither money nor time.
    static func saved(_ habit: SoberHabit, weeks: Double) -> Saved? {
        guard habit.moneyPerWeek != nil || habit.minutesPerWeek != nil else { return nil }
        return Saved(money: habit.moneyPerWeek.map { $0 * weeks }, currency: habit.currency,
                     minutes: habit.minutesPerWeek.map { $0 * weeks })
    }

    static func dayMilestones(_ record: SoberRecord, now: Int, timeZone: TimeZone) -> [Milestone] {
        let cal = calendar(timeZone)
        return milestoneDays.map { count in
            func moment(_ s: SoberStretch) -> Int? {
                cal.date(byAdding: .day, value: count, to: date(s.startTs)).map { Int($0.timeIntervalSince1970) }
            }
            let first = record.stretches.lazy.compactMap { s -> Int? in
                guard let at = moment(s), at <= (s.endTs ?? now) else { return nil }
                return at
            }.first
            let running = record.openStretch.flatMap(moment)
            return Milestone(id: "days.\(count)", unit: .days, count: count, reached: first != nil,
                             at: first ?? running, inThisStretch: running.map { $0 <= now } ?? false)
        }
    }

    static func weekMilestones(within: Int) -> [Milestone] {
        milestoneWeeks.map {
            Milestone(id: "weeks.\($0)", unit: .weeksWithinLimit, count: $0, reached: within >= $0, at: nil,
                      inThisStretch: within >= $0)
        }
    }

    /// The running week, the finished whole weeks, and how many usual weeks were left out in the finished ones. A week
    /// counts when all of it lies inside one stretch, so a pause or a start in the middle is not judged.
    static func lessWeek(_ record: SoberRecord, now: Int, timeZone: TimeZone, firstWeekday: Int)
        -> (info: Less, savedWeeks: Double)? {
        let cal = calendar(timeZone, firstWeekday: firstWeekday)
        guard let current = cal.dateInterval(of: .weekOfYear, for: date(now)) else { return nil }
        let uses = record.entries.filter { $0.kind == SoberEntryKind.use.rawValue }
        func used(_ week: DateInterval) -> Double {
            uses.reduce(0) { sum, e in
                let at = date(e.ts)
                return at >= week.start && at < week.end ? sum + (e.amount ?? 1) : sum
            }
        }
        let limit = record.habit.limitPerWeek
        let usual = record.habit.usualPerWeek
        var counted = 0, within = 0, savedWeeks = 0.0
        for stretch in record.stretches {
            let end = date(stretch.endTs ?? now)
            var day = date(stretch.startTs)
            while let week = cal.dateInterval(of: .weekOfYear, for: day), week.end <= end {
                if week.start >= date(stretch.startTs) {
                    let amount = used(week)
                    counted += 1
                    if let limit, amount <= limit { within += 1 }
                    if let usual, usual > 0 { savedWeeks += max(0, 1 - amount / usual) }
                }
                day = week.end
            }
        }
        let now = used(current)
        let info = Less(weekStart: dayKey(current.start, timeZone: timeZone), used: now, limit: limit, usual: usual,
                        left: limit.map { max(0, $0 - now) }, weeksCounted: counted, weeksWithin: within)
        return (info, savedWeeks)
    }

    static func dayKey(_ date: Date, timeZone: TimeZone) -> String {
        let c = calendar(timeZone).dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// The part of the way the page draws: the last two milestones behind and the next three ahead.
    public static func path(_ milestones: [Milestone]) -> [Milestone] {
        let behind = milestones.filter { $0.reached && $0.inThisStretch }, ahead = milestones.filter { !($0.reached && $0.inThisStretch) }
        return Array(behind.suffix(2)) + Array(ahead.prefix(3))
    }

    // MARK: - What the wearer does

    /// One change to write (`WhoopStore.saveSober`).
    public struct Change: Equatable, Sendable {
        public var habit: SoberHabit
        public var stretches: [SoberStretch] = []
        public var entries: [SoberEntry] = []
        public var removingStretches: [String] = []
        public var removingEntries: [String] = []
    }

    public enum Refusal: String, Error, Codable, Sendable {
        /// The warning before stopping (alcohol, and every counter with a name of its own) is due and was not confirmed (`SoberSafety.notice`).
        case noticeDue
        /// This habit already counts or is paused, in this counter or in another one.
        case alreadyThere
        /// "Less" for a habit that only offers "none", or a use logged for one that counts "none".
        case goalNotOffered
        /// A custom habit without a name.
        case nameMissing
        /// A time in the future, or before the stretch it belongs to.
        case time
        /// Not possible in this state (a relapse while paused, a pause while paused).
        case state
        case notFound
    }

    /// What the wearer enters to start.
    public struct Start: Equatable, Codable, Sendable {
        public var kind: SoberKind
        public var customName: String?
        public var goal: SoberGoal
        /// Since when; nil is now. Any time in the past.
        public var since: Int?
        public var moneyPerWeek: Double?
        public var currency: String?
        public var minutesPerWeek: Double?
        public var usualPerWeek: Double?
        public var limitPerWeek: Double?
        /// The wearer has read the notice due before this start.
        public var noticeConfirmed: Bool

        public init(kind: SoberKind, customName: String? = nil, goal: SoberGoal = .none, since: Int? = nil,
                    moneyPerWeek: Double? = nil, currency: String? = nil, minutesPerWeek: Double? = nil,
                    usualPerWeek: Double? = nil, limitPerWeek: Double? = nil, noticeConfirmed: Bool = false) {
            self.kind = kind
            self.customName = customName
            self.goal = goal
            self.since = since
            self.moneyPerWeek = moneyPerWeek
            self.currency = currency
            self.minutesPerWeek = minutesPerWeek
            self.usualPerWeek = usualPerWeek
            self.limitPerWeek = limitPerWeek
            self.noticeConfirmed = noticeConfirmed
        }
    }

    static func trimmed(_ text: String?) -> String? {
        let t = text?.trimmingCharacters(in: .whitespacesAndNewlines)
        return t?.isEmpty == false ? t : nil
    }

    static func positive(_ value: Double?) -> Double? { value.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } }
    static func notNegative(_ value: Double?) -> Double? { value.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil } }

    public static func start(_ s: Start, existing: [SoberHabit], now: Int) -> Result<Change, Refusal> {
        if s.goal == .less && !s.kind.allowsLess { return .failure(.goalNotOffered) }
        let name = s.kind == .custom ? trimmed(s.customName) : nil
        if s.kind == .custom && name == nil { return .failure(.nameMissing) }
        let since = s.since ?? now
        guard since <= now else { return .failure(.time) }
        if isTaken(s.kind.rawValue, name, in: existing) { return .failure(.alreadyThere) }
        if SoberSafety.notice(beforeStarting: s.kind) != nil && !s.noticeConfirmed { return .failure(.noticeDue) }
        let habit = SoberHabit(kind: s.kind.rawValue, customName: name, goal: s.goal.rawValue,
                               moneyPerWeek: positive(s.moneyPerWeek), currency: trimmed(s.currency),
                               minutesPerWeek: positive(s.minutesPerWeek),
                               usualPerWeek: s.goal == .less ? positive(s.usualPerWeek) : nil,
                               limitPerWeek: s.goal == .less ? notNegative(s.limitPerWeek) : nil, createdTs: now)
        return .success(Change(habit: habit, stretches: [SoberStretch(habitId: habit.id, startTs: since)]))
    }

    /// Whether a counter that is not ended stands for the same habit.
    static func isTaken(_ kind: String, _ name: String?, in habits: [SoberHabit]) -> Bool {
        habits.contains { $0.endedTs == nil && $0.kind == kind && $0.customName?.lowercased() == name?.lowercased() }
    }

    /// A relapse: the running stretch ends at `at` and the next one starts there. Everything before stays.
    public static func relapse(_ record: SoberRecord, at: Int, now: Int, tzOffsetSeconds: Int, trigger: String? = nil,
                               note: String? = nil) -> Result<Change, Refusal> {
        guard record.goal == .none else { return .failure(.goalNotOffered) }
        guard record.habit.endedTs == nil, var open = record.openStretch else { return .failure(.state) }
        guard at > open.startTs, at <= now else { return .failure(.time) }
        open.endTs = at
        open.endedBy = SoberStretchEnd.relapse.rawValue
        let entry = SoberEntry(habitId: record.habit.id, kind: SoberEntryKind.relapse.rawValue, ts: at,
                               tzOffsetSeconds: tzOffsetSeconds, trigger: trimmed(trigger), note: trimmed(note))
        return .success(Change(habit: record.habit, stretches: [open, SoberStretch(habitId: record.habit.id, startTs: at)],
                               entries: [entry]))
    }

    /// Takes the last relapse back: the stretch before it runs on. Nil when there is none to take back.
    public static func undoRelapse(_ record: SoberRecord) -> Change? {
        guard record.habit.endedTs == nil, let open = record.openStretch,
              var before = record.stretches.last(where: { $0.id != open.id }),
              before.endedBy == SoberStretchEnd.relapse.rawValue, let end = before.endTs else { return nil }
        let entry = record.entries.last { $0.kind == SoberEntryKind.relapse.rawValue && $0.ts == end }
        before.endTs = nil
        before.endedBy = nil
        return Change(habit: record.habit, stretches: [before], removingStretches: [open.id],
                      removingEntries: entry.map { [$0.id] } ?? [])
    }

    public static func pause(_ record: SoberRecord, now: Int) -> Result<Change, Refusal> {
        guard record.habit.endedTs == nil, var open = record.openStretch else { return .failure(.state) }
        open.endTs = max(now, open.startTs)
        open.endedBy = SoberStretchEnd.pause.rawValue
        return .success(Change(habit: record.habit, stretches: [open]))
    }

    /// Goes on after a pause or after the counter was ended. `stayedWithout` is the wearer's answer to whether they
    /// stayed without it meanwhile: then the stretch runs on as if it never stopped. Otherwise a new one starts now,
    /// and the notice is due again, since the body may have got used to it once more. `existing`: every counter, so an
    /// ended one does not run beside a newer one for the same habit.
    public static func resume(_ record: SoberRecord, existing: [SoberHabit], stayedWithout: Bool, noticeConfirmed: Bool = false,
                              now: Int) -> Result<Change, Refusal> {
        guard record.openStretch == nil else { return .failure(.state) }
        if isTaken(record.habit.kind, record.habit.customName, in: existing.filter { $0.id != record.habit.id }) { return .failure(.alreadyThere) }
        var habit = record.habit
        habit.endedTs = nil
        if stayedWithout, var last = record.stretches.last {
            last.endTs = nil
            last.endedBy = nil
            return .success(Change(habit: habit, stretches: [last]))
        }
        if SoberSafety.notice(beforeStarting: record.kind) != nil && !noticeConfirmed { return .failure(.noticeDue) }
        return .success(Change(habit: habit, stretches: [SoberStretch(habitId: habit.id, startTs: now)]))
    }

    /// Ends the counter. Everything stays readable.
    public static func end(_ record: SoberRecord, now: Int) -> Result<Change, Refusal> {
        guard record.habit.endedTs == nil else { return .failure(.state) }
        var habit = record.habit
        habit.endedTs = now
        guard var open = record.openStretch else { return .success(Change(habit: habit)) }
        open.endTs = max(now, open.startTs)
        open.endedBy = SoberStretchEnd.end.rawValue
        return .success(Change(habit: habit, stretches: [open]))
    }

    /// Corrects since when the running stretch counts. After a relapse a later start leaves the relapse and the stretch
    /// before it alone: the days between were days with the habit, and no stretch counts them. An earlier one says that
    /// the relapse was earlier too, so both move; it cannot reach the start of the stretch before.
    public static func setSince(_ record: SoberRecord, since: Int, now: Int) -> Result<Change, Refusal> {
        guard var open = record.openStretch else { return .failure(.state) }
        guard since <= now else { return .failure(.time) }
        var change = Change(habit: record.habit)
        if var before = record.stretches.last(where: { $0.id != open.id }), let end = before.endTs, since < end {
            guard before.endedBy == SoberStretchEnd.relapse.rawValue, since > before.startTs else { return .failure(.time) }
            if var entry = record.entries.last(where: { $0.kind == SoberEntryKind.relapse.rawValue && $0.ts == end }) {
                entry.ts = since
                change.entries.append(entry)
            }
            before.endTs = since
            change.stretches.append(before)
        }
        open.startTs = since
        change.stretches.append(open)
        return .success(change)
    }

    /// The figures and the name the wearer can change at any time. The kind and the goal stay: "none" and "less"
    /// count different things, so the other one is a counter of its own.
    public static func edit(_ record: SoberRecord, customName: String?, moneyPerWeek: Double?, currency: String?,
                            minutesPerWeek: Double?, usualPerWeek: Double?, limitPerWeek: Double?) -> Result<Change, Refusal> {
        var habit = record.habit
        if record.kind == .custom {
            guard let name = trimmed(customName) else { return .failure(.nameMissing) }
            habit.customName = name
        }
        habit.moneyPerWeek = positive(moneyPerWeek)
        habit.currency = trimmed(currency)
        habit.minutesPerWeek = positive(minutesPerWeek)
        if record.goal == .less {
            habit.usualPerWeek = positive(usualPerWeek)
            habit.limitPerWeek = notNegative(limitPerWeek)
        }
        return .success(Change(habit: habit))
    }

    /// Logs or changes an urge (an `id` that exists replaces it, so "what helped" can be added later). Allowed while
    /// paused too: an urge is worth noting whether or not the counter runs.
    public static func urge(_ record: SoberRecord, id: String? = nil, at: Int, now: Int, tzOffsetSeconds: Int,
                            strength: Int, trigger: String? = nil, helped: String? = nil,
                            note: String? = nil) -> Result<Change, Refusal> {
        guard at <= now else { return .failure(.time) }
        let known = id.flatMap { id in record.entries.first { $0.id == id } }
        if id != nil && known == nil { return .failure(.notFound) }
        if let known, known.kind != SoberEntryKind.urge.rawValue { return .failure(.notFound) }
        let entry = SoberEntry(id: known?.id ?? UUID().uuidString, habitId: record.habit.id,
                               kind: SoberEntryKind.urge.rawValue, ts: at,
                               tzOffsetSeconds: known.map { $0.ts == at ? $0.tzOffsetSeconds : tzOffsetSeconds } ?? tzOffsetSeconds,
                               strength: min(5, max(1, strength)), trigger: trimmed(trigger), helped: trimmed(helped),
                               note: trimmed(note))
        return .success(Change(habit: record.habit, entries: [entry]))
    }

    /// Logs a use for "less instead of none".
    public static func use(_ record: SoberRecord, at: Int, now: Int, tzOffsetSeconds: Int, amount: Double = 1,
                           note: String? = nil) -> Result<Change, Refusal> {
        guard record.goal == .less else { return .failure(.goalNotOffered) }
        guard at <= now else { return .failure(.time) }
        let entry = SoberEntry(habitId: record.habit.id, kind: SoberEntryKind.use.rawValue, ts: at,
                               tzOffsetSeconds: tzOffsetSeconds, amount: positive(amount) ?? 1, note: trimmed(note))
        return .success(Change(habit: record.habit, entries: [entry]))
    }

    /// Removes an urge or a use. A relapse goes only through `undoRelapse`, which also joins the stretches again.
    public static func removeEntry(_ record: SoberRecord, id: String) -> Result<Change, Refusal> {
        guard let entry = record.entries.first(where: { $0.id == id }) else { return .failure(.notFound) }
        guard entry.kind != SoberEntryKind.relapse.rawValue else { return .failure(.state) }
        return .success(Change(habit: record.habit, removingEntries: [id]))
    }

    // MARK: - Store

    public static func record(store: WhoopStore, id: String) async throws -> SoberRecord? {
        guard let habit = try await store.soberHabit(id: id) else { return nil }
        return SoberRecord(habit: habit, stretches: try await store.soberStretches(habitId: id),
                           entries: try await store.soberEntries(habitId: id))
    }

    /// Every habit, running and paused ones first, then the ended ones; each group oldest first.
    public static func records(store: WhoopStore) async throws -> [SoberRecord] {
        var out: [SoberRecord] = []
        for habit in try await store.soberHabits() {
            out.append(SoberRecord(habit: habit, stretches: try await store.soberStretches(habitId: habit.id),
                                   entries: try await store.soberEntries(habitId: habit.id)))
        }
        return out.filter { $0.habit.endedTs == nil } + out.filter { $0.habit.endedTs != nil }
    }

    public static func write(_ change: Change, store: WhoopStore) async throws {
        try await store.saveSober(habit: change.habit, stretches: change.stretches, entries: change.entries,
                                  removingStretches: change.removingStretches, removingEntries: change.removingEntries)
    }
}
