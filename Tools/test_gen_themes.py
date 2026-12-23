"""The theme files and their generator: schema, ranges, readable text, and generated files in step with the JSON."""

import copy
import json
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import gen_themes as g  # noqa: E402


def _raw(theme_id):
    return json.loads((g.THEMES_DIR / f"{theme_id}.json").read_text(encoding="utf-8"))


class ThemeFilesTest(unittest.TestCase):
    def setUp(self):
        self.themes = g.load_themes()
        self.by_id = {t["id"]: t for t in self.themes}

    def test_the_bundled_themes_load_in_picker_order(self):
        self.assertEqual([t["id"] for t in self.themes], ["colorful", "stone", "slate", "sage", "ember", "lumen"])

    def test_every_theme_clears_the_contrast_floors(self):
        for t in self.themes:
            self.assertEqual(g.contrast_failures(t), [], t["id"])

    def test_text_is_checked_on_every_fill(self):
        # A grey that dissolves into one fill is caught, whichever fill it is.
        t = copy.deepcopy(self.by_id["lumen"])
        t["colors"]["tertiaryText"] = {"light": "#EDF1EF33", "dark": "#EDF1EF33"}
        failures = g.contrast_failures(t)
        self.assertTrue(any("tertiaryText on inset" in f for f in failures), failures)
        self.assertTrue(any("tertiaryText on canvas" in f for f in failures), failures)

    def test_the_contrast_maths_matches_chrome_contrast_tests(self):
        self.assertAlmostEqual(g.contrast_ratio("#000000", "#FFFFFF"), 21.0, places=6)
        self.assertAlmostEqual(g.contrast_ratio("#FFFFFF", "#FFFFFF"), 1.0, places=6)
        # A translucent colour is composited over its fill first: half white over black is a mid grey.
        self.assertAlmostEqual(g.contrast_ratio("#FFFFFF80", "#000000"), g.contrast_ratio("#808080", "#000000"), places=2)

    def test_the_older_profiles_kept_their_values(self):
        stone = self.by_id["stone"]["colors"]
        self.assertEqual(stone["canvas"], {"light": "#F4EFE8", "dark": "#0A0D12"})
        self.assertEqual(stone["accent"], {"light": "#9A3E1C", "dark": "#E8B64A"})
        self.assertIsNone(self.by_id["colorful"]["colors"]["accent"])
        for tid in ("colorful", "stone", "slate", "sage", "ember"):
            t = self.by_id[tid]
            self.assertEqual(t["fonts"], {k: {**v, "tracking": float(v["tracking"])} for k, v in g.DEFAULT_FONTS.items()}, tid)
            self.assertEqual((t["radii"]["card"], t["radii"]["inner"]), (14, 10), tid)
            self.assertTrue(g.data_colors_are_default(t), tid)
        self.assertFalse(g.data_colors_are_default(self.by_id["lumen"]))

    def test_every_bundled_theme_keeps_the_radius_ladder_defaults(self):
        # The ladder reproduces the numbers the screens drew before themes (docs/fork/design/THEME_TOKEN_MAP.md).
        self.assertEqual(g.RADIUS_LADDER, {"xs": 4, "s": 6, "m": 8, "l": 16, "tile": 18, "sheet": 20, "xl": 22,
                                           "feature": 24, "xxl": 28})
        for tid, t in self.by_id.items():
            self.assertEqual({k: t["radii"][k] for k in g.RADIUS_LADDER}, g.RADIUS_LADDER, tid)

    def test_the_ladder_defaults_match_swift_and_kotlin(self):
        swift = (g.ROOT / "Packages/StrandDesign/Sources/StrandDesign/Theme.swift").read_text(encoding="utf-8")
        kotlin = (g.ROOT / "android/app/src/main/java/com/noop/ui/forge/ForgeTheme.kt").read_text(encoding="utf-8")
        for k, v in g.RADIUS_LADDER.items():
            self.assertIn(f"{k}: Double = {v}", swift, k)
            self.assertIn(f'"{k}": {v}', swift, k)
            self.assertIn(f"val {k}: Float = {v}f", kotlin, k)

    def test_a_bundled_theme_must_write_the_ladder_and_an_import_may_leave_it_out(self):
        raw = _raw("lumen")
        del raw["radii"]["xxl"]
        with self.assertRaises(g.ThemeError):
            g.normalise(copy.deepcopy(raw), strict=True)
        t = g.normalise(raw, strict=False)
        self.assertEqual(t["radii"]["xxl"], 28)
        raw = _raw("lumen")
        raw["radii"]["huge"] = 3
        with self.assertRaises(g.ThemeError):
            g.normalise(raw, strict=False)

    def test_forced_schemes(self):
        self.assertEqual(self.by_id["ember"]["scheme"], "light")
        self.assertEqual(self.by_id["lumen"]["scheme"], "dark")

    def test_every_theme_font_is_bundled_or_a_system_face(self):
        import gen_font_assets
        families = gen_font_assets.load_manifest()  # also checks every file's size and sha256
        self.assertEqual(gen_font_assets.unbundled_theme_families(self.themes, families), [])
        lumen = {r["family"] for r in self.by_id["lumen"]["fonts"].values()}
        self.assertEqual(lumen, {"Outfit", "Instrument Sans", "Instrument Serif"})

    def test_a_theme_naming_an_unbundled_font_is_refused(self):
        t = copy.deepcopy(self.by_id["lumen"])
        t["fonts"]["body"]["family"] = "Not A Bundled Font"
        self.assertEqual(g.unbundled_fonts([t]), ["lumen/body: Not A Bundled Font"])

    def test_the_older_themes_keep_their_rings_and_washes(self):
        for tid in ("colorful", "stone", "slate", "sage", "ember"):
            t = self.by_id[tid]
            self.assertEqual(t["ring"], {"trackOpacity": None, "cap": "round", "thickness": 1.0}, tid)
            self.assertEqual((t["card"]["shadow"], t["card"]["topHighlight"], t["card"]["glass"], t["card"]["borderWidth"]),
                             (True, True, None, 0.0), tid)
            self.assertEqual(set(t["washes"]), set(g.WASHES), tid)
            if tid != "colorful":
                self.assertEqual(t["washes"]["energy"], t["washes"]["health"], tid)
        self.assertEqual(self.by_id["colorful"]["washes"]["today"], {"light": "#CFE4FF", "dark": "#12335F"})
        self.assertEqual(self.by_id["colorful"]["washes"]["energy"], {"light": "#FFE4C2", "dark": "#4A2509"})

    def test_washes_are_optional(self):
        raw = _raw("stone")
        del raw["washes"]
        self.assertIsNone(g.normalise(raw)["washes"])
        raw = _raw("stone")
        del raw["washes"]["energy"]
        with self.assertRaises(g.ThemeError):
            g.normalise(raw)

    def test_file_name_is_the_id(self):
        for t in self.themes:
            self.assertTrue((g.THEMES_DIR / f"{t['id']}.json").exists())


