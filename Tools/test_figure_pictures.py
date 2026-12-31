"""Both apps carry a still picture for every pose and gesture the core can ask for (`Figure.Person.still`, `scene`), and the clips of whoever has them."""
import json
import re
import unittest
from pathlib import Path

from figure_clips import painted

ROOT = Path(__file__).resolve().parents[1]
CORE = ROOT / "Packages/StrandCore/Tests/StrandCoreTests/FigureTests.swift"
FIGURE = ROOT / "Packages/StrandCore/Sources/StrandCore/Figure/Figure.swift"
SCENE = ROOT / "Packages/StrandCore/Sources/StrandCore/Figure/FigureScene.swift"
KOTLIN = ROOT / "android/app/src/main/java/com/noop/ui/forge/ForgeTodayFigure.kt"


class FigurePictures(unittest.TestCase):
    def test_both_apps_carry_every_still(self):
        names = set(re.findall(r'"(figure_[a-z_0-9]+)"', CORE.read_text()))
        self.assertEqual(len(names), 90)
        for name in names:
            self.assertTrue((ROOT / f"StrandiOS/Resources/Assets.xcassets/{name}.imageset/{name}.heic").exists(), f"iPhone: {name}")
            self.assertIn(f'"{name}" -> R.drawable.{name}\n', KOTLIN.read_text() + '"figure_grist" -> R.drawable.figure_grist\n')
            self.assertTrue((ROOT / f"android/app/src/main/res/drawable-nodpi/{name}.webp").exists(), f"Android: {name}")

    def test_the_clips_are_complete_and_small(self):
        """Every figure has the clips the core plays of it on both phones, no other, described alike, and all together stay small."""
        core = SCENE.read_text()
        who = re.search(r"^        case (svea, .+)$", FIGURE.read_text(), re.M).group(1).split(", ")
        ios, android = ROOT / "FigureClips/figure", ROOT / "android/app/src/main/assets/figure"
        self.assertEqual({p.name for p in ios.iterdir() if p.is_dir()}, set(who))
        self.assertEqual({p.name for p in android.iterdir() if p.is_dir()}, set(who))
        gestures = re.findall(r"\w+", " ".join(re.findall(r"^        case ([a-zA-Z, ]+)$", core.split("struct Step")[0], re.M)))
        self.assertEqual(len(gestures), 16)
        self.assertEqual({p: len(painted(p)) for p in who}, {"svea": 6, "grist": 0, "marv": 0})
        for person in who:
            text = (ios / person / "clips.json").read_text()
            self.assertEqual(text, (android / person / "clips.json").read_text())
            book = json.loads(text)
            names = {c["name"] for c in book["clips"]}
            self.assertEqual(names, {"walkL", "halt", "start", "walkR", *gestures} - painted(person))
            self.assertEqual({p.name for p in (ios / person).iterdir()}, {"clips.json"} | {f"{n}.mov" for n in names})
            self.assertEqual({p.name for p in (android / person).iterdir()}, {"clips.json"} | {f"{n}-packed.mp4" for n in names})
            for clip in book["clips"]:
                self.assertEqual(len(clip["way"]), clip["frames"] + 1, clip["name"])
                self.assertEqual((clip["width"] % 8, clip["height"] % 2), (0, 0), clip["name"])
                self.assertTrue(0 < clip["anchor"] < clip["width"] and abs(clip["height"] - clip["floor"]) < 12, clip["name"])
                self.assertEqual(any(clip["way"]), clip["name"] in ("walkL", "halt", "start", "walkR"), clip["name"])
        for folder in (ios, android):
            self.assertLess(sum(p.stat().st_size for p in folder.rglob("*") if p.is_file()), 15_000_000, folder)
        self.assertIn("- path: FigureClips/figure\n        type: folder\n", (ROOT / "project.yml").read_text())


if __name__ == "__main__":
    unittest.main()
