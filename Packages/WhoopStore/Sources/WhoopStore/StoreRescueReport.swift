import Foundation

/// What a rescue carried into the new store and what stayed behind, by table, with the groups a screen names.
///
/// Analysis migration required: no. Counts of rows, nothing derived.
public struct StoreRescueReport: Sendable, Equatable, Codable {
    /// The kinds of data a report lists, in its order.
    public enum Group: String, Sendable, Codable, CaseIterable {
        case readings, nights, days, workouts, plans, food, body, journal, health, coach, other
    }

    public struct Line: Sendable, Equatable {
        public let group: Group
        /// Entries in the wearer's sense: workouts, not the sets and laps stored under them.
        public let carried: Int
        /// Entries known to have stayed behind.
        public let left: Int
        /// More stayed behind than can be named as entries: rows nobody can count, or parts of entries.
        public let incomplete: Bool
    }

    /// Rows in the new store, by table.
    public internal(set) var carried: [String: Int] = [:]
    /// Rows the old file holds that did not come over, by table, where they could be counted.
    public internal(set) var left: [String: Int] = [:]
    /// Tables with a part nobody can read any more, so nobody can say how many rows it held.
    public internal(set) var unreadable: [String] = []
    /// Tables of the old file this version has no place for, with their rows (-1 when they cannot be counted).
    public internal(set) var unknown: [String: Int] = [:]
    /// `table.column` the old file has and this version does not.
    public internal(set) var unknownColumns: [String] = []
    /// Nothing could be read and the wearer chose to start with an empty store.
    public internal(set) var startedEmpty = false
    /// The old file's name, beside the store.
    public internal(set) var keptFile = ""

    public init() {}

    /// A report with given counts, for a page shown without a rescue (a demo start, a test).
    public init(carried: [String: Int], left: [String: Int] = [:], unreadable: [String] = [], startedEmpty: Bool = false) {
        self.carried = carried
        self.left = left
        self.unreadable = unreadable
        self.startedEmpty = startedEmpty
    }

    public var carriedTotal: Int { carried.values.reduce(0, +) }
    public var leftTotal: Int { left.values.reduce(0, +) + unknown.values.reduce(0) { $0 + max(0, $1) } }
    /// Every row of the old file is in the new one.
    public var complete: Bool {
        !startedEmpty && leftTotal == 0 && unreadable.isEmpty && unknownColumns.isEmpty && !unknown.values.contains(-1)
    }

    /// One line per group that holds anything, in `Group`'s order.
    public var lines: [Line] {
        var came: [Group: Int] = [:]
        var stayed: [Group: Int] = [:]
        var broken: Set<Group> = []
        for (table, rows) in carried where Self.isEntry(table) {
            if let group = Self.group(of: table) { came[group, default: 0] += rows }
        }
        for (table, rows) in left where rows > 0 {
            guard let group = Self.group(of: table) else { continue }
            if Self.isEntry(table) { stayed[group, default: 0] += rows } else { broken.insert(group) }
        }
        for table in unreadable { broken.insert(Self.group(of: table) ?? .other) }
        for rows in unknown.values {
            if rows < 0 { broken.insert(.other) } else { stayed[.other, default: 0] += rows }
        }
        return Group.allCases.compactMap { group in
            let line = Line(group: group, carried: came[group] ?? 0, left: stayed[group] ?? 0, incomplete: broken.contains(group))
            return line.carried > 0 || line.left > 0 || line.incomplete ? line : nil
        }
    }

