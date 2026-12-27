import Foundation
import StrandAnalytics

// StrapHelp.swift: what to try when the strap does not connect or hands nothing over, from easy to laborious.
//
// The reason is not judged here. `StrapHealth.finding` and the link facts already know it; this only says which steps fit it, in which order, and
// which are done. A step the app can see (Bluetooth on, connected, charged) is ticked by the app and only by the app; the others by the wearer.
// No step sends a command to the strap: each is something the wearer does, or a button the app has already.
//
// Analysis migration required: no. A readout of the link.

public enum StrapHelp {
    /// Where the page is shown. The raw values are those of `StrapRadioText.Host`.
    public enum Host: String, Sendable { case iPhone, mac, android, androidLocation }

    public enum Reason: String, Codable, CaseIterable, Sendable {
        case bluetoothOff, bluetoothNotAllowed, bluetoothUnsupported
        /// Nearly empty when it was last heard.
        case empty
        case outOfRange
        /// The strap says no to pairing. Most often something else holds it.
        case heldElsewhere
        /// The two are pairing right now.
        case pairingNow
        /// The strap forgot this phone, or the phone holds an old pairing.
        case pairingLost
        /// The strap does not answer the handshake. Live heart rate may still come.
        case noAnswer
        case keepsDropping
        /// Connected, but no history arrives and nobody knows why.
        case noHistory
        case clockWrong
        case locked
    }

    /// What the connection code saw when pairing failed. The link facts only say that it did.
    public enum Pairing: String, Sendable {
        /// Refused for lack of a valid pairing.
        case refused
        /// The strap removed the pairing, or the link dropped right after it again and again.
        case lost
        /// No answer at all.
        case unanswered
        /// Under way since `Input.pairingSince`. After a minute without an outcome it counts as unanswered.
        case running
    }

    /// What the connection code noted about the pairing, unjudged. Both phones fill it and `pairing(_:)` reads it, so
    /// neither decides for itself what a pause means.
    public struct PairingSeen: Equatable, Sendable {
        /// A 5.0 or MG; a 4.0 never pairs, so nothing here is about it.
        public var pairs: Bool
        public var connected: Bool
        /// Paired over this link.
        public var bonded: Bool
        /// The phone was told that the strap has removed the pairing.
        public var removed: Bool
        /// Why the app stopped connecting by itself, if it did.
        public var paused: Pairing?
        /// When this link's pairing request went out, unix seconds.
        public var askedAt: Int?

        public init(pairs: Bool, connected: Bool, bonded: Bool, removed: Bool = false, paused: Pairing? = nil, askedAt: Int? = nil) {
            self.pairs = pairs; self.connected = connected; self.bonded = bonded; self.removed = removed; self.paused = paused; self.askedAt = askedAt
        }
    }

    /// The pairing's state and, while it runs, since when. Nil for a strap that is paired or never pairs.
    public static func pairing(_ seen: PairingSeen) -> (state: Pairing, since: Int?)? {
        guard seen.pairs, !(seen.connected && seen.bonded) else { return nil }
        // Asking again: what stopped the app before is over until this one has its answer.
        if seen.connected, let askedAt = seen.askedAt { return (.running, askedAt) }
        if seen.removed { return (.lost, nil) }
        return seen.paused.map { ($0, nil) }
    }

    public enum Step: String, Codable, CaseIterable, Sendable {
        case allowBluetooth, turnOnBluetooth
        case comeClose, reconnect, closeOtherApps, charge, chargeFull
        case keepAlive, toggleBluetooth, restartPhone
        case forgetOnPhone, pairingMode, restartStrap
        case unlock
    }

    /// The button a page may offer beside the step. All of them exist already.
    public enum Action: String, Codable, Sendable { case bluetooth, connect, devices, batterySettings, firmwareHelp }

    public struct Input: Sendable {
        public var reading: StrapHealth.Reading
        public var pairing: Pairing?
        /// When the pairing began, unix seconds; only for `running`.
        public var pairingSince: Int?
        /// A 5.0 or MG: only these pair with the phone, so only for them can a pairing be forgotten or a pairing mode help.
        public var pairs: Bool
        public var host: Host
        /// The phone ends apps in the background and this one is not exempt (Android).
        public var backgroundLimited: Bool

