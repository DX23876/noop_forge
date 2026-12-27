"""The strap's state has one set of words (`StrapReadingText`), and a strap out of reach is never drawn as a fault.

Until 2026-12-27 the same strap was "Bonded · streaming" in Settings, "FULL BOND" on Live and "Connected" on Today, and
"Disconnected" in red on one page while another said "Not connected". Words of the radio may stand in logs, the change
log and Test Centre; a page a wearer reads asks `StrapLinkState` / `rememberLinkWords`.
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
# A whole text, or the start of one, that names the link in the radio's words.
OLD = re.compile(r'^(Disconnected|OFFLINE|FULL BOND|LIVE HR ONLY|Bonded\b.*|Strap bonded|Paired · idle'
                 r'|Live HR \(not fully paired\)|.*\b(is bonded|bonded connection|full bond|pairing handshake)\b.*)$')
# Not read as the strap's state: the log of changes, and the pages that show raw protocol facts on purpose.
SKIP = re.compile(r"AppChangelog|TestCentre|RawDiagnostics|/BLE/|/ble/|LogExport|Demo|StatePill\.swift")
APPLE = ["Strand", "StrandiOS", "StrandiOSWidgets", "StrandiOSShared"]
ANDROID = ROOT / "android/app/src/main"
LITERAL = re.compile(r'"((?:[^"\\]|\\.)*)"')


def code_lines(path):
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        text = line.strip()
        if not text.startswith(("//", "*", "/*")) and "log(" not in text:
            yield number, text


class StrapWords(unittest.TestCase):
    def pages(self):
        for folder in APPLE:
            yield from (ROOT / folder).rglob("*.swift")
        yield from (ANDROID / "java/com/noop/ui").rglob("*.kt")
        yield from (ANDROID / "java/com/noop/widget").rglob("*.kt")

    def test_no_page_words_the_link_itself(self):
        old_resources = {}
        for file in (ANDROID / "res/values").glob("*.xml"):
            for name, text in re.findall(r'<string name="([^"]+)"[^>]*>(.*?)</string>', file.read_text(encoding="utf-8"), re.S):
                if OLD.match(text):
                    old_resources[name] = text
        found = []
        for path in self.pages():
            if SKIP.search(str(path.relative_to(ROOT))):
                continue
            for number, line in code_lines(path):
                texts = [t for t in LITERAL.findall(line) if OLD.match(t)]
                texts += [old_resources[n] for n in re.findall(r"R\.string\.(\w+)", line) if n in old_resources]
                found += [f"{path.relative_to(ROOT)}:{number}: {t[:70]}" for t in texts]
        self.assertEqual(found, [], "\nsay it with StrapLinkState / rememberLinkWords:\n" + "\n".join(found))

    def test_a_missing_strap_is_never_red(self):
        tone = (ROOT / "Strand/Screens/SettingsView+Device.swift").read_text(encoding="utf-8")
        body = tone[tone.index("extension StrapLinkState"):][:400]
        self.assertNotIn(".critical", body)
        words = (ANDROID / "java/com/noop/ui/forge/ForgeLiveReadings.kt").read_text(encoding="utf-8")
        self.assertNotIn("Critical", words[words.index("class StrapLinkWords"):][:900])


if __name__ == "__main__":
    unittest.main()
