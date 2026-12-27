"""Bright colours stay fills: words and symbols take the darker form of them.

`statusWarning` is a bright yellow in light (1.4:1 on a card) and in the photo round of 2026-12-27 it wrote words on
several pages. Words take `statusWarningForeground`, or `legibleText` / `legibleOnWash(_:)` of a colour chosen at
run time (StrandDesign, `LegibleText.swift`; Android, `LegibleText.kt`). A tinted system button is `.noopBordered` or
`.noopProminent`, whose label reads on its wash; plain `.bordered` writes the tint on its own pale wash.

A line that needs the plain form (a stage that is dark in every look, a menu whose tint is the text colour) carries
`// theme-ok: <reason>` on the same line or the one above it.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
APPLE = ("Strand", "StrandiOS", "StrandiOSShared", "StrandiOSWidgets", "Packages/StrandDesign/Sources")
ANDROID = ("android/app/src/main/java/com/noop",)

SWIFT_WARNING = re.compile(r"\.foreground(?:Style|Color)\([^\n]*\bstatusWarning\b")
SWIFT_BORDERED = re.compile(r"\.buttonStyle\(\s*\.bordered\s*\)")
KOTLIN_WARNING = re.compile(r"\bText\([^\n]*\bcolor\s*=\s*[^\n,)]*\bstatusWarning\b")
ESCAPE = re.compile(r"theme-ok\s*:\s*\S")


def hits(pattern, text):
    """The 1-based lines matching `pattern` outside comments and without an escape."""
    lines = text.split("\n")
    out = []
    for i, line in enumerate(lines):
        code = line.split("//", 1)[0]
        if pattern.search(code) and not ESCAPE.search(line) and not (i and ESCAPE.search(lines[i - 1])):
            out.append(i + 1)
    return out


def scan(pattern, dirs, suffix, skip=()):
    found = []
    seen = 0
    for d in dirs:
        for path in sorted((ROOT / d).rglob("*" + suffix)):
            seen += 1
            if path.name in skip:
                continue
            found += ["%s:%d" % (path.relative_to(ROOT), n) for n in hits(pattern, path.read_text(encoding="utf-8"))]
    return found, seen


class ThemeTextColoursTest(unittest.TestCase):
    def test_the_warning_fill_never_colours_words_on_apple(self):
        found, seen = scan(SWIFT_WARNING, APPLE, ".swift")
        self.assertGreater(seen, 500, "the Swift sources were not found")
        self.assertEqual(found, [], "use StrandPalette.statusWarningForeground: %s" % found)

    def test_a_tinted_system_button_is_the_apps_own(self):
        found, _ = scan(SWIFT_BORDERED, ("Strand", "StrandiOS"), ".swift")
        self.assertEqual(found, [], "use .noopBordered with .noopTint: %s" % found)

    def test_the_warning_fill_never_colours_words_on_android(self):
        found, seen = scan(KOTLIN_WARNING, ANDROID, ".kt")
        self.assertGreater(seen, 200, "the Kotlin sources were not found")
        self.assertEqual(found, [], "use Palette.statusWarningForeground: %s" % found)

    def test_the_scan_sees_a_fault_and_respects_a_reason(self):
        bad = "Text(word).foregroundStyle(up ? StrandPalette.statusWarning : StrandPalette.accent)"
        self.assertEqual(hits(SWIFT_WARNING, bad), [1])
        self.assertEqual(hits(SWIFT_WARNING, bad.replace("statusWarning", "statusWarningForeground")), [])
        self.assertEqual(hits(SWIFT_WARNING, bad + " // theme-ok: always on the dark stage"), [])
        self.assertEqual(hits(SWIFT_WARNING, bad + " // theme-ok"), [1])
        self.assertEqual(hits(SWIFT_BORDERED, "}.buttonStyle(.bordered)"), [1])
        self.assertEqual(hits(SWIFT_BORDERED, "}.buttonStyle(.borderedProminent)"), [])
        self.assertEqual(hits(KOTLIN_WARNING, 'Text("x", color = Palette.statusWarning)'), [1])
        self.assertEqual(hits(KOTLIN_WARNING, 'Text("x", color = Palette.statusWarningForeground)'), [])


if __name__ == "__main__":
    unittest.main()
