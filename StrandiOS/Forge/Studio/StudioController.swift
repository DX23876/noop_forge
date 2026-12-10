#if os(iOS)
import SwiftUI
import StrandCore
import StrandTraining
import StrandAnalytics
import WhoopStore

// The Training Studio's one app-side model: it loads the active plan and the athlete profile, asks the core for
// strategies, validation, the audit and the forecast, and stores and activates plans. Every decision is the core's
// (`PlanSolver`, `PlanValidator`, `PlanAudit`, `PlanSimulation`, `StudioPlanSync`); this file only carries values
// between the store and the screens, so Android's shell does the same through the core doors.
//
// Analysis migration required: no.

@MainActor
final class StudioController: ObservableObject {
    @Published private(set) var loaded = false
    @Published private(set) var active: StudioPlan?
    @Published private(set) var drafts: [StudioPlan] = []
    @Published private(set) var profile = AthleteProfile(computedFor: "")
    @Published private(set) var exercises: [TrainingExercise] = []
    @Published private(set) var candidates: [StudioCandidate] = []
    @Published private(set) var solving = false
    @Published private(set) var forecast: StudioForecast?
    @Published private(set) var lastError: String?

    private var history: [PlanSimulation.DailyLoad] = []

    var today: String { Repository.localDayKey(Date()) }

    // MARK: Loading

    func load(repo: Repository) async {
        guard let store = await repo.storeHandle() else { loaded = true; return }
        async let exercises = repo.nativeTrainingExercises()
        async let profile = AthleteModelPass.latest(store: store)
        let rows = (try? await store.studioPlans()) ?? []
        self.exercises = await exercises
        self.profile = await profile ?? AthleteProfile(computedFor: today)
        active = rows.first { $0.status == .active }?.plan
        drafts = rows.filter { $0.status == .draft }.compactMap(\.plan)
        // The cardio lane's own load, the unit `PlanSimulation` prices the plan in (never the day strain).
        history = await repo.cardioLaneDailyLoads()
        loaded = true
    }

    // MARK: Engine

    /// The three strategies for a request, solved off the main thread (the search is bounded but not instant).
    func solve(_ request: StudioRequest) async {
        solving = true
        defer { solving = false }
        let catalog = exercises
        candidates = await Task.detached(priority: .userInitiated) {
            PlanSolver.solve(request, catalog: catalog, now: Int(Date().timeIntervalSince1970))
        }.value
    }

    func context(for plan: StudioPlan, limits: PlanLimits) -> ValidationContext {
        ValidationContext(catalogue: exercises, limits: limits, spared: plan.setup.spare, equipment: plan.setup.equipment,
                          profile: profile, today: today)
    }

    /// Every plan, whoever wrote it, passes the one validator before it is shown or stored.
    func validated(_ plan: StudioPlan, limits: PlanLimits) -> (plan: StudioPlan, findings: [StudioFinding]) {
        PlanValidator.validate(plan, context: context(for: plan, limits: limits))
    }

    func audit(_ plan: StudioPlan, limits: PlanLimits) -> StudioAudit {
        PlanAudit.audit(plan, context: context(for: plan, limits: limits))
    }

    /// The plan run forward on the cardio lane from today, from the wearer's own load history.
    func simulate(_ plan: StudioPlan) {
        forecast = PlanSimulation.run(plan: plan, profile: profile, history: history, from: today)
    }

    // MARK: Storing

    @discardableResult
    func saveDraft(_ plan: StudioPlan, repo: Repository) async -> Bool {
        guard let store = await repo.storeHandle() else { return false }
        do {
            let saved = try await store.saveStudioPlan(plan, status: .draft)
            await load(repo: repo)
            return saved
        } catch {
            lastError = error.localizedDescription
            return false
        }
    }

    /// Stores the plan and takes it up: the plan before rests, followed programmes and the walking and running plans
    /// stand down (their settings keys are cleared here, the one thing the core cannot reach), the coming weeks are
    /// written and the Today and week readouts refresh.
    func activate(_ plan: StudioPlan, repo: Repository) async {
        guard let store = await repo.storeHandle() else { return }
        do {
            _ = try await store.saveStudioPlan(plan)
            let activation = try await StudioPlanSync.activate(store: store, planId: plan.id, today: today,
                                                               stored: { UserDefaults.standard.string(forKey: $0) })
            for key in activation?.ladderSettingKeysToClear ?? [] { UserDefaults.standard.removeObject(forKey: key) }
            await repo.refreshTrainingGuidance()
            await load(repo: repo)
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// Saves an edit to the plan being followed and writes its coming weeks again.
    func update(_ plan: StudioPlan, repo: Repository) async {
        guard let store = await repo.storeHandle() else { return }
        do {
            _ = try await store.saveStudioPlan(plan)
            try await StudioPlanSync.refresh(store: store, today: today)
            await repo.refreshTrainingGuidance()
            await load(repo: repo)
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// Puts the plan aside; done days stay.
    func rest(_ plan: StudioPlan, repo: Repository) async {
        guard let store = await repo.storeHandle() else { return }
        try? await StudioPlanSync.standDown(store: store, planId: plan.id, today: today)
        await repo.refreshTrainingGuidance()
        await load(repo: repo)
    }

    /// Archives a draft the wearer does not want.
    func discard(_ plan: StudioPlan, repo: Repository) async {
        guard let store = await repo.storeHandle() else { return }
        _ = try? await store.setStudioPlanStatus(id: plan.id, .archived, now: Int(Date().timeIntervalSince1970))
        await load(repo: repo)
    }

    // MARK: Readouts

    func exerciseName(_ id: String) -> String {
        exercises.first { $0.id == id }?.title ?? id
    }

    /// The plan's week that holds today, or nil before the start or after the end.
    func currentWeekIndex(of plan: StudioPlan) -> Int? {
        guard let days = StudioDay.days(from: plan.startDay, to: today), days >= 0 else { return nil }
        let index = days / 7
        return index < plan.totalWeeks ? index : nil
    }
}
#endif
