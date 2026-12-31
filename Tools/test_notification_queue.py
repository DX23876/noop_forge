"""A reminder may not wait for the notification centre on the main thread (seen 2026-12-25: the app stood still at launch).

`Strand/System/NotificationQueue.swift` is the way in. The files below talk to the centre themselves because the call
already runs off the main thread, on a queue of its own, or before the app opens anything.
"""
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
CALL = re.compile(r"\.(removePendingNotificationRequests|removeDeliveredNotifications|"
                  r"removeAllPendingNotificationRequests|removeAllDeliveredNotifications)\b")
ALLOWED = {
    "Strand/System/NotificationQueue.swift": "the queue itself",
    "Strand/System/NoticeDesk.swift": "works on that queue",
    "Strand/Data/FullErase.swift": "runs before the app opens anything, on purpose",
}
# iOS keeps 64 planned notifications for the whole app and drops the rest silently, so one place plans them all.
ONLY_PLANNER = "Strand/System/NoticeDesk.swift"
PLAN = ROOT / "Packages/StrandCore/Sources/StrandCore/Conversation/NoticePlan.swift"
FOLDERS = ("Strand", "StrandiOS", "StrandiOSShared", "StrandiOSWidgets", "NOOPWatch")
CENTRE = r"UNUserNotificationCenter\s*\.\s*current\(\)"
# Every file that plans or posts one, with an identifier (or its beginning) it uses. One that is not in
# `NoticePlan.known` is a suggestion of the app: moved out of the quiet hours and the first to wait for a place.
POSTERS = {
    "Strand/AI/AICoach+ForgeNotesApple.swift": {"forge-coach-note-": None},
    "Strand/AI/GoalEventNotifier.swift": {"goal-snoozed-": "snooze"},
    "Strand/AI/GoalMaintenance.swift": {"goals.notify.": "moment"},
    "Strand/AI/PlanReminder.swift": {"plan-reminder-": "training"},
    "Strand/App/AppModel.swift": {"smart-alarm-wake": "alarm", "stress-check-in": "moment", "inactivity-nudge": "moment"},
    "Strand/Screens/SessionRPECard.swift": {"session-rpe-reminder-": "moment"},
    "Strand/Screens/TrainingRestNotification.swift": {"training-rest-": "timer"},
    "Strand/System/ActivitySuggestionNotifier.swift": {"noop.activity.suggestion": None},
    "Strand/System/AppMessageNotifier.swift": {"battery-critical": "urgent", "battery-bedtime": "urgent",
                                               "night-missing": "urgent", "illness": "urgent", "strap-locked": "urgent"},
    "Strand/System/BodyMeasurementReminder.swift": {"body-measurement-weekly": "weight", "body-weigh-in-daily": "weight"},
    "Strand/System/CoachBriefScheduler.swift": {"coach-brief-": None},
    "Strand/System/CoachCheckIn.swift": {"coach-checkin": "coachCheckIn", "coach-checkin-snoozed": "snooze"},
    "Strand/System/DayPlanReminder.swift": {"dayplan-": "dayPlan"},
    "Strand/System/FertileReminder.swift": {"cycle-fertile-": "cycle"},
    "Strand/System/JournalReminder.swift": {"journal-daily": "journal"},
    "Strand/System/MedicationReminder.swift": {"medication-": "medication"},
    "Strand/System/MorningAdviceNotifier.swift": {"noop.morningAdvice": None},
    "Strand/System/ProjectReportWatcher.swift": {"project.report": None},
    "Strand/System/ReportSummaryNotifier.swift": {"noop.morningReport": None, "noop.workoutSummary": None},
    "Strand/System/StrainTargetNotifier.swift": {"strain-target": None},
    "Strand/System/SyncReminder.swift": {"noop.syncReminder": None},
    "Strand/System/TrainingLoadNotifier.swift": {"training-load-strain": None},
    "Strand/System/WindDownNudge.swift": {"wind-down-nudge": "bedtime"},
    "Strand/System/WorkoutWarningNotifier.swift": {"noop-live-workout-warning": "timer"},
    "StrandiOS/Forge/Food/FoodReminders.swift": {"food-morning": "food", "food-evening": "food"},
    "StrandiOS/Forge/ForgeJetLag.swift": {"jetLag.push.": None},
    "StrandiOS/Forge/Studio/StudioReminderScheduler.swift": {"studio-remind:": "training"},
}


def sources():
    for folder in FOLDERS:
        for path in sorted((ROOT / folder).rglob("*.swift")):
            code = "\n".join(l for l in path.read_text(encoding="utf-8").splitlines()
                             if not l.lstrip().startswith("//"))
            yield path.relative_to(ROOT).as_posix(), code


def adds_itself(code):
    """Whether `code` calls the centre's own `add`, on `current()` or on a name that holds it."""
    names = re.findall(r"\b(\w+)\s*(?::\s*UNUserNotificationCenter\s*)?=\s*" + CENTRE, code)
    names += re.findall(r"\b(\w+)\s*:\s*UNUserNotificationCenter\b", code)
    holders = [CENTRE] + [r"\b" + re.escape(name) for name in set(names)]
    return any(re.search(h + r"\s*[?!]?\s*\.\s*add\s*\(", code) for h in holders)


class NotificationQueueTests(unittest.TestCase):
    def test_removals_go_through_the_queue(self):
        users = set()
        for name, code in sources():
            if CALL.search(code):
                users.add(name)
        self.assertEqual(users - set(ALLOWED), set(),
                         "call NotificationQueue instead, or say in ALLOWED why the main thread cannot wait there")
        self.assertEqual(set(ALLOWED) - users, set(), "no longer calls the centre itself: drop it from ALLOWED")

    def test_only_the_desk_gives_the_phone_a_notification(self):
        found = {name for name, code in sources() if adds_itself(code)}
        self.assertEqual(found, {ONLY_PLANNER}, "hand it to NotificationQueue.add: past 64 iOS drops reminders silently")

    def test_the_search_sees_each_way_to_call_it(self):
        for code in ("UNUserNotificationCenter.current().add(request)",
                     "try? await UNUserNotificationCenter.current()\n    .add(request)",
                     "let centre = UNUserNotificationCenter.current()\ncentre.add(request)",
                     "func post(on c: UNUserNotificationCenter) { c.add(request) }"):
            self.assertTrue(adds_itself(code), code)
        self.assertFalse(adds_itself("NotificationQueue.add(request)\nids.add(1)"))

    def test_every_poster_has_its_kind_in_the_plan(self):
        posters = {name for name, code in sources()
                   if re.search(r"NotificationQueue\s*\.\s*add(BeforeReturning)?\s*\(", code)}
        self.assertEqual(posters, set(POSTERS), "name the file and its identifiers here and in NoticePlan.known")
        known = re.findall(r'\("([^"]+)", \.(\w+)\)', PLAN.read_text(encoding="utf-8"))
        for name, ids in POSTERS.items():
            for id_, kind in ids.items():
                first = next((k for prefix, k in known if id_.startswith(prefix)), None)
                self.assertEqual(first, kind, f"{id_} of {name}")

if __name__ == "__main__":
    unittest.main()
