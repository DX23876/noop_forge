"""The turnable exercise figure in Exercise3D/ is complete, matches the exercise catalogue and stays offline."""
import gzip
import json
import pathlib
import re
import struct
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
FOLDER = ROOT / "Exercise3D"
CATALOG = ROOT / "Packages/StrandTraining/Sources/StrandTraining/Resources/exercise-catalog.json"


def read_move(path):
    """The header and the numbers of one movement, as app.js reads them."""
    data = gzip.decompress(path.read_bytes())
    length = struct.unpack_from("<I", data)[0]
    body = data[4 + length:]
    return json.loads(data[4:4 + length]), struct.unpack(f"<{len(body) // 2}h", body)


class Exercise3DTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.index = json.loads((FOLDER / "index.json").read_text())
        cls.bones = json.loads((FOLDER / "bones.json").read_text())
        exercises = json.loads(CATALOG.read_text())["exercises"]
        cls.without_main = {cls.index[e["mediaId"]] for e in exercises
                            if e.get("mediaId") in cls.index and not e.get("primaryMuscleId")}
        cls.moves = {p.stem: read_move(p) for p in (FOLDER / "moves").glob("*.gz")}

    def test_every_figure_belongs_to_an_exercise_of_the_catalogue(self):
        known = {e["mediaId"] for e in json.loads(CATALOG.read_text())["exercises"] if e.get("mediaId")}
        self.assertTrue(self.index)
        self.assertEqual(set(self.index) - known, set())

    def test_index_and_movements_name_each_other(self):
        self.assertEqual(set(self.index.values()), set(self.moves))

    def test_the_whole_catalogue_has_figures_or_only_the_trial(self):
        """The library hides its "with a figure" filter from 1,000 figures on, so from there none may be missing."""
        known = {e["mediaId"] for e in json.loads(CATALOG.read_text())["exercises"] if e.get("mediaId")}
        if len(self.index) >= 1000:
            self.assertEqual(known - set(self.index), set())

    def test_movements_are_whole(self):
        width = len(self.bones["bones"]) * 7
        self.assertEqual(len(self.bones["rest"]), len(self.bones["bones"]))
        for name, (head, numbers) in self.moves.items():
            with self.subTest(name):
                self.assertGreater(head["n"], 1)
                self.assertEqual(len(numbers), head["n"] * width)
                self.assertEqual(len(head["cam"]), 3)
                # A plain text here instead of a list leaves the picture black.
                for group in ("main", "assist", "stretch"):
                    self.assertIsInstance(head.get(group) or [], list)
                # Running or a burpee has no single main muscle; its movement still has to light up something.
                self.assertTrue(head.get("main") or head.get("stretch") or (name in self.without_main and head.get("assist")))

    def test_rotations_are_rotations(self):
        for name, (head, numbers) in self.moves.items():
            for at in range(0, len(numbers), 7):
                size = sum((v / 32000) ** 2 for v in numbers[at + 3:at + 7])
                self.assertAlmostEqual(size, 1, delta=.01, msg=f"{name}, value {at}")

    def test_figure_has_all_its_parts(self):
        size = len(gzip.decompress((FOLDER / "figure.bin.gz").read_bytes()))
        for name, offset, length in json.loads((FOLDER / "figure.json").read_text())["parts"]:
            self.assertLessEqual(offset + length, size, name)

    def test_page_reads_only_from_the_app(self):
        policy = (FOLDER / "index.html").read_text()
        self.assertIn("default-src 'none'", policy)
        # 'self' is Android's own asset address, which the app answers itself.
        self.assertIn("connect-src forge3d: 'self';", policy)
        for name in ("app.js", "viewer.js", "orbit.js", "RoomEnvironment.js"):
            text = (FOLDER / name).read_text()
            for source in re.findall(r"""(?:from\s*|import\s*\(?\s*|fetch\()['"]([^'"]+)""", text):
                self.assertNotRegex(source, r"^(https?:)?//", name)
                self.assertTrue((FOLDER / source).is_file(), f"{name}: {source}")

    def test_licence_is_named(self):
        """Once in the acknowledgements, not under every figure, but there it has to stay."""
        entry = (ROOT / "Packages/StrandCore/Sources/StrandCore/Acknowledgements.swift").read_text(encoding="utf-8")
        entry = entry[entry.index("figureEntry = Entry("):entry.index("mediaEntry = Entry(")]
        for part in ("github.com/Charleeh/ecorche", "CC BY-SA 4.0, modified", "BodyParts3D", "CC BY 4.0", "Z-Anatomy", "MakeHuman"):
            self.assertIn(part, entry)
        self.assertIn("Acknowledgements.figureEntry.link", (ROOT / "Strand/Screens/AcknowledgementsView.swift").read_text(encoding="utf-8"))
        self.assertIn("github.com/Charleeh/ecorche", (ROOT / "ATTRIBUTION.md").read_text(encoding="utf-8"))

if __name__ == "__main__":
    unittest.main()
