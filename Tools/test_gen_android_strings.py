#!/usr/bin/env python3
"""Tests for `gen_android_strings.py`: Android's string resources are written from the text catalogue.

The repository tests at the end are the gate of `tools-python.yml`: the generated files are what the catalogue and
the links say, every resource is linked or explained, and a value asks for no argument its callers do not pass,
because that is a crash when the sentence is shown.
"""
from __future__ import annotations

import json
import re
import subprocess
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import gen_android_strings as gas  # noqa: E402


def unit(value: str) -> dict:
    return {"stringUnit": {"state": "translated", "value": value}}


def plural(**forms: str) -> dict:
    return {"variations": {"plural": {q: unit(v) for q, v in forms.items()}}}


CATALOGUE = {
    "Set as goal": {"localizations": {"de": unit("Als Ziel setzen")}},
    "%@ of %lld nights": {"localizations": {"de": unit("Von %2$lld Nächten %1$@")}},
    "%lld nights": {"localizations": {"en": plural(one="%lld night", other="%lld nights"),
                                      "de": plural(one="%lld Nacht", other="%lld Nächte"),
                                      "pl": plural(one="%lld noc", few="%lld noce", many="%lld nocy", other="%lld nocy.")}},
    "%lld%% of it, it's \"done\"": {"localizations": {"de": unit("%lld %% davon")}},
    "50% off": {"localizations": {"de": unit("50 % weniger")}},
    "Your Effort": {"localizations": {"en": unit("Your Strain"), "de": unit("Dein Strain")}},
}
SCORE_NAMES = {"Your Effort": {"localizations": {"de": unit("Deine Belastung")}}}


class Fixture(unittest.TestCase):
    def setUp(self):
        self._dir = tempfile.TemporaryDirectory()
        self.addCleanup(self._dir.cleanup)
        self.root = Path(self._dir.name)
        self.put(gas.CATALOGUE, json.dumps({"strings": CATALOGUE}))
        self.put(gas.SCORE_NAMES, json.dumps({"strings": SCORE_NAMES}))
        self.put(gas.LINKS, "{}")

    def put(self, path: str, text: str) -> None:
        file = self.root / path
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(text, encoding="utf-8")

    def values(self, rows: str, folder: str = "values") -> None:
        self.put(f"{gas.RES}/{folder}/strings.xml", f"<resources>\n{rows}\n</resources>\n")

    def text(self, folder: str, name: str, file: str = gas.FILE) -> str:
        root = ET.parse(self.root / gas.RES / folder / file).getroot()
        return next("|".join(i.text for i in e) if len(e) else e.text for e in root if e.get("name") == name)

    def link(self, name: str, key: str) -> None:
        source = gas.Source(self.root)
        gas.adopt(self.root, {name: gas.link_of(key, gas.by_hand(source).get(name), CATALOGUE)})

    def problems(self) -> list[str]:
        return gas.check(gas.Source(self.root))


class WritingTests(Fixture):
    def test_the_callers_order_and_types_survive_a_translation_that_turns_the_sentence(self):
        # Kotlin passes the count first and a zero-padded number; the iPhone passes them the other way round.
        self.values('<string name="n">%2$s of %1$02d nights</string>')
        self.values('<string name="n">alt</string>', "values-de")
        self.link("n", "%@ of %lld nights")
        self.assertEqual(self.text("values", "n"), "%2$s of %1$02d nights")
        self.assertEqual(self.text("values-de", "n"), "Von %1$02d Nächten %2$s")
        self.assertNotIn('"n"', (self.root / gas.RES / "values-de/strings.xml").read_text())
        self.assertEqual(self.problems(), [])

    def test_a_new_resource_needs_only_the_link(self):
        self.link("fresh", "%@ of %lld nights")
        self.assertEqual(self.text("values", "fresh"), "%1$s of %2$d nights")

    def test_plurals_have_every_form_a_language_needs(self):
        self.values('<plurals name="p"><item quantity="one">x %1$d</item><item quantity="other">x %1$d</item></plurals>')
        self.link("p", "%lld nights")
        self.assertEqual(self.text("values-de", "p"), "%1$d Nacht|%1$d Nächte")
        self.assertEqual(self.text("values-pl", "p"), "%1$d noc|%1$d noce|%1$d nocy|%1$d nocy.")

    def test_a_plain_string_shows_the_form_most_counts_take(self):
        self.values('<string name="s">%1$d nights</string>')
        self.link("s", "%lld nights")
        self.assertEqual((self.text("values-de", "s"), self.text("values-pl", "s")), ("%1$d Nächte", "%1$d nocy"))

    def test_quotes_apostrophes_and_percent_signs(self):
        self.link("a", "%lld%% of it, it's \"done\"")
        self.link("b", "50% off")
        self.assertEqual(self.text("values", "a"), "%1$d%% of it, it\\'s \\\"done\\\"")
        self.assertEqual(self.text("values-de", "b"), "50 % weniger")
        self.assertIn('name="b" formatted="false"', (self.root / gas.RES / "values-de" / gas.FILE).read_text())

    def test_the_score_names_in_the_apps_language_come_along(self):
        self.values('<string name="s">Your Strain</string>\n<string name="s__native">Your Strain</string>')
        self.values('<string name="s">x</string>\n<string name="s__native">y</string>', "values-de")
        self.link("s", "Your Effort")
        self.assertEqual(self.text("values-de", "s"), "Dein Strain")
        self.assertEqual(self.text("values-de", "s__native", gas.NATIVE_FILE), "Deine Belastung")
        self.assertEqual(self.text("values", "s__native", gas.NATIVE_FILE), "Your Strain")
        self.assertEqual(self.problems(), [])

    def test_arguments_that_do_not_fit_are_refused(self):
        self.values('<string name="n">%1$s nights</string>')
        with self.assertRaises(gas.Broken):
            self.link("n", "%@ of %lld nights")


