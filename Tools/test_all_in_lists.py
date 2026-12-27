"""Both phones draw the tabs' "All in" lists and search the app's pages from one table (`AppPages`, Strand/Data).

On 2026-12-23 seven rows were missing from Android's lists and seven pages were found by neither search ("Weekly report"
among them), because each list was kept by hand. The names, words, order and colours are the table's now. What a phone
still adds is how a page opens: the iPhone's switch over the ids does not compile when one is missing, and this test
says the same for Android's `MoreDest`. The actions of the lists (a sheet of the tab) are handed over by each tab, which
no compiler checks on either phone.
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FORGE = ROOT / "android/app/src/main/java/com/noop/ui/forge"


def read(path) -> str:
    return (ROOT / path).read_text(encoding="utf-8")


def table() -> tuple[set[str], set[str], set[str]]:
    """The table's ids, those that stand in a tab's list, and the actions among them."""
    text = read("Strand/Data/AppPages.swift")
    ids = {i.strip() for line in re.findall(r"^        case ([\w, ]+)$", text[:text.index("var isAction")], re.M) for i in line.split(",")}
    actions = set(re.findall(r"\.(\w+)", re.search(r"var isAction: Bool \{ \[([^\]]+)\]", text)[1]))
    # Training's settings are the sliders in the tab's header and stand in no list.
    actions.discard("trainingSettings")
    return ids, set(re.findall(r"Row\(id: \.(\w+)", text)), actions


class AllInLists(unittest.TestCase):
    def test_android_opens_every_page_of_the_lists(self):
        ids, listed, actions = table()
        self.assertGreater(len(listed), 35, "the table was not read")
        pages = re.findall(r'page = "(\w+)"', (FORGE / "ForgeMoreIndex.kt").read_text(encoding="utf-8"))
        self.assertEqual(len(pages), len(set(pages)), "two destinations stand for one page")
        self.assertEqual(set(pages) - ids, set(), "a page id the table does not have")
        text = read("Strand/Data/AppPages.swift")
        apple_only = set(re.findall(r"\.(\w+)", re.search(r"var appleOnly: Bool \{ \[([^\]]+)\]", text)[1]))
        self.assertEqual(listed - actions - apple_only - set(pages), set(), "a row Android's lists would leave out")
        # The search reads the same table, so a page only one phone can open has to say so.
        self.assertEqual(ids - {"trainingSettings", "foodData"} - apple_only - set(pages), set(), "a page Android's search would miss")

    def test_android_hears_of_every_part_that_is_ready(self):
        folder = ROOT / "Strand/Data/PageReady"
        flags = {f for p in folder.glob("PageReady*.swift") for f in re.findall(r"static let (\w+) = (?:true|false|\w+\.\w+ != nil)", p.read_text(encoding="utf-8"))}
        self.assertGreater(len(flags), 20, "the flags were not read")
        named = re.findall(r'\("(\w+)", (\w+)\)', (folder / "PageReady.swift").read_text(encoding="utf-8"))
        self.assertEqual({a for a, b in named if a == b}, flags, "`PageReady.names` leaves one out")
        # A part drawn on a name nobody turns on would never appear.
        android = "".join(p.read_text(encoding="utf-8") for p in FORGE.rglob("*.kt"))
        self.assertEqual(set(re.findall(r'pageReady\("(\w+)"\)', android)) - flags, set())

    def test_each_action_is_handed_over_on_both_phones(self):
        _, listed, actions = table()
        self.assertEqual(actions - listed, set())
        ios = "".join(p.read_text(encoding="utf-8") for p in (ROOT / "StrandiOS/Forge").rglob("*.swift"))
        android = "".join(p.read_text(encoding="utf-8") for p in FORGE.glob("*.kt") if p.name != "ForgeAllIn.kt")
        icons = (FORGE / "ForgeAllIn.kt").read_text(encoding="utf-8")
        for action in sorted(actions):
            self.assertRegex(ios, rf"\.{action}: ", f"the iPhone's list would leave out {action}")
            self.assertIn(f'"{action}" to {{', android, f"Android's list would leave out {action}")
            self.assertIn(f'"{action}" to Icons', icons)

    def test_every_tab_draws_its_list(self):
        ios = "".join(p.read_text(encoding="utf-8") for p in (ROOT / "StrandiOS/Forge").rglob("*.swift"))
        android = "".join(p.read_text(encoding="utf-8") for p in FORGE.glob("*.kt"))
        for tab in ("today", "training", "nutrition", "sleep", "health"):
            self.assertIn(f"ForgeAllIn.groups(.{tab}", ios)
            self.assertRegex(android, rf"ForgeAllInFooter\(\s*AllInTab\.{tab}\b")
        # The pages that are a list themselves: You, "History and comparison" and "Data".
        for page in ("you", "history", "data"):
            self.assertIn(f"ForgeAllIn.groups(.{page}", ios)
            self.assertIn(f'lists?.get("{page}")', android)

    def test_an_android_overlay_page_can_open_another_tab(self):
        """The host draws overlay pages outside the place that opened them, so the tab switch has to be handed over."""
        source = "".join(p.read_text(encoding="utf-8") for p in (ROOT / "android/app/src/main/java/com/noop/ui").rglob("*.kt")
                         if "fun ForgeOverlayPage(" in p.read_text(encoding="utf-8"))
        body = source[source.index("fun ForgeOverlayPage("):][:1200]
        self.assertIn("LocalForgeTabSelect provides", body)


if __name__ == "__main__":
    unittest.main()
