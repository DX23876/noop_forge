import Foundation
import StrandTraining
import WhoopStore

/// The quick counter over the store: the board a page or a widget shows, the tap and its undo. A day is the logical one, so
/// push-ups at half past midnight still count for the evening.
///
/// Analysis migration required: no. The taps are the wearer's own input.
public enum RepCounterBook {
    static let settingsId = "settings"
    public static let boardDays = 28
    /// How far back a run of days is followed once it fills the days before: a board reads four weeks as long as that is enough.
    static let streakDays = [120, 800]

    public struct Row: Codable, Equatable, Sendable, Identifiable {
        public var move: RepMove
        public var id: String { move.rawValue }
        /// The day's repetitions, workouts included.
        public var total: Int
        /// How many of them came from logged workouts.
        public var fromWorkouts: Int
        public var target: Int?
        public var amount: Int
        /// Days in a row on which the target was met.
        public var streak: Int
        /// The last seven days, the oldest first, today last.
        public var week: [Int]
        /// 0 to 1, nil without a target.
        public var share: Double? { target.map { min(1, Double(total) / Double($0)) } }
        public var met: Bool { target.map { total >= $0 } ?? false }
    }

    public struct Board: Codable, Equatable, Sendable {
        public var day: String
        /// The day turns here, unix seconds: a widget shows zero from then on.
        public var validUntil: Int
        /// The chosen movement first, then those used lately or with a target, then the rest.
        public var rows: [Row]
        /// The day's newest tap, for an undo.
        public var lastTapId: String?
        public var lastTapMove: RepMove?
        public var lastTapReps: Int?
    }

    public static func settings(_ store: WhoopStore) async -> RepCounterSettings {
        guard let row = (try? await store.raceRecord(.repCounter, id: settingsId)) ?? nil else { return RepCounterSettings() }
        return RaceLibrary.read(row) ?? RepCounterSettings()
    }

    public static func save(_ s: RepCounterSettings, store: WhoopStore, now: Int) async throws {
        try await RaceLibrary.write(.repCounter, id: settingsId, s, store: store, now: now)
    }

    public static func board(_ store: WhoopStore, now: Int, timeZone: TimeZone) async -> Board {
        let today = day(now, timeZone: timeZone), settings = await Self.settings(store)
        func read(_ days: Int) async -> Board {
            let taps = await Self.taps(store, from: WallClock.shift(today, by: -(days - 1)), to: today)
            let workouts = await logged(store, from: now - (days + 1) * 86_400, to: now + 86_400, timeZone: timeZone)
            return board(taps: taps, workouts: workouts, settings: settings, today: today, now: now, timeZone: timeZone, days: days)
        }
        var days = boardDays, out = await read(days)
        // A run that fills every day before today may have begun earlier.
        for more in streakDays where out.rows.contains(where: { $0.streak >= days - 1 }) {
            days = more
            out = await read(days)
        }
        return out
    }

    public static func board(taps: [RepCounter.Tap], workouts: [RepCounter.Logged], settings: RepCounterSettings, today: String, now: Int, timeZone: TimeZone,
                             days: Int = boardDays) -> Board {
        let first = WallClock.shift(today, by: -(days - 1)), lastSeven = (0..<7).map { WallClock.shift(today, by: $0 - 6) }
        let rows = RepMove.allCases.map { move -> Row in
            let own = taps.filter { $0.move == move }, done = workouts.filter { $0.move == move }
            let totals = RepCounter.totals(move, taps: own, workouts: done).filter { $0.key >= first && $0.key <= today }
            let target = settings.target(move)
            return Row(move: move, total: totals[today] ?? 0, fromWorkouts: done.filter { $0.day == today }.flatMap(\.reps).reduce(0, +), target: target,
                       amount: settings.amount(move), streak: target.map { RepCounter.streak(move, target: $0, today: today, totals: totals) } ?? 0,
                       week: lastSeven.map { totals[$0] ?? 0 })
        }
        func rank(_ r: Row) -> Int { r.move == settings.move ? 0 : (r.target != nil || r.week.contains { $0 > 0 } ? 1 : 2) }
        let sorted = rows.enumerated().sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.map(\.element)
        // The ids are random: of two taps in one second the later one in the list, which is in the order they were tapped.
        let last = taps.enumerated().filter { $0.element.day == today }.max { ($0.element.ts, $0.offset) < ($1.element.ts, $1.offset) }?.element
        return Board(day: today, validUntil: turn(after: now, day: today, timeZone: timeZone), rows: sorted, lastTapId: last?.id, lastTapMove: last?.move,
                     lastTapReps: last?.reps)
    }

