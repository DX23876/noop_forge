#!/usr/bin/env python3
"""Turns one box of the open Overture road data into the raw file the `pack` command of `routeregions-cli` reads.

Map data: (c) OpenStreetMap contributors, Overture Maps Foundation, Open Database License (ODbL 1.0). The data itself is
never committed to this repository.

    python3 -I region_from_overture.py fetch  <west> <south> <east> <north> <out.parquet>
    python3 -I region_from_overture.py raw    <in.parquet> <out.raw>

Needs pyarrow, numpy and requests. `fetch` reads only the row groups that touch the box, over plain range requests.

The raw file, little endian: per way piece between two junctions
    u64 node a, u64 node b, u8 kind, u8 surface, u8 access, u8 bridge or tunnel, u16 points, points * (i32 lat, i32 lon) in 1e-5 degrees
"""
import collections
import io
import re
import struct
import sys
import time

import numpy as np

BASE = "https://overturemaps-us-west-2.s3.amazonaws.com/"
RELEASE = "release/2026-12-16.0/theme=transportation/type=segment/"
COLUMNS = ["subtype", "class", "subclass", "road_surface", "road_flags", "access_restrictions", "connectors", "geometry", "bbox"]

# The order is the file format's (`WayKind`, `WaySurface` in Swift).
KINDS = {k: i for i, k in enumerate(["path", "footway", "track", "cycleway", "pedestrian", "living_street", "residential", "service",
                                     "unclassified", "tertiary", "secondary", "primary", "steps", "bridleway", "unknown"])}
SURFACES = {"paved": 1, "metal": 1, "paving_stones": 2, "gravel": 3, "unpaved": 3, "dirt": 4}
FOOT, RIDE_THERE, RIDE_BACK, CLOSED_AT_TIMES = 1, 2, 4, 8


def fetch(west, south, east, north, out):
    import concurrent.futures as cf
    import pyarrow as pa
    import pyarrow.compute as pc
    import pyarrow.parquet as pq
    import requests

    session = requests.Session()
    session.mount("https://", requests.adapters.HTTPAdapter(pool_maxsize=32, max_retries=4))

    class Remote(io.RawIOBase):
        def __init__(self, key, size):
            self.key, self.length, self.at = key, size, 0

        def seekable(self):
            return True

        def readable(self):
            return True

        def seek(self, offset, whence=0):
            self.at = {0: 0, 1: self.at, 2: self.length}[whence] + offset
            return self.at

        def tell(self):
            return self.at

        def size(self):
            return self.length

        def read(self, n=-1):
            n = self.length - self.at if n < 0 else min(n, self.length - self.at)
            if n <= 0:
                return b""
            for _ in range(5):
                try:
                    r = session.get(BASE + self.key, headers={"Range": f"bytes={self.at}-{self.at + n - 1}"}, timeout=60)
                    if r.status_code == 206 and len(r.content) == n:
                        self.at += n
                        return r.content
                except requests.RequestException:
                    pass
                time.sleep(1)
            raise OSError(f"{self.key}: range not read")

    listing = session.get(BASE + "?list-type=2&prefix=" + RELEASE, timeout=60).text
    files = [(k, int(z)) for k, z in re.findall(r"<Key>([^<]+)</Key>.*?<Size>(\d+)</Size>", listing, re.S)]

    def hits(item):
        meta = pq.ParquetFile(Remote(*item)).metadata
        columns = {meta.schema.column(i).path: i for i in range(len(meta.schema))}
        found = []
        for g in range(meta.num_row_groups):
            s = {c: meta.row_group(g).column(columns["bbox." + c]).statistics for c in ("xmin", "xmax", "ymin", "ymax")}
            if s["xmin"].min <= east and s["xmax"].max >= west and s["ymin"].min <= north and s["ymax"].max >= south:
                found.append((item, g))
        return found

    def rows(hit):
        table = pq.ParquetFile(Remote(*hit[0]), pre_buffer=True).read_row_group(hit[1], columns=COLUMNS)
        box = table["bbox"].combine_chunks()
        return table.filter(pc.and_(pc.and_(pc.less_equal(box.field("xmin"), east), pc.greater_equal(box.field("xmax"), west)),
                                    pc.and_(pc.less_equal(box.field("ymin"), north), pc.greater_equal(box.field("ymax"), south))))

    with cf.ThreadPoolExecutor(16) as pool:
        groups = [h for found in pool.map(hits, files) for h in found]
    with cf.ThreadPoolExecutor(6) as pool:
        table = pa.concat_tables(pool.map(rows, groups))
    pq.write_table(table, out)
    print(table.num_rows, "segments")
    empty = gaps(table["bbox"].combine_chunks().field("xmin").to_numpy(), table["bbox"].combine_chunks().field("ymin").to_numpy(), west, south, east, north)
    if empty:
        print("NO WAY AT ALL in %d of 100 tenths of the box, counted from the south-west (row, column): %s. Sea, or data that is missing?" % (len(empty), empty))


def gaps(x, y, west, south, east, north):
    """The tenths of the box in which no way begins."""
    seen, _, _ = np.histogram2d(y, x, bins=10, range=[[south, north], [west, east]])
    return [(int(row), int(column)) for row, column in np.argwhere(seen == 0)]