        public init(reading: StrapHealth.Reading, pairing: Pairing? = nil, pairingSince: Int? = nil, pairs: Bool, host: Host, backgroundLimited: Bool = false) {
            self.reading = reading; self.pairing = pairing; self.pairingSince = pairingSince; self.pairs = pairs; self.host = host; self.backgroundLimited = backgroundLimited
        }
    }

    public struct Item: Codable, Equatable, Sendable {
        public let step: Step
        public let done: Bool
        /// The app sees for itself whether this is done, so the wearer cannot tick it.
        public let seen: Bool
        public let action: Action?
    }

    public struct Plan: Codable, Equatable, Sendable {
        public let reason: Reason
        public let items: [Item]
        /// The first step still to do; nil when every one is done and the strap still does not work.
        public var next: Step? { items.first { !$0.done }?.step }
    }

    // MARK: The reason

    /// Assumption: a pairing is done in a few seconds, and phones give up after half a minute.
    static let pairingSeconds = 60

    /// Nil when nothing is wrong, or when there is no strap to help with.
    public static func reason(_ i: Input) -> Reason? {
        let r = i.reading, f = r.facts
        guard f.hasStrap else { return nil }
        // Without Bluetooth nothing else can be known. A held link proves that it works.
        if !f.connected {
            switch f.radio {
            case .off: return .bluetoothOff
            case .notAllowed: return .bluetoothNotAllowed
            case .unsupported: return .bluetoothUnsupported
            case .ready, .unknown: break
            }
            if i.pairing == .running { return pairing(i) }
            // Asked for before the hours are up after which a warning is due: whoever opens the page wants to connect now.
            if f.pairingRefused || i.pairing != nil { return pairing(i) }
        }
        // The link can be up while the two are still pairing: then nothing is wrong yet.
        if f.connected, i.pairing == .running, pairing(i) == .pairingNow { return .pairingNow }
        let empty = r.battery.percent.map { $0 <= StrapHealth.emptyPercent } ?? false
        switch r.finding {
        case .noStrap: return nil
        case .flat: return .empty
        case .sync(let w):
            switch w.cause {
            case .bluetoothOff: return .bluetoothOff
            case .bluetoothNotAllowed: return .bluetoothNotAllowed
            case .bluetoothUnsupported: return .bluetoothUnsupported
            case .pairingRefused: return pairing(i)
            case .handshakeOff: return .noAnswer
            case .linkDrops: return .keepsDropping
            case .clockWrong: return .clockWrong
            case .locked: return .locked
            case .unknown: return w.kind == .outOfRange ? .outOfRange : .noHistory
            }
        // Nothing is wrong with these, but a strap that is not connected can still be brought back.
        case .batteryLow, .offWrist, .noPulse, .hardlyRecorded, .nightPending, .waiting, .catchingUp, .justBack, .apart, .good:
            return f.connected ? nil : empty ? .empty : .outOfRange
        }
    }

    private static func pairing(_ i: Input) -> Reason {
        switch i.pairing {
        case .lost: return .pairingLost
        case .unanswered: return .noAnswer
        case .running:
            // Without its start nobody knows how long it has been going on: it is taken as just begun.
            let since = i.pairingSince ?? i.reading.strap.nowTs
            return i.reading.strap.nowTs - since < pairingSeconds ? .pairingNow : .noAnswer
        case .refused, nil: return .heldElsewhere
        }
    }

    // MARK: The steps

    /// For each reason what helps with it first, then the rest from easy to laborious.
    static func steps(_ reason: Reason, _ i: Input) -> [Step] {
        let all: [Step]
        switch reason {
        case .bluetoothOff: all = [.turnOnBluetooth]
        case .bluetoothNotAllowed: all = [.allowBluetooth]
        case .bluetoothUnsupported, .pairingNow: all = []
        case .empty: all = [.charge, .comeClose, .closeOtherApps, .toggleBluetooth, .restartPhone]
        case .outOfRange: all = [.comeClose, .closeOtherApps, .charge, .keepAlive, .toggleBluetooth, .restartPhone, .forgetOnPhone, .pairingMode]
        case .heldElsewhere: all = [.closeOtherApps, .forgetOnPhone, .pairingMode, .toggleBluetooth, .restartPhone]
        case .pairingLost: all = [.forgetOnPhone, .pairingMode, .closeOtherApps, .restartPhone]
        case .noAnswer: all = [.reconnect, .closeOtherApps, .charge, .pairingMode, .restartPhone]
        case .keepsDropping: all = [.comeClose, .charge, .closeOtherApps, .keepAlive, .toggleBluetooth, .restartPhone, .forgetOnPhone, .pairingMode]
        case .noHistory: all = [.reconnect, .charge, .closeOtherApps, .toggleBluetooth, .restartPhone, .restartStrap]
        case .clockWrong: all = [.chargeFull, .reconnect]
        case .locked: all = [.unlock]
        }
        return all.filter { step in
            switch step {
            case .forgetOnPhone, .pairingMode: return i.pairs
            case .keepAlive: return i.backgroundLimited
            // The app's own button for it needs the link, and a 4.0 does not react to it.
            case .restartStrap: return i.reading.facts.connected && i.pairs
            default: return true
            }
        }
    }

