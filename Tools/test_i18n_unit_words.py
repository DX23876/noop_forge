"""A unit is read beside a number, so a wrong word there is a wrong value: "ms" once read "minutes" in French, "untrained" in
Polish and "minutes" in Chinese, and "in" (inches) read "ein" in German. Every unit that stands alone is pinned here."""
import json
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
LANGUAGES = ("de", "es", "fr", "it", "pl", "pt-PT", "ru", "zh-Hans", "zh-Hant")

ALLOWED = {
    "ms": {"ms", "мс", "毫秒"},
    "bpm": {"bpm", "ppm", "уд/мин"},
    "min": {"min", "Min.", "мин", "分钟", "分鐘"},
    "h": {"h", "ч", "小时", "小時"},
    "s": {"s", "с", "秒"},
    "in": {"in", "po", "дюйм", "英寸"},
    "cm": {"cm", "см", "厘米"},
    "kg": {"kg", "кг", "公斤"},
    "lb": {"lb", "funty", "фунт", "磅"},
    "g": {"g", "г", "克"},
    "kcal": {"kcal", "ккал", "千卡", "大卡"},
}
# The same units with their number: what is left once the placeholders are gone has to be the unit, too.
RANGES = {"%lld–%lld bpm": "bpm", "%lld bpm": "bpm", "%@ bpm": "bpm", "%lld ms": "ms"}


class UnitWords(unittest.TestCase):
    def setUp(self):
        catalogue = ROOT / "Strand/Resources/Localizable.xcstrings"
        self.strings = json.loads(catalogue.read_text(encoding="utf8"))["strings"]

    def value(self, key, language):
        return self.strings[key]["localizations"][language]["stringUnit"]["value"]

    def test_units_alone(self):
        for key, allowed in ALLOWED.items():
            for language in LANGUAGES:
                with self.subTest(key=key, language=language):
                    self.assertIn(self.value(key, language), allowed)

    def test_units_with_their_number(self):
        for key, unit in RANGES.items():
            for language in LANGUAGES:
                with self.subTest(key=key, language=language):
                    self.assertIn(self.value(key, language).split()[-1], ALLOWED[unit])


if __name__ == "__main__":
    unittest.main()
