"""The iPhone app does not carry the Mac's asset catalogue: `project.yml` leaves `Strand/Resources/Assets.xcassets` out and
builds `StrandiOS/Resources/Assets.xcassets`. A picture that lies only in the Mac's shows as an empty grey card on the iPhone,
without an error (2026-12-31: the photos of the record day and of the movement check)."""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
# Pictures only the Mac shows. A name here says why in a comment.
MAC_ONLY: set[str] = set()


def names(catalog: str) -> set[str]:
    return {p.stem for p in (ROOT / catalog).rglob("*.imageset")}


class PictureCatalogTests(unittest.TestCase):
    def test_every_picture_of_the_mac_is_on_the_iphone(self):
        mac, phone = names("Strand/Resources/Assets.xcassets"), names("StrandiOS/Resources/Assets.xcassets")
        self.assertGreater(len(mac), 20)
        missing = sorted(mac - phone - MAC_ONLY)
        self.assertEqual(missing, [], "move them to StrandiOS/Resources/Assets.xcassets (copy, if the Mac shows them too)")


if __name__ == "__main__":
    unittest.main()
