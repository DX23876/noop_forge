"""The groups that say how building blocks are drawn (charts, sleepStages, rating, header, night, background), the short
form of the corners and the check every theme passes."""
import copy
import unittest

import gen_themes as g
from test_gen_themes import _raw

STAGES = {"awake": "#F2F2F2", "rem": "#A98BE0", "light": "#4A69BC", "deep": "#2B3E86"}
RATING = {k: list(v) for k, v in g.DEFAULT_RATING.items()}


def rating():
    return {k: {"light": light, "dark": dark} for k, (light, dark) in RATING.items()}


class Parity(unittest.TestCase):
    """The shared list both phones' parity tests compare with, and the scene files."""

    def test_the_complete_theme_leaves_nothing_out(self):
        values = g.resolved(g.complete_theme())
        self.assertEqual([p for p, v in values.items() if v == "null"], [])
        colours = [v for v in values.values() if v.startswith("#")]
        self.assertEqual(len(colours), len(set(colours)), "two keys share a colour, so a mix-up would pass")
        # Every value a bundled theme resolves to is one the complete theme writes too.
        for theme in g.load_themes():
            own = g.resolved(theme)
            groups = {p for p, v in own.items() if v == "null" and not p in values}
            missing = {p for p in own if p not in values and not p.startswith("scene.sky[")} - groups
            self.assertEqual(missing, set(), theme["id"])

    def test_the_complete_theme_sets_every_new_role_away_from_its_default(self):
        full = g.complete_theme()
        for group, table in g.ROLE_GROUPS.items():
            for key, (_, default, _) in table.items():
                self.assertNotEqual(full[group][key], default, (group, key))

    def test_a_scene_file_is_checked_against_its_renderer(self):
        import json
        import tempfile
        from pathlib import Path
        source = g.SCENES_DIR / "test.json"
        self.assertEqual(g.scene_text(source), source.read_text(encoding="utf-8"))
        def refused(change):
            raw = json.loads(source.read_text(encoding="utf-8"))
            change(raw)
            with tempfile.TemporaryDirectory() as d:
                path = Path(d) / "test.json"
                path.write_text(json.dumps(raw), encoding="utf-8")
                with self.assertRaises(g.ThemeError):
                    g.scene_text(path)
        refused(lambda r: r.update(renderer="shader"))
        refused(lambda r: r.update(url="https://example.org"))
        refused(lambda r: r["place"]["numbers"].pop("reach"))
        refused(lambda r: r["place"]["numbers"].update(breathSeconds=0.1))
        refused(lambda r: r["place"]["colors"].update(moon="#FFFFFF"))
        refused(lambda r: r["light"].update(side="below"))


