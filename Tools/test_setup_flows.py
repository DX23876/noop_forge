"""The first setup walks the same pages on both phones, and stays short.

The pages are an enum on each phone, with one function that says which of them a chosen device walks. Nothing at run time
notices when one phone gets a page the other does not have, or when the setup grows back to the seventeen pages it had.
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
IOS = ROOT / "Strand/Onboarding/OnboardingWizard.swift"
ANDROID = ROOT / "android/app/src/main/java/com/noop/ui/OnboardingScreen.kt"

# Android's page for each of the iPhone's.
NAMES = {"welcome": "Welcome", "what": "WhatItDoes", "device": "Device", "watch": "Watch", "ring": "Ring", "bluetooth": "Bluetooth",
         "scan": "Connect", "bonded": "Bonded", "profile": "Profile", "priorities": "Priorities", "importData": "Import",
         "notifications": "Notifications", "done": "Done"}
DEVICES = {"strap": "Strap", "appleWatch": "Watch", "oura": "Oura"}


def ios_flows() -> dict[str, list[str]]:
    text = IOS.read_text(encoding="utf-8")
    steps = re.findall(r"\w+", re.search(r"private enum Step: Int, CaseIterable \{\s*case ([\w,\s]+?)\n\n", text)[1])
    phone = [s for s in steps if s not in re.findall(r"\.(\w+)", re.search(r"static var phone: .*?\[(\..*?)\]\.contains", text)[1])]
    return {DEVICES[d]: [NAMES[s] for s in phone if s not in re.findall(r"\.(\w+)", out)]
            for d, out in re.findall(r"case \.(\w+): return phone\.filter \{ !\[([^\]]+)\]", text)}


def android_flows() -> dict[str, list[str]]:
    text = ANDROID.read_text(encoding="utf-8")
    body = text[text.index("private enum class OnboardingPage"):]
    pages = re.findall(r"^    (\w+)\(R\.string", body[:body.index("companion object")], re.M)
    return {d: [p for p in pages if p not in re.findall(r"it != (\w+)", out)]
            for d, out in re.findall(r"OnboardingDevice\.(\w+) -> entries\.filter \{ (.*?) \}", body)}


class SetupFlows(unittest.TestCase):
    def test_both_phones_walk_the_same_pages(self):
        ios, android = ios_flows(), android_flows()
        self.assertEqual(set(ios), set(DEVICES.values()))
        self.assertEqual(ios, android)

    def test_the_setup_stays_short(self):
        for device, pages in ios_flows().items():
            self.assertLessEqual(len(pages), 11, device)
            self.assertEqual((pages[0], pages[-1]), ("Welcome", "Done"))

    def test_android_keeps_the_page_by_name(self):
        """A number saved by a version with other pages would land a half finished setup on a page nobody meant."""
        text = ANDROID.read_text(encoding="utf-8")
        self.assertIn('rememberSaveable(key = "forge.setup.page")', text)
        self.assertNotIn("var pageIndex", text)


if __name__ == "__main__":
    unittest.main()
