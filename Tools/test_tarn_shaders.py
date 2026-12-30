import hashlib
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class TarnShaderTests(unittest.TestCase):
    def test_libraries_are_built_from_the_present_source(self):
        for source, library in (("scene", "tarn"), ("photo", "photo")):
            text = (ROOT / f"Scenery/{source}.metal").read_bytes()
            noted = (ROOT / f"Scenery/lib/{source}.sha256").read_text().strip()
            self.assertEqual(hashlib.sha256(text).hexdigest(), noted, "run Tools/build_tarn_shaders.sh")
            for name in (f"{library}-ios.metallib", f"{library}-sim.metallib"):
                self.assertTrue((ROOT / "Scenery/lib" / name).stat().st_size > 0, name)

    def test_both_phones_move_a_photograph_by_the_same_lines(self):
        """The painter's sums are written twice, in Metal and in Android's language, and are the same word for word. Only the
        remarks, the line breaks, the name of the read and one declaration that Android has to write as two may differ."""
        def sums(path, first, last):
            text = (ROOT / path).read_text()
            body = text[text.index(first):]
            body = re.sub(r"//[^\n]*", "", body[:body.index(";", body.index(last))])
            body = body.replace("layer.sample(", "place(").replace("; float b = ", ", b = ")
            return [line.strip() for line in " ".join(body.split()).split(";")]
        apple = sums("Scenery/photo.metal", "// Leaves and grass", "return mix(still")
        android = sums("android/app/src/main/java/com/noop/ui/forge/ThemeBackdrop.kt", "// Leaves and grass", "return mix(still")
        self.assertGreater(len(apple), 12)
        self.assertEqual(apple, android)


if __name__ == "__main__":
    unittest.main()
