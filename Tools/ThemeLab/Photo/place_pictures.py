"""The six lights of a photographed place as the apps carry them (`Scenery/<id>/<light>.heic`).

The view is set lower, so that the page's figures stand in the sky and not on roofs or rocks: the sky goes on upwards, by day
as clear sky into which the clouds thin out, at night as its own mirror, for stars show no seam. The foot that lies behind the cards
falls away. `motion.png` is lowered by the same share.

    place_pictures.py <folder with aufgang/morgen/noon/abend/daemmer/nacht.png> <Scenery folder>/<id>
"""
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image

LOWER = 0.15
LIGHTS = {"nacht": "night", "aufgang": "dawn", "morgen": "morning", "noon": "noon", "abend": "evening", "daemmer": "dusk"}


THIN = 420      # rows over which the clouds of the old top edge thin out


def clear(a, rows):
    """The sky without its clouds, `rows` above the picture and THIN rows into it, by carrying its own shades on."""
    know = a[:900].astype(float)
    dark = np.argsort(know.mean(2), 1)[:, :a.shape[1] // 4]      # the clear quarter of every row; clouds are brighter
    tone = np.take_along_axis(know, dark[..., None], 1).mean(1)
    y = np.arange(900)
    at = np.arange(-rows, THIN).astype(float)
    shown = len(at)
    at = np.where(at < 0, -140 * (1 - np.exp(at / 140)), at)      # higher up the shade changes less and less
    line = np.stack([np.polyval(np.polyfit(y, tone[:, c], 1), at) for c in range(3)], 1)
    grain = np.random.default_rng(1).normal(0, .7, (shown, a.shape[1], 1))      # so that no bands show
    return line[:, None] + grain


def lowered(a, sky=None):
    """`a` set lower by LOWER of its height. `sky`: "clear", "mirror", or None for marks, which get nothing above."""
    n = round(a.shape[0] * LOWER)
    foot = a[:a.shape[0] - n]
    if sky is None:
        return np.concatenate([np.zeros_like(a[:n]), foot])
    if sky == "mirror":
        return np.concatenate([a[1:n + 1][::-1], foot])
    c = clear(a, n)
    u = np.linspace(0, 1, THIN)[:, None, None]
    u = u * u * (3 - 2 * u)
    foot = foot.astype(float)
    foot[:THIN] = c[n:] * (1 - u) + foot[:THIN] * u
    return np.clip(np.concatenate([c[:n], foot]) + .5, 0, 255).astype("uint8")


def main(source, out):
    out = Path(out)
    with tempfile.TemporaryDirectory() as t:
        for name, light in LIGHTS.items():
            png = f"{t}/{light}.png"
            Image.fromarray(lowered(np.asarray(Image.open(Path(source) / f"{name}.png").convert("RGB")), "mirror" if light == "night" else "clear")).save(png)
            subprocess.run(["sips", "-s", "format", "heic", "-s", "formatOptions", "60", png, "--out", str(out / f"{light}.heic")],
                           check=True, capture_output=True)


if __name__ == "__main__":
    main(*sys.argv[1:3])
