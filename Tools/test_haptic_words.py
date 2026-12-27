"""Every touch the phone answers goes through the app's own words (`StrandHaptic`, `ForgeHaptic`).

A direct call to the system's feedback does not know the wearer's vibration setting (`haptics.level`): with "Off" chosen
it would still be felt. The setting speaks of touches only: a cue the body waits for (a rest that is over, a phase that
changes, a pulse limit) has a switch of its own and is felt whatever the level.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
IOS = ["Strand", "StrandiOS", "Packages/StrandDesign/Sources"]
ANDROID = "android/app/src/main/java/com/noop"
CUES = ["ForgeRestTimer.kt", "ForgeStudioSessionGuided.kt", "WorkoutsController.kt"]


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
        driving = sorted(p.name for p in files if re.search(r"\.vibrate\(", code(p)))
        self.assertEqual(driving, CUES, "only a cue drives the vibrator itself; a touch is ForgeHaptic.<WORD>.play(view)")

    def test_a_cue_does_not_ask_the_level(self):
        for name in CUES:
            text = code(next((ROOT / ANDROID).rglob(name)))
            self.assertNotIn("ForgeHapticLevel", text, name)
        for path, cue in [("Strand/Screens/NativeWorkoutLoggerView.swift", "StrandHaptic.success.cue()"),
                          ("Strand/App/AppModel.swift", "StrandHaptic.warning.cue()"),
                          ("Strand/App/AppModel.swift", "StrandHaptic.light.cue()"),
                          ("StrandiOS/Forge/Studio/StudioGuidedSessionView.swift", ".strandCue(trigger: model.player.current)")]:
            self.assertIn(cue, code(ROOT / path))


if __name__ == "__main__":
    unittest.main()