class Roles(unittest.TestCase):
    def test_a_file_without_the_groups_has_none(self):
        for theme in g.load_themes():
            for group in (*g.ROLE_GROUPS, "sleepStages", "rating", "background"):
                if (theme["id"], group) == ("forge-heat", "sleepStages"):
                    continue   # the one shipped theme with stage colours of its own
                if theme["id"] != "colorful" and group in ("pulse", "burn", "age", "intake", "trail"):
                    continue   # the standard look alone keeps the app's own pulse, energy and body age
                if theme["id"] in ("tarn", "alpine", "oldtown") and group in ("background", "header"):
                    continue   # the shipped themes that stand on a place, with their figures free on it
                self.assertIsNone(theme[group], (theme["id"], group))

    def test_the_defaults_are_the_drawing_before_the_groups(self):
        charts = {k: d for k, (_, d, _) in g.ROLE_GROUPS["charts"].items()}
        self.assertEqual(charts, {"line": "data", "lineWidth": 2.5, "endPoint": True, "gridWidth": 0.5,
                                  "rangeOpacity": 0.16, "pastOpacity": 0.4, "barRadius": None, "estimated": "dashed"})
        self.assertEqual({k: d for k, (_, d, _) in g.ROLE_GROUPS["header"].items()},
                         {"surface": "plain", "figureWeight": None, "figureWidth": "standard", "scores": "rings"})
        self.assertEqual(g.ROLE_GROUPS["night"]["top"][1], "standard")
        self.assertEqual((g.DEFAULT_STAGE_MARK, g.DEFAULT_BACKGROUND), ("plain", "none"))

    def test_a_partial_group_takes_the_defaults(self):
        raw = {**_raw("lumen"), "charts": {"line": "neutral"}, "header": {}, "sleepStages": {"mark": "height"}}
        t = g.normalise(raw)
        self.assertEqual((t["charts"]["line"], t["charts"]["lineWidth"]), ("neutral", 2.5))
        self.assertEqual(t["header"]["surface"], "plain")
        self.assertEqual(t["sleepStages"], {"colors": None, "mark": "height"})

    def test_bad_values_are_refused(self):
        bad = [{"charts": {"line": "red"}}, {"charts": {"lineWidth": 9}}, {"charts": {"endPoint": 1}},
               {"charts": {"glow": True}}, {"header": {"figureWeight": "fat"}}, {"night": {"top": None}},
               {"sleepStages": {"colors": {"awake": "#FFFFFF"}}}, {"sleepStages": {"mark": "blink"}},
               {"rating": {"low": "#FFFFFF"}}, {"background": "scene:beach"}, {"background": "https://example.com/a.png"},
               {"background": {"scene": "test"}}]
        for extra in bad:
            with self.assertRaises(g.ThemeError, msg=str(extra)):
                g.normalise({**_raw("lumen"), **extra})

    def test_an_import_is_clamped_and_draws_without_an_unknown_scene(self):
        t = g.normalise({**_raw("lumen"), "charts": {"lineWidth": 9, "barRadius": 99}, "background": "scene:beach"},
                        strict=False)
        self.assertEqual((t["charts"]["lineWidth"], t["charts"]["barRadius"]), (5, 12))
        self.assertIsNone(t["background"])

    def test_every_group_reaches_both_catalogues(self):
        raw = {**_raw("lumen"), "charts": {"barRadius": 0}, "sleepStages": {"colors": STAGES, "mark": "pattern"},
               "rating": rating(), "header": {"figureWeight": "bold", "figureWidth": "condensed"},
               "night": {"top": "scene"}, "background": "scene:test"}
        t = g.normalise(raw)
        swift, kotlin = g.emit_swift([t]), g.emit_kotlin([t])
        for text in ("charts: ThemeCharts(line: .data, lineWidth: 2.5, endPoint: true", "barRadius: 0",
                     "mark: .pattern", "rating: ThemeRating(veryLow:", "figureWeight: .bold, figureWidth: .condensed",
                     "night: ThemeNight(top: .scene)", 'background: "scene:test"'):
            self.assertIn(text, swift)
        for text in ("charts = ThemeCharts(line = ThemeLineInk.DATA, lineWidth = 2.5f, endPoint = true", "barRadius = 0f",
                     "mark = ThemeStageMark.PATTERN", "rating = ThemeRating(veryLow =", "figureWeight = ThemeFontWeight.BOLD",
                     "night = ThemeNight(top = ThemeNightTop.SCENE)", 'background = "scene:test"'):
            self.assertIn(text, kotlin)

    def test_the_canonical_form_keeps_the_groups_and_is_a_fixed_point(self):
        raw = {**_raw("lumen"), "charts": {}, "sleepStages": {"colors": STAGES}, "rating": rating(), "night": {},
               "background": "gradient"}
        once = g.canonical(g.normalise(raw))
        self.assertEqual(once["charts"]["lineWidth"], 2.5)
        self.assertEqual(g.canonical(g.normalise(once)), once)