    /// Stores a tap under its token. False when this very tap was stored before.
    public static func log(_ move: RepMove, reps: Int, token: String, store: WhoopStore, now: Int, timeZone: TimeZone) async throws -> Bool {
        let range = RepCounterSettings.amountRange
        guard range.contains(reps), !token.isEmpty else { return false }
        return try await store.addQuickSet(QuickSetRow(id: token, day: day(now, timeZone: timeZone), ts: now, move: move.rawValue, reps: reps))
    }

    /// Changes the amount of a tap, the target or the movement that stands first. A target of 0 takes it away.
    /// A read that failed throws before anything is written: the defaults would take the place of the wearer's targets.
    public static func change(move: RepMove, amount: Int? = nil, target: Int? = nil, first: Bool = false, store: WhoopStore, now: Int) async throws {
        let row = try await store.raceRecord(.repCounter, id: settingsId)
        var s: RepCounterSettings = row.flatMap { RaceLibrary.read($0) } ?? RepCounterSettings()
        if let amount { s.amounts[move.rawValue] = min(RepCounterSettings.amountRange.upperBound, max(1, amount)) }
        if let target {
            let range = RepCounterSettings.targetRange
            s.targets[move.rawValue] = target > 0 ? min(range.upperBound, max(range.lowerBound, target)) : nil
        }
        if first { s.move = move }
        try await save(s, store: store, now: now)
    }

    /// The sets the taps add to the muscles between two moments.
    public static func credits(_ store: WhoopStore, from: Int, to: Int, timeZone: TimeZone) async -> [RepCounter.SetCredit] {
        // Four more weeks, since a set is measured against what the wearer usually does.
        let start = from - boardDays * 86_400
        let taps = await Self.taps(store, from: day(start, timeZone: timeZone), to: day(to, timeZone: timeZone))
        guard !taps.isEmpty else { return [] }
        let workouts = await logged(store, from: start - 86_400, to: to + 86_400, timeZone: timeZone)
        return RepCounter.credits(taps, workouts: workouts).filter { $0.ts >= from && $0.ts <= to }
    }

    /// Somebody counts: a target, or a tap in the last seven days. `today` is a logical day.
    public static func inUse(_ store: WhoopStore, today: String) async -> Bool {
        let settings = await Self.settings(store)
        if RepMove.allCases.contains(where: { settings.target($0) != nil }) { return true }
        return await !taps(store, from: WallClock.shift(today, by: -7), to: today).isEmpty
    }

    // MARK: Reading

    /// The logical day of a moment: it turns at four in the morning.
    public static func day(_ ts: Int, timeZone: TimeZone) -> String {
        let r = WallClock.reading(ts, timeZone: timeZone)
        return r.minute < LogicalDay.rolloverHour * 60 ? WallClock.shift(r.day, by: -1) : r.day
    }

    static func turn(after now: Int, day: String, timeZone: TimeZone) -> Int {
        WallClock.moment(day: WallClock.shift(day, by: 1), minute: LogicalDay.rolloverHour * 60, timeZone: timeZone) ?? now + 86_400
    }

    private static func taps(_ store: WhoopStore, from: String, to: String) async -> [RepCounter.Tap] {
        ((try? await store.quickSets(from: from, to: to)) ?? []).compactMap { r in
            RepMove(rawValue: r.move).map { RepCounter.Tap(id: r.id, move: $0, day: r.day, ts: r.ts, reps: r.reps) }
        }
    }

    private static func logged(_ store: WhoopStore, from: Int, to: Int, timeZone: TimeZone) async -> [RepCounter.Logged] {
        workouts(await LoggedReps.read(store, from: from, to: to), timeZone: timeZone)
    }

    static func workouts(_ sets: [LoggedReps], timeZone: TimeZone) -> [RepCounter.Logged] {
        var out: [RepCounter.Logged] = []
        for move in RepMove.allCases {
            let own = sets.filter { $0.id(where: move.holds) != nil }
            for (start, list) in Dictionary(grouping: own, by: \.startTs) {
                out.append(.init(move: move, day: day(start, timeZone: timeZone), startTs: start, endTs: list.map(\.endTs).max() ?? start, reps: list.map(\.reps)))
            }
        }
        return out.sorted { ($0.startTs, $0.move.rawValue) < ($1.startTs, $1.move.rawValue) }
    }
}
