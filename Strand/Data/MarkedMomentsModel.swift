import Foundation
import StrandCore
import WhoopStore

/// The moments the wearer marked, one shared model for the timeline, the full day and the double tap's settings. Every
/// rule is the core's (`MarkedMoments`); this keeps a mark safe until the store takes it and runs the wearer's taps.
///
/// Analysis migration required: no.
@MainActor
final class MarkedMomentsModel: ObservableObject {
    static let shared = MarkedMomentsModel(defaults: .standard)

    /// The list every mark went to before 2026-12-27, seconds since 1970. It is now the waiting room: a mark is written
    /// here first, since the store may be closed or locked while the phone is in a pocket, and leaves once stored.
    static let waitingKey = "moments"

    private let defaults: UserDefaults
    /// Moves on every mark, note and delete, so open screens read again.
    @Published private(set) var revision = 0
    /// Moments whose delete waits on the undo bar.
    @Published private(set) var hidden: Set<Int> = []

    init(defaults: UserDefaults) { self.defaults = defaults }

    private var waiting: [Double] { defaults.array(forKey: Self.waitingKey) as? [Double] ?? [] }

    /// Marks `date`: kept at once, stored as soon as the store takes it.
    func mark(at date: Date, repo: Repository) {
        defaults.set(waiting + [date.timeIntervalSince1970], forKey: Self.waitingKey)
        revision += 1
        Task { if let store = await repo.storeHandle(), await takeOver(into: store) { revision += 1 } }
    }

    /// Marks `date` and waits until the store took it: iOS may put a process it started for one press to sleep right
    /// after. A mark the store could not take stays on the waiting list.
    func markNow(at date: Date, repo: Repository) async {
        defaults.set(waiting + [date.timeIntervalSince1970], forKey: Self.waitingKey)
        if let store = await repo.storeHandle() { await takeOver(into: store) }
        revision += 1
    }

    /// Hands the waiting marks to the store and takes them off the list. True when some moved. Safe to run twice: a
    /// moment that is stored already stays as it is, and a mark made meanwhile stays on the list.
    @discardableResult
    func takeOver(into store: WhoopStore) async -> Bool {
        let list = waiting
        guard !list.isEmpty, (try? await MarkedMoments.add(store: store, seconds: list)) != nil else { return false }
        let left = waiting.filter { !list.contains($0) }
        if left.isEmpty { defaults.removeObject(forKey: Self.waitingKey) } else { defaults.set(left, forKey: Self.waitingKey) }
        return true
    }

    /// The moments from `from` to `to`, newest first, without the ones on the undo bar.
    func lines(from: Date, to: Date, limit: Int = 100, repo: Repository) async -> [MarkedMoments.Line] {
        guard let store = await repo.storeHandle() else { return [] }
        await takeOver(into: store)
        return await MarkedMoments.lines(reader: repo.storeReader(store), from: Int(from.timeIntervalSince1970),
                                         to: Int(to.timeIntervalSince1970), limit: limit)
    }

    /// Writes a moment's note; an empty one clears it. False when it was not written.
    func setNote(_ note: String, of ts: Int, repo: Repository) async -> Bool {
        guard let store = await repo.storeHandle(),
              (try? await MarkedMoments.setNote(store: store, ts: ts, note: note)) == true else { return false }
        revision += 1
        return true
    }

    /// Deletes every moment with its note, the waiting ones too. The caller has asked first.
    func deleteAll(repo: Repository) async {
        guard let store = await repo.storeHandle() else { return }
        await takeOver(into: store)
        try? await store.deleteAllMarkedMoments()
        revision += 1
    }

    /// Hides a moment at once and deletes it when the undo bar goes (decision 7).
    func delete(_ ts: Int, undo: ForgeUndoQueue, repo: Repository) {
        hidden.insert(ts)
        undo.offer(String(localized: "Deleted: marked moment"),
                   undo: { [weak self] in _ = self?.hidden.remove(ts) },
                   commit: { [weak self] in
                       guard let store = await repo.storeHandle() else { return false }
                       // It stays hidden: the lists read again a moment later, and until then it must not come back.
                       let removed = await MarkedMoments.delete(store: store, ts: ts)
                       if removed { self?.revision += 1 }
                       return removed
                   })
    }
}