    /// Whether the app can see that a step is done; nil when only the wearer knows.
    static func seen(_ step: Step, _ reason: Reason, _ i: Input) -> Bool? {
        let f = i.reading.facts, b = i.reading.battery
        switch step {
        case .allowBluetooth: return f.connected || f.radio == .ready || f.radio == .off
        case .turnOnBluetooth: return f.connected || f.radio == .ready
        // A link that keeps breaking off is no proof of being near enough.
        case .comeClose: return reason == .keepsDropping ? nil : f.connected
        case .keepAlive: return !i.backgroundLimited
        // Only a level read over this link counts. The last one of a strap out of reach says nothing about now.
        case .charge: return b.isLive ? b.percent.map { b.charging || $0 >= StrapHealth.lowPercent } : nil
        case .chargeFull: return b.isLive ? b.percent.map { $0 >= 100 } : nil
        case .reconnect, .closeOtherApps, .toggleBluetooth, .restartPhone, .forgetOnPhone, .pairingMode, .restartStrap, .unlock: return nil
        }
    }

    static func action(_ step: Step) -> Action? {
        switch step {
        case .allowBluetooth, .turnOnBluetooth: return .bluetooth
        case .comeClose, .reconnect, .pairingMode: return .connect
        case .restartStrap: return .devices
        case .keepAlive: return .batterySettings
        case .unlock: return .firmwareHelp
        case .closeOtherApps, .charge, .chargeFull, .toggleBluetooth, .restartPhone, .forgetOnPhone: return nil
        }
    }

    /// The steps for this moment; `ticked` are the ones the wearer has done (`StrapHelpProgress`).
    public static func plan(_ i: Input, ticked: Set<Step> = []) -> Plan? {
        guard let reason = reason(i) else { return nil }
        return Plan(reason: reason, items: steps(reason, i).map {
            let seen = seen($0, reason, i)
            return Item(step: $0, done: seen ?? ticked.contains($0), seen: seen != nil, action: action($0))
        })
    }
}

/// What the wearer has ticked. It belongs to one reason and lasts a day: "Bluetooth off and on" from last week helps nobody today.
public enum StrapHelpProgress {
    public static let key = "strap.help.done"
    static let lasts: TimeInterval = 24 * 3_600

    struct Stored: Codable { var reason: StrapHelp.Reason; var done: [String: Double] }

    static func stored(_ reason: StrapHelp.Reason, _ now: Date, _ defaults: UserDefaults) -> Stored {
        guard let data = defaults.data(forKey: key), var s = try? JSONDecoder().decode(Stored.self, from: data), s.reason == reason else { return Stored(reason: reason, done: [:]) }
        s.done = s.done.filter { (0..<lasts).contains(now.timeIntervalSince1970 - $0.value) }
        return s
    }

    public static func ticked(_ reason: StrapHelp.Reason, now: Date = Date(), defaults: UserDefaults = .standard) -> Set<StrapHelp.Step> {
        Set(stored(reason, now, defaults).done.keys.compactMap(StrapHelp.Step.init(rawValue:)))
    }

    public static func tick(_ step: StrapHelp.Step, _ done: Bool, reason: StrapHelp.Reason, now: Date = Date(), defaults: UserDefaults = .standard) {
        var s = stored(reason, now, defaults)
        s.done[step.rawValue] = done ? now.timeIntervalSince1970 : nil
        if let data = try? JSONEncoder().encode(s) { defaults.set(data, forKey: key) }
    }
}
