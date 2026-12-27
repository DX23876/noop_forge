"""Prepare public cycling and walking controls outside the repository. See docs/fork/interval-replay.md."""
import csv
import json
import math
import sys
import zipfile
from datetime import datetime
from io import TextIOWrapper
from itertools import groupby, islice
from statistics import mean

# Early stops and split recordings per the study's data_constraints.txt.
EXCLUDED = {"ANAEROBIC": {"S06", "S16"}, "AEROBIC": {"S03", "S07", "S11"}}


def stream(archive, name, hz):
    rows = csv.reader(TextIOWrapper(archive.open(name)))
    start = datetime.fromisoformat(next(rows)[0])
    if float(next(rows)[0]) != hz:
        raise ValueError("Unexpected sampling rate")
    return start, rows


def cycling(archive):
    for name in sorted(archive.namelist()):
        if not name.endswith("/HR.csv"):
            continue
        protocol, subject, _ = name.split("/")[-3:]
        if protocol not in EXCLUDED or subject.split("_")[0] in EXCLUDED[protocol]:
            continue
        start, hr = stream(archive, name, 1)
        origin, acc = stream(archive, name[:-6] + "ACC.csv", 32)
        offset = int((start - origin).total_seconds())
        if offset < 0:
            raise ValueError("Unexpected HR offset")
        for _ in range(offset * 32):
            next(acc)
        beats, gravity = [], []
        for row in hr:
            bpm = float(row[0])
            beats.append(int(bpm + 0.5) if math.isfinite(bpm) and bpm > 0 else 0)
            block = list(islice(acc, 32))
            if len(block) == 32:
                gravity.append([sum(map(float, axis)) / (32 * 64) for axis in zip(*block)])
        yield dict(group=protocol + "-" + subject[0], beats=beats, gravity=gravity)


def walking(archive):
    for name in sorted(archive.namelist()):
        if "/Protocol/" not in name or not name.endswith(".dat"):
            continue
        with archive.open(name) as raw:
            rows = (line.split(None, 3)[:3] for line in raw)
            for label, run in groupby(rows, key=lambda row: int(row[1])):
                if label not in (4, 7):
                    continue
                samples = {}
                start = None
                for ts, _, hr in run:
                    if start is None:
                        start = float(ts)
                    second = math.floor(float(ts) - start + 1e-6)
                    bucket = samples.setdefault(second, [])
                    if math.isfinite(float(hr)) and float(hr) > 0:
                        bucket.append(float(hr))
                if second < 239:
                    continue
                beats = [int(mean(samples[i]) + 0.5) if samples.get(i) else 0 for i in range(second + 1)]
                yield dict(group="walk" if label == 4 else "nordic", beats=beats, gravity=[])


if __name__ == "__main__":
    with zipfile.ZipFile(sys.argv[1]) as bike, zipfile.ZipFile(sys.argv[2]) as pam:
        records = list(cycling(bike)) + list(walking(pam))
    with open(sys.argv[3], "x") as out:
        json.dump(records, out, allow_nan=False)
