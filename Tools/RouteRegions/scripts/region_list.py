#!/usr/bin/env python3
"""Writes the list of regions the app reads (`RouteRegions.List` in StrandCore) from finished region files.

    python3 region_list.py names.json <folder with .ways files> regions.json

`names.json` says what no file knows:  {"de-south-west": {"country": "DE", "names": {"en": "...", "de": "..."}}}  A plan of `make_regions.py` will do.
Every file needs its entry there and every entry its file. Nothing goes online and nothing is uploaded.
"""
import hashlib
import json
import os
import re
import sys
import zlib

VERSION = 2
FORMAT = 1
# Who made the data, word for word as `RouteCredits.sources` in the app. The heights are those of Europe: a region elsewhere has other sources, see the
# attribution page of the height tiles, and needs its own sentences here first.
ATTRIBUTION = [
    {"name": "OpenStreetMap", "text": "© OpenStreetMap contributors. Available under the Open Database License (ODbL) 1.0.", "url": "https://www.openstreetmap.org/copyright"},
    {"name": "Overture Maps Foundation", "text": "© OpenStreetMap contributors, Overture Maps Foundation. Transportation data, Open Database License (ODbL) 1.0.",
     "url": "https://docs.overturemaps.org/attribution/"},
    {"name": "Heights", "text": "SRTM and GMTED2010 data courtesy of the U.S. Geological Survey."},
    {"name": "Heights", "text": "Produced using Copernicus data and information funded by the European Union - EU-DEM layers."},
    {"name": "Heights", "text": "© offene Daten Österreichs – Digitales Geländemodell (DGM) Österreich."},
]


def header(data):
    """Id, date and box of a region file, after its checksum. The layout stands in `WayRegionFile.swift`."""
    if data[:6] != b"NFWAYS" or len(data) < 16:
        raise ValueError("not a region file")
    if data[6] != VERSION:
        raise ValueError("version %d, expected %d" % (data[6], VERSION))
    length = int.from_bytes(data[8:12], "little")
    head = data[12:12 + length]
    if zlib.crc32(head) != int.from_bytes(data[12 + length:16 + length], "little"):
        raise ValueError("damaged header")
    at = 0

    def count():
        nonlocal at
        out = shift = 0
        while True:
            byte = head[at]
            at += 1
            out |= (byte & 127) << shift
            shift += 7
            if byte < 128:
                return out

    def signed():
        value = count()
        return value >> 1 if value % 2 == 0 else -((value + 1) >> 1)

    def text():
        nonlocal at
        n = count()
        at += n
        return head[at - n:at].decode()

    name, date = text(), text()
    south, west, north, east = (signed() / 1e5 for _ in range(4))
    return name, date, {"south": south, "west": west, "north": north, "east": east}


def make(names, folder):
    files = sorted(f for f in os.listdir(folder) if f.endswith(".ways"))
    regions = []
    for file in files:
        with open(os.path.join(folder, file), "rb") as f:
            data = f.read()
        name, date, box = header(data)
        if not re.fullmatch(r"[a-z0-9][a-z0-9.-]*", file) or file != name + ".ways":
            raise ValueError("%s holds the region %s" % (file, name))
        if not re.fullmatch(r"\d{4}-\d\d-\d\d", date):
            raise ValueError("%s has no date" % file)
        if name not in names or not names[name]["names"].get("en"):
            raise ValueError("%s has no English name" % name)
        regions.append({"id": name, "names": names[name]["names"], "country": names[name]["country"], "box": box, "date": date, "file": file,
                        "bytes": len(data), "sha256": hashlib.sha256(data).hexdigest(), "version": VERSION, "attribution": ATTRIBUTION})
    lost = set(names) - {r["id"] for r in regions}
    if lost:
        raise ValueError("no file for " + ", ".join(sorted(lost)))
    return {"format": FORMAT, "regions": regions}


if __name__ == "__main__":
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    with open(sys.argv[1], encoding="utf-8") as source:
        made = make(json.load(source), sys.argv[2])
    with open(sys.argv[3], "w", encoding="utf-8") as out:
        json.dump(made, out, ensure_ascii=False, indent=1)
    print("%d regions, %.1f MB" % (len(made["regions"]), sum(r["bytes"] for r in made["regions"]) / 1e6))
