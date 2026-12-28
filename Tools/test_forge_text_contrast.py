"""The iPhone Forge text greys come from the theme and clear 4.5:1 on every theme's surfaces, in light and dark.

`ForgeColor.text`, `secondary` and `tertiary` (StrandiOS/Forge/ForgeTheme.swift) were literal `dyn(...)` tokens;
since the theme engine they read the active theme's `primaryText`, `secondaryText` and `tertiaryText`. This test
holds the Swift to that, and composites each theme's greys over every canvas, card and inset with the same maths
as `ChromeContrastTests` (through `Tools/gen_themes.py`). The review of 2026-12-17 measured the old literal
tertiary (0.42) at about 2.8:1.
"""

import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import gen_themes  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
THEME = os.path.join(ROOT, "StrandiOS", "Forge", "ForgeTheme.swift")

FILLS = ("canvas", "surface", "surfaceTop", "surfaceBottom", "inset")


class ForgeTextContrastTest(unittest.TestCase):
    def setUp(self):
        with open(THEME, encoding="utf-8") as f:
            self.source = f.read()
        self.themes = gen_themes.load_themes()

    def test_the_text_tokens_read_the_theme(self):
        for name, key in (("text", "primaryText"), ("secondary", "secondaryText"), ("tertiary", "tertiaryText")):
            self.assertRegex(self.source, r"static let %s = NoopVisualStyle\.themed\(\\\.%s\)" % (name, key),
                             "ForgeColor.%s no longer reads the theme's %s" % (name, key))

    def test_the_themes_were_found(self):
        self.assertGreaterEqual({t["id"] for t in self.themes}, {"colorful", "lumen", "forge-heat", "anvil"})

    def test_secondary_and_tertiary_clear_aa_on_every_surface(self):
        for t in self.themes:
            c = t["colors"]
            for scheme in ("light", "dark"):
                for text in ("secondaryText", "tertiaryText"):
                    for fill in FILLS:
                        r = gen_themes.contrast_ratio(c[text][scheme], c[fill][scheme])
                        self.assertGreaterEqual(r, 4.5, "%s %s/%s on %s: %.2f:1" % (t["id"], scheme, text, fill, r))

    def test_secondary_stays_at_least_as_strong_as_tertiary(self):
        for t in self.themes:
            c = t["colors"]
            for scheme in ("light", "dark"):
                sec = gen_themes.rgba(c["secondaryText"][scheme])[3]
                ter = gen_themes.rgba(c["tertiaryText"][scheme])[3]
                self.assertGreaterEqual(sec, ter, "%s %s" % (t["id"], scheme))


if __name__ == "__main__":
    unittest.main()
