#if os(iOS)
import Foundation
import StrandAnalytics
import StrandCore
import StrandTraining

/// The test week as its page and its card read it: one for both, so a set logged on the page is on the card at once. What happens
/// is `StrengthTestPage.swift`'s, shared with Android.
///
/// Analysis migration required: no.
@MainActor
final class StrengthTestWeekModel: ObservableObject {
    static let shared = StrengthTestWeekModel()

    @Published private(set) var offer: StrengthTestOffer?
    @Published private(set) var state: StrengthTestState?
    @Published private(set) var loaded = false
    /// Neither could be read.
    @Published private(set) var failed = false
    /// Why the last tap did nothing.
    @Published private(set) var refusal: String?
    @Published private(set) var busy = false
    /// Sets were logged that the rest of the app has not read yet.
    private var changed = false
    private let studio = StudioController()

    private func host(_ repo: Repository) async throws -> StrengthTestHost {
        guard let store = await repo.storeHandle() else { throw StrengthTestRefusal.store }
        // A pause, an illness and the morning's advice are the guidance's; without it a test would go on through them.
        if repo.trainingGuidance == nil { await repo.refreshTrainingGuidance() }
        return StrengthTestHost(store: store, repo: repo, limits: PlanSafety.limits(repo.trainingGuidance?.safety ?? TrainingSafety.Constraints()),
                                guidance: repo.trainingGuidance, now: Int(Date().timeIntervalSince1970))
    }

    func load(repo: Repository) async {
        do {
            let host = try await host(repo)
            await studio.load(repo: repo)
            let state = try await studio.strengthTestState(host), offer = state == nil ? try await studio.strengthTestOffer(host) : nil
            self.state = state; self.offer = offer
            failed = false
        } catch { failed = true }
        loaded = true
    }

    /// For the card on the Training tab: nothing is worked out while no week is under way and the offer has its answer.
    func loadCard(repo: Repository) async {
        guard PageReady.strengthTest, let store = await repo.storeHandle() else { return }
        await ForgeOffers.shared.read([.strengthTest], store: store)
        let running = (try? await StrengthTestBook.current(store)) ?? nil
        guard running != nil || ForgeOffers.shared.open.contains(.strengthTest) else { state = nil; return }
        await load(repo: repo)
    }

    func start(days: Set<Int>, place: String?, repo: Repository) {
        act(repo) { h in
            try await self.studio.startStrengthTest(weekdays: Set(days.compactMap(TrainingWeekday.init(rawValue:))),
                                                    place: place.flatMap(PlanIntent.Place.init(rawValue:)) ?? .gym, h)
        }
    }

    func set(_ id: String, kg: Double, reps: Int, left: String, repo: Repository) {
        guard let left = StrengthTestWeek.Left(rawValue: left) else { return }
        step(.set(weightKg: kg, reps: reps, left: left), id, repo)
    }
    func hurts(_ id: String, repo: Repository) { step(.hurts, id, repo) }
    func undo(_ id: String, repo: Repository) { step(.undo, id, repo) }

    private func step(_ step: StudioController.StrengthTestStep, _ id: String, _ repo: Repository) {
        act(repo) { try await self.studio.strengthTest(step, exerciseId: id, $0) }
    }

    func confirm(_ weights: [String: Double], repo: Repository) { act(repo) { try await self.studio.confirmStrengthTest(weights, $0) } }

    func end(repo: Repository) {
        act(repo) { h in
            try await self.studio.endStrengthTest(h)
            return nil
        }
    }

    private func act(_ repo: Repository, _ run: @escaping @MainActor (StrengthTestHost) async throws -> StrengthTestState?) {
        guard !busy else { return }
        busy = true; refusal = nil
        Task {
            defer { busy = false }
            do {
                let host = try await host(repo)
                state = try await run(host)
                changed = true
                if state == nil { offer = try await studio.strengthTestOffer(host) }
            } catch { refusal = (error as? StrengthTestRefusal)?.text ?? String(localized: "This could not be saved. Try again.") }
        }
    }

    /// The other pages read the logged sets and the plan's new weights once this page is left, not after every set.
    func leave(repo: Repository) {
        refusal = nil
        guard changed else { return }
        changed = false
        Task { await repo.refresh() }
    }
}
#endif
