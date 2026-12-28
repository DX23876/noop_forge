"""Tests for check_theme_tokens.py, on fixture trees in a temp dir (no git needed)."""
from __future__ import annotations

import contextlib
import io
import json
import tempfile
import unittest
from pathlib import Path

import check_theme_tokens as gate

IOS = "StrandiOS/Forge/ForgeFixture.swift"
AND = "android/app/src/main/java/com/noop/ui/forge/ForgeFixture.kt"


OLD_IOS = "Strand/Screens/OldSubPage.swift"
OLD_AND = "android/app/src/main/java/com/noop/ui/OldSubPage.kt"


class EveryPage(unittest.TestCase):
    """A sub-page is on the theme wherever its file lies, today and in a folder made later."""

    def run_on(self, files, baseline=None):
        t = Tree(files, baseline)
        self.addCleanup(t.close)
        return t.run("--check")

    def test_the_older_pages_are_scanned_like_the_forge_pages(self):
        for rel, line in ((OLD_IOS, "Text(x).foregroundStyle(Color(hex: \"5E5CE6\"))"), (OLD_AND, "Text(x, color = Color(0xFF5E5CE6))")):
            code, out = self.run_on({rel: line}, {})
            self.assertEqual(code, 1, rel)
            self.assertIn(rel, out)

    def test_a_page_in_a_folder_nobody_watches_fails(self):
        for rel, text in (("StrandNew/Page.swift", "struct Page: View {\n    var body: some View { Text(x) }\n}"),
                          ("android/app/src/main/java/com/noop/fresh/Page.kt", "@Composable\nfun Page() {}")):
            code, out = self.run_on({rel: text}, {})
            self.assertEqual(code, 1, rel)
            self.assertIn("in no watched folder", out)
            self.assertIn(rel, out)

    def test_a_file_that_draws_nothing_or_is_left_out_with_a_reason_passes(self):
        code, _ = self.run_on({"StrandNew/Math.swift": "struct Sum { let a = 1 }",
                               "StrandiOSWidgets/Tile.swift": "struct Tile: View {}",
                               "StrandNew/Tests/PageTests.swift": "struct Page: View {}"}, {})
        self.assertEqual(code, 0)
        self.assertTrue(all(reason.strip() for reason in gate.LEFT_OUT.values()))

    def test_the_repository_has_no_page_outside(self):
        self.assertEqual(gate.unwatched(gate.ROOT), [])


class Tree:
    def __init__(self, files: dict[str, str], baseline: dict | None = None):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        for rel, text in files.items():
            self.write(rel, text)
        if baseline is not None:
            self.write(gate.BASELINE, gate.dump_baseline(baseline))

    def write(self, rel: str, text: str) -> None:
        p = self.root / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text, encoding="utf-8")

    def run(self, *args: str) -> tuple[int, str]:
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = gate.main(list(args), root=self.root)
        return code, out.getvalue() + err.getvalue()

    def baseline(self) -> dict:
        return json.loads((self.root / gate.BASELINE).read_text())["files"]

    def close(self):
        self.tmp.cleanup()


def counts(rel: str, text: str) -> dict[str, int]:
    hits, _ = gate.scan_text(rel, text)
    return {k: len(v) for k, v in hits.items()}


class ScanTests(unittest.TestCase):
    def test_swift_kinds(self):
        text = "\n".join([
            'Text("a").font(.system(size: 14, weight: .bold))',
            '.foregroundStyle(Color(red: 1, green: 0, blue: 0))',
            'RoundedRectangle(cornerRadius: 12)',
            'let c = UIColor(white: 1, alpha: 1)',
            'x.fill(Color.white)',
            'dyn(0x3A3A3F, 0xC7C7CC)',
            'Text("b").font(ForgeFont.body)',
            'RoundedRectangle(cornerRadius: ForgeRadius.card)',
        ])
        self.assertEqual(counts(IOS, text), {"colour": 5, "font": 1, "radius": 1})

    def test_kotlin_kinds(self):
        text = "\n".join([
            'Text("a", fontSize = 13.sp)',
            'val s = TextStyle(fontWeight = FontWeight.Bold)',
            'Box(Modifier.background(Color(0xFF112233)))',
            'tint = Color.White',
            'shape = RoundedCornerShape(12.dp)',
            'shape = RoundedCornerShape(topStart = 8.dp, topEnd = 8.dp)',
            'shape = RoundedCornerShape(ForgeMetrics.cardRadius)',
            'Text("b", style = Forge.type.body)',
        ])
        self.assertEqual(counts(AND, text), {"colour": 2, "font": 2, "radius": 2})

    def test_icon_lines_are_not_fonts(self):
        swift = "\n".join([
            'Image(systemName: "heart.fill")',
            '    .font(.system(size: 14, weight: .semibold))',
            '    .foregroundStyle(ForgeColor.accent)',
            'Image(systemName: "x").font(.system(size: 9))',
            'Text("t")',
            '    .font(.system(size: 11))',
        ])
        self.assertEqual(counts(IOS, swift)["font"], 1)
        kotlin = "\n".join([
            'Icon(Icons.Default.Add, null, Modifier.size(16.dp), fontSize = 12.sp)',
            'drawText(textMeasurer, "x", style = TextStyle(fontSize = 9.sp))',
            'paint.textSize = 12f',
            'Text("t", fontSize = 12.sp)',
        ])
        self.assertEqual(counts(AND, kotlin)["font"], 1)

    def test_comments_and_strings_are_stripped(self):
        text = "\n".join([
            '// RoundedRectangle(cornerRadius: 12) and Color(red: 1)',
            'let s = "Color.white .font(.system(size: 3))"',
            '/* UIColor(',
            '   cornerRadius: 4 */ let y = 1',
            'let doc = """',
            'cornerRadius: 9',
            '"""',
        ])
        self.assertEqual(counts(IOS, text), {"colour": 0, "font": 0, "radius": 0})

    def test_escape_needs_a_reason(self):
        ok = 'x.fill(Color.white) // theme-ok: white on the photo in every theme'
        bare = 'x.fill(Color.white) // theme-ok'
        self.assertEqual(counts(IOS, ok)["colour"], 0)
        self.assertEqual(counts(IOS, bare)["colour"], 1)
        self.assertEqual(counts(AND, 'tint = Color.White // theme-ok: brand mark')["colour"], 0)

    def test_token_files_are_not_scanned(self):
        for rel in ("StrandiOS/Forge/ForgeTheme.swift",
                    "android/app/src/main/java/com/noop/ui/forge/ForgeTheme.kt",
                    "android/app/src/main/java/com/noop/ui/forge/ForgeDesign.kt",
                    "android/app/src/main/java/com/noop/ui/forge/ThemeCatalog.kt",
                    "StrandiOS/Forge/Generated/X.swift",
                    "Strand/BLE/Other.txt"):
            self.assertFalse(gate.is_scanned(rel), rel)
        self.assertTrue(gate.is_scanned("Strand/Forge/ForgeToday.swift"))
        self.assertTrue(gate.is_scanned("android/app/src/main/java/com/noop/ui/forge/studio/S.kt"))


