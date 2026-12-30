"""The list of regions is made from the region files themselves, and refuses what the app would refuse."""
import contextlib
import importlib.util
import io
import json
import os
import pathlib
import struct
import tempfile
import unittest
import zlib

PATH = pathlib.Path(__file__).parent / "RouteRegions" / "scripts" / "region_list.py"
EXAMPLE = PATH.parents[1] / "example"


def load(name):
    spec = importlib.util.spec_from_file_location(name, PATH.with_name(name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


region_list, ways, make_regions = load("region_list"), load("region_from_overture"), load("make_regions")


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

    def test_the_attribution_is_the_one_the_app_shows(self):
        source = (PATH.parents[3] / "Packages/StrandCore/Sources/StrandCore/Routes/RouteRegions.swift").read_text(encoding="utf-8")
        shown = source[source.index("static let sources = ["):source.index("/// Under the sources")]
        self.assertEqual(shown.count("Source(name:"), len(region_list.ATTRIBUTION))
        for a in region_list.ATTRIBUTION:
            self.assertIn('Source(name: "%s", text: "%s"' % (a["name"], a["text"]), shown)

    def test_the_example_list_is_what_the_tool_writes(self):
        self.assertEqual(json.loads((EXAMPLE / "regions.json").read_text(encoding="utf-8")), region_list.make(make_regions.INVENTED, EXAMPLE))


class RouteRegionMakingTest(unittest.TestCase):
    """The way from segments to the raw file, on the invented town. Packing needs Swift: `make_regions.py --invented` does all of it."""

    def pieces(self, segments):
        with tempfile.TemporaryDirectory() as folder:
            source, out = os.path.join(folder, "s.json"), os.path.join(folder, "s.raw")
            with open(source, "w", encoding="utf-8") as f:
                json.dump(segments, f)
            with contextlib.redirect_stdout(io.StringIO()):
                ways.raw(source, out)
            data, at, found = pathlib.Path(out).read_bytes(), 0, []
            while at < len(data):
                a, b, kind, surface, access, off, n = struct.unpack_from("<QQBBBBH", data, at)
                found.append((a, b, kind, surface, access, [struct.unpack_from("<ii", data, at + 22 + 8 * i) for i in range(n)]))
                at += 22 + 8 * n
            return found

    def test_the_town(self):
        found = self.pieces(make_regions.town())
        side = make_regions.SIDE
        self.assertEqual(len(found), 2 * side * (side - 1) - (side - 1), "every street but the private one")
        access = [p[4] for p in found]
        self.assertEqual((access.count(7), access.count(7 | 8), access.count(3)), (len(found) - 2 * (side - 1), side - 1, side - 1), "open, closed at night, one-way")
        places = {}
        for a, b, _, _, _, line in found:
            for node, place in ((a, line[0]), (b, line[-1])):
                self.assertEqual(places.setdefault(node, place), place, "a junction is in one place")
        self.assertEqual(len(places), side * side)

    def test_who_may_use_a_way(self):
        def rule(kind, mode=None, **when):
            return {"access_type": kind, "when": dict(when, mode=mode) if mode or when else None, "between": None}
        for kind, rules, expected in [("path", [], 7), ("footway", [], 1), ("motorway", [], 0), ("path", [rule("denied")], 0), ("footway", [rule("allowed", ["bicycle"])], 7),
                                      ("path", [rule("denied", during="22:00-06:00")], 15), ("footway", [rule("denied", during="22:00-06:00")], 9),
                                      ("residential", [rule("denied", ["hgv"], during="22:00-06:00")], 7), ("service", [rule("denied", ["vehicle"], during="Mo-Fr")], 15),
                                      ("path", [rule("denied"), rule("denied", during="22:00-06:00")], 0)]:
            self.assertEqual(ways.access(kind, rules, 0.5), expected, (kind, rules))

    def test_holes_and_tiles(self):
        spots = [(0.05 + i / 10, 0.05 + j / 10) for i in range(10) for j in range(10) if (i, j) != (3, 7)]
        self.assertEqual(ways.gaps([s[0] for s in spots], [s[1] for s in spots], 0, 0, 1, 1), [(7, 3)], "row and column from the south-west")
        self.assertEqual(ways.tiles(8.3, 49.1, 9.1, 49.65), ["N49E008", "N49E009"])
        self.assertEqual(ways.tiles(-0.5, -0.5, 0.5, 0.5), ["S01W001", "S01E000", "N00W001", "N00E000"])

    def test_a_plan_is_checked(self):
        good = {"country": "DE", "names": {"en": "X"}, "box": [8, 49, 9, 50]}
        make_regions.check({"a-1": good})
        for plan in ("plan.json", "first.json"):
            make_regions.check(json.loads((EXAMPLE / plan).read_text(encoding="utf-8")))
        for name, change in [("A", {}), ("../a", {}), ("a", {"country": "Germany"}), ("a", {"names": {"de": "X"}}), ("a", {"box": [49, 9, 50, 8]})]:
            with self.assertRaises(ValueError):
                make_regions.check({name: dict(good, **change)})


if __name__ == "__main__":
    unittest.main()
