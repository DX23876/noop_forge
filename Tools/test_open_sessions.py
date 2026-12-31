#!/usr/bin/env python3
"""Every "today's plan" start and every "next session" asks what is still open. A page that read the plan alone went on
offering a routine after it was trained: five places on the iPhone and four on Android did (2026-12-31)."""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ANDROID = ROOT / "android/app/src/main/java/com/noop"


class OpenSessionTests(unittest.TestCase):
    def test_nothing_on_the_iphone_reads_todays_first_routine_from_the_plan_alone(self):
        found = []
        for folder in ("Strand", "StrandiOS"):
            for f in (ROOT / folder).rglob("*.swift"):
                for n, line in enumerate(f.read_text(encoding="utf-8").splitlines(), 1):
                    if re.search(r"(?<!open)[rR]outines\((?:in: \w+, )?on: (?:Date\(\)|now)\)", line) or "context.plan.routines(day:" in line:
                        if "WatchTrainingPackBuilder" not in f.name:  # sends planned and open ones side by side
                            found.append(f"{f.name}:{n}")
        self.assertEqual(found, [], "ask TrainingHubModel.openRoutines or openToday")

    def test_nothing_on_android_starts_from_the_plan_alone(self):
        found = [f"{f.name}:{n}" for f in ANDROID.rglob("*.kt") for n, line in enumerate(f.read_text(encoding="utf-8").splitlines(), 1)
                 if re.search(r"isToday \}\?\.routineIds|== day\.toString\(\) \}\?\.routineIds", line)]
        self.assertEqual(found, [], "ask openRoutineIds")

    def test_a_start_waits_for_the_sheet_and_not_for_a_fixed_time(self):
        text = (ROOT / "Strand/App/ActiveSessionController.swift").read_text(encoding="utf-8")
        self.assertNotIn("milliseconds(450)", text, "use SheetGone.wait(): a fixed pause lost the workout page on a busy phone")
        shell = (ROOT / "Strand/App/ActiveSessionPresentation.swift").read_text(encoding="utf-8")
        self.assertLess(shell.index("struct ActiveSessionScreen"), shell.index("$session.showsHealthBackgroundHint"),
                        "asked on the shell, this alert keeps the workout page from opening")


if __name__ == "__main__":
    unittest.main()
