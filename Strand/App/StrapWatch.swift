import Combine
import SwiftUI
import StrandCore

// Analysis migration required: no. Which readouts redraw on which strap change.

/// What a small strap readout can show of `LiveState`.
enum StrapSignal: Hashable, Sendable {
    /// Connected, bonded, the phone's Bluetooth and whether the strap is the active device.
    case link
    /// Level, charging and the readings behind the runtime estimate, of a strap or a ring.
    case battery
    /// The last sync and whether one runs. The minute is part of it: "Synced 5 minutes ago" moves on by itself.
    case sync
    /// How far the history download is.
    case history
    /// On or off the wrist.
    case wrist
}

/// The values behind the named signals at one moment; a signal the view does not name stays nil.
struct StrapFacts: Equatable {
    struct Link: Equatable { let connected, bonded, encrypted, isActive: Bool; let radio: StrapRadioState }
    struct Battery: Equatable {
        let percent: Double?, charging: Bool?, millivolts: Int?
        let readings: Int, newest: Int?, ratedHours: Double
        let ringPercent: Int?, ring: String?
    }
    struct Sync: Equatable { let running: Bool, last: TimeInterval?, minute: Int, catchUp: HistoryCatchUp.Readout? }
    struct History: Equatable { let running: Bool, catchUp: HistoryCatchUp.Readout? }
    struct Wrist: Equatable { let worn: Bool, thisLink: Bool? }

    var link: Link?, battery: Battery?, sync: Sync?, history: History?, wrist: Wrist?

    @MainActor
    init(_ live: LiveState, _ signals: [StrapSignal], now: Date = Date()) {
        for signal in signals {
            switch signal {
            case .link:
                link = Link(connected: live.connected, bonded: live.bonded, encrypted: live.encryptedBond,
                            isActive: live.activeIsWhoop, radio: live.strapRadio)
            case .battery:
                battery = Battery(percent: live.batteryPct, charging: live.charging, millivolts: live.batteryMv,
                                  readings: live.batterySamples.count, newest: live.batterySamples.last?.ts,
                                  ratedHours: live.batteryRatedHours, ringPercent: live.ouraBatteryPct,
                                  ring: live.ouraWearState?.rawValue)
            case .sync:
                sync = Sync(running: live.backfilling, last: live.lastSyncedAt,
                            minute: Int(now.timeIntervalSince1970 / 60), catchUp: live.historyCatchUp)
            case .history:
                history = History(running: live.backfilling, catchUp: live.historyCatchUp)
            case .wrist:
                wrist = Wrist(worn: live.worn, thisLink: live.wristEventThisLink)
            }
        }
    }
}

/// The strap's state for a view, redrawing it only on the signals it names.
///
/// `LiveState` publishes with every heart rate, R-R value and frame, several times a second while a strap streams. A
/// readout of the battery or the last sync on a page that scrolls ran its body each time. A view that shows the pulse
/// itself keeps `@EnvironmentObject`, in a small leaf.
@propertyWrapper
struct WatchedStrap: DynamicProperty {
    @Environment(\.dashboardAppModel) private var model
    @StateObject private var relay = ChangeRelay<StrapFacts>()
    private let signals: [StrapSignal]

    init(_ signals: StrapSignal...) { self.signals = signals }

    @MainActor var wrappedValue: LiveState {
        guard let model else { fatalError("No AppModel in the environment: apply dashboardPresentationScope(model:)") }
        return model.live
    }

    /// SwiftUI calls this on the main thread before every body.
    nonisolated func update() {
        MainActor.assumeIsolated {
            guard let live = model?.live else { return }
            let signals = signals
            relay.follow(live, changes: live.objectWillChange.eraseToAnyPublisher()) { [weak live] in
                live.map { StrapFacts($0, signals) }
            }
        }
    }
}
