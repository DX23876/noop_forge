#!/usr/bin/env python3
"""A plural form stands only on a text with one number.

Xcode picks the plural by the text's single number. With two ("%.1f ... %lld weeks") it stops the iPhone build with "Cannot infer
format specifier for string group", which no other gate sees: a round's texts passed every check here and broke the build on
2026-12-27. Such a text either says the number in a way that needs no plural, or names it in `substitutions`.
"""
import json
import re
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
NUMBER = re.compile(r"%(?:\d+\$)?[-+ 0#]*\d*(?:\.\d+)?(?:hh|h|ll|l|q|z|t|j)?[diuoxXfFeEgGaA]")


def ambiguous_plurals(catalogue: dict) -> list[str]:
    found = []
    for key, entry in catalogue.get("strings", {}).items():
        for language, text in entry.get("localizations", {}).items():
            forms = (text.get("variations") or {}).get("plural")
            if not forms or "substitutions" in text:
                continue
            for form in forms.values():
                value = (form.get("stringUnit") or {}).get("value", "").replace("%%", "")
                if len(NUMBER.findall(value)) > 1:
                    found.append(f"{language}: {key}")
                    break
    return found


class CataloguePluralsTest(unittest.TestCase):
    def test_every_plural_hangs_on_one_number(self):
        files = subprocess.run(["git", "ls-files", "*.xcstrings"], cwd=ROOT, capture_output=True, text=True, check=True).stdout.split("\n")
        files = [f for f in files if f]
        self.assertTrue(files)
        for name in files:
            with self.subTest(name):
                self.assertEqual(ambiguous_plurals(json.loads((ROOT / name).read_text(encoding="utf-8"))), [])

    def test_two_numbers_are_found_and_one_is_not(self):
        def plural(value):
            return {"strings": {value: {"localizations": {"de": {"variations": {"plural": {"other": {"stringUnit": {"value": value}}}}}}}}}
        self.assertEqual(len(ambiguous_plurals(plural("%.1f after %lld weeks"))), 1)
        self.assertEqual(ambiguous_plurals(plural("%@ after %lld weeks, 100 %% sure")), [])


if __name__ == "__main__":
    unittest.main()
