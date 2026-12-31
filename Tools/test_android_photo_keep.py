#!/usr/bin/env python3
"""The release build throws away every drawable it cannot see used. A picture found by its name at run time is one it cannot see,
so it has to be covered by a `tools:keep` in `res/raw/keep_*.xml`. Without that the page shows a grey box, only in the release.

Two rules: a name the code holds as text and that is a drawable is kept, and a drawable that nothing names as `R.drawable.x` or
`@drawable/x` is kept (its name is put together at run time) or removed. `UNUSED` holds the ones nobody shows any more.
"""
import fnmatch
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / "android/app/src/main"
CORE = ROOT / "Packages/NoopCoreJNI/Sources/NoopCore"
# Families whose names travel as text and that also are asset names of the iPhone (`goalPhoto_run`).
BY_NAME = re.compile(r'"((?:goal|race|studio|record|skill|movement|training|setup|route|diet)(?:Photo|Plan|Goal)\w+|(?:diet|msg)_\w+)"')
UNUSED = {"gym_ready_hero"}


def snake(name: str) -> str:
    """The rule of `studioPhoto` in ForgeStudioKit.kt."""
    return re.sub(r"([a-z0-9])([A-Z])", r"\1_\2", name).lower()


def text(files) -> str:
    return "\n".join(f.read_text(encoding="utf-8") for f in files)


class AndroidPhotoKeepTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.pictures = {p.stem for p in (APP / "res").glob("drawable*/*") if p.suffix in {".webp", ".jpg", ".png"}}
        cls.keep = re.findall(r"@drawable/([\w*]+)", text((APP / "res/raw").glob("keep*.xml")))
        cls.kotlin = text((ROOT / "android/app/src/main/java").rglob("*.kt"))
        layouts = [p for p in APP.rglob("*.xml") if not p.name.startswith("keep")]
        cls.seen = set(re.findall(r"R\.drawable\.(\w+)", cls.kotlin)) | set(re.findall(r"@drawable/(\w+)", text(layouts)))

    def kept(self, name: str) -> bool:
        return any(fnmatch.fnmatchcase(name, k) for k in self.keep)

    def test_a_picture_named_as_text_is_kept(self):
        # `rglob` follows no link to a folder, but the shared files are links to files and are read.
        shared = text(p for p in CORE.rglob("*.swift") if p.exists())
        named = {snake(n) for n in BY_NAME.findall(self.kotlin + shared)} & self.pictures
        self.assertGreater(len(named), 40, "the search for names found next to nothing: the pattern no longer fits the code")
        self.assertEqual([], sorted(n for n in named if not self.kept(n)), "add the family to res/raw/keep_shared_photos.xml")

    def test_a_picture_nothing_names_is_kept_or_gone(self):
        lost = {n for n in self.pictures if n not in self.seen and not self.kept(n)}
        self.assertEqual(set(), lost - UNUSED, "found by name at run time? then keep the family; shown nowhere? then delete it")
        self.assertEqual(set(), UNUSED - lost, "no longer unused: take it out of UNUSED")


if __name__ == "__main__":
    unittest.main()
