"""Every touch the phone answers goes through the app's own words (`StrandHaptic`, `ForgeHaptic`).

A direct call to the system's feedback does not know the wearer's vibration setting (`haptics.level`): with "Off" chosen
it would still be felt. The few cues that drive Android's vibrator themselves (the rest timer, the guided session, the
interval countdown) ask `isFelt` first.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
IOS = ["Strand", "StrandiOS", "Packages/StrandDesign/Sources"]
ANDROID = "android/app/src/main/java/com/noop"


def code(path: Path) -> str:
    return "\n".join(l for l in path.read_text(encoding="utf-8").splitlines() if not l.lstrip().startswith(("//", "*", "/*")))


class HapticWordsTest(unittest.TestCase):
    def test_the_iphone_uses_the_words(self):
        direct = re.compile(r"\bsensoryFeedback\(|UI(?:Impact|Selection|Notification)FeedbackGenerator")
        found = [str(p.relative_to(ROOT)) for base in IOS for p in (ROOT / base).rglob("*.swift")
                 if p.name != "Haptics.swift" and direct.search(code(p))]
        self.assertEqual(found, [], "use StrandHaptic.<word>.play() or .strandHaptic(<word>, trigger:)")

    def test_android_uses_the_words(self):
        files = list((ROOT / ANDROID).rglob("*.kt"))
        self.assertGreater(len(files), 100)
        direct = [p.name for p in files if p.name != "ForgeHaptic.kt" and re.search(r"performHapticFeedback\(", code(p))]
        self.assertEqual(direct, [], "use ForgeHaptic.<WORD>.play(view)")
        unasked = [p.name for p in files if re.search(r"\.vibrate\(", code(p)) and "isFelt(" not in code(p)]
        self.assertEqual(unasked, [], "ask ForgeHaptic.<WORD>.isFelt(context) before driving the vibrator")


if __name__ == "__main__":
    unittest.main()
