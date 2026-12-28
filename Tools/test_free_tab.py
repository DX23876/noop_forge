"""The tab of the wearer's choice (`tabs.choice`): one rule on both phones, and no way to Nutrition past it.

Android keeps the list of pages a second time (`FreeTab`), because its bar draws before the core is loaded. And a way that
selects the Nutrition tab directly would land on a tab that is not shown once another page has its place, so both shells
may only do that through their resolver.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FORGE = ROOT / "android/app/src/main/java/com/noop/ui/forge"


def read(path: str) -> str:
    return (ROOT / path).read_text(encoding="utf-8")


class FreeTabTest(unittest.TestCase):
    def test_both_phones_offer_the_same_pages_under_one_key(self):
        swift, kotlin = read("Strand/Data/AppTabs.swift"), (FORGE / "ForgeFreeTab.kt").read_text(encoding="utf-8")
        ios = re.findall(r"\.(\w+)", re.search(r"offered: \[AppPages\.ID\] = \[(.*?)\]", swift).group(1))
        android = re.findall(r'"(\w+)" to ForgeTab', re.search(r"offered: Map.*?linkedMapOf\((.*?)\)\n", kotlin, re.S).group(1))
        self.assertGreater(len(ios), 1)
        self.assertEqual(ios, android)
        key = re.search(r'storageKey = "([\w.]+)"', swift).group(1)
        self.assertIn(f'const val KEY = "{key}"', kotlin)
        for backup in ["Packages/WhoopStore/Sources/WhoopStore/BackupSettings.swift",
                       "android/app/src/main/java/com/noop/data/BackupSettings.kt"]:
            self.assertIn(f'"{key}"', read(backup), f"{backup} does not carry the choice")

    def test_every_offered_page_has_a_root_on_the_iphone(self):
        shell = read("StrandiOS/App/RootTabView.swift")
        root = shell[shell.index("private var forgeFreeRoot"):]
        root = root[:root.index("private var forgeFreeBar")]
        pages = re.findall(r"\.(\w+)", re.search(r"offered: \[AppPages\.ID\] = \[(.*?)\]", read("Strand/Data/AppTabs.swift")).group(1))
        for page in pages:
            if page != "food":
                self.assertIn(f"case .{page}:", root)

    def test_the_iphone_opens_a_main_page_through_one_resolver(self):
        shell = read("StrandiOS/App/RootTabView.swift")
        for page in ["food", "trends", "goals", "journal", "weight"]:
            self.assertIn(f"openMainPage(.{page}", shell)
        # The free place itself is opened by the resolver, the coach's one way in and the icon menu's journal.
        self.assertEqual(shell.count("openTab(Self.forgeFreeTag)"), 3)
        self.assertNotIn("selectedTab = Self.forgeFreeTag", shell)

    def test_android_selects_it_only_where_the_shell_resolves_it(self):
        shell = (FORGE / "ForgeShell.kt").read_text(encoding="utf-8")
        self.assertIn("FreeTab.pageOf(t)?.let { openDest?.invoke(it) }", shell)
        self.assertNotIn("ForgeDesign.tabs(ForgeDesign.preview", shell)


class ArrangementResetTest(unittest.TestCase):
    """The reset takes back the same choices on both phones, and nothing that is not an arrangement."""

    KEYS = ["today.header", "today.scoreOrder", "tabs.choice", "today.keyMetricsColumns", "forge.today.showsTimeline",
            "forge.today.tilesBelowTimeline", "forge.health.vitalColumns", "forge.health.vitalTiles"]

    def test_the_iphone_clears_every_key(self):
        reset = read("Strand/Screens/SettingsArrangementReset.swift")
        body = reset[reset.index("static let plainKeys"):reset.index("static func run")]
        homes = {"AppTabs": "Strand/Data/AppTabs.swift",
                 "KeyMetricPrefs": "Strand/Data/KeyMetricPrefs.swift", "ForgeTodayWidgetStore": "StrandiOS/Forge/ForgeTodayWidgets.swift",
                 "ForgeVitalTileStore": "StrandiOS/Forge/ForgeHealthTiles.swift"}
        roles = read("Packages/StrandDesign/Sources/StrandDesign/ThemeRoles.swift")
        found = [re.search(rf'enum {owner}\b.*?static let {name} = "([\w.]+)"', roles, re.S).group(1)
                 if owner in ("ThemeHeaderScores", "TodayScoreOrder") else re.search(rf'static let {name} = "([\w.]+)"', read(homes[owner])).group(1)
                 for owner, name in re.findall(r"(\w+)\.(\w+Key)\b", body)]
        self.assertEqual(sorted(found), sorted(k for k in self.KEYS if k != "forge.health.vitalTiles"))
        self.assertIn("ForgeVitalTileStore.shared.startOver()", reset)
        for page in ["sleep", "training", "health"]:
            self.assertIn(f".{page}", reset)

    def test_android_clears_the_same(self):
        reset = (FORGE / "ForgeArrangementReset.kt").read_text(encoding="utf-8")
        for call in ["TodayHeaderPref.set(context, null)", "TodayScoreOrderPref.set(context, null)", "FreeTab.clear(context)", "TodayWidgets.startOver(context)",
                     "KeyMetricPrefs.clearColumns(context)", "VitalTilePrefs.clear(context)", "clearPageArrange(context, it)"]:
            self.assertIn(call, reset)
        source = "".join(p.read_text(encoding="utf-8") for p in (ROOT / "android/app/src/main/java/com/noop").rglob("*.kt"))
        for key in self.KEYS:
            self.assertIn(f'"{key}"', source)

    def test_the_scores_have_one_standard_order(self):
        swift = read("Packages/StrandDesign/Sources/StrandDesign/ThemeRoles.swift")
        kotlin = (FORGE / "ThemeRoles.kt").read_text(encoding="utf-8")
        ios = re.findall(r"\.(\w+)", re.search(r"static let standard: \[OrganicScoreMetric\] = \[(.*?)\]", swift).group(1))
        android = re.findall(r'"(\w+)"', re.search(r"val standard = listOf\((.*?)\)", kotlin).group(1))
        self.assertEqual(ios, ["charge", "effort", "rest"])
        self.assertEqual(ios, android)

    def test_a_page_is_held_equally_long_on_both_phones(self):
        swift = read("StrandiOS/Forge/ForgePageArrange.swift")
        kotlin = (FORGE / "ForgePageArrange.kt").read_text(encoding="utf-8")
        seconds = float(re.search(r"static let seconds = ([\d.]+)", swift).group(1))
        millis = int(re.search(r"ARRANGE_HOLD_MS = ([\d_]+)L", kotlin).group(1).replace("_", ""))
        self.assertEqual(round(seconds * 1000), millis)


if __name__ == "__main__":
    unittest.main()
