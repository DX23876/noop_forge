"""A text key put together at run time is not found in the generated table, and the page then shows the key itself."""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


class StudioTextKeysTests(unittest.TestCase):
    def test_no_key_is_built_from_parts(self):
        built = []
        for path in sorted((ROOT / "android/app/src/main/java").rglob("*.kt")):
            for n, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
                if re.search(r'StudioText\.t\("[^"]*\$', line):
                    built.append(f"{path.relative_to(ROOT)}:{n}")
        self.assertEqual(built, [], "write each key out, StudioText.t looks for the exact words")


if __name__ == "__main__":
    unittest.main()
