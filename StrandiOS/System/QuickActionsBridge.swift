#if os(iOS)
import Foundation
import StrandCore
import WidgetKit

/// The app's half of the everyday controls and spoken actions: stores what a control asks for with the functions the
/// app's own pages use, and keeps what the controls show in the App Group.
@MainActor
enum QuickActionsBridge {
    /// Called once at launch, before iOS may run a control's intent in a process it started for it.
    static func install(repo: Repository) {
        QuickControlActions.logWater = { await QuickLogWidgetBridge.tapWater() }
        QuickControlActions.markMoment = { [weak repo] in
            guard let repo else { return }
            await MarkedMomentsModel.shared.markNow(at: Date(), repo: repo)
        }
        QuickControlActions.setFast = { [weak repo] on in
            guard let repo else { return }
            _ = await ForgeFastingModel.shared.turn(on: on, repo: repo)
        }
        lastSportChanged()
    }

    /// The fasting page read the store: the control follows.
    static func fastChanged(runs: Bool) {
        if QuickControlState.setFastRuns(runs) { reload(QuickControlState.fastKind) }
    }

    /// The last activity names the control and is offered to Siri by name. Asked for when the app leaves the front.
    static func lastSportChanged() {
        let name = QuickWorkoutStart.lastSport(recent: RecentSportsPrefs.recent())
        let shown = name.flatMap { WorkoutCatalog.sport(named: $0)?.displayName }
        guard QuickControlState.setLastSport(shown) else { return }
        reload(QuickControlState.workoutKind)
        NOOPShortcuts.updateAppShortcutParameters()
    }

    static func reload(_ kind: String) {
        if #available(iOS 18.0, *) { ControlCenter.shared.reloadControls(ofKind: kind) }
    }
}

extension QuickActionRequest {
    /// The waiting request, taken out of the inbox; nil when there is none this app knows.
    static func takeWaiting() -> QuickActionRequest? {
        guard let waiting = QuickActionInbox.take(), let page = Page(rawValue: waiting.page) else { return nil }
        return QuickActionRequest(page: page, sport: waiting.sport, at: waiting.at)
    }
}
#endif
