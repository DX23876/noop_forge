"""Tests for check_screen_texts.py, the gate that compares what the iPhone and Android can say on a screen."""
import json
import tempfile
import unittest
from pathlib import Path

import check_platform_parity as parity
import check_screen_texts as cst

IOS = "StrandiOS/Forge/ForgeAgeLessHero.swift"
KT = "android/app/src/main/java/com/noop/ui/forge/ForgeAgeLess.kt"
KT_PART = "android/app/src/main/java/com/noop/ui/forge/ForgeParts.kt"
XML = "android/app/src/main/res/values/strings.xml"
CORE = "Packages/StrandCore/Sources/StrandCore/Words.swift"

SWIFT = '''
struct Hero: View {
    var body: some View {
        // Text("only a comment")
        Text("\\(nights) of \\(need) nights")
        Text(need - nights > 0 ? String(localized: "\\(need - nights) to go") : String(localized: "Enough nights"))
        Text("Not in the catalogue yet")
        Image(systemName: "checkmark.circle")
        #if os(macOS)
        Text("Only on the Mac")
        #endif
    }
}
#Preview {
    Text("Only a preview")
}
'''
KOTLIN = '''
fun Page() {
    Text(stringResource(R.string.forge_nights))
    Part(StudioText.t("Enough nights"))
}
'''


