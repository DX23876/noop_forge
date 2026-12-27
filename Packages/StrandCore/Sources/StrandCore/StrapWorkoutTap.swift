import Foundation

/// Starting and finishing a workout with a double tap on the strap, the one rule both phones follow.
///
/// A tap starts, the next one finishes. A finish is held back for `undoSeconds`: until then the workout is only
/// paused at the tap, so a second tap goes on with the same recording and nothing was lost. A second tap right after
/// a start takes that start back. What nobody could mean (a strength session is running, the last workout is still
/// being saved) answers nothing, and the strap stays quiet: no buzz means nothing happened.
public enum StrapWorkoutTap {
    /// How long a tap can be taken back, seconds.
    public static let undoSeconds: Double = 10
    /// How long a workout opened on the phone waits for the tap, with GPS running, before it stops waiting.
    public static let readySeconds: Double = 30 * 60
    /// A session shorter than this is not kept, as when it is ended on the phone.
    public static let shortestKeptSeconds: Double = 60
    /// Buzzes when a workout starts or goes on.
    public static let runningBuzzes = 1
    /// Buzzes when a workout finishes or a start is taken back.
    public static let finishedBuzzes = 3
    /// The sport of someone who never started one.
    public static let firstSport = "Running"

    /// A finish that can still be taken back. Kept on disk, so an app that was ended in between still finishes the
    /// workout at the tap. Times are Unix seconds.
    public struct PendingStop: Codable, Equatable, Sendable {
        /// The start of the workout it belongs to, so it never ends another one.
        public var workoutStart: Double
        public var tappedAt: Double
        /// Since when the workout is paused: the tap, or earlier when the wearer had paused it before.
        public var pausedAt: Double
        /// The wearer had paused it by hand; taking the finish back leaves it paused.
        public var wasPaused: Bool

        public init(workoutStart: Double, tappedAt: Double, pausedAt: Double, wasPaused: Bool) {
            self.workoutStart = workoutStart
            self.tappedAt = tappedAt
            self.pausedAt = pausedAt
            self.wasPaused = wasPaused
        }
    }

    public struct Situation: Equatable, Sendable {
        /// A workout with a clock of its own runs (not a strength session).
        public var running: Bool
        /// When a tap started the running workout; nil when it was started on the phone.
        public var startedByTapAt: Double?
        public var pendingStop: PendingStop?
        /// Something else has the strap: a strength session, or the last workout is still being saved.
        public var busy: Bool

        public init(running: Bool, startedByTapAt: Double? = nil, pendingStop: PendingStop? = nil, busy: Bool = false) {
            self.running = running
            self.startedByTapAt = startedByTapAt
            self.pendingStop = pendingStop
            self.busy = busy
        }
    }

    public enum Answer: String, Codable, CaseIterable, Sendable {
        case start, finish
        /// The finish is taken back; the same workout goes on.
        case goOn
        /// The start is taken back; nothing is kept.
        case takeBackStart
        case nothing

        public var buzzes: Int {
            switch self {
            case .start, .goOn: runningBuzzes
            case .finish, .takeBackStart: finishedBuzzes
            case .nothing: 0
            }
        }
    }

    public static func answer(_ situation: Situation, now: Double) -> Answer {
        guard !situation.busy else { return .nothing }
        guard situation.running else { return .start }
        if let stop = situation.pendingStop {
            // Past its time the caller settles it first; a tap that still finds one may not finish it twice.
            return isOpen(since: stop.tappedAt, now: now) ? .goOn : .nothing
        }
        if let started = situation.startedByTapAt, isOpen(since: started, now: now) { return .takeBackStart }
        return .finish
    }

    public enum Settlement: String, Codable, Sendable {
        /// The tap can still be taken back.
        case wait
        /// End the workout at `PendingStop.tappedAt` and save it.
        case finish
        /// Shorter than a workout that is kept.
        case discard
        /// The wearer went on, ended or threw it away on the phone: the tap has no say any more.
        case drop
    }

    /// What becomes of a held finish. `workoutStart` and `pausedAt` are the workout's as it stands now.
    public static func settle(_ stop: PendingStop, workoutStart: Double?, pausedAt: Double?,
                              activeSeconds: Double, now: Double) -> Settlement {
        guard let workoutStart, abs(workoutStart - stop.workoutStart) < 1,
              let pausedAt, abs(pausedAt - stop.pausedAt) < 1.5 else { return .drop }
        if isOpen(since: stop.tappedAt, now: now) { return .wait }
        return activeSeconds < shortestKeptSeconds ? .discard : .finish
    }

    /// The sport a tap starts: the chosen one, else the last one started, else running. Strength is never started by
    /// a tap; it has its own logger, where the tap logs the next set.
    public static func sport(chosen: String?, recent: [String]) -> String {
        ([chosen].compactMap { $0 } + recent)
            .lazy.compactMap { WorkoutCatalog.sport(named: $0)?.name }
            .first { !WorkoutCatalog.isStrength($0) } ?? firstSport
    }

    /// A clock set back in between keeps the tap open rather than ending a workout early.
    private static func isOpen(since: Double, now: Double) -> Bool { now - since < undoSeconds }
}

extension WorkoutCatalog {
    /// Set-based lifting only, which runs in the strength logger. CrossFit stays a heart-rate session on purpose: a
    /// WOD runs for time or as an AMRAP, and nobody logs it set by set while the clock runs.
    private static let strengthSportKeys: Set<String> = Set([
        "Strength", "Strength Training", "Bodybuilding", "Weightlifting", "Powerlifting",
        "Calisthenics",
        "Traditional Strength Training", "Functional Strength Training", // i18n: ignore names compared, never shown
    ].map(WorkoutSource.sportKey))

    public static func isStrength(_ sport: String) -> Bool {
        strengthSportKeys.contains(WorkoutSource.sportKey(sport))
    }
}
