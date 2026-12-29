import hashlib
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class TarnShaderTests(unittest.TestCase):
    def test_libraries_are_built_from_the_present_source(self):
        source = (ROOT / "Scenery/scene.metal").read_bytes()
        noted = (ROOT / "Scenery/lib/scene.sha256").read_text().strip()
        self.assertEqual(hashlib.sha256(source).hexdigest(), noted, "run Tools/build_tarn_shaders.sh")
        for name in ("tarn-ios.metallib", "tarn-sim.metallib"):
            self.assertTrue((ROOT / "Scenery/lib" / name).stat().st_size > 0, name)


if __name__ == "__main__":
    unittest.main()
