#!/usr/bin/env python3
"""Whole-number literals beyond 32 bits in the packages the Apple Watch compiles.

On the Watch's 64_32 processors `Int` has 32 bits, so `9_999_999_999` as an Int does not compile there. The simulator
runs 64-bit code and says nothing: on 2026-12-27 the first build for a real iPhone stopped on such a literal after every
simulator build had passed. A line that names its type (Int64, UInt64, UInt32, Double, TimeInterval) is let through.
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
#: The Watch app's packages and what they depend on, followed through the manifests.
START = ("StrandDesign", "StrandAnalytics", "StrandWatchLink", "StrandTraining", "StrandUtterance", "MuscleMap")
LITERAL = re.compile(r"(?<![\w.])(\d[\d_]{9,})(?![\w.]|\.\d)")
WIDE = re.compile(r"Int64|UInt32|Double|TimeInterval|nanoseconds|timeIntervalSince1970|&\*|\^")


def packages() -> set[str]:
    seen, open_ = set(), list(START)
    while open_:
        name = open_.pop()
        manifest = ROOT / "Packages" / name / "Package.swift"
        if name in seen or not manifest.exists():
            continue
        seen.add(name)
        open_ += re.findall(r'path:\s*"\.\./(\w+)"', manifest.read_text(encoding="utf-8"))
    return seen


def findings(text: str) -> list[str]:
    out = []
    for number, line in enumerate(text.split("\n"), 1):
        code = re.sub(r'"[^"]*"', '""', line).split("//")[0]
        if WIDE.search(code):
            continue
        out += [f"{number}: {m}" for m in LITERAL.findall(code) if int(m.replace("_", "")) > 2**31 - 1]
    return out


class IntFitsTheWatchTests(unittest.TestCase):
    def test_no_int_literal_is_too_large_for_the_watch(self):
        bad = [f"{f.relative_to(ROOT)}:{hit}" for name in sorted(packages())
               for f in sorted((ROOT / "Packages" / name / "Sources").rglob("*.swift")) for hit in findings(f.read_text(encoding="utf-8"))]
        self.assertEqual(bad, [], "use Int64 for these: an Int has 32 bits on the Apple Watch")

    def test_the_check_sees_the_line_that_stopped_the_build(self):
        self.assertEqual(findings("let d = String(min(max(ts, 0), 9_999_999_999))"), ["1: 9_999_999_999"])
        self.assertEqual(findings("let d = min(Int64(ts), 9_999_999_999) // 9_999_999_999"), [])
        self.assertEqual(findings("let y = 2_147_483_647"), [])

    def test_the_store_is_among_the_packages(self):
        self.assertIn("WhoopStore", packages())


if __name__ == "__main__":
    unittest.main()
