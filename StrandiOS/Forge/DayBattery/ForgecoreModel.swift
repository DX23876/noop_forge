#if os(iOS)
import Foundation
import SwiftUI
import StrandAnalytics
import StrandCore
import WhoopStore

/// The one reading of Forgecore, for its page and its card on Today: both show this, so they can never say two things.
/// Worked out when it is read (`EnergyBatteryRead`), stored nowhere.
///
/// Analysis migration required: no.
@MainActor
final class ForgecoreModel: ObservableObject {
    static let shared = ForgecoreModel()

    enum Phase {
        case loading, failed
        case missing(EnergyBattery.Missing)
        case ready(EnergyBattery.Reading)
    }

    @Published private(set) var phase = Phase.loading
    private var key: Repository.DataReloadKey?
    private var readAt = Date.distantPast
    private var reading = false

    /// Every five minutes while nothing new came in: the time awake alone moves it.
    static let every: TimeInterval = 300

    /// Reads again when the data changed or the last reading is old. `force` for a pull.
    func read(_ repo: Repository, _ profile: ProfileStore, force: Bool = false) async {
        let now = Date(), wanted = repo.reloadKeyWithCaches(.sleep, .daily)
        guard force || wanted != key || now.timeIntervalSince(readAt) >= Self.every, !reading else { return }
        reading = true
        defer { reading = false }
        guard let store = await repo.storeHandle() else {
            // What was read before stays.
            if case .loading = phase { phase = .failed }
            return
        }
        // The core's clock is Gregorian on both phones, whatever calendar the iPhone shows.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let result = await EnergyBatteryRead.read(reader: repo.storeReader(store), now: Int(now.timeIntervalSince1970), calendar: calendar,
                                                  maxHR: Double(profile.hrMax), age: Double(profile.age), sex: profile.sex) { from, to in
            await DaytimeStressSpan.hours(source: repo, from: from, to: to, calendar: calendar)
        }
        guard !Task.isCancelled else { return }
        key = wanted
        readAt = now
        switch result {
        case .success(let r): phase = .ready(r)
        case .failure(let m): phase = .missing(m)
        }
    }
}

extension View {
    /// Keeps Forgecore's reading fresh while the view stands there.
    func readsForgecore() -> some View { modifier(ReadsForgecore()) }
}

private struct ReadsForgecore: ViewModifier {
    @WatchedRepository(.refresh, .data(.sleep), .data(.daily)) private var repo: Repository
    @EnvironmentObject private var profile: ProfileStore

    func body(content: Content) -> some View {
        content.task(id: repo.reloadKeyWithCaches(.sleep, .daily)) {
            while !Task.isCancelled {
                await ForgecoreModel.shared.read(repo, profile)
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }
}
#endif
