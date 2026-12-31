import Foundation

// MARK: - Everyday actions from outside the app
//
// Siri, Shortcuts, the Action button and Control Center on the iPhone, the quick settings tiles and the app icon's
// menu on Android. Every one of them stores through the function its page uses; here is only what both phones have to
// decide the same way.
//
// Analysis migration required: no. Nothing here derives a value.

/// A page an action asked for. It opens the app, so it waits until the app stands, but not for long: a workout must
/// not start because somebody finished the first setup ten minutes later.
public struct QuickActionRequest: Equatable, Sendable {
    public enum Page: String, CaseIterable, Sendable {
        case startWorkout, logFood, counter
    }

    public static let freshSeconds: Double = 120

    public let page: Page
    /// The activity to start, by its catalogue name; nil is the last one.
    public let sport: String?
    public let at: Date

    public init(page: Page, sport: String? = nil, at: Date) {
        self.page = page
        self.sport = sport
        self.at = at
    }

    /// A clock set back in between keeps the request.
    public func isFresh(now: Date) -> Bool { now.timeIntervalSince(at) < Self.freshSeconds }
}

/// What "Start a workout" does.
public enum QuickWorkoutStart {
    public enum Answer: Equatable, Sendable {
        /// One runs already: show it, never a second one.
        case backToRunning
        /// No activity to go by: the start page.
        case choose
        /// Lifting has its own logger.
        case strength
        case start(String)
    }

    /// The last activity with a clock of its own; nil before the first one. Lifting is left out, as for the strap's
    /// double tap: a single press cannot know which plan is meant.
    public static func lastSport(recent: [String]) -> String? {
        for name in recent {
            guard let sport = WorkoutCatalog.sport(named: name)?.name else { continue }
            if !WorkoutCatalog.isStrength(sport) { return sport }
        }
        return nil
    }

    public static func answer(asked: String?, recent: [String], running: Bool) -> Answer {
        if running { return .backToRunning }
        if let asked {
            guard let sport = WorkoutCatalog.sport(named: asked)?.name else { return .choose }
            return WorkoutCatalog.isStrength(sport) ? .strength : .start(sport)
        }
        return lastSport(recent: recent).map { Answer.start($0) } ?? .choose
    }
}