class ShortCorners(unittest.TestCase):
    def _radii(self, radii, strict=True):
        return g.normalise({**_raw("lumen"), "radii": radii}, strict=strict)["radii"]

    def test_four_steps_stand_for_all_fourteen(self):
        self.assertEqual(sorted(k for keys in g.RADIUS_STEPS.values() for k in keys), sorted(g.ALL_RADII))
        r = self._radii({"small": 5, "control": 9, "card": 15, "sheet": 21})
        self.assertEqual(r, {"xs": 5, "s": 5, "m": 5, "control": 9, "inner": 9, "button": 9, "card": 15, "panel": 15,
                             "l": 15, "tile": 15, "sheet": 21, "xl": 21, "feature": 21, "xxl": 21})

    def test_an_older_key_written_anyway_keeps_its_value(self):
        self.assertEqual(self._radii({"small": 5, "control": 9, "card": 15, "sheet": 21, "xxl": 30})["xxl"], 30)

    def test_the_short_form_needs_all_four(self):
        for missing in ("control", "card", "sheet"):
            radii = {"small": 5, "control": 9, "card": 15, "sheet": 21}
            del radii[missing]
            with self.assertRaises(g.ThemeError):
                self._radii(radii, strict=False)

    def test_a_file_without_small_reads_as_before(self):
        radii = {"card": 22, "inner": 12, "control": 12, "button": 16, "panel": 22}
        self.assertEqual(self._radii(radii, strict=False), {**radii, **g.RADIUS_LADDER})

    def test_the_canonical_form_never_writes_the_short_one(self):
        raw = {**_raw("lumen"), "radii": {"small": 5, "control": 9, "card": 15, "sheet": 21}}
        out = g.canonical(g.normalise(raw))["radii"]
        self.assertEqual(set(out), set(g.ALL_RADII))


class Checks(unittest.TestCase):
    def _failures(self, change):
        raw = copy.deepcopy(_raw("lumen"))
        change(raw)
        return g.contrast_failures(g.normalise(raw))

    def test_the_bundled_themes_pass(self):
        for theme in g.load_themes():
            self.assertEqual(g.contrast_failures(theme), [])

    def test_a_finding_says_what_to_change(self):
        found = self._failures(lambda t: t["colors"].update(tertiaryText="#3A3F3D"))
        self.assertTrue(found)
        line = found[0]
        for word in ("colors.tertiaryText on canvas", "contrast of ", "needs at least 4.5", "Change colors.tertiaryText.", "to #"):
            self.assertIn(word, line)

    def test_the_colour_it_suggests_passes(self):
        for fg, bg, floor in (("#3A3F3D", "#141817", 4.5), ("#BBBBBB", "#FFFFFF", 3), ("#777777", "#808080", 4.5),
                              ("#FF000080", "#101010", 3)):
            hex_text = g.suggest(fg, bg, floor)
            self.assertGreaterEqual(g.contrast_ratio(hex_text, bg), floor, (fg, bg))
        self.assertEqual(g.suggest("#777777", "#808080", 21), "")

    def test_lines_and_accents_need_three(self):
        self.assertTrue(any(f.startswith("lumen: palette.chargeLine on surface") and "at least 3." in f for f in
                            self._failures(lambda t: t["palette"].update(chargeLine="#2A302E"))))

    def test_neighbouring_stages_need_a_step_or_a_mark(self):
        close = {**STAGES, "rem": "#E6E6E6"}
        found = self._failures(lambda t: t.update(sleepStages={"colors": close}))
        self.assertEqual([f for f in found if "awake and sleepStages.colors.rem" in f and "at least 1.5" in f], found)
        self.assertEqual(len(found), 2)   # light and dark, each on its own
        self.assertEqual(self._failures(lambda t: t.update(sleepStages={"colors": close, "mark": "height"})), [])
        self.assertEqual(self._failures(lambda t: t.update(sleepStages={"colors": STAGES})), [])

    def test_the_default_rating_reads_on_every_bundled_theme(self):
        for theme in g.load_themes():
            for i, scheme in enumerate(("light", "dark")):
                if theme["scheme"] in ("system", scheme):
                    for step, pair in g.DEFAULT_RATING.items():
                        ratio = g.contrast_ratio(pair[i], theme["colors"]["surface"][scheme])
                        self.assertGreaterEqual(ratio, 3, (theme["id"], scheme, step))

    def test_the_default_rating_is_apart_from_the_rings(self):
        rings = {c[s].upper() for t in g.load_themes() for k in ("charge", "effort", "rest")
                 for c in (t["colors"][k],) for s in ("light", "dark")}
        self.assertFalse(rings & {h for v in g.DEFAULT_RATING.values() for h in v})

    def test_a_miss_never_reads_as_the_floor(self):
        self.assertEqual(g.measured(4.4999), "4.49")


if __name__ == "__main__":
    unittest.main()
