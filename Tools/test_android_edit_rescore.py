import pathlib
import re
import unittest

SRC = pathlib.Path(__file__).resolve().parent.parent / "android/app/src/main/java/com/noop/ui/AppViewModel.kt"


class AndroidEditRescoreTest(unittest.TestCase):
    """An edited night is scored by the shared core. The Kotlin engine returns at once while the core owns the
    scores, so a rescore that calls it changes nothing (DX23876/noop#67)."""

    def test_rescore_after_edit_reaches_the_core(self):
        body = re.search(r"private suspend fun rescoreAfterEdit\(\) \{(.*?)\n    \}", SRC.read_text(), re.S).group(1)
        code = "\n".join(l for l in body.splitlines() if not l.strip().startswith("//"))
        self.assertIn("CoreAnalysisMaintenance.rescore(", code)
        self.assertNotIn("analyzeRecent", code)


if __name__ == "__main__":
    unittest.main()
