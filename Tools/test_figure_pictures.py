"""Both apps carry a still picture for every pose and gesture the core can ask for (`Figure.Person.still`, `scene`), and no clip is in the repository."""
import re
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CORE = ROOT / "Packages/StrandCore/Tests/StrandCoreTests/FigureTests.swift"
KOTLIN = ROOT / "android/app/src/main/java/com/noop/ui/forge/ForgeTodayFigure.kt"


class FigurePictures(unittest.TestCase):
    def test_both_apps_carry_every_still(self):
        names = set(re.findall(r'"(figure_[a-z_0-9]+)"', CORE.read_text()))
        self.assertEqual(len(names), 80)
        for name in names:
            self.assertTrue((ROOT / f"StrandiOS/Resources/Assets.xcassets/{name}.imageset/{name}.heic").exists(), f"iPhone: {name}")
            self.assertIn(f'"{name}" -> R.drawable.{name}\n', KOTLIN.read_text() + '"figure_grist" -> R.drawable.figure_grist\n')
            self.assertTrue((ROOT / f"android/app/src/main/res/drawable-nodpi/{name}.webp").exists(), f"Android: {name}")

    def test_no_clip_is_committed(self):
        files = subprocess.run(["git", "ls-files"], cwd=ROOT, capture_output=True, text=True, check=True).stdout.splitlines()
        self.assertEqual([f for f in files if f.endswith(("-packed.mp4", "clips.json")) or "/figure/" in f and f.endswith(".mov")], [])


if __name__ == "__main__":
    unittest.main()
