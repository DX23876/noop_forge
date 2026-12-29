"""A translation in the wrong language, a mark left by a translator or a stray full stop.

On 2026-12-28 sixteen sentences about the cycle and the body clock stood in Portuguese in the Italian, Polish, Russian and
Chinese app, "Restore" was "Descansoaurar" and "Sets" was a sentence about sync. The audit sees missing texts and texts
left in English; it cannot see these.
"""
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CATALOGUES = ["Strand/Resources/Localizable.xcstrings", "NOOPWatch/Localizable.xcstrings",
              "NOOPWatchComplications/Localizable.xcstrings", "StrandiOSWidgets/Localizable.xcstrings"]
LATIN = ("de", "es", "fr", "it", "pl", "pt-PT")


def texts():
    for name in CATALOGUES:
        path = ROOT / name
        if not path.is_file():
            continue
        for key, entry in json.loads(path.read_text(encoding="utf-8"))["strings"].items():
            values = {lang: loc["stringUnit"]["value"] for lang, loc in entry.get("localizations", {}).items() if "stringUnit" in loc}
            yield name, key, values.get("en", key), values


class WrongLanguageTests(unittest.TestCase):
    def test_no_sentence_is_the_same_in_two_languages(self):
        for name, key, english, values in texts():
            seen = {}
            for lang, value in values.items():
                if lang == "en" or value == english or len(re.findall(r"[^\W\d_]{3,}", re.sub(r"%[\d$]*l*[@dfs]", "", value))) < 7:
                    continue
                self.assertNotIn(value, seen, f"{name}: {key!r} has one text in {seen.get(value)} and {lang}")
                seen[value] = lang

    def test_russian_and_chinese_are_not_written_in_a_latin_language(self):
        for name, key, english, values in texts():
            for lang in ("ru", "zh-Hans", "zh-Hant"):
                value = values.get(lang)
                if not value or value == english or re.search(r"[\u0400-\u04ff\u3400-\u9fff]", value) or not re.search(r"[a-z]{4}", value):
                    continue
                others = [l for l in LATIN if values.get(l) == value]
                # A name is the same everywhere; a sentence that only one or two others share is theirs.
                self.assertFalse(0 < len(others) < 4 and not re.search(r"Recovery|Strain|Sleep", value), f"{name}: {key!r} [{lang}] = {value!r}")

    def test_no_marks_of_a_translator_and_no_glued_words(self):
        for name, key, english, values in texts():
            for lang, value in values.items():
                self.assertNotRegex(value, r"\[\[|\]\]|\ufffd|Descansoa", f"{name}: {key!r} [{lang}]")

    def test_one_word_gets_no_full_stop(self):
        for name, key, english, values in texts():
            if not re.fullmatch(r"[A-Z][a-z]{3,}", english):
                continue
            for lang, value in values.items():
                # A long word with a stop is a sentence, a short one an abbreviation ("Wdh.").
                self.assertFalse(re.fullmatch(r"[^\W\d_]{6,}[.\u3002]", value), f"{name}: {key!r} [{lang}] = {value!r}")


if __name__ == "__main__":
    unittest.main()
