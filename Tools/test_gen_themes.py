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
            self.assertEqual(t["fonts"], g.DEFAULT_FONTS, tid)
            self.assertEqual((t["radii"]["card"], t["radii"]["inner"]), (14, 10), tid)
            self.assertTrue(g.data_colors_are_default(t), tid)
        self.assertFalse(g.data_colors_are_default(self.by_id["lumen"]))

    def test_every_bundled_theme_keeps_the_radius_ladder_defaults(self):
        # The ladder reproduces the numbers the screens drew before themes (docs/fork/design/THEME_TOKEN_MAP.md).
        self.assertEqual(g.RADIUS_LADDER, {"xs": 4, "s": 6, "m": 8, "l": 16, "tile": 18, "sheet": 20, "xl": 22,
                                           "feature": 24, "xxl": 28})
        # Lumen sets its own large corners close to its 22 point card; every other bundled theme keeps the ladder.
        for tid, t in self.by_id.items():
            if tid == "lumen":
                continue
            self.assertEqual({k: t["radii"][k] for k in g.RADIUS_LADDER}, g.RADIUS_LADDER, tid)
        lumen = self.by_id["lumen"]["radii"]
        self.assertEqual([lumen[k] for k in ("tile", "sheet", "xl", "feature", "xxl")], [22, 26, 22, 24, 26])

    def test_page_spacing_and_typography(self):
        # Each page's earlier margin and gap in the older themes, none of them with a typography group; Lumen 20/12.
        self.assertEqual(g.SPACING_LADDER, {"gutterToday": 22, "gutterDetail": 16, "cardGapTab": 14, "cardGapDetail": 16})
        for tid, t in self.by_id.items():
            if tid == "lumen":
                continue
            self.assertEqual({k: t["spacing"][k] for k in g.SPACING_LADDER}, g.SPACING_LADDER, tid)
            self.assertIsNone(t["typography"], tid)
        lumen = self.by_id["lumen"]
        self.assertEqual([lumen["spacing"][k] for k in g.ALL_SPACING if k != "cardPadding"], [20, 12, 20, 20, 12, 12])
        self.assertEqual(lumen["typography"], {"headerTitleScale": 1.35, "unitScale": 0.5, "unitWeight": "light",
                                               "unitTone": "secondary", "figureWeightStep": 0})

    def test_the_shell_groups_are_lumens_alone(self):
        # Page glow and the bar's look: absent from the older themes, so they draw as before themes. Colorful's
        # tab bar is the standard one with each tab in its area's colour (`tint: areas`), as the code did by name.
        for tid, t in self.by_id.items():
            if tid == "lumen":
                self.assertIsNotNone(t["pageGlow"])
                self.assertEqual(t["tabBar"]["tint"], "accent")
            elif tid == "colorful":
                self.assertIsNone(t["pageGlow"], tid)
                self.assertEqual(t["tabBar"], {**g.DEFAULT_TAB_BAR, "tint": "areas"})
            else:
                self.assertIsNone(t["pageGlow"], tid)
                self.assertIsNone(t["tabBar"], tid)

    def test_a_partial_tab_bar_takes_the_defaults(self):
        raw = json.loads((g.THEMES_DIR / "lumen.json").read_text(encoding="utf-8"))
        raw["tabBar"] = {"contentFade": 40}
        t = g.normalise(raw)
        self.assertEqual(t["tabBar"], {**g.DEFAULT_TAB_BAR, "contentFade": 40})
        raw["tabBar"] = {"tint": "neon"}
        with self.assertRaises(g.ThemeError):
            g.normalise(raw)

    def test_the_defaults_are_generated_into_swift_and_kotlin(self):
        # One source: the generator writes the defaults (`ThemeDefaults`) into both catalogues, and the hand-written
        # types read them instead of carrying their own literals.
        themes = g.load_themes()
        swift, kotlin = g.emit_swift(themes), g.emit_kotlin(themes)
        for k, v in g.RADIUS_LADDER.items():
            self.assertIn(f"public static let {k}: Double = {v}", swift, k)
            self.assertIn(f"const val RADIUS_{k.upper()} = {v}f", kotlin, k)
        for lang, scripts in g.scripts_by_language().items():
            self.assertIn(f'"{lang}" to setOf({", ".join(f"{chr(34)}{s}{chr(34)}" for s in sorted(scripts))})', kotlin, lang)
        theme_swift = (g.ROOT / "Packages/StrandDesign/Sources/StrandDesign/Theme.swift").read_text(encoding="utf-8")
        theme_kotlin = (g.ROOT / "android/app/src/main/java/com/noop/ui/forge/ForgeTheme.kt").read_text(encoding="utf-8")
        self.assertIn("ThemeDefaults.Radius", theme_swift)
        self.assertIn("ThemeDefaults.RADIUS_XXL", theme_kotlin)
        self.assertIn("ThemeDefaults.LANGUAGE_SCRIPTS", theme_kotlin)
        fonts_swift = (g.ROOT / "Packages/StrandDesign/Sources/StrandDesign/ThemeFonts.swift").read_text(encoding="utf-8")
        self.assertIn("ThemeDefaults.languageScripts", fonts_swift)
        # No hand twin of the language table is left on either side.
        self.assertNotIn('"ru", "uk"', theme_kotlin)
        self.assertNotIn('case "ru"', fonts_swift)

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

    def test_lumen_falls_back_to_onest_for_cyrillic_and_the_older_themes_have_none(self):
        self.assertEqual(self.by_id["lumen"]["scriptFallbacks"], {"cyrillic": "Onest"})
        for tid in ("colorful", "stone", "slate", "sage", "ember"):
            self.assertIsNone(self.by_id[tid]["scriptFallbacks"], tid)
        self.assertEqual(g.script_fallback_failures(self.themes), [])
        import gen_font_assets
        self.assertEqual(g.SCRIPTS, gen_font_assets.SCRIPTS)
        swift = g.emit_swift(self.themes)
        kotlin = g.emit_kotlin(self.themes)
        self.assertIn('scriptFallbacks: ["cyrillic": "Onest"]', swift)
        self.assertIn('scriptFallbacks = mapOf("cyrillic" to FAMILY_ONEST)', kotlin)
        self.assertIn('const val FAMILY_ONEST = "Onest"', kotlin)
        self.assertEqual(swift.count("scriptFallbacks:"), 1)

    def test_a_script_fallback_must_be_bundled_and_cover_the_script(self):
        t = copy.deepcopy(self.by_id["lumen"])
        t["scriptFallbacks"] = {"cyrillic": "Not A Bundled Font"}
        self.assertEqual(g.script_fallback_failures([t]), ["lumen/scriptFallbacks.cyrillic: Not A Bundled Font is not bundled"])
        # Outfit is bundled but has no Cyrillic.
        t["scriptFallbacks"] = {"cyrillic": "Outfit"}
        self.assertEqual(g.script_fallback_failures([t]), ["lumen/scriptFallbacks.cyrillic: Outfit does not cover cyrillic"])

    def test_script_fallbacks_reject_bad_shapes(self):
        for bad in ({"klingon": "Onest"}, {"cyrillic": ""}, {"cyrillic": 3}, {}, ["cyrillic"]):
            raw = _raw("lumen")
            raw["scriptFallbacks"] = bad
            with self.assertRaises(g.ThemeError, msg=repr(bad)):
                g.normalise(raw)
        raw = _raw("lumen")
        del raw["scriptFallbacks"]
        self.assertIsNone(g.normalise(raw)["scriptFallbacks"])

    def test_only_lumen_offers_a_widget_set_and_only_a_known_one(self):
        self.assertEqual(self.by_id["lumen"]["widgetSet"], "lumen")
        for tid in ("colorful", "stone", "slate", "sage", "ember"):
            self.assertIsNone(self.by_id[tid]["widgetSet"], tid)
        for bad in ("aurora", 3, True, ""):
            raw = _raw("lumen")
            raw["widgetSet"] = bad
            with self.assertRaises(g.ThemeError, msg=repr(bad)):
                g.normalise(raw)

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

    def test_the_older_themes_carry_no_scene_or_chrome_and_the_defaults_are_the_old_literals(self):
        # A theme without the groups draws the colours the Android screens wrote before themes. Colorful and Ember
        # carry only the scene's switches, for what the code once did by their names (the day sky, the atmosphere).
        for tid in ("colorful", "stone", "slate", "sage", "ember"):
            expected = {"colorful": {"daySky": True}, "ember": {"atmosphere": True}}.get(tid)
            scene = self.by_id[tid]["scene"]
            self.assertEqual(scene and {k: v for k, v in scene.items() if v is not None}, expected, tid)
            self.assertIsNone(self.by_id[tid]["chrome"], tid)
        scene = g.default_scene()
        self.assertEqual([f["hour"] for f in scene["sky"]], [0, 5, 6.5, 8.5, 11, 14, 17.5, 19.5, 22, 24])
        self.assertEqual(scene["sky"][0]["top"], {"light": "#DCE3ED", "dark": "#191A1F"})
        self.assertEqual(scene["sky"][5]["horizon"], {"light": "#F0F2F5", "dark": "#292C34"})
        self.assertEqual(scene["settle"], {"light": "#F2F2F7", "dark": "#1D1E23"})
        self.assertEqual(scene["atmosphereFoot"], {"light": "#DBBD8F", "dark": "#DBBD8F"})
        chrome = g.default_chrome()
        self.assertEqual(chrome["shadowTint"], {"light": "#5C3D1F", "dark": "#5C3D1F"})
        self.assertEqual(chrome["tabSleep"], {"light": "#5856D6", "dark": "#7D7AFF"})
        self.assertNotIn("segmentThumb", chrome, "white in light, the raised surface in dark")
        for k in ("cardHighlight", "switchThumb", "tileGloss", "ringHighlight", "onAccentFixed"):
            self.assertEqual(chrome[k], {"light": "#FFFFFF", "dark": "#FFFFFF"}, k)

    def test_lumen_turns_the_gloss_off_and_inks_its_accent(self):
        lumen = self.by_id["lumen"]
        self.assertEqual(lumen["chrome"]["tileGloss"]["dark"], "#FFFFFF00")
        self.assertEqual(lumen["chrome"]["ringHighlight"]["dark"], "#FFFFFF00")
        self.assertEqual(lumen["chrome"]["onAccentFixed"], lumen["colors"]["onAccent"])
        self.assertEqual(lumen["scene"]["settle"], lumen["colors"]["canvas"])

    def test_scene_and_chrome_are_optional_key_by_key(self):
        raw = _raw("stone")
        raw["chrome"] = {"tileEdge": "#11223344"}
        raw["scene"] = {"settle": "#101010"}
        t = g.normalise(raw)
        self.assertEqual(t["chrome"], {"tileEdge": {"light": "#11223344", "dark": "#11223344"}})
        self.assertEqual(t["scene"], {"settle": {"light": "#101010", "dark": "#101010"}})
        raw["chrome"]["glow"] = "#FFFFFF"
        with self.assertRaises(g.ThemeError):
            g.normalise(raw)

    def test_a_sky_must_run_from_hour_0_to_24_with_rising_hours(self):
        frame = {"top": "#000000", "middle": "#000000", "horizon": "#000000"}
        for hours in ([0], [0, 12], [1, 24], [0, 12, 12, 24], [0, 13, 12, 24]):
            raw = _raw("stone")
            raw["scene"] = {"sky": [{"hour": h, **frame} for h in hours]}
            with self.assertRaises(g.ThemeError, msg=hours):
                g.normalise(raw)
        raw = _raw("stone")
        raw["scene"] = {"sky": [{"hour": h, **frame} for h in (0, 12, 24)]}
        self.assertEqual([f["hour"] for f in g.normalise(raw)["scene"]["sky"]], [0, 12, 24])

    def test_a_fixed_accent_ink_must_read_on_the_accent(self):
        t = copy.deepcopy(self.by_id["lumen"])
        t["chrome"]["onAccentFixed"] = {"light": "#FFFFFF", "dark": "#FFFFFF"}
        self.assertTrue(any("onAccentFixed" in f for f in g.contrast_failures(t)))

    def test_area_and_status_colours_are_optional_checked_and_lumens_alone(self):
        for tid in ("colorful", "stone", "slate", "sage", "ember"):
            pal = self.by_id[tid].get("palette") or {}
            self.assertNotIn("areas", pal, tid)
            self.assertNotIn("status", pal, tid)
            self.assertNotIn("chartRange", pal, tid)
        lumen = self.by_id["lumen"]["palette"]
        self.assertEqual(lumen["areas"]["training"]["accent"]["dark"], "#17A2E6")
        self.assertNotIn("nutrition", lumen["areas"])
        raw = _raw("lumen")
        raw["palette"]["areas"]["weight"] = {"ink": "#202020"}
        self.assertTrue(any("palette.areas.weight ink" in f for f in g.contrast_failures(g.normalise(raw, strict=True))))
        raw = _raw("lumen")
        raw["palette"]["status"]["warning"] = "#303030"
        self.assertTrue(any("palette.status.warning" in f for f in g.contrast_failures(g.normalise(raw, strict=True))))
        raw = _raw("lumen")
        raw["palette"]["areas"]["sleep"] = {"accent": "#17A2E6"}
        with self.assertRaises(g.ThemeError):
            g.normalise(raw, strict=True)
        raw = _raw("lumen")
        raw["palette"]["areas"]["weight"]["glow"] = "#17A2E6"
        with self.assertRaises(g.ThemeError):
            g.normalise(raw, strict=True)
        swift = g.emit_swift(g.load_themes())
        self.assertIn("areas: ThemeAreas(", swift)
        self.assertIn("chartRange: ", swift)
        kotlin = g.emit_kotlin(g.load_themes())
        self.assertIn("areas = ThemeAreas(", kotlin)
        self.assertIn("status = ThemeStatusColors(", kotlin)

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
        raw["ring"]["thickness"] = 0.1
        raw["card"]["glass"]["top"] = -0.2
        with self.assertRaises(g.ThemeError):
            g.normalise(copy.deepcopy(raw), strict=True)
        t = g.normalise(raw, strict=False)
        self.assertEqual(t["radii"]["card"], 32)
        self.assertEqual(t["spacing"]["gutter"], 0)
        self.assertEqual(t["card"]["borderOpacity"], 1)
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
        for path, text in a.items():
            if path.suffix == ".json":
                continue   # the test fixtures are JSON, which carries no comment; their folder says where they come from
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
        # An alpha under 0x80 fits an Int, so it is written as a Long for ForgeColor.
        self.assertIn("ForgeColor(0x00FFFFFFL, 0x00FFFFFFL)", kotlin)
        self.assertIn("val defaultChrome = ThemeChrome(", kotlin)
        self.assertIn("public static let defaultScene = ThemeScene(", swift)

    def test_every_bundled_theme_has_a_named_profile(self):
        # The profile is a theme id on both sides; the bundled ids are named constants there.
        ids = {t["id"] for t in g.load_themes()}
        swift = (g.ROOT / "Packages/StrandDesign/Sources/StrandDesign/NoopVisualStyle.swift").read_text(encoding="utf-8")
        kotlin = (g.ROOT / "android/app/src/main/java/com/noop/ui/forge/ForgeTheme.kt").read_text(encoding="utf-8")
        for tid in ids:
            self.assertIn(f'ForgeColorProfile(unchecked: "{tid}")', swift, f"no Swift profile for {tid}")
            self.assertIn(f'ForgeColorProfile("{tid}")', kotlin, f"no Kotlin profile for {tid}")

    def test_a_theme_without_the_flags_draws_none_of_them(self):
        raw = _raw("stone")
        raw.pop("scene", None)
        raw.pop("tabBar", None)
        t = g.normalise(raw)
        self.assertIsNone(t["scene"])
        self.assertIsNone(t["tabBar"])
        raw["scene"] = {"daySky": "yes"}
        with self.assertRaises(g.ThemeError):
            g.normalise(copy.deepcopy(raw))
        raw["scene"] = {}
        raw["tabBar"] = {"tint": "rainbow"}
        with self.assertRaises(g.ThemeError):
            g.normalise(raw)


