#!/usr/bin/env python3
"""No new `confirmationDialog` on a whole page.

On iOS 26 and later a `confirmationDialog` shows as a bubble at the view it is attached to. Attached to a page, a list or
the end of a long modifier chain it appears in the middle of the screen or in a corner, away from the button that was
tapped. 69 of them did (2026-12-31). So:

- a plain yes or no is an `.alert`,
- a question with several answers is a `choiceSheet` (`Strand/Screens/ChoiceSheet.swift`),
- a `confirmationDialog` is allowed where it hangs on the control that opens it, and is then listed here.

The rules in full: docs/fork/decisions.md, "Which presentation is for what". The watch app is not read: watchOS shows the
dialog over the whole screen. This test cannot see WHERE a dialog hangs; it only makes a new one stop and be looked at.

    python3 Tools/test_page_dialogs.py
"""

from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

# File and the start of the dialog's title. Each hangs on the button or row that opens it, read on 2026-12-31.
ON_THEIR_CONTROL = {
    ("Strand/Screens/WorkoutsView+Sessions.swift", 'String(localized: "Delete'),
    ("Strand/Screens/CoachSettingsView+Access.swift", '"Sign out of ChatGPT?"'),
    ("Strand/Screens/CoachSettingsView+Access.swift", '"Forget your saved'),
    ("Strand/Screens/CoachSettingsView+Access.swift", '"Forget every provider'),
    ("Strand/Screens/CoachSettingsView+Routines.swift", '"Forget everything the coach'),
    ("Strand/Screens/WorkoutDetailView.swift", '"Export route"'),
    ("Strand/Screens/WorkoutDetailView.swift", '"Export workout"'),
    ("Strand/Screens/TrainingLoadView.swift", '"Recalculate cardio history"'),
    ("Strand/Screens/StrengthView.swift", 'Text("How recovered does'),
    ("Strand/Screens/LiveWorkoutFollowCard.swift", '"Back to the start"'),
    ("StrandiOS/Forge/Sober/SoberSheets.swift", '"Remove this entry?"'),
    ("StrandiOS/Forge/Ways/PlanRoutePage.swift", '"Cut the route in two here"'),
    ("StrandiOS/Forge/Ways/PlannedWayPage.swift", '"Export as a GPX file"'),
    ("StrandiOS/Forge/Ways/PlannedWayPage.swift", '"Delete this route?"'),
    ("StrandiOS/Forge/Strength/StrengthTestWeekPage.swift", "state.end"),
}

# Still on the page and wrong. This list may only shrink.
TO_REPAIR = {
    ("StrandiOS/Forge/ForgeTrainingFlagship.swift", "TrainingFlagshipText.endPlanQuestion"),
}

DIALOG = re.compile(r"\.confirmationDialog\(\s*")


def dialogs(root: Path = ROOT) -> list[tuple[str, int, str]]:
    found = []
    for folder in ("Strand", "StrandiOS"):
        for path in sorted((root / folder).rglob("*.swift")):
            text = path.read_text(encoding="utf-8")
            # Comments keep their length, so the line numbers stay right.
            text = re.sub(r"(?m)^\s*//.*$", lambda m: " " * len(m[0]), text)
            for match in DIALOG.finditer(text):
                found.append((path.relative_to(root).as_posix(), text.count("\n", 0, match.start()) + 1,
                              text[match.end():match.end() + 80]))
    return found


def unlisted(found: list[tuple[str, int, str]], allowed: set[tuple[str, str]]) -> tuple[list[str], set[tuple[str, str]]]:
    """The dialogs no entry covers, and the entries that cover none. One entry covers one dialog."""
    left, loose = set(allowed), []
    for file, line, title in found:
        entry = next((e for e in left if e[0] == file and title.startswith(e[1])), None)
        if entry:
            left.remove(entry)
        else:
            loose.append(f"{file}:{line} {title.splitlines()[0]}")
    return loose, left


class PageDialogTests(unittest.TestCase):
    def test_no_new_confirmation_dialog(self) -> None:
        loose, stale = unlisted(dialogs(), ON_THEIR_CONTROL | TO_REPAIR)
        self.assertEqual(loose, [], "a confirmationDialog appears as a bubble at the view it is attached to. Make a yes "
                         "or no an .alert and a choice a choiceSheet; if it hangs on its own button, list it in "
                         "ON_THEIR_CONTROL in Tools/test_page_dialogs.py")
        self.assertEqual(stale, set(), "these dialogs are gone or renamed: take them off the list in "
                         "Tools/test_page_dialogs.py")

    def test_the_check_sees_a_new_and_a_missing_one(self) -> None:
        allowed = {("A.swift", '"Delete'), ("B.swift", '"Gone')}
        loose, stale = unlisted([("A.swift", 3, '"Delete this?", isPresented'), ("A.swift", 9, '"Delete that?"')], allowed)
        self.assertEqual(loose, ['A.swift:9 "Delete that?"'])
        self.assertEqual(stale, {("B.swift", '"Gone')})


if __name__ == "__main__":
    unittest.main()
