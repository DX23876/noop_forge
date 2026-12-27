import Foundation

/// How the link to the worn device and its reading are, as the one answer every page gives (2026-12-27). The Live page
/// said "live" in its header, "Missing" in one tile and "Streaming now" under it, each worked out on its own; the pulse,
/// the words beside it and Today's header now ask this.
///
/// Analysis migration required: no. Presentation only.
public enum StrapReadingState: String, Codable, CaseIterable, Sendable {
    case notConnected
    /// No link yet, and the phone is looking for the strap.
    case searching
    /// The radio link is up, but nothing may be believed yet.
    case connecting
    /// Connected and not on the body, as far as the device says.
    case offWrist
    /// Connected, worn, and no heartbeat has arrived yet.
    case waiting
    /// A heartbeat arrives, but the pairing is not finished: buzzing, alarms and sync do not work.
    case pulseOnly
    case good

    public struct Facts: Codable, Equatable, Sendable {
        public var connected: Bool
        /// The device answers as the wearer's own: a strap that is bonded, or a ring that streams.
        public var trusted: Bool
        /// Everything works, not only the pulse. True for a device that has no fuller link.
        public var fullyPaired: Bool
        public var hasPulse: Bool
        /// False only when the device itself said it is off; nil while nothing is known.
        public var worn: Bool?
        public var searching: Bool

        public init(connected: Bool, trusted: Bool, fullyPaired: Bool, hasPulse: Bool, worn: Bool? = nil,
                    searching: Bool = false) {
            self.connected = connected
            self.trusted = trusted
            self.fullyPaired = fullyPaired
            self.hasPulse = hasPulse
            self.worn = worn
            self.searching = searching
        }
    }

    public static func resolve(_ f: Facts) -> StrapReadingState {
        guard f.connected else { return f.searching ? .searching : .notConnected }
        guard f.trusted else { return .connecting }
        // A heartbeat that arrives beats an older "taken off".
        if f.hasPulse { return f.fullyPaired ? .good : .pulseOnly }
        return f.worn == false ? .offWrist : .waiting
    }

    /// Whether the device is there at all. The header shows a level only then, and Live a page of readings.
    public var isLinked: Bool { self != .notConnected && self != .searching }
}

/// Whether the strap is there and how far it can be used, without the reading: what a pill, a row or the Mac's sidebar
/// says about the link (2026-12-27). Settings said "Bonded · streaming" and a red "Disconnected" where Today and Live said
/// "Connected" and "Not connected". Every such place asks this, from the same facts as `StrapReadingState`.
///
/// Analysis migration required: no. Presentation only.
public enum StrapLinkState: String, Codable, CaseIterable, Sendable {
    case notConnected
    case searching
    case connecting
    /// The pulse arrives, but the strap is not paired in full: motion, buzzing, alarms and sync are missing. Never worded
    /// as plain "Connected", because those features depend on the difference.
    case partlyPaired
    case connected

    public static func resolve(_ f: StrapReadingState.Facts) -> StrapLinkState {
        guard f.connected else { return f.searching ? .searching : .notConnected }
        guard f.trusted || f.fullyPaired else { return .connecting }
        return f.fullyPaired ? .connected : .partlyPaired
    }

    /// Something keeps the strap from being used in full while it is there. A strap that is merely out of reach is
    /// neither this nor a fault, so no state here is ever drawn in red.
    public var needsAttention: Bool { self == .partlyPaired || self == .connecting }
}