def holds(rule, at):
    between = rule.get("between")
    return not between or between[0] <= at <= between[1]


def access(kind, rules, at):
    """Who may use a piece of way: the general rule of its kind, then every rule on it, the general before the special."""
    foot = kind not in ("motorway", "trunk")
    ride = kind not in ("motorway", "trunk", "steps", "footway", "pedestrian", "bridleway")
    there = back = ride
    at_times = 0
    for special in (False, True):
        for r in sorted(rules or [], key=lambda r: bool((r.get("when") or {}).get("heading"))):
            when = r.get("when") or {}
            modes = set(when.get("mode") or ())
            if bool(modes) != special or not holds(r, at):
                continue
            if when.get("during") and r["access_type"] == "denied" and not when.get("vehicle") and not when.get("recognized") and (not modes or modes & {"foot", "bicycle", "vehicle"}):
                at_times = CLOSED_AT_TIMES
            if when.get("during") or when.get("vehicle") or when.get("recognized"):
                continue
            using = set(when.get("using") or ())
            ok = r["access_type"] != "denied"
            # A way open only to its owners' guests, customers or the forester is not open to a runner.
            if ok and using and not special:
                ok = using <= {"at_destination"} and kind not in ("service", "track")
            elif ok and using:
                continue
            heading = when.get("heading")
            if not modes and ok and not using and heading is None:
                foot = True     # "allowed" for everybody
                there = back = kind != "steps"
                continue
            if (not modes and heading is None) or "foot" in modes:
                foot = ok if heading is None else foot
            if not modes or modes & {"bicycle", "vehicle"}:
                if heading in (None, "forward"):
                    there = ok
                if heading in (None, "backward"):
                    back = ok
    who = (FOOT if foot else 0) | (RIDE_THERE if there else 0) | (RIDE_BACK if back else 0)
    return who and who | at_times


def value_at(rules, at):
    out = None
    for r in rules or []:
        if holds(r, at):
            out = r["value"]
    return out


def flags_at(rules, at):
    return {v for r in rules or [] if holds(r, at) for v in r["values"]}


def raw(source, out):
    import pyarrow.parquet as pq
    table = pq.read_table(source, columns=COLUMNS)
    nodes, place, written, dropped = {}, {}, 0, collections.Counter()
    pack_head, pack_point = struct.Struct("<QQBBBBH").pack, struct.Struct("<ii").pack
    with open(out, "wb") as f:
        for batch in table.to_batches(20_000):
            for s in batch.to_pylist():
                kind = s["class"] or "unknown"
                if s["subtype"] != "road" or kind not in KINDS:
                    dropped[kind] += 1
                    continue
                if s["subclass"] in ("driveway", "parking_aisle"):
                    dropped[s["subclass"]] += 1
                    continue
                g = s["geometry"]
                order = "<" if g[0] == 1 else ">"
                n = struct.unpack_from(order + "I", g, 5)[0]
                xy = np.frombuffer(g, dtype=order + "f8", count=2 * n, offset=9).reshape(-1, 2)
                step = np.hypot(np.diff(xy[:, 0]) * np.cos(np.radians(xy[0, 1])), np.diff(xy[:, 1]))
                along = np.concatenate([[0], np.cumsum(step)])
                if along[-1] <= 0:
                    continue
                along /= along[-1]
                joints = sorted((c["at"], c["connector_id"]) for c in s["connectors"])
                for (a, ida), (b, idb) in zip(joints, joints[1:]):
                    if b - a <= 1e-9:
                        continue
                    mid = (a + b) / 2
                    flags = flags_at(s["road_flags"], mid)
                    if flags & {"is_under_construction", "is_abandoned", "is_indoor"}:
                        dropped["flags"] += 1
                        continue
                    who = access(kind, s["access_restrictions"], mid)
                    if who == 0:
                        dropped["closed"] += 1
                        continue
                    ends = []
                    for at, name in ((a, ida), (b, idb)):
                        node = nodes.setdefault(name, len(nodes))
                        if node not in place:
                            place[node] = (int(round(float(np.interp(at, along, xy[:, 1])) * 1e5)), int(round(float(np.interp(at, along, xy[:, 0])) * 1e5)))
                        ends.append(node)
                    inner = (along > a + 1e-9) & (along < b - 1e-9)
                    points = [place[ends[0]]] + [(int(round(y * 1e5)), int(round(x * 1e5))) for x, y in xy[inner]] + [place[ends[1]]]
                    if len(points) > 65_535:
                        raise ValueError("a way with too many points")
                    f.write(pack_head(ends[0], ends[1], KINDS[kind], SURFACES.get(value_at(s["road_surface"], mid), 0), who,
                                      1 if flags & {"is_bridge", "is_tunnel"} else 0, len(points)))
                    f.write(b"".join(pack_point(*p) for p in points))
                    written += 1
    print(written, "pieces,", len(nodes), "junctions, left out:", dropped.most_common(12))


if __name__ == "__main__":
    if len(sys.argv) == 7 and sys.argv[1] == "fetch":
        fetch(*map(float, sys.argv[2:6]), sys.argv[6])
    elif len(sys.argv) == 4 and sys.argv[1] == "raw":
        raw(sys.argv[2], sys.argv[3])
    else:
        sys.exit(__doc__)
