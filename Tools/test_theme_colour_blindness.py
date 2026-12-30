#!/usr/bin/env python3
"""A theme's score colours stay apart for a colour-blind wearer.

Recovery, strain and sleep each have one colour, and beside each other they are told apart by it first. About one man in
twelve sees red and green poorly. This draws every pair as such an eye sees it (Machado, Oliveira and Fernandes 2009,
full protanopia and deuteranopia) and measures the distance in OKLab.

The scores always carry their names, so a weak pair is no fault that hides a value, but it is one a new theme should not
add. `KNOWN` holds the pairs that were weak when the check came; an entry that no longer holds must be removed.
"""

from __future__ import annotations

import json
import unittest
from itertools import combinations
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
THEMES = ROOT / "Packages/StrandDesign/Themes"
ROLES = ("charge", "effort", "rest")
FLOOR = 8.0
KNOWN: dict[tuple[str, str], str] = {
    ("anvil light", "charge/effort"): "shipped before the check; the scores carry their names",
    ("forge-heat light", "charge/effort"): "shipped before the check; the scores carry their names",
    ("lumen light", "charge/effort"): "shipped before the check; the scores carry their names",
    ("lumen dark", "charge/effort"): "shipped before the check; the scores carry their names",
    ("lumen light", "charge/rest"): "shipped before the check; the scores carry their names",
    ("lumen dark", "charge/rest"): "shipped before the check; the scores carry their names",
}

EYES = {
    "protanopia": ((0.152286, 1.052583, -0.204868), (0.114503, 0.786281, 0.099216), (-0.003882, -0.048116, 1.051998)),
    "deuteranopia": ((0.367322, 0.860646, -0.227968), (0.280085, 0.672501, 0.047413), (-0.011820, 0.042940, 0.968881)),
}


def linear(hexed: str) -> tuple[float, ...]:
    parts = (int(hexed.lstrip("#")[i:i + 2], 16) / 255 for i in (0, 2, 4))
    return tuple(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in parts)


def seen(rgb: tuple[float, ...], eye: str) -> tuple[float, ...]:
    return tuple(min(1.0, max(0.0, sum(m * c for m, c in zip(row, rgb)))) for row in EYES[eye])


def oklab(rgb: tuple[float, ...]) -> tuple[float, ...]:
    r, g, b = rgb
    l, m, s = (v ** (1 / 3) for v in (0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b,
                                      0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b,
                                      0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b))
    return (0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s, 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
            0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)


def distance(a: str, b: str, eye: str) -> float:
    one, two = (oklab(seen(linear(c), eye)) for c in (a, b))
    return 100 * sum((x - y) ** 2 for x, y in zip(one, two)) ** 0.5


def weak_pairs() -> dict[tuple[str, str], float]:
    """(theme and mode, pair) to the smallest distance any eye leaves, below the floor."""
    out: dict[tuple[str, str], float] = {}
    for path in sorted(THEMES.glob("*.json")):
        colours = json.loads(path.read_text(encoding="utf-8"))["colors"]
        for mode in ("light", "dark"):
            value = {r: c[mode] if isinstance(c := colours[r], dict) else c for r in ROLES}
            for a, b in combinations(ROLES, 2):
                least = min(distance(value[a], value[b], eye) for eye in EYES)
                if least < FLOOR:
                    out[f"{path.stem} {mode}", f"{a}/{b}"] = round(least, 1)
    return out


class ThemeColourBlindnessTests(unittest.TestCase):
    def test_the_measure_itself(self):
        self.assertAlmostEqual(distance("#123456", "#123456", "protanopia"), 0)
        self.assertLess(distance("#8A7A00", "#A86A00", "deuteranopia"), distance("#8A7A00", "#2244CC", "deuteranopia"))

    def test_no_theme_adds_a_weak_pair(self):
        new = {k: v for k, v in weak_pairs().items() if k not in KNOWN}
        self.assertEqual(new, {}, f"these score colours look alike to a colour-blind wearer (distance below {FLOOR:g}): "
                                  "make one lighter or darker, hue alone does not help")

    def test_no_entry_outlives_its_pair(self):
        self.assertEqual([k for k in KNOWN if k not in weak_pairs()], [], "repaired: remove these from KNOWN")


if __name__ == "__main__":
    unittest.main()
