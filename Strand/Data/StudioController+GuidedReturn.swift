import Foundation
import StrandCore
import StrandTraining

// A guided session outlives its screen, for both phones: the running one is written down in the app's settings store and
// offered again after the app was closed. It comes back paused at its step for up to four hours, the time after which
// the strength logger calls a workout forgotten too; an older one can still be saved with its last minute as the end.
//
// Analysis migration required: no.

/// The guided session that is written down, with the plan it belongs to.
struct StudioGuidedWaiting: Codable, Equatable, Identifiable {
    var id = UUID()
    var run: StudioGuidedRun.Saved
    var planId: String?
    var week: Int?

    var restored: StudioGuidedRun { StudioGuidedRun(run) }

    /// It can go on: it still has steps, and the last of it is not too long ago.
    func canGoOn(now: Date) -> Bool {
        guard let last = run.lastActiveAt, !restored.player.isFinished else { return false }
        return now.timeIntervalSince(last) <= TimeInterval(ForgottenWorkout.afterSeconds)
    }
}

/// Where the running guided session is written down. One at a time, as only one can be on screen.
@MainActor
enum StudioGuidedKeep {
    static let key = "training.guidedRun"
    /// Every step change and pause is written at once, the seconds in between this often: that is what a closed app loses.
    static let everySeconds = 10

    /// The sessions on screen now. While there is one, nothing is offered.
    static var onScreen = 0

    private struct Mark: Equatable { var id: UUID; var current: Int; var paused: Bool; var finished: Bool; var seconds: Int }
    private static var written: Mark?

    static func note(_ id: UUID, _ run: StudioGuidedRun, planId: String?, week: Int?, defaults: UserDefaults = .standard) {
        guard run.startedAt != nil else { return }
        let player = run.player
        let mark = Mark(id: id, current: player.current, paused: player.paused, finished: player.isFinished,
                        seconds: player.totalSeconds)
        if let last = written, last.id == mark.id, last.current == mark.current, last.paused == mark.paused,
           last.finished == mark.finished, mark.seconds - last.seconds < everySeconds { return }
        let waiting = StudioGuidedWaiting(id: id, run: run.saved, planId: planId, week: week)
        guard let data = try? JSONEncoder().encode(waiting) else { return }
        defaults.set(data, forKey: key)
        written = mark
    }

    /// Clears the session with `id` and leaves one that started meanwhile alone.
    static func clear(_ id: UUID, defaults: UserDefaults = .standard) {
        guard written(defaults)?.id == id else { return }
        clear(defaults: defaults)
    }

    /// A session of another screen that still waits when the one with `id` begins, whatever is on screen.
    static func leftBehind(by id: UUID, defaults: UserDefaults = .standard) -> StudioGuidedWaiting? {
        guard let left = written(defaults), left.id != id, left.restored.worthSaving else { return nil }
        return left
    }

    private static func written(_ defaults: UserDefaults) -> StudioGuidedWaiting? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(StudioGuidedWaiting.self, from: $0) }
    }

    static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: key)
        written = nil
    }

    /// The session to offer, nil when none waits. Under a minute is no session and goes without a question.
    static func waiting(defaults: UserDefaults = .standard) -> StudioGuidedWaiting? {
        guard onScreen == 0, let data = defaults.data(forKey: key) else { return nil }
        guard let found = try? JSONDecoder().decode(StudioGuidedWaiting.self, from: data), found.restored.worthSaving else {
            clear(defaults: defaults)
            return nil
        }
        return found
    }
}

/// The words of both questions, on both phones.
enum StudioGuidedKeepText {
    static var endTitle: String { String(localized: "End this session?") }
    static var endBody: String { String(localized: "It is paused. Saving keeps the minutes you did.") }
    static var goOn: String { String(localized: "Keep going") }
    static var save: String { String(localized: "Save what was done") }
    static var discard: String { String(localized: "Discard") }

    static var waitingTitle: String { String(localized: "Unfinished session") }

    static func waitingBody(_ waiting: StudioGuidedWaiting, now: Date) -> String {
        let run = waiting.restored
        let title = StudioSessionText.title(run.session)
        let minutes = Int((Double(run.player.totalSeconds) / 60).rounded(.down))
        if waiting.canGoOn(now: now) {
            return String(localized: "\(title) stopped after \(minutes) min. It waits paused where you left it.")
        }
        return String(localized: "\(title) was left after \(minutes) min. Saving ends it at its last minute.")
    }
}

extension StudioController {
    /// The plan a guided session belongs to: the followed one, else the stored plan with that id.
    func plan(id: String, repo: any StudioRepository) async -> StudioPlan? {
        if let active, active.id == id { return active }
        guard let store = await repo.studioStore() else { return nil }
        let stored = (try? await store.studioPlans()) ?? []
        return stored.first { $0.id == id }?.plan
    }

    /// Records a waiting session as it was left, without asking how it was.
    func saveWaiting(_ waiting: StudioGuidedWaiting, repo: any StudioRepository) async {
        var run = waiting.restored
        run.endHere()
        var plan: StudioPlan?
        if let id = waiting.planId { plan = await self.plan(id: id, repo: repo) }
        await recordGuided(run.session, plan: plan, week: waiting.week, finish: run.finish(), repo: repo)
        StudioGuidedKeep.clear(waiting.id)
    }
}
