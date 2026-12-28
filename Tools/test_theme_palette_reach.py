"""Both phones hand the same theme colours to the pages that read the chart style's palette.

The older pages ask `StrandPalette` on iOS and `Palette` on Android. iOS asked the theme first, Android did not, so under
Lumen, Forge and Anvil these pages kept green, purple and blue there until 2026-12-28.
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SWIFT = ROOT / "Packages/StrandDesign/Sources/StrandDesign/Palette.swift"
KOTLIN = ROOT / "android/app/src/main/java/com/noop/ui/forge/ThemedRamp.kt"
THEME = ROOT / "android/app/src/main/java/com/noop/ui/Theme.kt"


class PaletteReach(unittest.TestCase):
    def test_android_lays_every_key_ios_asks_the_theme_for(self):
        ios = set(re.findall(r"ThemePalette\.active(?:Tone)?\(\\\.(\w+)", SWIFT.read_text(encoding="utf-8")))
        android = set(re.findall(r"\bp\?\.(\w+)", KOTLIN.read_text(encoding="utf-8")))
        self.assertGreaterEqual(len(ios), 7, "the pattern no longer finds iOS's keys")
        self.assertEqual(ios - android, set())

    def test_androids_palette_reads_the_ramp_through_the_theme(self):
        text = THEME.read_text(encoding="utf-8")
        self.assertRegex(text, r"val ramp: ChartStyleRamp get\(\) = com\.noop\.ui\.forge\.ThemedRamp\.of\(")
        self.assertEqual(text.count("ChartStyleTable.of("), 1, "a second reader would pass the theme by")

    def test_no_forge_page_reads_the_fixed_token_of_a_themed_colour(self):
        """`ForgeTokens.StrandPalette.metricCyan` is iOS's literal; the themed colour is `Palette.metricCyan`."""
        names = "|".join(f"{a}{b}" for a, bs in (("metric", ("Cyan", "Purple", "Amber", "Rose")), ("charge", ("Color", "Deep", "Bright")),
                                               ("effort", ("Color", "Deep", "Bright")), ("rest", ("Color", "Deep", "Bright"))) for b in bs)
        fixed = re.compile(rf"\b(?:{names})\.resolve\(\)")
        found = [f"{p.name}:{n}" for p in sorted(KOTLIN.parent.rglob("*.kt"))
                 for n, line in enumerate(p.read_text(encoding="utf-8").splitlines(), 1) if fixed.search(line)]
        self.assertEqual(found, [])


if __name__ == "__main__":
    unittest.main()
