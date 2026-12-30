#!/usr/bin/env python3
"""Puts the rendered medal frames into both apps: python3 Tools/medal_frames.py <folder with area+stage(.png|b.png)>.
All are cut to one common square, so that a frame keeps its size beside the others."""
import json, pathlib, subprocess, sys, tempfile


ROOT = pathlib.Path(__file__).resolve().parent.parent
AREAS = ("strength", "endurance", "everyday", "sleep", "recovery", "nutrition", "goals", "special")
# The middle of the picture that every frame fits into, as shares of its side.
CROP = (.18, .82)
SIZE = 640


def names():
    return [f"medal_{a}_{s}{side}" for a in AREAS for s in range(1, 6) for side in ("", "_back")]


def main(folder):
    from PIL import Image
    ios = ROOT / "StrandiOS/Resources/Assets.xcassets"
    android = ROOT / "android/app/src/main/res/drawable-nodpi"
    for area in AREAS:
        for stage in range(1, 6):
            for side, name in (("", ""), ("b", "_back")):
                key = f"medal_{area}_{stage}{name}"
                im = Image.open(pathlib.Path(folder) / f"{area}{stage}{side}.png").convert("RGBA")
                a, b = (round(im.width * c) for c in CROP)
                im = im.crop((a, a, b, b)).resize((SIZE, SIZE), Image.LANCZOS)
                im.save(android / f"{key}.webp", quality=84, method=6)
                place = ios / f"{key}.imageset"
                place.mkdir(exist_ok=True)
                with tempfile.TemporaryDirectory() as t:
                    im.save(f"{t}/x.png")
                    subprocess.run(["sips", "-s", "format", "heic", "-s", "formatOptions", "75", f"{t}/x.png", "--out", str(place / f"{key}.heic")],
                                   check=True, capture_output=True)
                (place / "Contents.json").write_text(json.dumps(
                    {"images": [{"filename": f"{key}.heic", "idiom": "universal"}], "info": {"author": "xcode", "version": 1}}, indent=2) + "\n")


if __name__ == "__main__":
    main(sys.argv[1])
