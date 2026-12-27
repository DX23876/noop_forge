import SwiftUI
import StrandDesign
import StrandCore

/// Keeps `ForgeStrapClock` going while Today is on screen: every minute and whenever the link or Bluetooth changes. A leaf of its
/// own, so the live stream does not re-render Today. It goes in Today's background: the message
/// card draws nothing until something has a word to say, and SwiftUI never runs a task on nothing.
struct ForgeStrapClockTicker: View {
    @UnobservedAppModel private var model: AppModel
    @WatchedRepository() private var repo: Repository
    @WatchedStrap(.link) private var live: LiveState

    /// What a new reading is due for at once.
    private struct LinkState: Equatable {
        let connected: Bool
        let radio: StrapRadioState
    }

    var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task(id: LinkState(connected: live.connected, radio: live.strapRadio)) {
                while !Task.isCancelled {
                    await ForgeStrapClock.shared.tick(repo: repo, facts: model.ble.strapLinkFacts)
                    try? await Task.sleep(for: .seconds(60))
                }
            }
    }
}

/// The strap's reading on one clock (Forge round 2026-12-17, item 4): the strap's warning on the message card and the
/// line under Today's rings read the same `TodayStateLine.StrapReading`, taken every minute and whenever the link changes, so
/// "No data from your strap since" can never stand beside a card that says otherwise, nor lag a reconnect.
@MainActor
final class ForgeStrapClock: ObservableObject {
    static let shared = ForgeStrapClock()
    @Published private(set) var reading: TodayStateLine.StrapReading?
    /// The link facts the reading was taken under; part of what Today refreshes its line on.
    @Published private(set) var connected = false

    func tick(repo: Repository, facts: StrapLinkFacts, now: Date = Date()) async {
        guard let store = await repo.storeHandle() else { return }
        let next = await TodayStateLine.strapReading(store: store, deviceId: repo.deviceId, facts: facts, now: now)
        if next != reading { reading = next }
        if facts.connected != connected { connected = facts.connected }
    }
}
