"""The font manifest is what the fonts say. Skipped where fontTools is not installed."""
import importlib.util
import unittest

import gen_font_manifest


@unittest.skipUnless(importlib.util.find_spec("fontTools"), "fontTools not installed")
class ManifestTests(unittest.TestCase):
    def test_manifest_matches_the_bundled_files(self):
        self.assertEqual(0, gen_font_manifest.main(["--check"]))


if __name__ == "__main__":
    unittest.main()
