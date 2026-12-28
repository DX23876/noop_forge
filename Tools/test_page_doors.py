"""Every page of both apps can be reached from the start screen, and the same ones on both phones.

Reported 2026-12-28 for 13.2.0 on Android: with every plan resting, neither a new routine nor a saved one could be
opened. The pages were all there; a redesign had taken their last link away. `Tools/page_doors.py` walks the links; here it
runs on the tree as it is, and on copies with a link cut, to prove that it notices.
"""
import re
import unittest
from functools import lru_cache

import page_doors

TRAINING = "ui/forge/ForgeTraining.kt"


def kotlin(rel: str) -> str:
    return (page_doors.ROOT / page_doors.KOTLIN / rel).read_text(encoding="utf-8")


@lru_cache(maxsize=None)
def phones() -> tuple[page_doors.App, page_doors.App]:
    """Both apps as they are in the tree."""
    return page_doors.android(), page_doors.iphone()


def swift(rel: str) -> str:
    return (page_doors.ROOT / rel).read_text(encoding="utf-8")


class PageDoors(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.phones = phones()

    def test_every_page_has_a_way_in(self):
        for app in self.phones:
            with self.subTest(app.name):
                self.assertEqual(app.unexplained(), [], "no way leads here any more: link it, or remove the page")

    def test_the_known_exceptions_are_still_needed(self):
        for app in self.phones:
            with self.subTest(app.name):
                self.assertEqual(app.explained_in_vain(), [])

    def test_both_phones_reach_the_same_pages(self):
        self.assertEqual(page_doors.differences(*self.phones), [])

    def test_the_walk_sees_the_whole_app(self):
        for app in self.phones:
            with self.subTest(app.name):
                self.assertGreater(len(app.screens) + sum(map(len, app.pages.values())), 400)
                self.assertGreater(len(app.reached()), 2000)

    def test_a_new_page_list_is_walked_too(self):
        """A list of pages the walk does not know would hide its pages from every check above."""
        listed = re.compile(r"\bsealed interface (\w*(?:Page|Route|Dest|Destination|Sub|Sheet))\b")
        found = {n for f in (page_doors.ROOT / page_doors.KOTLIN / "ui").rglob("*.kt") for n in listed.findall(f.read_text("utf-8"))}
        # The stacks that carry a page of another list, and the exercise cards' own destinations.
        self.assertEqual(sorted(found - set(page_doors.ANDROID_PAGES) - {"MoreRoute", "Route", "HostedDestination"}), [])
        hosted = re.compile(r"navigationDestination\(for: (\w+)\.self\)")
        found = {n for top in ("Strand", "StrandiOS") for f in (page_doors.ROOT / top).rglob("*.swift")
                 for n in hosted.findall(page_doors.bare(f.read_text("utf-8")))}
        self.assertEqual(sorted(found - set(page_doors.IPHONE_PAGES) - {"DemoCaptureRoute", "Route"}), [])


class CutLinks(unittest.TestCase):
    """Each cuts one link in a copy of the source and expects the page behind it to be named."""

    def android_without(self, rel: str, link: str) -> list[str]:
        source = kotlin(rel)
        self.assertIn(link, source, "the test cuts a link that is no longer written this way")
        return page_doors.android(override={rel: source.replace(link, "")}).unexplained()

    def test_the_reported_fault(self):
        self.assertIn("TrainingPage.Plans", self.android_without(TRAINING, "onOpen(TrainingPage.Plans)"))

    def test_a_page_behind_a_lost_page_is_lost_too(self):
        source = kotlin(TRAINING)
        cut = re.sub(r"\bTrainingPage\.PlanLibrary\b(?! ->)", "null", source)
        self.assertNotEqual(cut, source)
        lost = page_doors.android(override={TRAINING: cut}).unexplained()
        self.assertIn("TrainingPage.PlanLibrary", lost)
        self.assertIn("TrainingPage.Plans", lost)

    def test_a_row_taken_from_the_shared_list(self):
        self.assertIn("MoreDest.History", self._without_row("history", page_doors.android))
        self.assertIn("ForgeRoute.history", self._without_row("history", page_doors.iphone))

    def _without_row(self, page: str, walk) -> list[str]:
        whole = page_doors.shared_lists
        page_doors.shared_lists = lambda root=page_doors.ROOT: {t: [r for r in rows if r != page] for t, rows in whole(root).items()}
        try:
            return walk().unexplained()
        finally:
            page_doors.shared_lists = whole

    def test_a_page_lost_on_one_phone_only(self):
        whole = page_doors.shared_lists
        without = lambda root=page_doors.ROOT: {t: [r for r in rows if r != "history"] for t, rows in whole(root).items()}
        page_doors.shared_lists = without
        try:
            android = page_doors.android()
        finally:
            page_doors.shared_lists = whole
        self.assertEqual(page_doors.differences(android, phones()[1]),
                         ["history: Android only by search, iPhone has a way in"])

    def test_a_page_behind_a_switch_nothing_turns_on(self):
        rel = "ui/forge/ForgeSleep.kt"
        source = kotlin(rel)
        self.assertIn("MoreDest.JetLag -> jetLag = true", source)
        app = page_doors.android(override={rel: source.replace("MoreDest.JetLag -> jetLag = true", "")})
        self.assertNotIn("ForgeSleepScreen#jetLag", app.reached())
        self.assertIn("ForgeSleepScreen#jetLag", phones()[0].reached())

    def test_an_iphone_settings_page(self):
        rel = "Strand/Screens/SettingsView+Training.swift"
        source = swift(rel)
        self.assertIn("route: .equipment", source)
        app = page_doors.iphone(override={rel: source.replace("route: .equipment", "route: .exerciseMedia")})
        self.assertIn("SettingsSubpage.equipment", app.unexplained())


class DayPageEntries(unittest.TestCase):
    """An entry of the day page opens the same kinds of page on both phones (a weigh-in opened its page on one only)."""

    #: Android's sheet names these itself: a marked moment is edited in place, the rest have no page of their own.
    WITHOUT_PAGE = {"caffeine", "fast", "moment", "bedtime"}

    def test_the_same_entries_open_a_page(self):
        page = swift("StrandiOS/Forge/ForgeTodayDayPage.swift")
        route = page[page.index("private func route("):]
        route = route[:route.index("// MARK:")]
        ios = {kind for case, answer in re.findall(r"case ([^:]+): return (.+)", route) if answer.strip() != "nil"
               for kind in re.findall(r"\.(\w+)", case)}
        source = kotlin("ui/forge/ForgeDayPage.kt")
        block = source[source.index("val page: (() -> Unit)? = when (entry.kind)"):]
        block = block[:block.index("else -> null")]
        android = {kind for case in re.findall(r"^\s*((?:\"\w+\",? ?)+)->", block, re.M) for kind in re.findall(r"\w+", case)}
        kinds = set(re.search(r"case (night[^\n]+)", swift("Strand/Forge/DayPage.swift")).group(1).split(", "))
        self.assertEqual(ios, android)
        self.assertEqual(ios, kinds - self.WITHOUT_PAGE)


if __name__ == "__main__":
    unittest.main()
