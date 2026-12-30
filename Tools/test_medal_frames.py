"""Every look of a medal exists in both apps: a missing frame would be an empty square on the page, and no build says so."""
import re
import unittest
from pathlib import Path

import medal_frames

ROOT = Path(__file__).resolve().parent.parent


class MedalFrameTests(unittest.TestCase):
    def test_every_area_of_the_core_has_its_frames_on_both_phones(self):
        source = (ROOT / "Packages/StrandCore/Sources/StrandCore/Medals/MedalSeries.swift").read_text(encoding="utf-8")
        areas = re.search(r"enum Area[^{]*\{\s*case ([a-z, ]+)", source).group(1).replace(" ", "").split(",")
        self.assertEqual(set(areas), set(medal_frames.AREAS))
        for name in medal_frames.names():
            self.assertTrue((ROOT / f"StrandiOS/Resources/Assets.xcassets/{name}.imageset/{name}.heic").exists(), f"iPhone: {name}")
            self.assertTrue((ROOT / f"android/app/src/main/res/drawable-nodpi/{name}.webp").exists(), f"Android: {name}")


if __name__ == "__main__":
    unittest.main()
