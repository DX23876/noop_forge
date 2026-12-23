"""The "All in <tab>" lists hold the same pages on both phones, and the search finds every one of them.

The iPhone's lists are `ForgeAllIn` (StrandiOS/Forge/ForgeNavigation.swift); its search adds them by itself
(`ForgeSearchView.screens`). Android draws its lists in the tabs, and its search reads `MoreDest`. On 2026-12-23 seven
rows were missing from Android's lists and seven pages were found by neither search ("Weekly report" among them), because
each list was kept by hand. The rows are compared by their subtitle, which both phones take from one catalogue key.
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FORGE = ROOT / "android/app/src/main/java/com/noop/ui/forge"
TABS = {"today": "ForgeToday.kt", "training": "ForgeTraining.kt", "nutrition": "ForgeFood.kt",
        "sleep": "ForgeSleep.kt", "health": "ForgeHealthTab.kt"}


def ios_rows() -> dict[str, list[tuple[str, bool]]]:
    """Each tab's rows: the subtitle, and whether the row is an action rather than a page."""
    text = (ROOT / "StrandiOS/Forge/ForgeNavigation.swift").read_text(encoding="utf-8")
    text = text[text.index("enum ForgeAllIn {"):text.index("struct ForgeHealthAllIn")]
    parts = re.split(r"static func (\w+)\(", text)[1:]
    return {tab: [(m[0], m[1] == "action") for m in
                  re.findall(r'subtitle: String\(localized: "([^"]+)"\),.*?target: \.(\w+)', body, re.S)]
            for tab, body in zip(parts[::2], parts[1::2])}


def android_rows(name: str) -> list[tuple[str, str]]:
    """The rows of a tab's file: the `MoreDest` a row stands for ("" for an action), and its subtitle."""
    text = (FORGE / name).read_text(encoding="utf-8")
    pages = re.findall(r'MoreDest\.(\w+)\.allIn\([\w.]+, "([^"]+)"', text)
    return pages + [("", s) for s in re.findall(r'subtitle = "([^"]+)"', text)]


class AllInLists(unittest.TestCase):
    def test_both_phones_list_the_same_rows(self):
        ios = ios_rows()
        self.assertEqual(set(ios), set(TABS))
        self.assertGreater(sum(map(len, ios.values())), 35, "the iPhone's lists were not read")
        for tab, name in TABS.items():
            self.assertEqual(sorted(s for s, _ in ios[tab]), sorted(s for _, s in android_rows(name)), tab)

    def test_every_page_in_androids_lists_is_a_search_destination(self):
        # "All metrics" is a page too; it opens Explore, which the search knows under its own row.
        pages = {s for rows in ios_rows().values() for s, action in rows if not action} - {"Every measure and its history"}
        for name in TABS.values():
            for dest, subtitle in android_rows(name):
                if subtitle in pages:
                    self.assertTrue(dest, f"{name}: '{subtitle}' opens a page but is no MoreDest, so the search misses it")

    def test_the_iphones_search_reads_the_lists(self):
        text = (ROOT / "StrandiOS/Forge/ForgeSearchView.swift").read_text(encoding="utf-8")
        for tab in TABS:
            self.assertIn(f"ForgeAllIn.{tab}(", text)


if __name__ == "__main__":
    unittest.main()
