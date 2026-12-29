"""What moves in a photographed place, as one small picture for the painters of both phones (`Scenery/<id>/motion.png`).

Red is how much water, green the way it runs (an angle, a full turn from 0 to 1, a half being to the right), blue how far leaves and
grass sway. Places are given in the small picture (1024 by 1536) that the large one was cut from.

    motion_masks.py <alpine: masks.npz> <Scenery folder>
"""
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from place_pictures import lowered

SC, OX = 1024 / 600, 130
W, H = round(775 * SC), round(1536 * SC)
HALF = (W // 2, H // 2)
f = np.float32
y, x = np.mgrid[0:H, 0:W].astype(f)
y, x = (y + .5) / SC - .5, (x + .5) / SC - .5 + OX


def ramp(v, a, b):
    return np.clip((v - a) / (b - a), 0, 1)


def wide(a):
    return np.asarray(Image.fromarray(a.astype(f)).crop((OX, 0, OX + 775, 1536)).resize((W, H), Image.BICUBIC), f)


def blob(cx, cy, rx, ry):
    return np.exp(-(np.maximum(np.hypot((x - cx) / rx, (y - cy) / ry) - .6, 0) / .28) ** 2)


def save(path, water, vx, vy, sway):
    turn = np.arctan2(vy, vx) / (2 * np.pi) + .5
    v = lowered(np.stack([np.clip(water, 0, 1), turn, np.clip(sway, 0, 1)], 2))
    Image.fromarray((v * 255 + .5).astype("uint8")).resize(HALF, Image.BOX).save(path, optimize=True)


def alpine(masks, out):
    q = np.load(masks)
    q = {k: wide(q[k]) for k in q.files}
    # The meadow in front: roots stand still along its brow, everything nearer gives way more.
    brow = np.interp(x[0], [0, 130, 260, 400, 520, 640, 760, 860, 940, 1024],
                     [1318, 1300, 1255, 1225, 1190, 1160, 1120, 1090, 1070, 1050])[None]
    save(out, q["water"], q["dx"], q["dy"], ramp(y - brow, 0, 330) ** 1.1 * .9)


def oldtown(out):
    shore = [(100, 892), (160, 862), (200, 847), (293, 819), (340, 803), (357, 797), (358, 815), (421, 815), (421, 766),
             (600, 766), (600, 815), (659, 815), (659, 768), (704, 768), (705, 846), (721, 850), (721, 884), (829, 940),
             (1024, 940), (1024, 1560), (100, 1560)]
    m = Image.new("L", (W, H))
    ImageDraw.Draw(m).polygon([((px - OX) * SC, py * SC) for px, py in shore], fill=255)
    water = np.asarray(m.filter(ImageFilter.GaussianBlur(1.4)), f) / 255
    willow = blob(790, 745, 118, 125) * ramp(y, 640, 850) * ramp(868 - y, 0, 14)
    trees = np.maximum(blob(170, 660, 110, 90), blob(905, 700, 60, 80)) * .3
    save(out, water, np.zeros_like(x), np.ones_like(x), np.maximum(willow, trees) * (1 - water))


if __name__ == "__main__":
    alpine(sys.argv[1], f"{sys.argv[2]}/alpine/motion.png")
    oldtown(f"{sys.argv[2]}/oldtown/motion.png")
