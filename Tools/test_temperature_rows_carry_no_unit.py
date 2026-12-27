#!/usr/bin/env python3
"""The Charge breakdown's skin-temperature lines must not name a temperature unit themselves.

The fault this pins: both lines carried a literal "C" in the string while the number came from the
scoring engine in Celsius, so a wearer who had set Fahrenheit was shown a Celsius figure and told it
was Celsius. Apple fixed the same thing in #622 with `ChargeBreakdownFormat.displayDriver`.

The unit now rides with the figure (`UnitFormatter.skinTempDeviation`, covered by
`UnitFormatterTest`), so the sentence is pinned at both ends: that test says the figure carries
"°C"/"°F", this one says the string around it carries no unit of its own, in every locale. Neither
half can see the other, which is exactly how the bug survived: each looked right alone.

Run with::

    python3 Tools/test_temperature_rows_carry_no_unit.py
"""

from __future__ import annotations

import re
import unittest
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from i18n_audit import android_values  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
RES = ROOT / "android/app/src/main/res"
FOLDERS = [RES / "values", *sorted(p.parent for p in RES.glob("values-*/strings.xml"))]

# Every line that states a skin-temperature deviation. The breakdown's two were the first found; the
# score page and the cycle page printed the same engine figure under their own fixed "°C".
KEYS = ("today_driver_value_temp_deviation", "forge_cb_vs_normal",
        "forge_ch_temp_vs_usual", "forge_cy_nights_x_c")

# A degree sign, or a lone C/F standing as a unit next to the figure. "°C" is the giveaway; the bare
# letter is how the fault was actually written.
UNIT = re.compile(r"°|(?:^|[\s(])[CF](?:$|[\s).,·])")
PLACEHOLDER = re.compile(r"%(?:\d+\$)?[-#+ 0,(]*\d*(?:\.\d+)?[a-zA-Z@]")




class TemperatureRowTests(unittest.TestCase):
    def test_no_locale_names_the_unit_in_the_string(self):
        files = FOLDERS
        self.assertGreater(len(files), 1, "no locale files found")
        for path in files:
            table = android_values(path)
            for key in KEYS:
                with self.subTest(locale=path.name, key=key):
                    self.assertIn(key, table, f"{key} is missing from {path.name}")
                    value = table[key]
                    self.assertIsNone(
                        UNIT.search(value),
                        f"{path.name}/{key} names a temperature unit itself ({value!r}); the "
                        f"figure carries it, so this one is wrong for a Fahrenheit reader")

    def test_each_line_takes_exactly_the_one_figure(self):
        """One placeholder, because the figure arrives whole: number, sign and unit together."""
        for path in FOLDERS:
            table = android_values(path)
            for key in KEYS:
                with self.subTest(locale=path.name, key=key):
                    found = PLACEHOLDER.findall(table[key].replace("%%", ""))
                    self.assertEqual(1, len(found),
                                     f"{path.name}/{key} takes {len(found)} values, not 1")


if __name__ == "__main__":
    unittest.main()
