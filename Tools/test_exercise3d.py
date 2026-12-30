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


def read_move(data):
    """The header and the numbers of one movement, as moves.js reads them: each value of a bone over all pictures, then the next."""
    data = gzip.decompress(data)
    length = struct.unpack_from("<I", data)[0]
    head, body = json.loads(data[4:4 + length]), data[4 + length:]
    half, numbers = len(body) // 2, []
    for at in range(half):
        z = body[at] | body[half + at] << 8
        step = z >> 1 ^ -(z & 1)
        numbers.append(step + (numbers[-1] if at % head["n"] else 0))
    return head, numbers


class Exercise3DTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.index = json.loads((FOLDER / "index.json").read_text())
        cls.bones = json.loads((FOLDER / "bones.json").read_text())
        exercises = json.loads(CATALOG.read_text())["exercises"]
        cls.without_main = {cls.index[e["mediaId"]] for e in exercises
                            if e.get("mediaId") in cls.index and not e.get("primaryMuscleId")}
        cls.places = json.loads((FOLDER / "moves.json").read_text())
        cls.packed = (FOLDER / "moves.bin").read_bytes()
        cls.moves = {name: read_move(cls.packed[at:at + size]) for name, (at, size) in cls.places.items()}

    def test_every_figure_belongs_to_an_exercise_of_the_catalogue(self):
        known = {e["mediaId"] for e in json.loads(CATALOG.read_text())["exercises"] if e.get("mediaId")}
        self.assertTrue(self.index)
        self.assertEqual(set(self.index) - known, set())

    def test_index_and_movements_name_each_other(self):
        self.assertEqual(set(self.index.values()), set(self.moves))

    def test_the_movements_fill_their_file_without_a_gap(self):
        end = 0
        for at, size in sorted(self.places.values()):
            self.assertEqual(at, end)
            end = at + size
        self.assertEqual(end, len(self.packed))

    def test_every_movement_has_its_small_picture(self):
        self.assertEqual({p.stem for p in (FOLDER / "stills").glob("*.webp")}, set(self.places))

    def test_the_page_asks_only_for_files_that_are_there(self):
        page = (FOLDER / "app.js").read_text()
        asked = re.findall(r"(?:fetch|unzip)\(['`]([^'`]+)['`]\)", page)
        self.assertGreaterEqual(len(asked), 6)
        for name in asked:
            self.assertTrue((FOLDER / name).is_file(), name)

    def test_every_bone_hangs_on_another_up_to_the_pelvis(self):
        parents = self.bones["parents"]
        self.assertEqual(len(parents), len(self.bones["bones"]))
        self.assertEqual([self.bones["bones"][i] for i, p in enumerate(parents) if p < 0], ["sp0"])
        for i in range(len(parents)):
            seen = set()
            while i >= 0:
                self.assertNotIn(i, seen)
                seen.add(i)
                i = parents[i]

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
            n = head["n"]
            for bone in range(len(self.bones["bones"])):
                turn = [numbers[(bone * 7 + k) * n:(bone * 7 + k + 1) * n] for k in range(3, 7)]
                for picture in zip(*turn):
                    self.assertAlmostEqual(sum((v / 4096) ** 2 for v in picture), 1, delta=.01, msg=f"{name}, bone {bone}")

    def test_figure_has_all_its_parts(self):
        size = len(gzip.decompress((FOLDER / "figure.bin.gz").read_bytes()))
        for name, offset, length in json.loads((FOLDER / "figure.json").read_text())["parts"]:
            self.assertLessEqual(offset + length, size, name)

    def test_page_reads_only_from_the_app(self):
        policy = (FOLDER / "index.html").read_text()
        self.assertIn("default-src 'none'", policy)
        # 'self' is Android's own asset address, which the app answers itself.
        self.assertIn("connect-src forge3d: 'self';", policy)
        for name in ("app.js", "moves.js", "viewer.js", "orbit.js", "RoomEnvironment.js"):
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
