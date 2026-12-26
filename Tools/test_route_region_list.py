"""The list of regions is made from the region files themselves, and refuses what the app would refuse."""
import importlib.util
import os
import pathlib
import tempfile
import unittest
import zlib

PATH = pathlib.Path(__file__).parent / "RouteRegions" / "scripts" / "region_list.py"
spec = importlib.util.spec_from_file_location("region_list", PATH)
region_list = importlib.util.module_from_spec(spec)
spec.loader.exec_module(region_list)


def varint(v):
    out = bytearray()
    while v >= 128:
        out.append(v & 127 | 128)
        v >>= 7
    return bytes(out + bytes([v]))


def region(name="town", date="2026-12-16", box=(5000000, -800000, 5100000, 900000), version=2):
    head = varint(len(name)) + name.encode() + varint(len(date)) + date.encode() + b"".join(varint(2 * v if v >= 0 else -2 * v - 1) for v in box) + varint(0)
    return b"NFWAYS" + bytes([version, 10]) + len(head).to_bytes(4, "little") + head + zlib.crc32(head).to_bytes(4, "little")


class RouteRegionListTest(unittest.TestCase):
    NAMES = {"town": {"country": "DE", "names": {"en": "Town"}}}

    def make(self, data, file="town.ways", names=None):
        with tempfile.TemporaryDirectory() as folder:
            with open(os.path.join(folder, file), "wb") as f:
                f.write(data)
            return region_list.make(names or self.NAMES, folder)

    def test_a_list(self):
        made = self.make(region())
        entry = made["regions"][0]
        self.assertEqual(made["format"], 1)
        self.assertEqual(entry["box"], {"south": 50.0, "west": -8.0, "north": 51.0, "east": 9.0})
        self.assertEqual((entry["id"], entry["date"], entry["file"], entry["bytes"], len(entry["sha256"])), ("town", "2026-12-16", "town.ways", len(region()), 64))

    def test_refusals(self):
        broken = bytearray(region())
        broken[15] ^= 1
        for data, file, names in [(b"something else entirely", "town.ways", None), (region(version=3), "town.ways", None), (bytes(broken), "town.ways", None),
                                  (region(), "other.ways", None), (region(date="today"), "town.ways", None), (region(), "town.ways", {"x": self.NAMES["town"]}),
                                  (region(), "town.ways", dict(self.NAMES, lost=self.NAMES["town"]))]:
            with self.assertRaises(ValueError):
                self.make(data, file, names)

    def test_the_version_is_the_one_the_app_reads(self):
        source = (PATH.parents[3] / "Packages/StrandTraining/Sources/StrandTraining/Loops/WayRegionFile.swift").read_text()
        self.assertIn("static let version = %d" % region_list.VERSION, source)


if __name__ == "__main__":
    unittest.main()
