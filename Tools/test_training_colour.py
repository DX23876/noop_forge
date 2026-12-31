"""Training pages take Training's own colour, never the app's accent.

The accent is the wearer's (blue by default) and follows the tab a page was opened from. Some forty training files used
it, so the logger, its rest bar and the start page were blue inside an orange tab. A line that needs the accent says so:
`training-colour-ok: <why>`.
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
IOS = ["Strand/Screens/Training*.swift",
       "Strand/Screens/Strength*.swift",
       "Strand/Screens/Strength/*.swift",
       "Strand/Screens/Workout*.swift",
       "Strand/Screens/WorkoutLogger/*.swift",
       "Strand/Screens/Interval*.swift",
       "Strand/Screens/LiveWorkout*.swift",
       "Strand/Screens/LiveRecord*.swift",
       "Strand/Screens/ExerciseLibrary/*.swift",
       "Strand/Screens/Muscle*.swift",
       "Strand/Screens/Lift*.swift",
       "Strand/Screens/NativeWorkout*.swift",
       "Strand/App/ActiveSessionPresentation.swift"]
ANDROID = ["ForgeTraining*.kt", "ForgeStrength*.kt", "ForgeLiftLogger.kt", "ForgeLogger*.kt", "ForgeWorkout*.kt",
           "ForgeExercise*.kt"]
# The running workout, its start and its settings live outside the Forge folder and still stood in blue on 2026-12-31.
ANDROID_LIVE = ["WorkoutStart.kt", "IntervalTemplates.kt", "ActiveWorkoutReady.kt", "LiveExtrasViews.kt", "LiveWorkoutScreen.kt",
                "LiveRecordCard.kt", "WorkoutFeedbackSettings.kt", "EndWorkoutConfirmation.kt", "WorkoutSpanPicker.kt",
                "ManualWorkoutDialog.kt", "RouteCanvas.kt"]


def offenders(files, pattern):
    found, seen = [], 0
    for path in files:
        seen += 1
        for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            if re.search(pattern, line) and "training-colour-ok" not in line:
                found.append(f"{path.relative_to(ROOT)}:{number}: {line.strip()[:100]}")
    return found, seen


class TrainingColour(unittest.TestCase):
    def test_iphone_training_pages_never_use_the_accent(self):
        files = sorted({p for glob in IOS for p in ROOT.glob(glob)})
        found, seen = offenders(files, r"StrandPalette\.accent(Fill)?\b")
        self.assertGreater(seen, 60, "the file list no longer finds the training pages")
        self.assertEqual(found, [], "use StrandPalette.trainingTint or trainingTintFill")

    def test_android_training_pages_never_use_the_accent(self):
        base = ROOT / "android/app/src/main/java/com/noop/ui/forge"
        files = sorted({p for glob in ANDROID for p in base.glob(glob)} - {base / "ForgeTrainingNewDesign.kt"})
        found, seen = offenders(files, r"colors\.accent\b")
        self.assertGreater(seen, 10, "the file list no longer finds the training pages")
        self.assertEqual(found, [], "use Forge.colors.trainingAccent")

    def test_android_running_workout_never_uses_the_accent(self):
        base = ROOT / "android/app/src/main/java/com/noop/ui"
        files = [base / name for name in ANDROID_LIVE]
        found, _ = offenders(files, r"Palette\.accent\b|solidButtonColors\(\)")
        self.assertEqual(found, [], "use Palette.trainingTint")

    def test_android_solid_buttons_take_the_deeper_orange(self):
        """White on `trainingAccent` is hard to read; `trainingFill` is the same orange made for a filled button (iOS `trainingFill`)."""
        files = sorted((ROOT / "android/app/src/main/java/com/noop/ui/forge").rglob("*.kt"))
        found, _ = offenders(files, r"\.background\((if \([^)]*\) )?(Forge\.colors\.|colors\.)?trainingAccent(,| else|\))")
        self.assertEqual(found, [], "use Forge.colors.trainingFill under onTrainingAccent")


if __name__ == "__main__":
    unittest.main()
