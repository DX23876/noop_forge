#!/usr/bin/env python3
"""Puts the rendered frames of one figure into the shape both apps carry: its clips and its still pictures.

    python3 Tools/figure_clips.py <folder with the frames> svea|grist|marv [--stills-only] [--only cheer,yawn]

In: `<folder>/<clip>/f000.png` and so on, 30 frames a second, transparent, 720 by 918 pixels for 2.45 metres of height, the camera always
at the same place; `<folder>/way.json` says for the clips that walk how far they have gone at every frame, in metres, one value more than
frames.

Out, for the iPhone in `FigureClips/figure/<who>` one `<clip>.mov` each (HEVC with alpha), for Android in `android/app/src/main/assets/figure/<who>`
one `<clip>-packed.mp4` each (H.264, the colour premultiplied in the left half, the alpha as grey in the right half), both cut to the
clip's own outline and three pixels a point of a figure 164 points high. Beside them `clips.json`: where in its picture the figure stands
(`anchor`, `floor`, in pixels) and how far it has moved since the first frame (`way`, in points). Both players read nothing else about a
clip, so another figure needs another folder and no code.

The still pictures are frames of the same clips under the names the core asks for (`Figure.Person.still`, `scene`), with the feet in the
middle of the lower edge, so the end of a clip and the picture after it lie on one another. Pictures of a gesture the core calls painted
(`Figure.painted`) are drawn by hand and stay as they are.

With `--only` the clips named and the pictures taken from them are made again and all others stay; `cheer` has to be there as well, for
the place at rest.

Needs ffmpeg with VideoToolbox, cwebp, sips, numpy and Pillow, so it runs on a Mac and never in a build.
"""
import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
HEIGHT, SCALE, FPS = 164, 3, 30
METRES, SOURCE = 2.45, (720, 918)
QUALITY, ALPHA = "54", "0.6"
POINTS_PER_METRE = 1224 / METRES * 0.4974 / SCALE
WALKS = ("walkL", "walkR", "halt", "start")
GESTURES = ("cheer", "proud", "wave", "idea", "listen", "stretch", "yawn", "warmUp", "relax", "playful", "funny",
            "morning", "training", "after", "restDay", "night")
CLIPS = WALKS + GESTURES
OUTFITS = {"morning": "morning", "training": "training", "after": "after", "rest": "restDay", "night": "night"}

# The frame each picture is taken from. One that says "0" stands at rest in the clothes of that clip.
STILLS = {
    "grist": {
        "": ("cheer", 0), "calm": ("idea", 68), "calm2": ("listen", 54), "proud": ("proud", 54), "waving": ("wave", 33), "sleepy": ("yawn", 20),
        "cheer1": ("cheer", 66), "cheer2": ("cheer", 82), "stretch1": ("stretch", 58), "stretch2": ("stretch", 97), "yawn": ("yawn", 87),
        "run1": ("warmUp", 34), "run2": ("warmUp", 51), "relax": ("relax", 46), "fun1": ("playful", 64), "fun2": ("funny", 82),
        "morning": ("morning", 93), "morning2": ("morning", 37), "training": ("training", 42), "training2": ("training", 104),
        "after": ("after", 64), "after2": ("after", 107), "rest": ("restDay", 92), "rest2": ("restDay", 137), "night": ("night", 66), "night2": ("night", 88),
    },
    "marv": {
        "": ("cheer", 0), "action": ("proud", 90), "calm": ("idea", 40), "calm2": ("listen", 54), "proud": ("funny", 40), "waving": ("wave", 33), "sleepy": ("yawn", 30),
        "cheer1": ("cheer", 31), "cheer2": ("cheer", 60), "stretch1": ("stretch", 70), "stretch2": ("stretch", 106), "yawn": ("yawn", 88),
        "run1": ("warmUp", 34), "run2": ("warmUp", 70), "relax": ("relax", 60), "fun1": ("playful", 90), "fun2": ("funny", 95),
        "morning": ("morning", 60), "morning2": ("morning", 125), "training": ("training", 90), "training2": ("training", 45),
        "after": ("after", 45), "after2": ("after", 135), "rest": ("restDay", 45), "rest2": ("restDay", 88), "night": ("night", 63), "night2": ("night", 84),
    },
    "svea": {
        "": ("cheer", 0), "action": ("proud", 100), "calm": ("idea", 40), "calm2": ("listen", 54), "proud": ("funny", 40), "waving": ("wave", 40), "sleepy": ("yawn", 20),
        "cheer1": ("cheer", 33), "cheer2": ("cheer", 60), "stretch1": ("stretch", 58), "stretch2": ("stretch", 97), "yawn": ("yawn", 87),
        "run1": ("warmUp", 34), "run2": ("warmUp", 70), "fun1": ("playful", 50), "fun2": ("funny", 95),
    },
}


