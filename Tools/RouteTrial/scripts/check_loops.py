#!/usr/bin/env python3
"""Checks loops the trial found against the untouched source data, with none of the trial's own code.

    python3 -I check_loops.py <region.parquet> <folder of .hgt> <loops.geojson> ...

For each loop: whether it closes, its length on the globe, its climb from the height tiles every ten metres, how many of its
points lie more than 8 metres off any way in the data, the share on main roads, and bends of more than 50 degrees a kilometre.
Needs numpy and pyarrow.
"""
import json
import math
import os
import struct
import sys

import numpy as np
import pyarrow.parquet as pq

MAIN = {"primary", "secondary", "trunk", "motorway"}


def tiles(folder):
    return {(int(n[1:3]), int(n[4:7])): np.fromfile(os.path.join(folder, n), ">i2").reshape(3601, 3601)
            for n in os.listdir(folder) if n.endswith(".hgt") and n[0] == "N" and n[3] == "E"}


def height(grid, lon, lat):
    y, x = int(lat), int(lon)
    row, col = (1 - (lat - y)) * 3600, (lon - x) * 3600
    i, j = min(int(row), 3599), min(int(col), 3599)
    a, b, g = row - i, col - j, grid[y, x]
    return (g[i, j] * (1 - b) + g[i, j + 1] * b) * (1 - a) + (g[i + 1, j] * (1 - b) + g[i + 1, j + 1] * b) * a


def meters(p, q):
    a, b, d = math.radians(p[1]), math.radians(q[1]), math.radians(q[0] - p[0])
    return 2 * 6371008.8 * math.asin(math.sqrt(math.sin((b - a) / 2) ** 2 + math.cos(a) * math.cos(b) * math.sin(d / 2) ** 2))


def climb(heights):
    anchor, up = heights[0], 0.0
    for h in heights:
        if abs(h - anchor) >= 3:
            up, anchor = up + max(0, h - anchor), h
    return up


def main(source, folder, files):
    grid, parts, kinds = tiles(folder), [], []
    for row in pq.read_table(source, columns=["subtype", "class", "geometry"]).to_pylist():
        if row["subtype"] == "road":
            n = struct.unpack_from("<I", row["geometry"], 5)[0]
            xy = np.frombuffer(row["geometry"], "<f8", 2 * n, 9).reshape(-1, 2)
            parts.append(np.hstack([xy[:-1], xy[1:]]))
            kinds += [row["class"] in MAIN] * (n - 1)
    ways, kinds = np.vstack(parts), np.array(kinds)
    for name in files:
        with open(name) as f:
            features = json.load(f)["features"]
        for number, feature in enumerate(features):
            line = feature["geometry"]["coordinates"]
            length = sum(map(meters, line, line[1:]))
            dots = []
            for a, b in zip(line, line[1:]):
                n = max(1, int(meters(a, b) // 10))
                dots += [(a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n) for i in range(n)]
            smooth = np.convolve([height(grid, *p) for p in dots], np.ones(5) / 5, "valid")
            off = main_road = 0
            kx, ky, some = math.cos(math.radians(line[0][1])) * 111195, 111195, dots[::max(1, len(dots) // 250)]
            for x, y in some:
                near = ((np.minimum(ways[:, 0], ways[:, 2]) < x + .0008) & (np.maximum(ways[:, 0], ways[:, 2]) > x - .0008)
                        & (np.minimum(ways[:, 1], ways[:, 3]) < y + .0005) & (np.maximum(ways[:, 1], ways[:, 3]) > y - .0005))
                w = ways[near]
                ax, ay, dx, dy = (w[:, 0] - x) * kx, (w[:, 1] - y) * ky, (w[:, 2] - w[:, 0]) * kx, (w[:, 3] - w[:, 1]) * ky
                t = np.clip(-(ax * dx + ay * dy) / np.maximum(dx * dx + dy * dy, 1e-9), 0, 1)
                away = np.hypot(ax + t * dx, ay + t * dy)
                if len(away) == 0 or away.min() > 8:
                    off += 1
                elif kinds[near][away.argmin()]:
                    main_road += 1
            c = math.cos(math.radians(line[0][1]))
            ways_on = [math.atan2(b[1] - a[1], (b[0] - a[0]) * c) for a, b in zip(line, line[1:])]
            bends = sum(abs((b - a + math.pi) % (2 * math.pi) - math.pi) > math.radians(50) for a, b in zip(ways_on, ways_on[1:]))
            print(f"{os.path.basename(name)} {number}: closed {line[0] == line[-1]}, {length / 1000:.2f} km (says {feature['properties']['km']}), "
                  f"{climb(smooth):.0f} m up, off the map {off}/{len(some)}, main roads {100 * main_road / len(some):.0f}%, bends {bends / length * 1000:.1f} a km")


if __name__ == "__main__":
    if len(sys.argv) < 4:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2], sys.argv[3:])
