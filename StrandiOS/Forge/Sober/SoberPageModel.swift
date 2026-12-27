#if os(iOS)
import Foundation
import SwiftUI
import StrandCore
import WhoopStore

/// What the sober counter's page shows and the one way it writes. Every rule and every sentence is the core's
/// (`SoberCounter`, `SoberText`, `SoberSafety`, `SoberLookBack`); this reads the store and keeps what is on screen.
///
/// Analysis migration required: no.
@MainActor
final class SoberPageModel: ObservableObject {
    enum State { case loading, failed, ready }

    struct Counter: Identifiable {
        let record: SoberRecord
        let status: SoberCounter.Status
        var id: String { status.id }
        var title: String { SoberText.title(status.kind, goal: status.goal, customName: status.customName).words }
        var name: String { SoberText.name(status.kind, customName: status.customName).words }
    }

    /// Said after a relapse, with the notice again where the habit has one.
    struct Noted {
        let counterId: String
        let text: String
        let notice: SoberSafety.Notice?
    }

    enum Outcome: Equatable {
        case done, refused(SoberCounter.Refusal), failed

        var text: String? {
            switch self {
            case .done: return nil
            case .refused(let why): return SoberText.refusal(why).words
            case .failed: return String(localized: "This could not be saved. Your entry is still here, try again.")
            }
        }
    }

    @Published private(set) var state = State.loading
    @Published private(set) var counters: [Counter] = []
    @Published private(set) var nights: [String: [SoberLookBack.Comparison]] = [:]
    @Published var chosen: String?
    @Published var noted: Noted?

    var shown: Counter? { counters.first { $0.id == chosen } ?? counters.first }

    nonisolated static var now: Int { Int(Date().timeIntervalSince1970) }
    private nonisolated static func offset(_ ts: Int) -> Int { TimeZone.current.secondsFromGMT(for: Date(timeIntervalSince1970: TimeInterval(ts))) }

    func read(_ repo: Repository) async {
        guard let store = await repo.storeHandle(), let records = try? await SoberCounter.records(store: store) else {
            // What was read before stays on the page.
            if counters.isEmpty { state = .failed }
            return
        }
        counters = records.map {
            Counter(record: $0, status: SoberCounter.status($0, now: Self.now, timeZone: .current, firstWeekday: TrainingPreferences.firstWeekday))
        }
        state = .ready
        for record in records {
            nights[record.habit.id] = await SoberLookBack.read(record, reader: repo.storeReader(store), now: Self.now, timeZone: .current)
        }
    }

    func start(_ start: SoberCounter.Start, _ repo: Repository) async -> Outcome {
        guard let store = await repo.storeHandle(), let habits = try? await store.soberHabits() else { return .failed }
        let outcome = await write(SoberCounter.start(start, existing: habits, now: Self.now), store, repo)
        if outcome == .done { chosen = counters.first { $0.status.kind == start.kind && $0.status.state == .counting && !habits.map(\.id).contains($0.id) }?.id ?? chosen }
        return outcome
    }

    func relapse(_ id: String, at: Int, trigger: String?, note: String?, _ repo: Repository) async -> Outcome {
        let outcome = await change(id, repo) {
            SoberCounter.relapse($0, at: at, now: Self.now, tzOffsetSeconds: Self.offset(at), trigger: trigger, note: note)
        }
        if outcome == .done, let status = counters.first(where: { $0.id == id })?.status {
            withAnimation(.snappy) {
                noted = Noted(counterId: id, text: SoberText.afterRelapse(status).words, notice: SoberSafety.notice(beforeStarting: status.kind))
            }
        }
        return outcome
    }

    func undoRelapse(_ id: String, _ repo: Repository) async -> Outcome {
        let outcome = await change(id, repo) { record in
            guard let back = SoberCounter.undoRelapse(record) else { return .failure(.state) }
            return .success(back)
        }
        if outcome == .done { withAnimation(.snappy) { noted = nil } }
        return outcome
    }

    func urge(_ id: String, entry: String?, at: Int, strength: Int, trigger: String?, helped: String?, note: String?, _ repo: Repository) async -> Outcome {
        await change(id, repo) {
            SoberCounter.urge($0, id: entry, at: at, now: Self.now, tzOffsetSeconds: Self.offset(at), strength: strength,
                              trigger: trigger, helped: helped, note: note)
        }
    }

    func use(_ id: String, at: Int, amount: Double, note: String?, _ repo: Repository) async -> Outcome {
        await change(id, repo) { SoberCounter.use($0, at: at, now: Self.now, tzOffsetSeconds: Self.offset(at), amount: amount, note: note) }
    }

    func remove(_ id: String, entry: String, _ repo: Repository) async -> Outcome { await change(id, repo) { SoberCounter.removeEntry($0, id: entry) } }
    func pause(_ id: String, _ repo: Repository) async -> Outcome { await change(id, repo) { SoberCounter.pause($0, now: Self.now) } }
    func end(_ id: String, _ repo: Repository) async -> Outcome { await change(id, repo) { SoberCounter.end($0, now: Self.now) } }
    func setSince(_ id: String, _ since: Int, _ repo: Repository) async -> Outcome {
        await change(id, repo) { SoberCounter.setSince($0, since: since, now: Self.now) }
    }

    func resume(_ id: String, stayedWithout: Bool, noticeConfirmed: Bool, _ repo: Repository) async -> Outcome {
        guard let store = await repo.storeHandle(), let habits = try? await store.soberHabits() else { return .failed }
        return await change(id, repo) {
            SoberCounter.resume($0, existing: habits, stayedWithout: stayedWithout, noticeConfirmed: noticeConfirmed, now: Self.now)
        }
    }

    func edit(_ id: String, name: String?, money: Double?, currency: String?, minutes: Double?, usual: Double?, limit: Double?, _ repo: Repository) async -> Outcome {
        await change(id, repo) {
            SoberCounter.edit($0, customName: name, moneyPerWeek: money, currency: currency, minutesPerWeek: minutes, usualPerWeek: usual, limitPerWeek: limit)
        }
    }

    func delete(_ id: String, _ repo: Repository) async -> Outcome {
        guard let store = await repo.storeHandle(), (try? await store.deleteSoberHabit(id: id)) == true else { return .failed }
        if noted?.counterId == id { noted = nil }
        chosen = nil
        await read(repo)
        return .done
    }

    /// Reads the counter again before it changes it, so two quick taps never write over each other.
    private func change(_ id: String, _ repo: Repository,
                        _ make: (SoberRecord) -> Result<SoberCounter.Change, SoberCounter.Refusal>) async -> Outcome {
        guard let store = await repo.storeHandle() else { return .failed }
        do {
            guard let record = try await SoberCounter.record(store: store, id: id) else { return .refused(.notFound) }
            return await write(make(record), store, repo)
        } catch { return .failed }
    }

    private func write(_ result: Result<SoberCounter.Change, SoberCounter.Refusal>, _ store: WhoopStore, _ repo: Repository) async -> Outcome {
        switch result {
        case .failure(let refusal): return .refused(refusal)
        case .success(let change):
            do { try await SoberCounter.write(change, store: store) } catch { return .failed }
            await read(repo)
            return .done
        }
    }
}
#endif