    /// One line for the log: tables and counts, never a value.
    public var logLine: String {
        func list(_ counts: [String: Int]) -> String {
            counts.filter { $0.value != 0 }.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: ",")
        }
        return "store rescue: carried \(list(carried)); left \(list(left)); unreadable \(unreadable.sorted().joined(separator: ",")); "
            + "unknown \(list(unknown)); columns \(unknownColumns.joined(separator: ",")); empty \(startedEmpty)"
    }

    /// The group a table belongs to; nil for bookkeeping nobody would miss by name (it is still in the log line).
    static func group(of table: String) -> Group? {
        if bookkeeping.contains(table) { return nil }
        if let group = groups[table] { return group }
        for (prefix, group) in prefixes where table.hasPrefix(prefix) { return group }
        return .other
    }

    /// Whether one row of `table` is one entry of its group. Of raw readings and what has no group of its own, every row is.
    private static func isEntry(_ table: String) -> Bool {
        switch group(of: table) {
        case .readings, .other: return true
        case nil: return false
        default: return entries.contains(table)
        }
    }

    private static let entries: Set<String> = [
        "sleepSession", "dailyMetric", "workout", "trainingWorkoutNative", "trainingRoutineNative", "trainingProgram",
        "dayPlan", "foodLogEntry", "bodyWeightEntry", "journal", "journalEvent", "labMarker", "medicationDose", "ecgReading",
        "conversationEntry", "coachMessage",
    ]

    private static let bookkeeping: Set<String> = [
        "rawStreamCounter", "rawStreamBucket", "cursors", "analysisInputRevision", "analysisDeviceRevision",
        "dayScanFingerprint", "rebuildDayScan", "device", "pairedDevice", "strapPairing", "healthExportChange",
        "healthExportVersion", "coreSetting", "rawBatch", "ouraRaw", "hostInputOwnership", "scoreInputProvenance",
    ]

    private static let groups: [String: Group] = [
        "hrSample": .readings, "rrInterval": .readings, "event": .readings, "battery": .readings, "stepSample": .readings,
        "spo2Sample": .readings, "spo2PctSample": .readings, "respSample": .readings, "skinTempSample": .readings,
        "gravitySample": .readings, "sleepStateSample": .readings, "ppgHrSample": .readings, "ppgWaveformSample": .readings,
        "v18AuxSample": .readings, "whoop4AuxSample": .readings, "ecgWaveformSample": .readings, "olderStrapRecord": .readings,
        "sleepSession": .nights, "dismissedSleep": .nights,
        "dailyMetric": .days, "metricSeries": .days, "appleDaily": .days, "appleStepHour": .days, "dayOwnership": .days,
        "liveSession": .workouts, "sessionSeries": .workouts, "raceRecord": .workouts, "routeDigest": .workouts,
        "sessionPoolLength": .workouts, "dismissedWorkout": .workouts,
        "trainingPlan": .plans, "trainingProgram": .plans, "trainingSchedule": .plans, "trainingDayOverride": .plans,
        "plannedDay": .plans, "dayPlan": .plans, "dayPlanTick": .plans, "intervalTemplate": .plans, "hevyRoutine": .plans,
        "trainingRoutineNative": .plans, "trainingRoutineExercise": .plans, "trainingRoutineSetPlan": .plans,
        "fastingWindow": .food, "bodyWeightEntry": .body, "labMarker": .health, "ecgReading": .health,
        "ecgReadingPacket": .health, "medication": .health, "medicationDose": .health,
    ]

    private static let prefixes: [(String, Group)] = [
        ("workout", .workouts), ("training", .workouts), ("lift", .workouts), ("hevy", .workouts), ("strength", .workouts),
        ("food", .food), ("mealPlan", .food), ("supplement", .food), ("journal", .journal),
        ("conversation", .coach), ("coach", .coach),
    ]
}

/// Why a rescue did not happen. The file at the store's path is unchanged in every case.
public enum StoreRescueError: Error, Sendable, Equatable {
    /// The volume needs `needed` free bytes and has `free`.
    case notEnoughSpace(needed: Int64, free: Int64)
    /// The store is open in this process, or the file is only locked at the moment.
    case notNow
    /// Not one row could be read. Starting empty needs a second word from the wearer.
    case nothingReadable
    /// Anything else, with a technical cause for the log.
    case failed(String)
}
