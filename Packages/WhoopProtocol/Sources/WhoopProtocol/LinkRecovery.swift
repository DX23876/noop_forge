import Foundation

/// The decisions behind getting a lost strap link back while the app is off screen. A suspended app runs no timer, so
/// every wait of the reconnect path needs an answer to "what is left with the system if the app stops now?". Pure: the
/// app's `BLEManager` holds the timers, the background time and the Bluetooth calls.
public enum LinkRecovery {

    /// How long to wait before the next try while auto-reconnect is paused because the strap keeps refusing to pair,
    /// or nil when nothing is to be planned.
    ///
    /// A try inside the floor is refused, and a refused try used to be the end of it: the strap had answered the
    /// parked request, said no and dropped, nothing was left with the system, and only opening the app helped.
    /// - Parameters:
    ///   - requestOutstanding: a connect request is parked with the system, so there is nothing to plan.
    ///   - sinceLastTry: seconds since the pause began or since the last try; nil when it has only just begun, which
    ///     is tried at once and not planned.
    public static func pausedRetryDelay(paused: Bool, connected: Bool, endedByWearer: Bool, requestOutstanding: Bool,
                                        sinceLastTry: TimeInterval?, floor: TimeInterval) -> TimeInterval? {
        guard paused, !connected, !endedByWearer, !requestOutstanding, let sinceLastTry else { return nil }
        // A phone clock set back reads as a negative age; the wait is never longer than the floor.
        return max(1, floor - max(0, sinceLastTry))
    }

    /// Whether a scan still running when the app leaves the screen is replaced by a request for the known strap. The
    /// system slows a scan down off screen until it finds next to nothing, while a request for one strap has no
    /// timeout and wakes the app.
    /// - Parameters:
    ///   - listing: the add-a-strap page lists what is nearby; that scan is not a reconnect.
    ///   - deciding: straps were heard and the choice between them is still open.
    ///   - startedByWearer: the wearer tapped Connect. Without a selected strap that may be the search for a new one,
    ///     so the last one must not take its place.
    public static func replacesScanOffScreen(scanning: Bool, listing: Bool, deciding: Bool, connected: Bool,
                                             endedByWearer: Bool, startedByWearer: Bool, hasSelectedStrap: Bool,
                                             hasLastStrap: Bool) -> Bool {
        guard scanning, !listing, !deciding, !connected, !endedByWearer else { return false }
        return hasSelectedStrap || (hasLastStrap && !startedByWearer)
    }
}

/// The wait after a connect request that failed at once. It keeps such a request from being repeated without pause, and
/// it is the one moment at which nothing is left with the system.
///
/// The first wait asks for background time. When the system takes that time back early, the request goes out right
/// then, so the app is never suspended empty-handed. Should that one fail at once too, a few short waits follow that
/// fit into the seconds a Bluetooth wake grants, and after them the full wait again.
public struct ReconnectWait: Equatable, Sendable {
    public struct Plan: Equatable, Sendable {
        public let id: Int
        public let seconds: TimeInterval
        /// Ask the system for background time over this wait.
        public let holdsBackgroundTime: Bool
    }

    public static let shortSeconds: TimeInterval = 5
    public static let maxShortWaits = 3

    private var lastID = 0
    private var runningID: Int?
    /// Short waits begun since background time was taken back; nil while it was not.
    private var shortWaits: Int?

    public init() {}

    public var isRunning: Bool { runningID != nil }

    /// Begins a wait and replaces one still running. `onScreen` forgets a background time taken back earlier.
    public mutating func begin(full: TimeInterval, onScreen: Bool) -> Plan {
        if onScreen { shortWaits = nil }
        lastID += 1
        runningID = lastID
        guard let used = shortWaits else { return Plan(id: lastID, seconds: full, holdsBackgroundTime: true) }
        guard used < Self.maxShortWaits else { return Plan(id: lastID, seconds: full, holdsBackgroundTime: false) }
        shortWaits = used + 1
        return Plan(id: lastID, seconds: min(full, Self.shortSeconds), holdsBackgroundTime: false)
    }

    /// Ends wait `id`. True once per wait, so of its timer and the end of its background time only one asks for the
    /// strap; false for a wait that was replaced or called off.
    public mutating func finish(_ id: Int, timeTakenBack: Bool = false) -> Bool {
        guard runningID == id else { return false }
        runningID = nil
        if timeTakenBack { shortWaits = 0 }
        return true
    }

    /// Calls the running wait off: a link came up, the wearer disconnected, or another connect took over.
    public mutating func cancel() { runningID = nil }

    /// A request stayed with the system or became a link, so requests do not fail at once any more.
    public mutating func requestHeld() { shortWaits = nil }
}
