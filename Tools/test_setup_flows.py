"""The first setup walks the same pages on both phones.

Which pages there are and in which order is the core's `SetupFlow`, tested there. What nothing notices at run time is a page
one phone does not draw: it would stand empty. So every page of the phones has to be drawn on both, and every picture the core
names has to be in both apps.
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FLOW = ROOT / "Packages/StrandCore/Sources/StrandCore/Setup/SetupFlow.swift"
IOS = ROOT / "Strand/Onboarding/OnboardingWizard.swift"
ANDROID = ROOT / "android/app/src/main/java/com/noop/ui/OnboardingScreen.kt"
ANDROID_PAGES = ROOT / "android/app/src/main/java/com/noop/ui/forge/SetupPages.kt"
IOS_PHOTOS = ROOT / "StrandiOS/Resources/Assets.xcassets"
ANDROID_PHOTOS = ROOT / "android/app/src/main/res/drawable-nodpi"


def phone_steps() -> set[str]:
    text = FLOW.read_text(encoding="utf-8")
    body = text[text.index("enum SetupStep"):text.index("enum SetupDevice")]
    steps = {s for line in re.findall(r"^    case (.+)$", body, re.M) for s in re.findall(r"\w+", line)}
    mac = re.search(r"macOnly: Set<SetupStep> = \[(.*?)\]", text, re.S)[1]
    return steps - set(re.findall(r"\.(\w+)", mac))


def photo_names() -> set[str]:
    """The names `SetupPages.kt` maps to a drawable; `sleep` is its fallback."""
    return set(re.findall(r"R\.drawable\.setup_photo_(\w+)", ANDROID_PAGES.read_text(encoding="utf-8")))


class SetupFlows(unittest.TestCase):
    def test_both_phones_draw_every_page(self):
        steps = phone_steps()
        self.assertGreaterEqual(len(steps), 18)
        android = set(re.findall(r'^ {24}"(\w+)" -> ', ANDROID.read_text(encoding="utf-8"), re.M))
        self.assertEqual(steps, android)
        ios = set(re.findall(r"\.(\w+)", " ".join(re.findall(r"case (\.[^:]+):", IOS.read_text(encoding="utf-8")))))
        self.assertEqual(steps - ios, set())

    def test_every_photo_is_in_both_apps(self):
        names = photo_names()
        self.assertGreaterEqual(len(names), 20)
        for name in names:
            self.assertTrue(list((IOS_PHOTOS / f"setupPhoto_{name}.imageset").glob("*.heic")), name)
            photo = ANDROID_PHOTOS / f"setup_photo_{name}.webp"
            self.assertTrue(photo.is_file(), name)
            self.assertLess(photo.stat().st_size, 150_000, name)

    def test_android_keeps_the_page_by_name(self):
        """A number saved by a version with other pages would land a half finished setup on a page nobody meant."""
        text = ANDROID.read_text(encoding="utf-8")
        self.assertIn('rememberSaveable(key = "forge.setup.page")', text)
        self.assertNotIn("var pageIndex", text)


if __name__ == "__main__":
    unittest.main()
