#if os(iOS)
import AppIntents
import Foundation

/// The everyday Control Center controls (iOS 18, `NOOPQuickControls`). The types compile into the app and the widget
/// extension; storing always runs in the app's process, through the handlers `QuickActionsBridge` installs at launch.
@MainActor
enum QuickControlActions {
    static var logWater: (() async -> Void)?
    static var setFast: ((Bool) async -> Void)?
    static var markMoment: (() async -> Void)?
}

/// What the controls draw, kept in the App Group by the app.
enum QuickControlState {
    static let workoutKind = "noop.control.startWorkout"
    static let fastKind = "noop.control.fast"
    static let waterKind = "noop.control.water"
    static let foodKind = "noop.control.food"
    static let counterKind = "noop.control.counter"
    static let momentKind = "noop.control.moment"

    private static let fastKey = "noop.control.fastRuns"
    private static let sportKey = "noop.control.lastSport"
    private static var defaults: UserDefaults? { UserDefaults(suiteName: WidgetSnapshot.suiteName) }

    static var fastRuns: Bool { defaults?.bool(forKey: fastKey) ?? false }
    /// The name of the activity "Start workout" starts, in the app's language; nil before the first one.
    static var lastSport: String? { defaults?.string(forKey: sportKey) }

    /// True when it changed.
    static func setFastRuns(_ on: Bool) -> Bool {
        guard fastRuns != on else { return false }
        defaults?.set(on, forKey: fastKey)
        return true
    }

    static func setLastSport(_ name: String?) -> Bool {
        guard lastSport != name else { return false }
        defaults?.set(name, forKey: sportKey)
        return true
    }
}

/// The page an action outside the app asked for, until the app opens it. One slot: a newer press replaces an older one.
/// The core says how long it stays good (`QuickActionRequest`).
enum QuickActionInbox {
    static let arrived = Notification.Name("noop.quickAction.arrived")
    private static let key = "noop.quickAction.request"
    private static var defaults: UserDefaults? { UserDefaults(suiteName: WidgetSnapshot.suiteName) }

    /// `page` is a `QuickActionRequest.Page`, `sport` a name of the activity catalogue.
    static func put(page: String, sport: String? = nil, at: Date = Date()) {
        var request: [String: Any] = ["page": page, "at": at.timeIntervalSince1970]
        if let sport { request["sport"] = sport }
        defaults?.set(request, forKey: key)
        // The app may be in front already, where no change of its state tells it to look.
        NotificationCenter.default.post(name: arrived, object: nil)
    }

    static func take() -> (page: String, sport: String?, at: Date)? {
        guard let request = defaults?.dictionary(forKey: key) else { return nil }
        defaults?.removeObject(forKey: key)
        guard let page = request["page"] as? String, let at = request["at"] as? Double else { return nil }
        return (page, request["sport"] as? String, Date(timeIntervalSince1970: at))
    }
}

// MARK: - Controls that open the app

/// The last activity starts, or the start page opens when there is none yet.
struct StartWorkoutControlIntent: AppIntent {
    static let title: LocalizedStringResource = "Start workout"
    static let isDiscoverable = false
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        QuickActionInbox.put(page: "startWorkout")
        return .result()
    }
}

struct LogFoodControlIntent: AppIntent {
    static let title: LocalizedStringResource = "Log food"
    static let isDiscoverable = false
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        QuickActionInbox.put(page: "logFood")
        return .result()
    }
}

struct CounterControlIntent: AppIntent {
    static let title: LocalizedStringResource = "Quick counter"
    static let isDiscoverable = false
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        QuickActionInbox.put(page: "counter")
        return .result()
    }
}

// MARK: - Controls that store without opening the app

struct LogWaterControlIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Log Water"
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        await QuickControlActions.logWater?()
        return .result()
    }
}

struct MarkMomentControlIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Mark a moment"
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        await QuickControlActions.markMoment?()
        return .result()
    }
}

/// A `LiveActivityIntent`, since a fast shows its own Live Activity.
struct FastControlIntent: SetValueIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Fasting"
    static let isDiscoverable = false

    @Parameter(title: "On")
    var value: Bool

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        await QuickControlActions.setFast?(value)
        return .result()
    }
}
#endif
