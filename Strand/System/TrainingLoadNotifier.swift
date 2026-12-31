import Foundation
@preconcurrency import UserNotifications
import StrandAnalytics

// MARK: - Training load alert (P6)
//
// Opt-in, default OFF. Posts once when training becomes more than the wearer copes with (`StrainReading.holdsBack`, the
// sentence at the top of Training Load) and not again until that is over. Training a lot is no reason on its own.
enum TrainingLoadNotifier {
    static let activeKey = "behavior.trainingLoadAlert.strain.active"

    /// Runs the rule for a freshly read guidance. The episode is tracked even while the alert is off, so turning it on
    /// during a hard stretch does not post for one already under way.
    static func onScale(_ scale: TrainingLoadScale, enabled: Bool) {
        let defaults = UserDefaults.standard
        let decision = TrainingLoadAlert.decide(enabled: enabled, tooMuch: scale.strain.holdsBack, episodeOpen: defaults.bool(forKey: activeKey))
        guard decision.notify, let body = TrainingLoadScaleText.strain(scale.strain.message) else {
            defaults.set(decision.episodeOpen, forKey: activeKey)
            return
        }
        // The night and the mode decide when (`TrainingNotificationPolicy`), the ledger whether (`VoiceGate`). An alert
        // that went out, or that the mode ruled out, opens the episode; one the sleep window, the wind-down or the quiet
        // hours held back leaves it closed, so the next read asks again (`Decision.settles`).
        let id = "training-load-strain-\(Repository.localDayKey(Date()))"
        let gate = TrainingNotificationGate.decide(.trainingLoad, id: id)
        guard gate.settles else { return }
        defaults.set(decision.episodeOpen, forKey: activeKey)
        guard gate.sends else { return }
        let requestId = "training-load-strain"
        Task { @MainActor in
            // The dial and the day's one budget across every voice (decision 3).
            guard await VoiceGate.ask(.trainingLoad, id: id) else { return }
            let center = UNUserNotificationCenter.current()
            center.getNotificationSettings { settings in
                guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
                else { return }
                TrainingNotificationGate.recordSent(.trainingLoad, id: id)
                let content = UNMutableNotificationContent()
                content.title = String(localized: "Training load")
                content.body = body
                content.userInfo = [TrainingNotificationGate.userInfoKey: id]
                VoiceGate.dress(content, .trainingLoad)
                NotificationQueue.add(UNNotificationRequest(identifier: requestId, content: content, trigger: nil))
            }
        }
    }
}
