"""The Health Connect import on Android outlives the page it was started on (issue #207).

A pull to refresh ran it on the page's own scope, so changing the tab ended it half way, and every `catch` counted the
cancelled read as a failure of Health Connect. Read from the source, because no JVM test has a composition to leave.
"""
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1] / "android/app/src/main/java/com/noop"


class ImportScope(unittest.TestCase):
    def test_a_pull_does_not_run_on_the_page(self):
        text = (ROOT / "ui/AppViewModel.kt").read_text(encoding="utf-8")
        body = text[text.index("suspend fun refreshConnectedSources("):][:900]
        self.assertIn("viewModelScope.async { fetchConnectedSources(strapReady) }.await()", body)
        self.assertNotIn("fetchConnectedSources(", "".join(
            p.read_text(encoding="utf-8") for p in (ROOT / "ui").rglob("*.kt") if p.name != "AppViewModel.kt"))

    def test_every_catch_of_the_importer_lets_a_cancelled_run_end(self):
        lines = (ROOT / "ingest/HealthConnectImporter.kt").read_text(encoding="utf-8").split("\n")
        catches = [i for i, line in enumerate(lines) if re.search(r"catch \(e: Exception\)", line)]
        self.assertGreater(len(catches), 10)
        for i in catches:
            self.assertIn("e.passOnCancel()", lines[i + 1], f"HealthConnectImporter.kt:{i + 1}")


if __name__ == "__main__":
    unittest.main()