class ThemeDocumentRulesTest(unittest.TestCase):
    """The core's import check (`ThemeDocument` in StrandCore) reads its rules and its expected output from here."""

    def setUp(self):
        self.themes = g.load_themes()

    def test_the_core_rules_come_from_the_tables(self):
        rules = g.emit_core_rules()
        for k, (lo, hi) in g.LIMITS.items():
            self.assertIn(f'"{k}": {g.num(lo)}...{g.num(hi)}', rules, k)
        self.assertIn(f"static let nameMax = {g.NAME_MAX}", rules)
        self.assertIn(f"static let maxDepth = {g.MAX_DEPTH}", rules)
        self.assertIn('static let requiredTopKeys: Set<String> = ["card", "colors", "fonts", "id", "name", "radii", '
                      '"ring", "scheme", "spacing"]', rules)
        self.assertIn('"Onest": ["latin", "latin-ext", "cyrillic", "vietnamese"],', rules)
        self.assertEqual((g.ROOT / "Packages/StrandCore/Sources/StrandCore/Generated/ThemeDocumentRules.swift")
                         .read_text(encoding="utf-8"), rules)

    def test_the_id_pattern_follows_its_bounds(self):
        self.assertTrue(g.ID.match("ab"))
        self.assertTrue(g.ID.match("a" * 32))
        self.assertFalse(g.ID.match("a" * 33))
        self.assertFalse(g.ID.match("a"))
        self.assertFalse(g.ID.match("1a"))

    def test_the_canonical_form_is_a_fixed_point(self):
        for t in self.themes:
            doc = g.canonical(t)
            self.assertEqual(doc["schema"], 1)
            self.assertEqual(g.canonical(g.normalise(json.loads(json.dumps(doc)), strict=False)), doc, t["id"])
            self.assertTrue(g.canonical_text(t).endswith("}\n"))

    def test_an_export_reads_back_as_the_theme_but_its_order(self):
        for t in self.themes:
            shape = g.export_shape(t)
            self.assertNotIn("schema", shape)
            self.assertNotIn("order", shape)
            back = g.normalise(copy.deepcopy(shape), strict=False)
            self.assertEqual(back["order"], g.IMPORT_DEFAULT_ORDER)
            self.assertEqual({**g.canonical(back), "order": t["order"]}, g.canonical(t), t["id"])
            # A bundled theme must still write every key.
            with self.assertRaises(g.ThemeError):
                g.normalise(copy.deepcopy(shape), strict=True)

    def test_an_import_clamps_its_order(self):
        raw = _raw("stone")
        raw["order"] = 10 ** 9
        self.assertEqual(g.normalise(raw, strict=False)["order"], g.ORDER_RANGE[1])

    def test_the_fixtures_are_written_for_every_theme(self):
        files = g.fixtures(self.themes)
        self.assertEqual(len(files), 2 * len(self.themes))
        for path, text in files.items():
            self.assertEqual(path.read_text(encoding="utf-8"), text, path.name)
        self.assertEqual(g.stray_fixtures(g.generate(self.themes)), [])


if __name__ == "__main__":
    unittest.main()