class SchemaTest(unittest.TestCase):
    def test_a_single_hex_means_both_appearances(self):
        t = g.normalise(_raw("lumen"))
        self.assertEqual(t["colors"]["canvas"], {"light": "#0A0C0B", "dark": "#0A0C0B"})

    def test_unknown_and_missing_keys_are_rejected(self):
        raw = _raw("colorful")
        raw["colours"] = {}
        with self.assertRaises(g.ThemeError):
            g.normalise(raw)
        raw = _raw("colorful")
        del raw["colors"]["divider"]
        with self.assertRaises(g.ThemeError):
            g.normalise(raw)
        raw = _raw("colorful")
        raw["fonts"]["body"]["size"] = 17
        with self.assertRaises(g.ThemeError):
            g.normalise(raw)

    def test_bad_values_are_rejected(self):
        cases = [
            ("schema", 2), ("id", "Bad Id"), ("scheme", "dusk"), ("order", "1"), ("name", ""),
        ]
        for key, value in cases:
            raw = _raw("colorful")
            raw[key] = value
            with self.assertRaises(g.ThemeError, msg=key):
                g.normalise(raw)
        raw = _raw("colorful")
        raw["colors"]["canvas"] = "#12345"
        with self.assertRaises(g.ThemeError):
            g.normalise(raw)
        raw = _raw("colorful")
        raw["fonts"]["title"]["weight"] = "fat"
        with self.assertRaises(g.ThemeError):
            g.normalise(raw)
        raw = _raw("colorful")
        raw["colors"]["accent"] = "#112233"
        with self.assertRaises(g.ThemeError, msg="accent without onAccent"):
            g.normalise(raw)
        raw = _raw("colorful")
        raw["ring"]["cap"] = "square"
        with self.assertRaises(g.ThemeError):
            g.normalise(raw)

    def test_a_bundled_theme_out_of_range_fails_and_an_import_is_clamped(self):
        raw = _raw("lumen")
        raw["radii"]["card"] = 80
        raw["spacing"]["gutter"] = -4
        raw["card"]["borderOpacity"] = 1.5
        raw["fonts"]["figure"]["tracking"] = 10
        raw["ring"]["thickness"] = 0.1
        raw["card"]["glass"]["top"] = -0.2
        with self.assertRaises(g.ThemeError):
            g.normalise(copy.deepcopy(raw), strict=True)
        t = g.normalise(raw, strict=False)
        self.assertEqual(t["radii"]["card"], 32)
        self.assertEqual(t["spacing"]["gutter"], 0)
        self.assertEqual(t["card"]["borderOpacity"], 1)
        self.assertEqual(t["fonts"]["figure"]["tracking"], 4)
        self.assertEqual(t["ring"]["thickness"], 0.5)
        self.assertEqual(t["card"]["glass"]["top"], 0)

    def test_the_limits(self):
        self.assertEqual(g.LIMITS["radius"], (0.0, 32.0))
        self.assertEqual(g.clamp(-1, "opacity"), 0.0)
        self.assertEqual(g.clamp(33, "radius"), 32.0)
        self.assertEqual(g.clamp(12, "radius"), 12.0)


