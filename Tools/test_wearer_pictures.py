#!/usr/bin/env python3
"""Every photo the shared code can answer exists on both phones: the pairs of `WearerPicture` and what the Training and goal pages
stand on. A name without its file is an empty box on the iPhone and a grey one on Android."""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
APPLE = ROOT / "StrandiOS/Resources/Assets.xcassets"
ANDROID = ROOT / "android/app/src/main/res/drawable-nodpi"
PAIRS = ROOT / "Strand/Data/WearerPicture.swift"
READERS = [PAIRS, ROOT / "Strand/Data/GoalPhoto.swift", ROOT / "Strand/Screens/StudioTexts.swift", ROOT / "Strand/Screens/RacePageModel.swift"]
PHOTO = re.compile(r'"((?:goal|race|studio)Photo_\w+|trainingPlan(?:Run|Walk)\w*|dietGoal_\w+)"')


def snake(name: str) -> str:
    return re.sub(r"([a-z0-9])([A-Z])", r"\1_\2", name).lower()


class WearerPictureTests(unittest.TestCase):
    def pairs(self):
        return re.findall(r'Pair\(man: "(\w+)", woman: "(\w+)"\)', PAIRS.read_text(encoding="utf-8"))

    def test_every_name_has_its_file_on_both_phones(self):
        names = {n for f in READERS for n in PHOTO.findall(f.read_text(encoding="utf-8"))} | {n for p in self.pairs() for n in p}
        self.assertGreater(len(names), 40)
        for name in sorted(names):
            with self.subTest(name):
                self.assertTrue([f for f in (APPLE / f"{name}.imageset").glob("*") if f.suffix != ".json"], "no picture in the iPhone's catalogue")
                self.assertTrue(list(ANDROID.glob(f"{snake(name)}.*")), "no drawable")

    def test_a_picture_stands_in_one_pair_only(self):
        names = [n for p in self.pairs() for n in p]
        self.assertEqual(len(names), len(set(names)), "the first pair would win and the other never show")


if __name__ == "__main__":
    unittest.main()