def painted(who):
    """The gestures the core shows of somebody in painted pictures (`Figure.painted`): they have no clip and their pictures are not made here."""
    core = (ROOT / "Packages/StrandCore/Sources/StrandCore/Figure/FigureScene.swift").read_text()
    table = re.search(r"static let painted: \[Person: Set<Gesture>\] = \[(.+)\]\n", core).group(1)
    mine = re.search(rf"\.{who}: \[([^\]]*)\]", table)
    return set(re.findall(r"\.(\w+)", mine.group(1))) if mine else set()


def size():
    k = POINTS_PER_METRE * SCALE / (SOURCE[1] / METRES)
    return round(SOURCE[0] * k), round(SOURCE[1] * k)


def read(paths):
    """Frames at the size of the app: premultiplied colour and alpha, 0 to 1."""
    import numpy as np
    from PIL import Image
    out = []
    for path in paths:
        a = np.asarray(Image.open(path).convert("RGBA"), np.float32) / 255
        a = np.dstack([a[..., :3] * a[..., 3:], a[..., 3]])
        out.append(np.dstack([np.asarray(Image.fromarray(a[..., i]).resize(size(), Image.LANCZOS)) for i in range(4)]).clip(0, 1))
    a = np.stack(out)
    a[..., 3][a[..., 3] < 0.02] = 0
    a[..., :3] = np.minimum(a[..., :3], a[..., 3:])
    return a


def feet(frame):
    """(left, right, bottom, middle) of what stands on the ground in that frame."""
    import numpy as np
    seen = frame[..., 3] > 200 / 255
    bottom = int(np.where(seen.any(1))[0][-1])
    xs = np.where(seen[int(bottom * 0.955):bottom + 1])[1]
    return int(xs.min()), int(xs.max()), bottom, round(float(xs.mean()))


def straight(a):
    import numpy as np
    alpha = np.maximum(a[..., 3:], 1e-4)
    return np.dstack([(a[..., :3] / alpha).clip(0, 1), a[..., 3]]) if a.ndim == 3 else np.concatenate([(a[..., :3] / alpha).clip(0, 1), a[..., 3:]], -1)


def encode(a, name, ios, android):
    import numpy as np
    h, w = a.shape[1:3]
    colour = ["-color_primaries", "bt709", "-color_trc", "bt709", "-colorspace", "bt709", "-movflags", "+faststart"]

    def run(kind, width, data, *options):
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-r", str(FPS), "-pix_fmt", kind, "-s", f"{width}x{h}", "-i", "-", *options],
                       input=(data * 255 + 0.5).astype(np.uint8).tobytes(), check=True)
    run("bgra", w, straight(a)[..., [2, 1, 0, 3]], "-c:v", "hevc_videotoolbox", "-allow_sw", "1", "-alpha_quality", ALPHA, "-q:v", QUALITY, "-g", "300",
        "-tag:v", "hvc1", "-pix_fmt", "bgra", *colour, str(ios / f"{name}.mov"))
    run("rgb24", 2 * w, np.concatenate([a[..., :3], np.repeat(a[..., 3:], 3, -1)], 2), "-vf", "scale=out_color_matrix=bt709:out_range=tv", "-c:v", "libx264",
        "-preset", "veryslow", "-crf", "25", "-pix_fmt", "yuv420p", "-g", "300", "-bf", "2", *colour, str(android / f"{name}-packed.mp4"))