class GeneratedFilesTest(unittest.TestCase):
    def test_generated_files_are_current(self):
        out = g.generate(g.load_themes())
        for path, text in out.items():
            self.assertTrue(path.exists(), f"{path} is missing: run python3 Tools/gen_themes.py")
            self.assertEqual(path.read_text(encoding="utf-8"), text,
                             f"{path.name} is out of date: run python3 Tools/gen_themes.py")

    def test_output_is_deterministic_and_marked(self):
        a = g.generate(g.load_themes())
        b = g.generate(g.load_themes())
        self.assertEqual(a, b)
        for text in a.values():
            self.assertIn("GENERATED by Tools/gen_themes.py", text.splitlines()[0])

    def test_check_mode_passes_on_the_committed_tree(self):
        self.assertEqual(g.main(["--check"]), 0)

    def test_kotlin_colours_are_argb(self):
        kotlin = g.emit_kotlin(g.load_themes())
        # #3C3C43D8 (RRGGBBAA) is 0xD83C3C43 (AARRGGBB) on Android, as ForgeColor holds it.
        self.assertIn("0xD83C3C43", kotlin)
        self.assertIn("val lumen = Theme(", kotlin)
        swift = g.emit_swift(g.load_themes())
        self.assertIn('"#3C3C43D8"', swift)
        self.assertIn("public static let lumen = Theme(", swift)

    def test_every_profile_case_names_a_theme(self):
        ids = {t["id"] for t in g.load_themes()}
        swift = (g.ROOT / "Packages/StrandDesign/Sources/StrandDesign/NoopVisualStyle.swift").read_text(encoding="utf-8")
        line = next(l for l in swift.splitlines() if l.strip().startswith("case colorful"))
        cases = {c.strip() for c in line.strip()[len("case "):].split(",")}
        self.assertEqual(cases, ids)
        kotlin = (g.ROOT / "android/app/src/main/java/com/noop/ui/forge/ForgeTheme.kt").read_text(encoding="utf-8")
        for tid in ids:
            self.assertIn(f'("{tid}")', kotlin, f"ForgeColorProfile has no entry for {tid}")


if __name__ == "__main__":
    unittest.main()
