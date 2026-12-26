#!/usr/bin/env python3
"""Makes region files and their list in one go, from a plan that names the regions.

    python3 make_regions.py <plan.json> <work folder> <out folder> [id ...]
    python3 make_regions.py --invented <work folder> <out folder>

The plan:  {"heidelberg": {"country": "DE", "names": {"en": "Heidelberg", "de": "Heidelberg"}, "box": [west, south, east, north]}}

For each region: the ways of its box from the newest Overture release, the height tiles it touches, the raw file, the finished `<id>.ways`. Then
`regions.json` with name, box, size, date, checksum and attribution of each. With ids, only those are made anew; the list is always written from every file
of the plan. What was loaded stays in the work folder, so a run that broke off goes on where it was. `fetch` needs pyarrow, numpy and requests
(`pip install pyarrow numpy requests`), making the file needs Swift. Nothing is uploaded.

`--invented` makes the small town in `example/`, without map data and without network: a way to see that everything works, and what the tests use.
"""
import array
import json
import math
import os
import re
import struct
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PACKAGE = os.path.dirname(HERE)
SIDE = 41


def script(name, *args):
    """Runs one of the scripts beside this one on its own (`-I`: no code from the folder with the data)."""
    return [sys.executable, "-I", os.path.join(HERE, name), *map(str, args)]


def run(command, **more):
    subprocess.run(command, check=True, **more)


def check(plan):
    for name, region in plan.items():
        if not re.fullmatch(r"[a-z0-9][a-z0-9-]{0,63}", name):
            raise ValueError("%r is no id: small letters, digits and hyphens" % name)
        if not region.get("names", {}).get("en") or not re.fullmatch(r"[A-Z]{2}", region.get("country", "")):
            raise ValueError("%s needs an English name and a country of two letters" % name)
        west, south, east, north = region["box"]
        if not (-180 <= west < east <= 180 and -85 <= south < north <= 85):
            raise ValueError("%s has a box that is not west, south, east, north" % name)


def pack(raw, heights, name, date, out):
    run(["swift", "build", "-c", "release", "--package-path", PACKAGE])
    tool = subprocess.run(["swift", "build", "-c", "release", "--package-path", PACKAGE, "--show-bin-path"], check=True, capture_output=True, text=True).stdout.strip()
    os.makedirs(out, exist_ok=True)
    run([os.path.join(tool, "routeregions-cli"), "pack", raw, heights, name, date, os.path.join(out, name + ".ways")])


def make(name, region, release, work, out):
    ways, raw, heights = os.path.join(work, "%s-%s.parquet" % (name, release)), os.path.join(work, name + ".raw"), os.path.join(work, "heights-" + name)
    # The box stands beside the ways: another box is another file.
    note = ways + ".box"
    known = open(note).read() if os.path.exists(note) else None
    if not os.path.exists(ways) or known != json.dumps(region["box"]):
        run(script("region_from_overture.py", "fetch", release, *region["box"], ways))
        with open(note, "w") as f:
            f.write(json.dumps(region["box"]))
    run(script("region_from_overture.py", "heights", *region["box"], heights))
    run(script("region_from_overture.py", "raw", ways, raw))
    pack(raw, heights, name, release[:10], out)


# MARK: An invented town

def town():
    """41 by 41 streets, 150 metres apart and a little bent, in the sea off West Africa where no street is. Every tenth is a main road. One path is closed
    at night, one is private, one street is one-way."""
    def place(x, y):
        bend = ((x * 7 + y * 13) % 5 - 2) * 12
        return (1.1 + (x * 150 - bend) / 111_195, 1.1 + (y * 150 + bend) / 111_195)

    out = []
    for across in (True, False):
        for line in range(SIDE):
            cells = [(i, line) if across else (line, i) for i in range(SIDE)]
            spots = [place(*c) for c in cells]
            long = [0.0]
            for (ax, ay), (bx, by) in zip(spots, spots[1:]):
                long.append(long[-1] + math.hypot((bx - ax) * math.cos(math.radians(spots[0][1])), by - ay))
            kind = "primary" if line % 10 == 0 else "track" if line % 4 == 2 else "residential"
            rules = []
            if across and line == 18:
                rules = [{"access_type": "denied", "when": {"during": "22:00-06:00"}, "between": None}]
            if across and line == 22:
                rules = [{"access_type": "denied", "when": None, "between": None}]
            if not across and line == 19:
                rules = [{"access_type": "denied", "when": {"heading": "backward", "mode": ["vehicle"]}, "between": None}]
            out.append({"subtype": "road", "class": kind, "subclass": None, "road_flags": None, "access_restrictions": rules,
                        "road_surface": [{"value": "gravel" if kind == "track" else "paved", "between": None}],
                        "connectors": [{"connector_id": "%d-%d" % c, "at": at / long[-1]} for c, at in zip(cells, long)],
                        "geometry": (b"\x01" + struct.pack("<II", 2, SIDE) + b"".join(struct.pack("<dd", *s) for s in spots)).hex()})
    return out


def hills(path):
    """A height tile with waves from west to east, the higher the further north."""
    waves = [math.sin(column / 3_600 * 2 * math.pi * 40) for column in range(3_601)]
    with open(path, "wb") as f:
        for row in range(3_601):
            high = 40 * max(0.0, min(1.0, (1 - row / 3_600 - 0.11) / 0.05))
            line = array.array("h", [int(100 + high * w) for w in waves])
            if sys.byteorder == "little":
                line.byteswap()
            f.write(line.tobytes())


INVENTED = {"invented-town": {"country": "XX", "names": {"en": "Invented town", "de": "Erfundene Stadt"}, "box": [1.1, 1.1, 1.16, 1.16]}}


def invented(work, out):
    heights = os.path.join(work, "heights")
    os.makedirs(heights, exist_ok=True)
    source, raw = os.path.join(work, "town.json"), os.path.join(work, "town.raw")
    with open(source, "w", encoding="utf-8") as f:
        json.dump(town(), f)
    hills(os.path.join(heights, "N01E001.hgt"))
    run(script("region_from_overture.py", "raw", source, raw))
    pack(raw, heights, "invented-town", "2026-01-01", out)
    return INVENTED


def main(arguments):
    if len(arguments) < 3:
        sys.exit(__doc__)
    first, work, out, only = arguments[0], arguments[1], arguments[2], arguments[3:]
    os.makedirs(work, exist_ok=True)
    if first == "--invented":
        plan = invented(work, out)
    else:
        with open(first, encoding="utf-8") as f:
            plan = json.load(f)
        check(plan)
        unknown = set(only) - set(plan)
        if unknown:
            sys.exit("not in the plan: " + ", ".join(sorted(unknown)))
        release = subprocess.run(script("region_from_overture.py", "latest"), check=True, capture_output=True, text=True).stdout.strip()
        for name in only or plan:
            print("==", name, release)
            make(name, plan[name], release, work, out)
    names = os.path.join(work, "names.json")
    with open(names, "w", encoding="utf-8") as f:
        json.dump(plan, f, ensure_ascii=False)
    run(script("region_list.py", names, out, os.path.join(out, "regions.json")))


if __name__ == "__main__":
    main(sys.argv[1:])