def clips(source, who, only=()):
    import numpy as np
    ios, android = ROOT / "FigureClips/figure" / who, ROOT / "android/app/src/main/assets/figure" / who
    for folder in (ios, android):
        folder.mkdir(parents=True, exist_ok=True)
        for old in folder.iterdir() if not only else ():
            old.unlink()
    rest = feet(read([source / "cheer/f000.png"])[0])
    ways, rows, place, edges = json.loads((source / "way.json").read_text()), {}, {}, {}
    if only:
        rows = {row["name"]: row for row in json.loads((ios / "clips.json").read_text())["clips"]}
        assert not set(only) & set(WALKS), "the walks join one another: make all clips again"
    for name in (c for c in CLIPS if c not in painted(who) and (not only or c in only)):
        paths = sorted((source / name).glob("f*.png"))
        if not paths:
            sys.exit(f"no frames of {name}")
        a = read(paths)
        seen = a[..., 3].max(0) > 0
        ys, xs = np.where(seen.any(1))[0], np.where(seen.any(0))[0]
        top, bottom = max(0, ys[0] - 2), min(a.shape[1], ys[-1] + 3)
        bottom -= (bottom - top) % 2
        # A half's width is a multiple of eight, which every decoder takes.
        width = min(-(-(xs[-1] + 5 - xs[0]) // 8) * 8, a.shape[2] // 8 * 8)
        left = min(max(0, xs[0] - 2), a.shape[2] - width)
        cut = a[:, top:bottom, left:left + width]
        # The camera never moves, so whatever stands at rest stands where the still pictures do (`stills`).
        place[name] = rest[3] - left, rest[2] - top
        edges[name] = [(l - left, r - left, b - top) for l, r, b, _ in (feet(a[0]), feet(a[-1]))]
        encode(cut, name, ios, android)
        way = [round(m * POINTS_PER_METRE, 2) for m in ways.get(name, [0.0] * (len(paths) + 1))]
        assert len(way) == len(paths) + 1, name
        rows[name] = dict(name=name, frames=len(paths), width=int(width), height=int(bottom - top), anchor=0, floor=0, way=way)
        print(name, len(paths), "frames", width, "x", bottom - top, "goes", way[-1], "points", flush=True)
    # A walk never stands still, so it is laid over the frame of the clip it joins.
    for walk, frame, joint, other in (("walkL", 0, "halt", 0), ("walkR", 1, "start", 1)) if not only else ():
        a, b = edges[walk][frame], edges[joint][other]
        place[walk] = place[joint][0] + a[0] - b[0], place[joint][1] + a[2] - b[2]
    for name, (anchor, floor) in place.items():
        rows[name].update(anchor=int(anchor), floor=int(floor))
    text = json.dumps(dict(figureHeight=HEIGHT, pixelsPerPoint=SCALE, framesPerSecond=FPS, clips=list(rows.values())), separators=(",", ":")) + "\n"
    for folder in (ios, android):
        (folder / "clips.json").write_text(text)


def stills(source, who, only=()):
    import numpy as np
    from PIL import Image
    wanted = dict(STILLS[who], **{f"{look}0": (clip, 0) for look, clip in OUTFITS.items() if clip not in painted(who)})
    _, _, floor, middle = feet(read([source / "cheer/f000.png"])[0])
    with tempfile.TemporaryDirectory() as folder:
        for look, (clip, frame) in wanted.items():
            if only and clip not in only:
                continue
            a = read([source / clip / f"f{frame:03d}.png"])[0]
            seen = a[..., 3] > 0
            xs, top = np.where(seen.any(0))[0], int(np.where(seen.any(1))[0][0])
            half = max(middle - xs[0], xs[-1] - middle) + 2
            wide = np.pad(a, ((0, 0), (half, half), (0, 0)))
            picture = Image.fromarray((straight(wide[max(0, top - 2):floor, middle:middle + 2 * half]) * 255 + 0.5).astype(np.uint8), "RGBA")
            name = f"figure_{who}" + (f"_{look}" if look else "")
            png = Path(folder) / f"{name}.png"
            picture.save(png)
            assets = ROOT / f"StrandiOS/Resources/Assets.xcassets/{name}.imageset"
            assets.mkdir(exist_ok=True)
            subprocess.run(["sips", "-s", "format", "heic", "-s", "formatOptions", "70", png, "--out", assets / f"{name}.heic"], check=True, capture_output=True)
            (assets / "Contents.json").write_text('{\n  "images" : [ { "filename" : "%s.heic", "idiom" : "universal" } ],\n  "info" : { "author" : "xcode", "version" : 1 }\n}\n' % name)
            subprocess.run(["cwebp", "-quiet", "-q", "86", png, "-o", ROOT / f"android/app/src/main/res/drawable-nodpi/{name}.webp"], check=True)
    print("still pictures done")


if __name__ == "__main__":
    if len(sys.argv) < 3 or sys.argv[2] not in STILLS:
        sys.exit(__doc__)
    chosen = tuple(sys.argv[sys.argv.index("--only") + 1].split(",")) if "--only" in sys.argv else ()
    stills(Path(sys.argv[1]), sys.argv[2], chosen)
    if "--stills-only" not in sys.argv:
        clips(Path(sys.argv[1]), sys.argv[2], chosen)
