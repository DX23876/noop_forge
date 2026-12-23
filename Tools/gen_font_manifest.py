#!/usr/bin/env python3
"""Measure the bundled theme fonts and write their `manifest.json`.

The manifest says what each family is: files with size and sha256, weight range, variable axis, the scripts its
character map covers and whether it has tabular figures. `Tools/gen_font_assets.py` checks the files against it and
builds the catalogues from it; the font reader for imported files (`FontFileInfo` in StrandCore) uses the same
character samples, and its test compares the two.

To add a family: put its files and `OFL.txt` under `Resources/Fonts/Bundled/<directory>/`, add an entry with
`family`, `directory`, `files` and `sourceDir` to the manifest, then run this script and `gen_font_assets.py`.

Needs fontTools (`python3 -m pip install fonttools`); nothing else in the build does.

Usage: python3 Tools/gen_font_manifest.py [--check]
"""
from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FONTS_DIR = ROOT / "Packages/StrandDesign/Sources/StrandDesign/Resources/Fonts/Bundled"

# The characters a font must have to count as covering a script. `FontScript.sampleCodePoints` in StrandCore
# mirrors these; `FontFileInfoTests` fails when the two disagree on a bundled font.
SCRIPT_SAMPLES: dict[str, list[int]] = {
    "latin": [*range(0x41, 0x5B), *range(0x61, 0x7B)],
    "latin-ext": [0x141, 0x142, 0x105, 0x119, 0x17C, 0x107, 0x144, 0x15B, 0x17A],
    "cyrillic": list(range(0x410, 0x450)),
    "greek": [*range(0x3B1, 0x3CA), 0x391, 0x3A9],
    "vietnamese": [0x1EA1, 0x1EA3, 0x1EC7, 0x1B0, 0x1A1, 0x1EF9],
}
GERMAN_POLISH = [ord(c) for c in "äöüßłąęż"]


def measure(entry: dict, fonts_dir: Path) -> dict:
    """The full manifest entry for one family, from its files."""
    from fontTools.ttLib import TTFont

    directory = fonts_dir / entry["directory"]
    characters: set[int] = set()
    variable, tabular = False, False
    weights: list[float] = []
    details = []
    for name in entry["files"]:
        path = directory / name
        data = path.read_bytes()
        details.append({"name": name, "sizeBytes": len(data), "sha256": hashlib.sha256(data).hexdigest()})
        font = TTFont(path, lazy=True)
        characters.update(font.getBestCmap())
        axes = [a for a in font["fvar"].axes if a.axisTag == "wght"] if "fvar" in font else []
        if "fvar" in font:
            for axis in axes:
                variable = True
                weights += [axis.minValue, axis.maxValue]
        else:
            weights.append(font["OS/2"].usWeightClass)
        if "GSUB" in font and font["GSUB"].table.FeatureList:
            tabular = tabular or any(r.FeatureTag == "tnum" for r in font["GSUB"].table.FeatureList.FeatureRecord)
    if not weights:  # a variable font without a weight axis
        weights = [400]
    return {
        "family": entry["family"],
        "directory": entry["directory"],
        "files": entry["files"],
        "fileDetails": details,
        "license": entry.get("license", "OFL-1.1"),
        "variable": variable,
        "weightMin": int(min(weights)),
        "weightMax": int(max(weights)),
        "scripts": [s for s, sample in SCRIPT_SAMPLES.items() if characters.issuperset(sample)],
        "hasGermanPolishGlyphs": characters.issuperset(GERMAN_POLISH),
        "tabularFigures": tabular,
        "sizeBytes": sum(d["sizeBytes"] for d in details),
        "sourceDir": entry["sourceDir"],
    }


def rendered(manifest: dict, fonts_dir: Path) -> str:
    updated = dict(manifest, families=[measure(f, fonts_dir) for f in manifest["families"]])
    return json.dumps(updated, indent=1, ensure_ascii=False)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true", help="write nothing; exit 1 when the manifest is out of date")
    args = parser.parse_args(argv)
    try:
        import fontTools  # noqa: F401
    except ImportError:
        print("fontTools is not installed: python3 -m pip install fonttools", file=sys.stderr)
        return 2
    path = FONTS_DIR / "manifest.json"
    current = path.read_text(encoding="utf-8")
    text = rendered(json.loads(current), FONTS_DIR)
    if json.loads(text) == json.loads(current):
        print("font manifest: ok")
        return 0
    if args.check:
        print("font manifest: out of date, run Tools/gen_font_manifest.py", file=sys.stderr)
        return 1
    path.write_text(text, encoding="utf-8")
    print("font manifest: written")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
