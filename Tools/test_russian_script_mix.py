#!/usr/bin/env python3
"""A Russian text must not mix Latin and Cyrillic letters inside one word.

Why: a Latin "a" among Cyrillic letters ("Фaкторы") looks right and breaks search, sorting and speech output; a
word half in English ("Coachинг") reads as an untranslated leftover. Placeholders (%lld, %1$s, \\n) and the
characters that follow them ("%lldм") are not words and are skipped. Covers every text catalogue and the Android
Russian resources.
"""
import glob
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CYR = re.compile("[\u0400-\u04FF]")
LAT = re.compile("[A-Za-z]")
PLACEHOLDER = re.compile(r"%(?:\d+\$)?[-+ 0#]*\d*(?:\.\d+)?(?:ll|l|h)?[a-zA-Z@]|\\[nt]|\\u[0-9a-fA-F]{4}")


def values(node):
    if isinstance(node, dict):
        if isinstance(node.get("value"), str):
            yield node["value"]
        for v in node.values():
            yield from values(v)


def mixed(text):
    out = []
    for w in re.findall(r"\w+", PLACEHOLDER.sub(" ", text)):
        if CYR.search(w) and LAT.search(w):
            out.append(w)
    return out


class RussianScriptMix(unittest.TestCase):
    def test_no_word_mixes_latin_and_cyrillic(self):
        bad = []
        for p in sorted(ROOT.glob("**/*.xcstrings")):
            if any(x in p.parts for x in ("build", ".build", "node_modules")):
                continue
            for key, entry in json.loads(p.read_text(encoding="utf-8"))["strings"].items():
                ru = entry.get("localizations", {}).get("ru")
                for v in values(ru) if ru else []:
                    bad += [f"{p.relative_to(ROOT)} {key[:50]!r}: {w}" for w in mixed(v)]
        for p in sorted(glob.glob(str(ROOT / "android/app/src/main/res/values-ru/*.xml"))):
            text = re.sub(r"<[^>]+>", " ", Path(p).read_text(encoding="utf-8"))
            bad += [f"{Path(p).name}: {w}" for w in mixed(text)]
        self.assertEqual(bad, [], "a word with Latin and Cyrillic letters together:\n" + "\n".join(bad[:40]))


if __name__ == "__main__":
    unittest.main()
