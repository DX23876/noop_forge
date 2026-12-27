#!/usr/bin/env python3
"""Draws the invented lab sheets of the StrandImport tests as pictures and reads them with Tesseract.

The words with their boxes are what `LabReportScanTests` reads. Every sheet is invented; no picture is kept in the
repository, only what the recogniser made of it.

    python3 Tools/lab_scans.py OUT [--sheets DIR ...] [--models own+eng|own|deu+eng] [--psm 6 11] [--keep]

Needs Pillow, numpy, the `tesseract` program with the tessdata_fast models of the languages, and the fonts Liberation Sans
and WenQuanYi Zen Hei. A file of OUT has one word per line: text, x, y, width, height, confidence, tab separated. The
readings of one picture (page as one block, then single words) stand below each other with an empty line between them.
"""
import argparse
import os
import random
import re
import subprocess
import sys
import unicodedata
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TESTS = ROOT / "Packages/StrandImport/Tests/StrandImportTests"
MODELS = {"de": "deu", "en": "eng", "es": "spa", "fr": "fra", "it": "ita", "pt": "por", "pl": "pol", "ru": "rus",
          "zh": "chi_sim", "zh-Hant": "chi_tra", "hant": "chi_tra"}
FONTS = "/usr/share/fonts/truetype/"
SIZE = 30          # 10 point print at the three pixels a point Android draws a PDF page with
PAGE = (1785, 2526)  # A4 at the same scale


def language(path):
    name = path.stem
    for key in ("zh-Hant", "hant", "zh", "de", "en", "es", "fr", "it", "pt", "pl", "ru"):
        if re.search(r"(^|-)" + key + r"(-|$)", name):
            return key
    return "en"


def width(text):
    return sum(2 if unicodedata.east_asian_width(c) in "WF" else 1 for c in text)


def draw(text, lang):
    """The sheet on paper: cells keep the place their columns have in the text, in a proportional font."""
    from PIL import Image, ImageDraw, ImageFont
    han = lang in ("zh", "zh-Hant", "hant")
    name = "wqy/wqy-zenhei.ttc" if han else "liberation/LiberationSans-Regular.ttf"
    lines = text.rstrip("\n").split("\n")
    longest = max(width(line) for line in lines)
    size = SIZE
    step = min(size * 0.56, (PAGE[0] - 140) / max(longest, 1))
    if step < size * 0.5:
        size = max(20, int(step / 0.5))
    font = ImageFont.truetype(FONTS + name, size)
    symbols = ImageFont.truetype(FONTS + "dejavu/DejaVuSans.ttf", size)
    height = max(PAGE[1], int(len(lines) * size * 1.55) + 200)
    image = Image.new("L", (PAGE[0], height), 255)
    pen = ImageDraw.Draw(image)
    y = 90
    for line in lines:
        x_end = 0
        for match in re.finditer(r"[^\s|](?:[^|]*?[^\s|])??(?=\s{2,}|\s*\||\t|\s*$)", line):
            cell = match.group(0)
            x = max(70 + width(line[:match.start()]) * step, x_end + size * 0.9 if x_end else 0)
            for char in re.findall(r"[↑↓⇑⇓▲▼⁰¹²³⁴-⁹µμ≤≥]|[^↑↓⇑⇓▲▼⁰¹²³⁴-⁹µμ≤≥]+", cell):
                used = symbols if char[0] in "↑↓⇑⇓▲▼⁰¹²³⁴⁵⁶⁷⁸⁹≤≥" else font
                pen.text((x, y), char, fill=20, font=used)
                x += pen.textlength(char, font=used)
            x_end = x
        y += size * 1.55
    return image


def photo(image, seed):
    """A page held by hand: slightly turned, not quite from above, a shadow across it, soft and noisy."""
    import io

    import numpy as np
    from PIL import Image, ImageFilter
    dice = random.Random(seed)
    w, h = image.size
    page = Image.new("L", (w + 240, h + 240), 120)
    page.paste(image, (120, 120))
    turned = page.rotate(dice.choice([-1, 1]) * dice.uniform(0.6, 1.8), resample=Image.BICUBIC, fillcolor=120)
    w, h = turned.size
    # The far edge is a little shorter than the near one.
    k = dice.uniform(0.008, 0.02)
    corners = (w * k, h * k, 0, h, w, h, w * (1 - k), h * k * 0.5)
    turned = turned.transform((w, h), Image.QUAD, corners, resample=Image.BICUBIC)
    data = np.asarray(turned).astype("float32")
    yy, xx = np.mgrid[0:h, 0:w]
    angle, place = dice.uniform(-0.8, 0.8), dice.uniform(0.35, 0.65)
    edge = (xx / w + angle * (yy / h - 0.5) - place) * 9
    data *= 0.93 - 0.33 / (1 + np.exp(-edge))
    data += np.random.default_rng(seed).normal(0, 7, data.shape)
    out = Image.fromarray(np.clip(data, 0, 255).astype("uint8")).filter(ImageFilter.GaussianBlur(0.8))
    store = io.BytesIO()
    out.save(store, "JPEG", quality=80)
    return Image.open(io.BytesIO(store.getvalue()))


def words(picture, models, psm, extra=()):
    table = subprocess.run(["tesseract", str(picture), "-", "-l", models, "--psm", str(psm), *extra, "tsv"], check=True, capture_output=True, text=True,
                           # Its own threads slow each other down on a busy machine.
                           env={**os.environ, "OMP_THREAD_LIMIT": "1"}).stdout
    out = []
    for row in table.split("\n")[1:]:
        cells = row.split("\t")
        if len(cells) == 12 and cells[0] == "5" and cells[11].strip():
            out.append("\t".join([cells[11].strip(), *cells[6:10], str(round(float(cells[10])))]))
    return out


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("out", type=Path)
    parser.add_argument("--sheets", nargs="*", default=["LabSheets", "LabSheetsBlind", "LabSheetsBlind2", "LabSheetsBlind3", "LabSheetsBlind4"])
    parser.add_argument("--models", default="own+eng")
    parser.add_argument("--psm", type=int, nargs="*", default=[6, 11])
    parser.add_argument("--set", action="append", default=None, help="a Tesseract variable, name=value; thresholding_method=2 when none is given")
    parser.add_argument("--keep", action="store_true", help="leave the pictures in OUT")
    args = parser.parse_args()
    extra = [x for one in args.set or ["thresholding_method=2"] for x in ("-c", one)]
    args.out.mkdir(parents=True, exist_ok=True)
    for folder in args.sheets:
        for path in sorted((TESTS / folder).glob("*.txt")):
            # Torn columns are what a recogniser made of a page, not a page.
            if path.stem == "README" or "torn" in path.stem or path.stem == "awkward":
                continue
            lang, text = language(path), path.read_text(encoding="utf-8").split("=== expected\n")[0]
            own = MODELS[lang]
            models = {"own": own, "own+eng": own if own == "eng" else own + "+eng"}.get(args.models, args.models)
            clean = draw(text, lang)
            for kind, image in (("clean", clean), ("photo", photo(clean, sum(map(ord, folder + path.stem))))):
                name = f"{folder}.{path.stem}.{kind}"
                picture = args.out / (name + ".png")
                if not picture.exists():
                    image.save(picture)
                (args.out / (name + ".tsv")).write_text(
                    "\n".join("\n".join(words(picture, models, psm, extra)) + "\n" for psm in args.psm), encoding="utf-8")
                if not args.keep:
                    picture.unlink()
    return 0


if __name__ == "__main__":
    sys.exit(main())
