#if os(iOS)
import SwiftUI
import StrandCore
import StrandTraining

// The guided session the app was closed on, offered when the app comes to the front with nothing over the tabs: go on
// paused at its step, save what was done, or drop it. Android asks the same from its shell (`ForgeUnfinishedHost`).
//
// Analysis migration required: no.

private struct StudioGuidedReturn: ViewModifier {
    /// A sheet of the shell is up; the question cannot present over it.
    let covered: Bool
    @EnvironmentObject private var session: ActiveSessionController
    @EnvironmentObject private var appModel: AppModel
    @EnvironmentObject private var repo: Repository
    @Environment(\.scenePhase) private var phase
    @StateObject private var studio = StudioController()
    @State private var asked: StudioGuidedWaiting?
    @State private var resumed: StudioGuidedWaiting?

    /// One question at a time: a workout that is open or still asked about comes first.
    private var free: Bool {
        phase == .active && !covered && !session.isPresented && session.staleDraft == nil && session.pendingStart == nil
    }

    func body(content: Content) -> some View {
        content
            .task(id: free) {
                guard free else { return }
                try? await Task.sleep(for: .milliseconds(800))
                guard !Task.isCancelled, resumed == nil, asked == nil else { return }
                asked = StudioGuidedKeep.waiting()
            }
            .alert(StudioGuidedKeepText.waitingTitle, isPresented: Binding(get: { asked != nil }, set: { if !$0 { asked = nil } }),
                   presenting: asked) { waiting in
                if waiting.canGoOn(now: Date()) {
                    Button(StudioGuidedKeepText.goOn) { resume(waiting) }
                }
                Button(StudioGuidedKeepText.save) { Task { await studio.load(repo: repo); await studio.saveWaiting(waiting, repo: repo) } }
                Button(StudioGuidedKeepText.discard, role: .destructive) { StudioGuidedKeep.clear() }
            } message: { waiting in Text(StudioGuidedKeepText.waitingBody(waiting, now: Date())) }
            .fullScreenCover(item: $resumed) { waiting in
                StudioGuidedSessionView(resuming: waiting, heartRate: { appModel.bpm },
                                        recap: { player in await recap(waiting, player) },
                                        onFinish: { finish in Task { await record(waiting, finish) } },
                                        exerciseName: studio.exerciseName)
            }
    }

    private func resume(_ waiting: StudioGuidedWaiting) {
        Task {
            await studio.load(repo: repo)
            resumed = waiting
        }
    }

    private func recap(_ waiting: StudioGuidedWaiting, _ player: GuidedPlayer) async -> StudioSessionRecap? {
        guard let id = waiting.planId, let plan = await studio.plan(id: id, repo: repo) else { return nil }
        return await studio.recap(waiting.run.session, plan: plan, week: waiting.week, player: player, repo: repo)
    }

    private func record(_ waiting: StudioGuidedWaiting, _ finish: StudioGuidedFinish) async {
        var plan: StudioPlan?
        if let id = waiting.planId { plan = await studio.plan(id: id, repo: repo) }
        await studio.recordGuided(waiting.run.session, plan: plan, week: waiting.week, finish: finish, repo: repo)
    }
}

extension View {
    /// Applied once to the app's shell.
    func guidedSessionReturn(covered: Bool) -> some View { modifier(StudioGuidedReturn(covered: covered)) }
}
#endif
