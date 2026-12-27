#!/usr/bin/env python3
"""Puts the finished clips of the figure on Today into the shape both phones read.

    python3 Tools/figure_clips.py <folder with the clips> <folder to write>

In: per clip `<name>.mov` (HEVC with alpha, iPhone) and `<name>-packed.mp4` (H.264, the colour premultiplied in the left half, the alpha as
grey in the right half, Android), 30 frames a second, pixels three times the points of a figure 164 points high, each clip cut to its own
outline. Out: the same files and `clips.json`, which says for each clip where in its picture the figure stands (`anchor`, `floor`, in pixels)
and how far it has moved since the first frame (`way`, in points, one value more than frames). Both players read nothing else about a clip,
so another figure needs another folder and no code.

A test build on the iPhone reads them with `--figure-clips <folder>` (`StrandiOS/Forge/Figure/FigureClips.swift`), one on Android from its own outer
files folder, `figure/<who>` (`ForgeFigureClips.kt`). The clips are not part of the repository.
Needs ffmpeg and ffprobe.
"""
import json
import shutil
import subprocess
import sys
from pathlib import Path

HEIGHT, SCALE, FPS = 164, 3, 30
POINTS_PER_METRE = 1224 / 2.45 * 0.4974 / SCALE
SPEED = 1.20 / FPS  # metres a frame, one double step a second
ENTER, LEAVE = ("walkL", "halt"), ("start", "walkR")


def hermite(u, a, b, s0, s1):
    return (2 * u**3 - 3 * u**2 + 1) * a + (u**3 - 2 * u**2 + u) * s0 + (-2 * u**3 + 3 * u**2) * b + (u**3 - u**2) * s1


def way(name, frames):
    """The path of the camera the clips were rendered with (`camx` in the figure's sources), in points."""
    def metres(f):
        if name == "walkL":
            return -SPEED * f
        if name == "walkR":
            return SPEED * f
        if name == "halt":
            return hermite(min(1, f / 24), 0, -0.304, -SPEED * 24, 0)
        if name == "start":
            rest = 16
            return 0 if f <= rest else hermite((f - rest) / (frames - rest), 0, 0.192, 0, SPEED * (frames - rest))
        return 0
    return [round(metres(f) * POINTS_PER_METRE, 2) for f in range(frames + 1)]


class Clip:
    def __init__(self, path):
        out = subprocess.check_output(["ffprobe", "-v", "error", "-select_streams", "v", "-show_entries", "stream=width,height", "-of", "csv=p=0", path])
        self.full, self.height = (int(v) for v in out.decode().strip().split(",")[:2])
        self.width = self.full // 2
        self.raw = subprocess.check_output(["ffmpeg", "-v", "error", "-i", path, "-f", "rawvideo", "-pix_fmt", "gray", "-"])
        self.frames = len(self.raw) // (self.full * self.height)

    def feet(self, frame):
        """(left, right, bottom, middle) of what stands on the ground in that frame."""
        frame %= self.frames
        xs, bottom = [], 0
        for y in range(int(self.height * 0.9), self.height):
            at = (frame * self.height + y) * self.full + self.width
            row = [x for x, v in enumerate(self.raw[at:at + self.width]) if v > 200]
            if row:
                xs, bottom = xs + row, y
        return min(xs), max(xs), bottom, round(sum(xs) / len(xs))


def main(source, target):
    source, target = Path(source), Path(target)
    target.mkdir(parents=True, exist_ok=True)
    clips = {p.name.removesuffix("-packed.mp4"): Clip(p) for p in sorted(source.glob("*-packed.mp4"))}
    if not clips:
        sys.exit(f"no clips in {source}")
    place = {}
    for name, clip in clips.items():
        if name not in ("walkL", "walkR"):
            # Everything else begins at rest, only the stop ends there.
            _, _, bottom, middle = clip.feet(-1 if name == "halt" else 0)
            place[name] = (middle, bottom)
    # A walk never stands still, so it is laid over the frame of the clip it joins.
    for walk, frame, joint, other in (("walkL", 0, "halt", 0), ("walkR", -1, "start", -1)):
        if walk in clips and joint in place:
            a, b = clips[walk].feet(frame), clips[joint].feet(other)
            place[walk] = (place[joint][0] + a[0] - b[0], place[joint][1] + a[2] - b[2])
    rows = []
    for name, clip in clips.items():
        if name not in place:
            sys.exit(f"{name}: nothing to join it to")
        rows.append(dict(name=name, frames=clip.frames, width=clip.width, height=clip.height, anchor=place[name][0], floor=place[name][1],
                         way=way(name, clip.frames)))
        for suffix in (".mov", "-packed.mp4"):
            shutil.copyfile(source / (name + suffix), target / (name + suffix))
        print(name, clip.frames, "frames, stands at", place[name], "goes", rows[-1]["way"][-1], "points")
    out = dict(figureHeight=HEIGHT, pixelsPerPoint=SCALE, framesPerSecond=FPS, clips=rows)
    (target / "clips.json").write_text(json.dumps(out, separators=(",", ":")) + "\n")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(*sys.argv[1:])
