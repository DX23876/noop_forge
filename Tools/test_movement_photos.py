"""The pictures of the ready programmes and the movement check: `MovementShown.photos` names exactly the files both phones carry.

A name without its file would draw an empty tile, a file without its name would never be seen. Each stays under 150 KB.
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
APPLE = ROOT / "StrandiOS/Resources/Assets.xcassets"
ANDROID = ROOT / "android/app/src/main/res/drawable-nodpi"
LIMIT = 150_000


def listed():
    source = (ROOT / "Strand/Data/MovementShown.swift").read_text(encoding="utf-8")
    block = re.search(r"static let photos: Set<String> = \[(.*?)\n    \]", source, re.S)
    return set(re.findall(r'"([^"]+)"', block.group(1))) if block else None


def snake(name):
    """As `studioPhoto` in ForgeStudioKit.kt."""
    return re.sub(r"([a-z0-9])([A-Z])", r"\1_\2", name).lower()


class MovementPhotoTests(unittest.TestCase):
    def test_both_phones_carry_what_is_listed(self):
        names = listed()
        self.assertTrue(names, "the list in MovementShown.swift was not found or is empty")
        apple = {p.parent.name.removesuffix(".imageset").removeprefix("movementPhoto_") for p in APPLE.glob("movementPhoto_*.imageset/*.heic")}
        android = {p.stem.removeprefix("movement_photo_") for p in ANDROID.glob("movement_photo_*.webp")}
        self.assertEqual(apple, names)
        self.assertEqual(android, {snake(n) for n in names})

    def test_each_is_small(self):
        files = list(APPLE.glob("movementPhoto_*.imageset/*.heic")) + list(ANDROID.glob("movement_photo_*.webp"))
        self.assertEqual([p.name for p in files if p.stat().st_size > LIMIT], [])


if __name__ == "__main__":
    unittest.main()