class GateTests(unittest.TestCase):
    def setUp(self):
        self.tree = Tree({IOS: 'Text("a").font(.system(size: 12))\nRoundedRectangle(cornerRadius: 8)\n',
                          AND: 'Text("a", fontSize = 12.sp)\n'})
        self.addCleanup(self.tree.close)
        code, _ = self.tree.run("--update-baseline", "--allow-increase")
        self.assertEqual(code, 0)

    def test_baseline_is_deterministic_and_passes(self):
        first = (self.tree.root / gate.BASELINE).read_text()
        self.tree.run("--update-baseline", "--allow-increase")
        self.assertEqual(first, (self.tree.root / gate.BASELINE).read_text())
        self.assertEqual(self.tree.baseline()[IOS], {"font": 1, "radius": 1})
        self.assertEqual(self.tree.run("--check")[0], 0)

    def test_new_literal_fails_and_names_the_token(self):
        self.tree.write(IOS, 'Text("a").font(.system(size: 12))\nRoundedRectangle(cornerRadius: 8)\n'
                             'Text("b").font(.system(size: 20))\n')
        code, out = self.tree.run("--check")
        self.assertEqual(code, 1)
        self.assertIn(IOS, out)
        self.assertIn("font", out)
        self.assertIn("2 hardcoded font", out)
        self.assertIn("ForgeFont", out)
        self.assertIn("lines: 1, 3", out)  # no git base here, so every hit line is listed
        self.assertIn("the base moved", out)

    def test_new_file_fails(self):
        self.tree.write("android/app/src/main/java/com/noop/ui/forge/ForgeNew.kt",
                        'val s = RoundedCornerShape(10.dp)\n')
        code, out = self.tree.run("--check")
        self.assertEqual(code, 1)
        self.assertIn("(new file)", out)
        self.assertIn("ForgeMetrics", out)

    def test_android_colour_hint(self):
        self.tree.write(AND, 'Text("a", fontSize = 12.sp)\nBox(Modifier.background(Color.Black))\n')
        code, out = self.tree.run("--check")
        self.assertEqual(code, 1)
        self.assertIn("Forge.colors", out)

    def test_bare_escape_is_reported(self):
        self.tree.write(AND, 'Text("a", fontSize = 12.sp)\ntint = Color.White // theme-ok\n')
        code, out = self.tree.run("--check")
        self.assertEqual(code, 1)
        self.assertIn("needs a reason", out)

    def test_lowering_passes_and_ratchets_down_only(self):
        self.tree.write(IOS, 'Text("a").font(ForgeFont.body)\nRoundedRectangle(cornerRadius: 8)\n')
        code, out = self.tree.run("--check")
        self.assertEqual(code, 0)
        self.assertIn("IMPROVED", out)
        self.tree.run("--update-baseline")
        self.assertEqual(self.tree.baseline()[IOS], {"radius": 1})
        # A later rise is not written into the baseline without --allow-increase.
        self.tree.write(IOS, 'Text("a").font(.system(size: 12))\nRoundedRectangle(cornerRadius: 8)\n'
                             'RoundedRectangle(cornerRadius: 9)\n')
        _, out = self.tree.run("--update-baseline")
        self.assertIn("not raised", out)
        self.assertEqual(self.tree.baseline()[IOS], {"radius": 1})
        self.assertEqual(self.tree.run("--check")[0], 1)

    def test_escape_lets_a_new_literal_pass(self):
        self.tree.write(IOS, 'Text("a").font(.system(size: 12))\nRoundedRectangle(cornerRadius: 8)\n'
                             'x.fill(Color.black) // theme-ok: scrim under a photo\n')
        self.assertEqual(self.tree.run("--check")[0], 0)

    def test_report(self):
        code, out = self.tree.run("--report")
        self.assertEqual(code, 0)
        self.assertIn("apple", out)
        self.assertIn("android", out)


class SurplusTests(unittest.TestCase):
    def test_surplus_against_old_version(self):
        old = 'A.font(.system(size: 1))\nB.font(.system(size: 2))\n'
        new = 'A.font(.system(size: 1))\nC.font(.system(size: 3))\nB.font(.system(size: 2))\n'
        self.assertEqual(gate.surplus_lines(IOS, "font", new, old), [2])


if __name__ == "__main__":
    unittest.main()