class Fixture(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.root = Path(self._tmp.name)
        self.addCleanup(self._tmp.cleanup)
        self.files = {
            IOS: SWIFT, KT: KOTLIN, KT_PART: 'fun Part(t: String) { Text("$n to go") }', CORE: 'let a = "x"',
            XML: '<resources><string name="forge_nights">From %1$d of your nights</string></resources>',
            cst.CATALOGUE: json.dumps({"strings": {k: {} for k in
                ("%lld of %lld nights", "%lld to go", "Enough nights", "Only on the Mac", "Only a preview", "only a comment")}}),
        }

    def tree(self):
        for path, text in self.files.items():
            (self.root / path).parent.mkdir(parents=True, exist_ok=True)
            (self.root / path).write_text(text, encoding="utf-8")
        map_path = self.root / "map.json"
        map_path.write_text(json.dumps({"enforced_from": "2000-01-01T00:00:00Z", "groups": {"ageless": {"ios": [IOS], "android": [KT]}}}))
        return cst.Tree(self.root, list(self.files), parity.load_map(map_path))

    def texts(self):
        return [m["text"] for m in self.tree().missing("ageless")]

    def baseline(self, entries, ceiling=0):
        self.files[f"{cst.BASELINE}/ageless.json"] = cst.dump_baseline({"open_at_most": ceiling, "texts": entries})


class MissingTests(Fixture):
    def test_the_ageless_case_is_found(self):
        # "From 12 of your nights" is another sentence than "12 of 30 nights": the state was missing for weeks.
        self.assertIn("{} of {} nights", self.texts())

    def test_a_text_the_catalogue_does_not_know_yet_counts(self):
        self.assertIn("Not in the catalogue yet", self.texts())

    def test_what_android_says_is_not_missing(self):
        # A key through StudioText.t in the group's file, and a literal in a file whose function that file calls.
        self.assertNotIn("Enough nights", self.texts())
        self.assertNotIn("{} to go", self.texts())

    def test_mac_previews_comments_and_symbols_do_not_count(self):
        found = self.texts()
        for text in ("Only on the Mac", "Only a preview", "only a comment", "checkmark.circle"):
            self.assertNotIn(text, found)

    def test_the_same_key_on_android_settles_it(self):
        self.files[KT] += '\nfun Building() { Text(StudioText.t("%lld of %lld nights", nights, need)) }'
        self.assertNotIn("{} of {} nights", self.texts())

    def test_a_sentence_of_the_core_settles_it(self):
        self.files[CORE] = 'let a = String(localized: "\\(n) of \\(m) nights")'
        self.assertNotIn("{} of {} nights", self.texts())

    def test_an_iphone_only_group_asks_for_nothing(self):
        tree = self.tree()
        tree.map["groups"]["ageless"]["iphone_only"] = "no such device"
        self.assertEqual(tree.missing("ageless"), [])


class BaselineTests(Fixture):
    def entries(self, why):
        return [{"text": t, "file": "ForgeAgeLessHero.swift", "why": why} for t in ("{} of {} nights", "Not in the catalogue yet")]

    def test_a_new_text_fails_and_names_screen_text_and_file(self):
        problem = cst.check(self.tree(), ["ageless"])[0]
        for part in ("ageless", "{} of {} nights", IOS):
            self.assertIn(part, problem)

    def test_a_reason_settles_it(self):
        self.baseline(self.entries("words: From 12 of your nights"))
        self.assertEqual(cst.check(self.tree(), ["ageless"]), [])

    def test_a_kind_without_reason_fails(self):
        for why in ("words:", "iphone", "gap: ", "nothing to do"):
            self.baseline(self.entries(why), ceiling=2)
            self.assertTrue(cst.check(self.tree(), ["ageless"]), why)

    def test_open_and_gap_stay_under_the_ceiling(self):
        self.baseline(self.entries("open"), ceiling=2)
        self.assertEqual(cst.check(self.tree(), ["ageless"]), [])
        self.baseline(self.entries("gap: the count of nights"), ceiling=1)
        self.assertTrue(cst.check(self.tree(), ["ageless"]))

    def test_a_settled_entry_is_named_and_pruned_with_its_place_under_the_ceiling(self):
        self.files[KT] += '\nfun Building() { Text(StudioText.t("%lld of %lld nights", nights, need)) }'
        self.baseline(self.entries("open"), ceiling=2)
        tree = self.tree()
        self.assertIn("--prune", cst.check(tree, ["ageless"])[0])
        self.assertEqual(cst.prune(tree, "ageless"), 1)
        self.assertEqual(cst.load_baseline(self.root, "ageless")["open_at_most"], 1)
        self.assertEqual(cst.check(tree, ["ageless"]), [])


class WordTests(unittest.TestCase):
    def has(self, android, ios):
        return cst.Pool({cst.words(android)}).has(cst.words(ios))

    def test_small_differences_are_forgiven(self):
        self.assertTrue(self.has("%1$s years younger", "years younger"))
        self.assertTrue(self.has("Nothing leaves this phone.", "Nothing leaves this iPhone"))
        self.assertTrue(self.has("Import workouts from Health Connect", "Import workouts from Apple Health"))
        self.assertTrue(self.has("%d routines", "1 routine"))
        self.assertTrue(self.has("Forge searches the food database and your own foods on this phone",
                                 "Forge searches the food database and your own foods here on this iPhone"))

    def test_other_sentences_are_not(self):
        self.assertFalse(self.has("Pace", "Your pace"))
        self.assertFalse(self.has("Your sleep debt appears after the first night", "Your age appears after 30 nights of sleep"))

    def test_literals_with_interpolations_and_joined_parts(self):
        self.assertEqual([t for _, t in cst.literals('a("x \\(f("y") + 1) z" +\n "!")')], ["x \x00 z!"])
        self.assertEqual([t for _, t in cst.literals('a("x ${f("y")} $z", \'"\', "b")', kotlin=True)], ["x \x00 \x00", "b"])


class RepositoryTests(unittest.TestCase):
    """The check itself on this tree. It reads Swift, Kotlin, resources and the core, so no path filter fits it."""

    @classmethod
    def setUpClass(cls):
        cls.tree = cst.Tree()

    def test_every_iphone_text_has_a_counterpart_or_a_reviewed_entry(self):
        problems = cst.check(self.tree, sorted(self.tree.map["groups"]))
        self.assertEqual(problems, [], "\n".join(problems[:40]) + "\n" + cst.ADVICE)

    def test_every_screen_file_with_a_text_is_in_a_group(self):
        lost = [f for f in parity.unmapped_ios(self.tree.map, self.tree.files) if self.tree.ios_texts(f)]
        self.assertEqual(lost, [], "add them to docs/fork/android/screen-map.json")

    def test_no_list_without_its_group(self):
        lists = {p.stem for p in (cst.ROOT / cst.BASELINE).glob("*.json")}
        self.assertEqual(lists - set(self.tree.map["groups"]), set())


if __name__ == "__main__":
    unittest.main()
