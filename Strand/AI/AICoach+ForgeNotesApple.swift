import Foundation
import UserNotifications
import WhoopStore
import StrandCore

/// Apple's side of the proactive notes (`AICoach+ForgeNotes`): the daily letters written in the same call, the
/// notification of a note and the pass in the background. Android does these three through its own stores.
extension AICoachEngine {

    /// Write whichever note is due right now, at most one per call. Called when Today loads.
    @discardableResult
    func runForgeNotesIfDue(workouts: [WorkoutRow], now: Date = Date(), includeMorning: Bool = true) async -> Bool {
        await writeDueNote(
            workouts: workouts, now: now, includeMorning: includeMorning,
            firstUseRead: UserDefaults.standard.bool(forKey: CoachFirstUse.acknowledgedKey),
            eveningStart: ForgeToday.eveningStart(now: now, bedtime: ForgeToday.plannedBedtime(now: now)),
            letter: { await self.writeDueLetter(now: now) },
            announce: { self.announceLatestNote(now: now, afterWorkoutStart: $0) })
    }

    /// The daily letters (2026-12-12): the morning once the night is scored, the evening at wind-down, each announced
    /// with its first sentence.
    private func writeDueLetter(now: Date) async -> Bool {
        if let draft = await dailyLetterIfDue(now: now, eveningStart: ForgeToday.eveningLetterStart(now: now),
                                              quiet: ForgeCoachNotes.isQuiet(now),
                                              previous: UpdateStore.shared.messageInbox.recentDailyLetters()) {
            // The letter always lands on the page; its notification asks the conversation ledger first, so a morning
            // the app already spoke inside (the morning talk) gets no push (plan "lebendig").
            let pushes = await AppMessageNotifier.letterMayPush(draft, store: await repo.storeHandle(), now: now)
            AppMessageNotifier.raiseLetter(draft, now: now, push: pushes)
            return true
        }
        return false
    }

    /// Whether the note after a workout tells the wearer about `row` (`noteSpeaks`), as this app stands.
    func speaksAfterWorkout(_ row: WorkoutRow, now: Date = Date()) -> Bool {
        guard ForgeDesignPrefs.isEnabled() else { return false }
        return noteSpeaks(afterWorkout: row, firstUseRead: UserDefaults.standard.bool(forKey: CoachFirstUse.acknowledgedKey),
                          mayNotify: VoiceGate.mayPlan(.coachNote, at: now), now: now)
    }

    /// After new strap data lands with the app in the background: the note after a workout, the evening recap and
    /// the daily letters, but only where they would be announced. A note nobody is told about can wait for Today to
    /// open, and the morning note is never announced, so it is never written here; the morning letter is.
    func runForgeNotesInBackground(now: Date = Date()) async {
        guard ForgeDesignPrefs.isEnabled() else { return }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        guard settings.authorizationStatus == .authorized else { return }
        let workouts = await repo.workoutRows(days: 2, reconcileHrCap: 0)
        _ = await runForgeNotesIfDue(workouts: workouts, now: now, includeMorning: false)
    }

    /// The note just written, as a local notification with its headline. No extra model call: the text
    /// is the transcript's. Only when notifications are already allowed and outside quiet hours.
    /// `afterWorkoutStart`: the session a note after a workout is about. Its note then speaks in that session's
    /// after-workout moment, which the rating question asks in too, so one of the two goes out, not both.
    private func announceLatestNote(now: Date, afterWorkoutStart: Int? = nil) {
        guard !ForgeCoachNotes.isQuiet(now), let message = latestNote else { return }
        let words = Self.noteAnnouncement(message, afterWorkoutStart: afterWorkoutStart)
        // The note asks the conversation ledger like every other voice (decision 3, 2026-12-17): the dial, a pause
        // and the moment's one voice decide whether it goes out.
        Task { @MainActor in
            guard await VoiceGate.ask(.coachNote, id: words.id, momentKey: afterWorkoutStart.map(String.init),
                                      moment: afterWorkoutStart == nil ? nil : .afterWorkout, at: now) else { return }
            let center = UNUserNotificationCenter.current()
            guard await center.notificationSettings().authorizationStatus == .authorized else { return }
            let content = UNMutableNotificationContent()
            content.title = words.title
            content.body = words.body
            VoiceGate.dress(content, .coachNote, id: words.id)
            NotificationQueue.add(UNNotificationRequest(identifier: "forge-coach-note-\(message.id.uuidString)",
                                                        content: content, trigger: nil))
        }
    }
}
