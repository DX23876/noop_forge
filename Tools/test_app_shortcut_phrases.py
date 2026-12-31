#!/usr/bin/env python3
"""The phrases Siri takes (`NOOPShortcuts`) against their translations (`AppShortcuts.xcstrings`).

The compiler accepts an eleventh App Shortcut, a phrase without a translation and a translation that lost the app's
name; Siri then simply does not answer. These checks read the source, so they run without a build.
"""
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
INTENTS = ROOT / "StrandiOS/System/NOOPAppIntents.swift"
CATALOG = ROOT / "StrandiOS/Resources/AppShortcuts.xcstrings"
PAGE = ROOT / "StrandiOS/App/SiriShortcutsSettingsView.swift"
CONTROLS = [ROOT / "StrandiOSShared/QuickControlIntents.swift", ROOT / "StrandiOSShared/ControlCenterIntents.swift"]
LANGUAGES = {"de", "es", "fr", "it", "pl", "pt-PT", "ru", "zh-Hans", "zh-Hant"}
MOST_SHORTCUTS = 10
TOKEN = re.compile(r"\$\{(\w+)\}")
APP = "applicationName"
# Behind their own lock in the app, so never said aloud.
PRIVATE = re.compile(r"medic|sober|alcohol|cycle|period", re.IGNORECASE)


def provider() -> str:
    source = INTENTS.read_text(encoding="utf-8")
    return source[source.index("struct NOOPShortcuts"):]


def phrases(source: str) -> list[str]:
    found = []
    for block in re.findall(r"phrases:\s*\[(.*?)\],\s*shortTitle", source, re.DOTALL):
        for text in re.findall(r'"((?:[^"\\]|\\.)*)"', block):
            text = text.replace(r"\(.applicationName)", "${applicationName}")
            found.append(re.sub(r"\\\(\\\.\$(\w+)\)", r"${\1}", text))
    return found


class AppShortcutPhraseTests(unittest.TestCase):
    def setUp(self):
        self.source = provider()
        self.phrases = phrases(self.source)
        self.catalog = json.loads(CATALOG.read_text(encoding="utf-8"))["strings"]

    def test_the_system_limit(self):
        count = len(re.findall(r"AppShortcut\(intent:", self.source))
        self.assertGreater(count, 0)
        self.assertLessEqual(count, MOST_SHORTCUTS)
        self.assertGreaterEqual(len(self.phrases), count)

    def test_each_phrase_names_the_app_once_and_has_at_most_one_parameter(self):
        for phrase in self.phrases:
            tokens = TOKEN.findall(phrase)
            self.assertEqual(tokens.count(APP), 1, phrase)
            self.assertLessEqual(len(tokens), 2, phrase)
        self.assertEqual(len(self.phrases), len(set(self.phrases)))

    def test_the_catalogue_holds_exactly_the_phrases(self):
        self.assertEqual(set(self.catalog), set(self.phrases))

    def test_each_phrase_is_translated_with_the_same_tokens(self):
        for phrase in self.phrases:
            texts = self.catalog[phrase]["localizations"]
            self.assertLessEqual(LANGUAGES, set(texts), phrase)
            for language in LANGUAGES:
                value = texts[language]["stringUnit"]["value"]
                self.assertEqual(sorted(TOKEN.findall(value)), sorted(TOKEN.findall(phrase)), f"{language}: {value}")

    def test_two_actions_never_share_a_sentence(self):
        for language in LANGUAGES:
            said = [self.catalog[p]["localizations"][language]["stringUnit"]["value"].casefold() for p in self.phrases]
            self.assertEqual(len(said), len(set(said)), language)

    def test_private_pages_are_not_offered(self):
        for text in self.phrases + [path.read_text(encoding="utf-8") for path in CONTROLS]:
            self.assertIsNone(PRIVATE.search(text), text[:80])

    def test_the_settings_page_shows_real_phrases(self):
        shown = re.findall(r'SpokenAction\("([^"]+)"', PAGE.read_text(encoding="utf-8"))
        self.assertGreater(len(shown), 0)
        self.assertLessEqual(set(shown), set(self.phrases))


if __name__ == "__main__":
    unittest.main()
