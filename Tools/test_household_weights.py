"""Every household weight in the app names the measure it was checked against (docs/fork/food-data/household-weights.tsv)."""
from __future__ import annotations

import csv
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SWIFT = ROOT / "Packages/StrandCore/Sources/StrandCore/Food/FoodEveryday.swift"
EVIDENCE = ROOT / "docs/fork/food-data/household-weights.tsv"
BUNDLED = ROOT / "Packages/StrandCore/Sources/StrandCore/Resources/food-bls.tsv"
ROW = re.compile(r"^    ([A-Z][A-Z0-9]{6})\|[^|\n]+\|(.*)$", re.M)
# Fruit, slices and spoons differ in size; a weight further off than this is another portion and needs its own reason.
TOLERANCE = 0.26


def app_weights() -> dict[tuple[str, str], float]:
    out: dict[tuple[str, str], float] = {}
    for food, portions in ROW.findall(SWIFT.read_text(encoding="utf-8")):
        for portion in portions.split(";"):
            unit, grams, _, _ = portion.split(":")
            out[food, unit] = float(grams)
    return out


class HouseholdWeights(unittest.TestCase):
    def setUp(self) -> None:
        with EVIDENCE.open(encoding="utf-8", newline="") as handle:
            self.rows = list(csv.DictReader(handle, delimiter="\t"))

    def test_the_table_was_read(self) -> None:
        self.assertGreaterEqual(len({food for food, _ in app_weights()}), 300)

    def test_every_weight_has_exactly_one_row_with_its_grams(self) -> None:
        listed = {(row["food_id"], row["unit"]): float(row["grams"]) for row in self.rows}
        self.assertEqual(len(listed), len(self.rows), "a weight is listed twice")
        self.assertEqual(listed, app_weights())

    def test_a_usda_row_is_named_and_near(self) -> None:
        for row in self.rows:
            with self.subTest(food=row["food_id"], unit=row["unit"]):
                if row["basis"] == "usda":
                    self.assertRegex(row["usda_ndb"], r"^\d{4,5}$")
                    self.assertTrue(row["usda_food"] and row["usda_measure"])
                    usda = float(row["usda_grams"])
                    self.assertLessEqual(abs(float(row["grams"]) - usda) / usda, TOLERANCE)
                else:
                    self.assertIn(row["basis"], {"typical", "volume"})
                    self.assertFalse(row["usda_ndb"] or row["usda_grams"])

    def test_every_food_is_in_the_bundled_table(self) -> None:
        ids = {line.split("\t", 1)[0] for line in BUNDLED.read_text(encoding="utf-8").splitlines()}
        self.assertEqual([food for food, _ in app_weights() if "bls:" + food not in ids], [])


if __name__ == "__main__":
    unittest.main()
