import tempfile
import unittest
from pathlib import Path

import check_promises as gate

NOTES = """---
whatsnew:
  items:
    - "**Not a promise here.**"
---
# 1.0
## Training
- **Route planner.** Draw your own way
  on the map.
- **Watch face.** On the iPhone only.
## Fixes
- **No crash.** Gone.
"""


class PromisesTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        for name, text in {
            "StrandiOS/Plan.swift": "struct RoutePlanner {}\n// struct OnlyAComment {}\n",
            "android/app/src/main/Plan.kt": "fun RoutePlanner() {}\n",
            "Packages/Core.swift": "func noCrash() {}\n",
        }.items():
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text, encoding="utf-8")
        self.good = {
            "Route planner": {"iphone": ["StrandiOS/Plan.swift: struct RoutePlanner"],
                              "android": ["android/app/src/main/Plan.kt: fun RoutePlanner"]},
            "Watch face": {"only": "iphone", "iphone": ["StrandiOS/Plan.swift: struct RoutePlanner"]},
            "No crash": {"core": ["Packages/Core.swift: func noCrash"]},
        }

    def found(self, **changes):
        return gate.problems(self.root, NOTES, {**self.good, **changes})

    def test_bullets_are_read_with_their_second_line_and_without_the_front_matter(self):
        self.assertEqual([title for title, _, _ in gate.promises(NOTES)], ["Route planner", "Watch face", "No crash"])
        self.assertIn("on the map", gate.promises(NOTES)[0][1])

    def test_everything_shown_passes(self):
        self.assertEqual(self.found(), [])

    def test_a_feature_without_its_android_side_stops(self):
        self.assertEqual(len(self.found(**{"Route planner": {"iphone": self.good["Route planner"]["iphone"]}})), 1)

    def test_a_feature_nobody_showed_stops(self):
        self.good.pop("Route planner")
        self.assertEqual(len(self.found()), 1)

    def test_one_phone_alone_has_to_be_named_in_the_notes(self):
        only = {"only": "iphone", "iphone": self.good["Route planner"]["iphone"]}
        self.assertEqual(len(self.found(**{"Route planner": only})), 1)

    def test_a_comment_a_wrong_place_and_a_missing_file_prove_nothing(self):
        for proof in ("StrandiOS/Plan.swift: struct OnlyAComment", "Packages/Core.swift: func noCrash", "StrandiOS/Gone.swift: struct Gone"):
            entry = {"iphone": [proof], "android": self.good["Route planner"]["android"]}
            self.assertEqual(len(self.found(**{"Route planner": entry})), 1, proof)

    def test_the_core_alone_proves_a_fix_and_no_feature(self):
        self.assertEqual(len(self.found(**{"Route planner": {"core": ["Packages/Core.swift: func noCrash"]}})), 1)

    def test_a_proof_whose_promise_is_gone_stops(self):
        self.assertEqual(len(self.found(Old=self.good["No crash"])), 1)


if __name__ == "__main__":
    unittest.main()
