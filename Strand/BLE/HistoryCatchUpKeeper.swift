import Foundation
import StrandCore
import WhoopProtocol

/// Feeds `HistoryCatchUp` with what the offload does and shows the result on `LiveState`. It only listens: `BLEManager`
/// calls it after a step is done, and nothing here is asked before the strap is answered.
///
/// The state is kept over a restart, so a backlog of days goes on at 40 percent after the app was closed.
@MainActor
final class HistoryCatchUpKeeper {
    static let storeKey = "strap.historyCatchUp"
    /// Often enough that a killed app loses little, seldom enough that a chunk a second costs nothing.
    private static let every: Double = 5

    private var catchUp: HistoryCatchUp
    private weak var live: LiveState?
    private let defaults: UserDefaults
    private var savedAt = 0.0
    private var shownAt = 0.0

    init(live: LiveState, defaults: UserDefaults = .standard) {
        self.live = live
        self.defaults = defaults
        catchUp = HistoryCatchUp(stored: defaults.string(forKey: Self.storeKey))
    }

    func began(strap: String?, family: DeviceFamily, now: Double = Date().timeIntervalSince1970) {
        guard let strap else { return }
        catchUp.began(strap: strap, kind: Self.kind(family), now: now)
        settle(now)
    }

    /// A checked GET_DATA_RANGE reply. One whose ring words do not add up is not reported.
    func range(_ frame: [UInt8], cmdOff: Int, strap: String?, family: DeviceFamily,
               now: Double = Date().timeIntervalSince1970) {
        guard let strap, let ring = DataRange.ring(from: frame, cmdOff: cmdOff) else { return }
        catchUp.range(strap: strap, kind: Self.kind(family), acked: ring.acked, behind: ring.behind,
                      capacity: ring.capacity, now: now)
        settle(now)
    }

    func chunk(token: UInt32, newest: Int?, now: Double = Date().timeIntervalSince1970) {
        catchUp.chunk(token: token, newest: newest, now: now)
        if now - savedAt >= Self.every || now < savedAt { save(now) }
        show(now)
    }

    func ended(_ end: HistoryCatchUp.End, rows: Int, now: Double = Date().timeIntervalSince1970) {
        catchUp.ended(end, rows: rows, now: now)
        settle(now)
    }

    func linkLost() {
        catchUp.linkLost()
        settle(Date().timeIntervalSince1970)
    }

    private static func kind(_ family: DeviceFamily) -> HistoryCatchUp.Kind { family == .whoop5 ? .whoop5 : .whoop4 }

    private func settle(_ now: Double) {
        save(now)
        show(now, always: true)
    }

    private func save(_ now: Double) {
        savedAt = now
        defaults.set(catchUp.stored, forKey: Self.storeKey)
    }

    /// Published on a new percentage at once, otherwise every few seconds: each publish redraws what shows the strap.
    private func show(_ now: Double, always: Bool = false) {
        guard let live else { return }
        live.unfinishedCatchUp = catchUp.standing
        let readout = catchUp.readout
        guard readout != live.historyCatchUp else { return }
        let moved = readout?.percent != live.historyCatchUp?.percent || (readout == nil) != (live.historyCatchUp == nil)
        guard always || moved || now - shownAt >= Self.every || now < shownAt else { return }
        shownAt = now
        live.historyCatchUp = readout
    }
}
