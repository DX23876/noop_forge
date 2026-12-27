"""One way past what covers the tabs (review of round A, 2026-12-26).

A page opened by a notification, a widget, the search or the coach used to open behind a sheet that was still up, because
every caller closed the sheets it happened to know. Each shell now closes them in one place; this checks that every cover
is known there and that nobody clears one by hand again."""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SHELL = (ROOT / "StrandiOS/App/RootTabView.swift").read_text(encoding="utf-8")
FORGE = ROOT / "android/app/src/main/java/com/noop/ui/forge"


def swift_function(source: str, name: str) -> str:
    start = re.search(rf"(?:func|var) {name}\b", source).start()
    end = source.index("\n    }\n", start)
    return source[start:end]


class IPhoneCovers(unittest.TestCase):
    # The sheets and covers this shell presents itself, by the state behind each. The coach's live session is left
    # alone on purpose: a tapped page must not end what is being recorded.
    def covers(self) -> set[str]:
        body = SHELL[SHELL.index("struct RootTabView"):SHELL.index("private func quickActionDestination")]
        found = set(re.findall(r"(?:\.sheet|\.fullScreenCover|\.coachCover)\((?:isPresented|item): \$(\w+(?:\.\w+)?)", body))
        self.assertGreaterEqual(len(found), 7, "no sheets found: this test reads the shell wrongly now")
        return {"showAllFeatures" if name == "router.profileSheetOpen" else name for name in found}

    def test_every_cover_is_closed_in_the_one_place(self):
        for function in ("coversOpen", "afterClosingCovers"):
            body = swift_function(SHELL, function)
            missing = {name for name in self.covers() if name not in body}
            self.assertEqual(missing, set(), f"{function} does not know {missing}")

    def test_a_running_workout_is_folded_away_and_not_reopened(self):
        self.assertIn("session.minimize()", swift_function(SHELL, "afterClosingCovers"))
        self.assertIn("case .activeWorkout where session.isPresented", swift_function(SHELL, "open"))

    def test_a_large_chart_goes_too(self):
        # It is a cover of its page and holds the phone across, so the search for the shell's own covers cannot find it.
        self.assertIn("ChartOrientation.hasOpenChart", swift_function(SHELL, "coversOpen"))
        self.assertIn("ChartOrientation.leaveOpenChart()", swift_function(SHELL, "afterClosingCovers"))

    def test_nothing_waits_for_a_sheet_by_itself(self):
        self.assertNotIn("0.45", SHELL, "use afterClosingCovers instead of closing one sheet and waiting")


class AndroidCovers(unittest.TestCase):
    """`ForgeCoversTest` checks that `ForgeCovers.close` closes everything; this, that the shell keeps no page beside it."""

    def test_the_shell_keeps_its_pages_in_forge_covers(self):
        for name in ("ForgeRoot.kt", "ForgeLogHost.kt", "ForgeWidgetPage.kt"):
            source = (FORGE / name).read_text(encoding="utf-8")
            self.assertIn("covers", source)
            self.assertNotIn("rememberMoreNavigator()", source, name)
            self.assertNotRegex(source, r"rememberSaveable\s*\{", name)

    def test_a_large_chart_goes_too(self):
        covers = (FORGE / "ForgeCovers.kt").read_text(encoding="utf-8")
        self.assertIn("LargeChartHolder.closeShown()", covers[covers.index("fun close()"):covers.index("internal fun state()")])

    def test_every_way_in_closes_what_is_open(self):
        root = (FORGE / "ForgeRoot.kt").read_text(encoding="utf-8")
        # The wind-down shortcut, the journal and breathing notifications, a help topic, a notification, a tab asked for,
        # the coach while it has a tab of its own.
        self.assertEqual(root.count("covers.close()"), 6)


if __name__ == "__main__":
    unittest.main()
