import Foundation

/// Whether the strap is on its charger, read from the events it sends.
///
/// While history is being copied every event travels with it, the one the strap sent a second ago and the one from last
/// week alike. All of them used to be kept away from the live display, so a strap put on the charger during a long
/// copy showed no sign of it, and after each reconnect the state stayed unknown until the next battery event, about
/// eight minutes later. An event that comes with history now counts when it is recent and not older than the last one
/// used. Kotlin twin: `com.noop.protocol.ChargingSignal`.
public struct ChargingSignal: Equatable, Sendable {
    /// A little more than the distance between two battery events, so the latest one of a copy always counts.
    public static let recentSeconds = 10 * 60

    private var lastEventAt: Int?

    public init() {}

    /// The state one event states, or nil when it says nothing about charging. `event` is "NAME(number)".
    public static func stated(event: String, chargerFlag: Int?) -> Bool? {
        if event.hasPrefix("BATTERY_LEVEL(") || event.hasPrefix("STRAP_CONDITION_REPORT(") { return chargerFlag.map { $0 != 0 } }
        if event.hasPrefix("CHARGING_ON(") || event.hasPrefix("BATTERY_PACK_CONNECTED(") { return true }
        if event.hasPrefix("CHARGING_OFF(") || event.hasPrefix("BATTERY_PACK_REMOVED(") { return false }
        return nil
    }

    /// The state to show after this event, or nil to leave the display as it is.
    /// - Parameters:
    ///   - eventAt: the event's own time on the strap's clock.
    ///   - withHistory: the event arrived while history was being copied, so it may be old.
    ///   - strapNow: the strap's clock now, on the same scale as `eventAt`.
    public mutating func read(event: String, chargerFlag: Int?, eventAt: Int?, withHistory: Bool, strapNow: Int) -> Bool? {
        guard let state = Self.stated(event: event, chargerFlag: chargerFlag) else { return nil }
        if withHistory {
            guard let eventAt, abs(strapNow - eventAt) <= Self.recentSeconds, eventAt >= lastEventAt ?? eventAt else { return nil }
        }
        if let eventAt { lastEventAt = eventAt }
        return state
    }

    /// Another link, possibly another strap: event times start over.
    public mutating func reset() { lastEventAt = nil }
}