class GateTests(Fixture):
    def test_an_edit_by_hand_and_a_moved_catalogue_are_seen(self):
        self.link("g", "Set as goal")
        file = self.root / gas.RES / "values-de" / gas.FILE
        good = file.read_text()
        file.write_text(good.replace("Als Ziel setzen", "Zum Ziel machen"))
        self.assertTrue(any("values-de" in p for p in self.problems()))
        file.write_text(good)
        self.assertEqual(self.problems(), [])
        changed = json.loads(json.dumps(CATALOGUE))
        changed["Set as goal"]["localizations"]["de"] = unit("Als Ziel nehmen")
        self.put(gas.CATALOGUE, json.dumps({"strings": changed}))
        self.assertTrue(any("values-de" in p for p in self.problems()))

    def test_a_resource_with_words_of_its_own_needs_a_link_or_a_reason(self):
        self.values('<string name="own">Allow exact alarms</string>\n<string name="app_name">Forge</string>\n'
                    '<string name="f" translatable="false">%d</string>')
        self.assertEqual(len(self.problems()), 1)
        entry = {"name": "own", "why": "android: the system asks for this permission"}
        self.put(f"{gas.LISTS}/alarms.json", gas.dump_list({"open_at_most": 0, "strings": [entry]}))
        self.assertEqual(self.problems(), [])
        for why in ("open", "android:", "because"):
            self.put(f"{gas.LISTS}/alarms.json", gas.dump_list({"open_at_most": 0, "strings": [entry | {"why": why}]}))
            self.assertEqual(len(self.problems()), 1, why)

    def test_a_link_to_a_key_the_catalogue_lost_is_named(self):
        self.put(gas.LINKS, '{"g": "Gone"}')
        self.assertTrue(any('no key "Gone"' in p for p in self.problems()))

    def test_a_commit_may_not_open_more(self):
        def git(*args: str) -> None:
            subprocess.run(["git", "-c", "user.name=t", "-c", "user.email=t@t", "-c", "core.hooksPath=/dev/null", *args],
                           cwd=self.root, check=True, capture_output=True)

        def entries(n: int) -> str:
            return gas.dump_list({"open_at_most": n, "strings": [{"name": f"s{i}", "why": "open"} for i in range(n)]})

        self.values('<string name="s0">a</string>\n<string name="s1">b</string>')
        self.put(f"{gas.LISTS}/alarms.json", entries(1))
        git("init")
        git("add", "-A")
        git("commit", "-m", "x")
        self.put(f"{gas.LISTS}/alarms.json", entries(2))
        git("add", "-A")
        source = gas.Source(self.root, staged=True)
        self.assertEqual(gas.check(source), [])
        self.assertEqual(len(gas.ceiling_problem(source)), 1)


class RepositoryTests(unittest.TestCase):
    def test_android_says_what_the_catalogue_says(self):
        problems = gas.check(gas.Source())
        self.assertEqual(problems, [], "\n".join(problems[:40]))

    def test_no_value_asks_for_an_argument_its_callers_do_not_pass(self):
        links = gas.links_of(gas.Source())
        spec = re.compile(r"%(\d+\$[-+#0,]*\d*(?:\.\d+)?[sdf])")
        for folder in gas.FOLDERS.values():
            for path in (gas.ROOT / gas.RES / folder).glob("strings_catalogue*.xml"):
                for e in ET.parse(path).getroot():
                    name = e.get("name").removesuffix(gas.NATIVE)
                    allowed = set(links[name].get("args", []))
                    for text in [e.text] if e.tag == "string" else [i.text for i in e]:
                        rest = spec.sub("", (text or "").replace("%%", ""))
                        with self.subTest(folder=folder, name=name):
                            self.assertLessEqual(set(spec.findall(text or "")), allowed)
                            self.assertTrue(text and text.strip(), "an empty text")
                            if allowed:
                                self.assertNotIn("%", rest)

    def test_every_name_stands_once_in_a_folder(self):
        for folder in gas.FOLDERS.values():
            seen: dict[str, str] = {}
            for path in sorted((gas.ROOT / gas.RES / folder).glob("*.xml")):
                for e in ET.parse(path).getroot():
                    if e.tag in ("string", "plurals"):
                        self.assertNotIn(e.get("name"), seen, f"{folder}/{path.name} and {seen.get(e.get('name'))}")
                        seen[e.get("name")] = path.name


if __name__ == "__main__":
    unittest.main()
