"""The theme schema's palette, controls and section label groups (`Packages/StrandDesign/Themes/SCHEMA.md`)."""
from __future__ import annotations

import copy
import json
import unittest
from pathlib import Path

import gen_themes as g

OLDER = ("colorful", "stone", "slate", "sage", "ember")


def raw(theme_id: str) -> dict:
    return json.loads((g.THEMES_DIR / f"{theme_id}.json").read_text(encoding="utf-8"))


class PaletteControlsSectionLabelTest(unittest.TestCase):
    def test_older_themes_carry_none_of_the_groups(self):
        # The five older themes draw exactly as before only while they leave all three groups out.
        for tid in OLDER:
            t = g.normalise(raw(tid))
            self.assertIsNone(t["palette"], tid)
            self.assertIsNone(t["controls"], tid)
            self.assertIsNone(t["sectionLabel"], tid)

    def test_lumen_groups(self):
        t = g.normalise(raw("lumen"))
        self.assertEqual(t["controls"], {"buttons": "filledPill", "icons": "plain"})
        self.assertEqual(t["sectionLabel"]["tone"], "tertiary")
        self.assertTrue(t["sectionLabel"]["uppercase"])
        self.assertEqual(set(t["palette"]), set(g.PALETTE_KEYS) | set(g.PALETTE_GROUPS))

    def test_missing_keys_take_defaults(self):
        doc = raw("stone")
        doc["controls"] = {"icons": "plain"}
        doc["sectionLabel"] = {"uppercase": True}
        t = g.normalise(doc)
        self.assertEqual(t["controls"], {"buttons": "tinted", "icons": "plain"})
        self.assertEqual(t["sectionLabel"], {**g.DEFAULT_SECTION_LABEL, "uppercase": True})

    def test_unknown_values_are_refused(self):
        for group, value in (("controls", {"buttons": "glow"}), ("controls", {"shape": "tile"}),
                             ("sectionLabel", {"style": "huge"}), ("sectionLabel", {"role": "banner"}),
                             ("sectionLabel", {"tone": "accent"}), ("palette", {"chargeGlow": "#FFFFFF"}),
                             ("palette", {"chargeLine": "blue"})):
            doc = copy.deepcopy(raw("stone"))
            doc[group] = value
            with self.assertRaises(g.ThemeError, msg=f"{group} {value}"):
                g.normalise(doc)

    def test_section_label_tracking_is_ranged(self):
        doc = raw("stone")
        doc["sectionLabel"] = {"tracking": 9}
        with self.assertRaises(g.ThemeError):
            g.normalise(doc)
        self.assertEqual(g.normalise(doc, strict=False)["sectionLabel"]["tracking"], 4.0)

    def test_generated_swift_and_kotlin_carry_lumen_groups(self):
        out = g.generate(g.load_themes())
        swift, kotlin = out[g.SWIFT_OUT], out[g.KOTLIN_OUT]
        self.assertIn("controls: ThemeControls(buttons: .filledPill, icons: .plain)", swift)
        self.assertIn("controls = ThemeControls(buttons = ThemeButtonFill.FILLED_PILL, icons = ThemeIconStyle.PLAIN)", kotlin)
        self.assertEqual(swift.count("palette: ThemePalette("), 1)
        self.assertEqual(kotlin.count("palette = ThemePalette("), 1)

    def test_glass_lit_top_is_checked(self):
        # A card's glass lightens its top; text must stay readable there too.
        doc = raw("lumen")
        doc["colors"]["tertiaryText"] = "#EDF1EF60"
        t = g.normalise(doc)
        self.assertTrue(any("surface under glass" in f for f in g.contrast_failures(t)))


if __name__ == "__main__":
    unittest.main()
