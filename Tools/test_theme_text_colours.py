"""Bright colours stay fills: words and symbols take the darker form of them.

`statusWarning` is a bright yellow in light (1.4:1 on a card) and in the photo round of 2026-12-27 it wrote words on
several pages. Words take `statusWarningForeground`, or `legibleText` / `legibleOnWash(_:)` of a colour chosen at
run time (StrandDesign, `LegibleText.swift`; Android, `LegibleText.kt`). A tinted system button is `.noopBordered` or
`.noopProminent`; plain `.bordered` writes the tint on its own pale wash.

The one main action of a page is solid in every theme, a destructive one is red words on a wash, and words in the
on-accent ink stand on `accentFill` / `trainingFill`, never on the bare accent (white on it is 3.5:1 to 4:1).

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
SWIFT_PROMINENT = re.compile(r"\.buttonStyle\(\s*\.borderedProminent\s*\)")
KOTLIN_BARE_BUTTON = re.compile(r"\bcontainerColor\s*=\s*(?:if\s*\([^)]*\)\s*)?Palette\.(?:accent|statusCritical)\b(?!\.)")
# The bare accent as a fill, and the ink that must not stand on it. The two are lines apart in one drawing.
SWIFT_BARE_FILL = re.compile(r"(?:\.fill\(|\.background\()[^\n]*\b(?:ForgeColor|StrandPalette)\."
                             r"(?:accent|forgeAccent|trainingAccent|forgeTrainingAccent)\b(?!\s*\.)")
SWIFT_INK = re.compile(r"foreground(?:Style|Color)\([^\n]*\b(?:onAccent|onTrainingAccent|forgeOnAccent|forgeOnTrainingAccent)\b")
KOTLIN_BARE_FILL = re.compile(r"(?:\bbackground\(|containerColor\s*=)[^\n]*(?:\b(?:colors\.accent|colors\.trainingAccent|Palette\.accent)\b(?!\.)"
                              r"|\b(?:builderAccent|sessionAccent|strengthAccent)\(\)(?!\.))")
KOTLIN_INK = re.compile(r"(?:color|contentColor|tint)\s*=[^\n]*\b(?:onAccent|onTrainingAccent|studioOnAccent|"
                        r"Palette\.surfaceBase|Palette\.goldDeepText)\b")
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


def bare_fills(fill, ink, text, before=6, after=12):
    """The lines that fill with the bare accent beside words in the on-accent ink."""
    lines = [line.split("//", 1)[0] for line in text.split("\n")]
    inks = [i + 1 for i, line in enumerate(lines) if ink.search(line)]
    return [n for n in hits(fill, text) if any(n - before <= i <= n + after for i in inks)]


def scan_bare_fills(fill, ink, dirs, suffix):
    return ["%s:%d" % (path.relative_to(ROOT), n) for d in dirs for path in sorted((ROOT / d).rglob("*" + suffix))
            for n in bare_fills(fill, ink, path.read_text(encoding="utf-8"))]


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
    def test_the_orange_fill_never_colours_words_on_android(self):
        words = re.compile(r"style = Forge\.type\.\w+,\s*color = ForgeTokens\.Color\.systemOrange\.resolve\(\)(?!\.)")
        found = [f.name for f in (ROOT / "android/app/src/main/java/com/noop/ui/forge").glob("*.kt")
                 if words.search(f.read_text(encoding="utf-8"))]
        self.assertEqual(found, [], "use ForgeTokens.StrandPalette.statusWarningForeground: %s" % found)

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

    def test_the_main_action_is_the_apps_solid_button(self):
        found, _ = scan(SWIFT_PROMINENT, ("Strand", "StrandiOS"), ".swift")
        self.assertEqual(found, [], "use .noopProminent with .noopTint: %s" % found)
        found, _ = scan(KOTLIN_BARE_BUTTON, ANDROID, ".kt")
        self.assertEqual(found, [], "use solidButtonColors() or destructiveButtonColors(): %s" % found)

    def test_the_main_button_is_solid_in_every_theme(self):
        apple = (ROOT / "Packages/StrandDesign/Sources/StrandDesign/NoopButton.swift").read_text(encoding="utf-8")
        android = (ROOT / "android/app/src/main/java/com/noop/ui/NoopButton.kt").read_text(encoding="utf-8")
        self.assertNotIn("ThemeControls", apple, "a theme must not turn the main button into a wash")
        self.assertIn("solidFill(under:", apple)
        self.assertIn("solidButton()", android)
        self.assertRegex(android, r"Destructive -> NoopButtonAppearance\(\s*fill = Palette\.statusCritical\.copy\(alpha")

    def test_words_in_the_on_accent_ink_never_stand_on_the_bare_accent(self):
        found = scan_bare_fills(SWIFT_BARE_FILL, SWIFT_INK, ("Strand", "StrandiOS"), ".swift")
        self.assertEqual(found, [], "use accentFill or trainingFill: %s" % found)
        found = scan_bare_fills(KOTLIN_BARE_FILL, KOTLIN_INK, ANDROID, ".kt")
        self.assertEqual(found, [], "use accentFill or trainingFill: %s" % found)

    def test_the_fill_scan_sees_a_fault(self):
        bad = "Text(title).foregroundStyle(ForgeColor.onAccent)\n    .background(ForgeColor.accent, in: Capsule())"
        self.assertEqual(bare_fills(SWIFT_BARE_FILL, SWIFT_INK, bad), [2])
        self.assertEqual(bare_fills(SWIFT_BARE_FILL, SWIFT_INK, bad.replace("ForgeColor.accent,", "ForgeColor.accentFill,")), [])
        self.assertEqual(bare_fills(SWIFT_BARE_FILL, SWIFT_INK, bad.replace("ForgeColor.accent,", "ForgeColor.accent.opacity(0.2),")), [])
        bad = "Box(Modifier.background(colors.accent)) {\n    Text(title, color = colors.onAccent)"
        self.assertEqual(bare_fills(KOTLIN_BARE_FILL, KOTLIN_INK, bad), [1])
        self.assertEqual(bare_fills(KOTLIN_BARE_FILL, KOTLIN_INK, bad.replace("colors.accent)", "colors.accentFill)")), [])
        self.assertEqual(hits(KOTLIN_BARE_BUTTON, "containerColor = Palette.accent,"), [1])
        self.assertEqual(hits(KOTLIN_BARE_BUTTON, "containerColor = Palette.accent.copy(alpha = 0.2f),"), [])

    def test_the_scan_sees_a_fault_and_respects_a_reason(self):
        bad = "Text(word).foregroundStyle(up ? StrandPalette.statusWarning : StrandPalette.accent)"
        self.assertEqual(hits(SWIFT_WARNING, bad), [1])
        self.assertEqual(hits(SWIFT_WARNING, bad.replace("statusWarning", "statusWarningForeground")), [])
        self.assertEqual(hits(SWIFT_WARNING, bad + " // theme-ok: always on the dark stage"), [])
        self.assertEqual(hits(SWIFT_WARNING, bad + " // theme-ok"), [1])
        self.assertEqual(hits(SWIFT_BORDERED, "}.buttonStyle(.bordered)"), [1])
        self.assertEqual(hits(SWIFT_BORDERED, "}.buttonStyle(.borderedProminent)"), [])
        self.assertEqual(hits(SWIFT_PROMINENT, "}.buttonStyle(.borderedProminent)"), [1])
        self.assertEqual(hits(KOTLIN_WARNING, 'Text("x", color = Palette.statusWarning)'), [1])
        self.assertEqual(hits(KOTLIN_WARNING, 'Text("x", color = Palette.statusWarningForeground)'), [])


if __name__ == "__main__":
    unittest.main()
