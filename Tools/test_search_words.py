"""The search's word table (`SearchWordTable`, StrandCore) leads somewhere on both phones.

A group takes a word typed in any offered language to its English words. Those only find something when a page or a
setting carries one of them, and nothing at run time says so: a renamed search word would leave "Blutdruck" finding
nothing again. So every group has to land on a row of the iPhone's index and on one of Android's.
"""

import re
import unicodedata
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TABLE = "Packages/StrandCore/Sources/StrandCore/Search/SearchWordTable.swift"
IOS = ["StrandiOS/Forge/ForgeSearchView.swift", "StrandiOS/Forge/ForgeNavigation.swift",
       "Strand/Screens/SettingsSearchCatalog.swift"]
ANDROID = ["android/app/src/main/java/com/noop/ui/forge/ForgeMoreIndex.kt",
           "android/app/src/main/java/com/noop/ui/forge/ForgeSettingsSearch.kt"]


def words(text: str) -> str:
    folded = "".join(c for c in unicodedata.normalize("NFKD", text.lower()) if not unicodedata.combining(c))
    return " ".join(re.split(r"[^\w]+", folded)).strip()


def carried(paths: list[str]) -> list[str]:
    return [words(s) for p in paths for s in re.findall(r'"((?:[^"\\]|\\.)*)"', (ROOT / p).read_text(encoding="utf-8"))]


def finds(term: str, rows: list[str]) -> bool:
    end = "" if len(term) >= 5 else " "
    return any(f" {term}{end}" in f" {row} " for row in rows)


class SearchWordsTest(unittest.TestCase):
    def setUp(self):
        text = (ROOT / TABLE).read_text(encoding="utf-8")
        self.groups = [g.split("|") for g in re.findall(r'\.init\("([^"]+)", de:', text)]

    def test_every_group_lands_on_both_phones(self):
        self.assertGreater(len(self.groups), 60)
        ios, android = carried(IOS), carried(ANDROID)
        for group in self.groups:
            terms = [words(t) for t in group]
            self.assertTrue(any(finds(t, ios) for t in terms), f"nothing on the iPhone carries any of {group}")
            self.assertTrue(any(finds(t, android) for t in terms), f"nothing on Android carries any of {group}")


if __name__ == "__main__":
    unittest.main()
