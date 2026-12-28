#!/usr/bin/env python3
"""Keep every screen on theme tokens: no new hardcoded colours, text fonts or corner radii.

A theme can only restyle what reads its tokens. A `Color(red:)`, a `.font(.system(size:))` on text or a
`cornerRadius: 12` in a Forge screen stays the same under every theme, so each one is a spot the theme
editor silently cannot reach. This gate counts those literals per file and per kind and refuses a file
that has more than its allowance in `Tools/theme_tokens_baseline.json` (decision 4 of
`docs/fork/design/THEME_ENGINE_PLAN.md`).

The baseline is a per-file COUNT, not a list of line numbers (the same design as `doc_comment_lint.py`: a
line-keyed baseline goes stale on every edit). It was frozen from the tree on the day the gate landed,
while the migration rounds were still moving fonts and radii onto tokens, so it is generous today and is
meant to shrink: after a round lowers a file, run `--update-baseline`, which only ever lowers an
allowance. Raising one needs `--allow-increase` and a reason in the commit; prefer the inline escape.

Scanned: every folder that draws the app's pages (`APPLE_DIRS`, `ANDROID_DIRS`), without the token files themselves
(`TOKEN_FILE_NAMES`, ThemeCatalog.*, ThemeFontCatalog.*, Generated/**). Until 2026-12-28 only the Forge folders were
read, and the older sub-pages went past it. So that a page made later cannot do the same, `--check` also refuses a
file that draws (a SwiftUI View, a @Composable) in a folder that is neither watched nor named in `LEFT_OUT` with its
reason.

Kinds:
  colour  Color(hex:/red:/white:), UIColor(, 0xRRGGBB / 0xAARRGGBB, Kotlin Color(0x...), Color.white/.black
  font    .font(.system(...)) and .font(.custom(...)) / Font.custom on text; Kotlin fontSize = N.sp and
          TextStyle(. Not counted: symbol sizing (a statement on Image(systemName:) or Icon(), Canvas and
          Paint text sizes)
  radius  cornerRadius: N, .cornerRadius(N), Kotlin RoundedCornerShape(N.dp)

Comments and string literals are stripped before matching. A line that must keep its literal (a photo
overlay that is white under every theme, a brand colour) carries `// theme-ok: <reason>` on the same line;
a bare `// theme-ok` without a reason does not excuse anything.

Usage:
  check_theme_tokens.py --check [--base REF]     working tree against the baseline (CI, by hand)
  check_theme_tokens.py --staged                 commit-msg hook: staged scanned files only, from the index
  check_theme_tokens.py --update-baseline [--allow-increase] [--rev REV]
  check_theme_tokens.py --report [--rev REV]     totals per kind and per area

Exit 0 when no file exceeds its allowance, 1 otherwise.
"""
from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BASELINE = "Tools/theme_tokens_baseline.json"

# The Forge folders first, so the report names them on their own.
APPLE_DIRS = ("StrandiOS/Forge/", "Strand/Forge/", "StrandiOS/", "Strand/", "Packages/MuscleMap/Sources/")
ANDROID_DIRS = ("android/app/src/main/java/com/noop/ui/forge/", "android/app/src/main/java/com/noop/ui/",
                "android/app/src/main/java/com/noop/push/", "android/app/src/main/java/com/noop/update/",
                "android/app/src/main/java/com/noop/MainActivity.kt")
SCANNED_DIRS = APPLE_DIRS + ANDROID_DIRS
TOKEN_FILE_NAMES = {"ForgeTheme.swift", "ForgeTheme.kt", "ForgeDesign.kt", "ForgeTokens.kt",
                    "Theme.kt", "PaletteTokens.kt", "ChartStyleTable.kt"}
TOKEN_FILE_STEMS = {"ThemeCatalog", "ThemeFontCatalog"}

#: Folders that draw and are not scanned, each with its reason.
LEFT_OUT = {
    "Packages/StrandDesign/": "the design system itself: the tokens and the pieces a theme is read by",
    "StrandiOSWidgets/": "Home Screen widgets draw in WidgetKit's own process and look",
    "NOOPWatch/": "the watch app is black under every theme",
    "NOOPWatchComplications/": "the watch face colours them",
    "android/app/src/main/java/com/noop/widget/": "Home Screen widgets draw in the launcher and its look",
}

KINDS = ("colour", "font", "radius")

DRAWS = {".swift": re.compile(r"^[^/\n]*\b(?:struct|class|enum|extension)\s+\w+[^{\n]*:\s*(?:[\w.]+\s*,\s*)*View\b", re.M),
         ".kt": re.compile(r"^\s*@Composable\b", re.M)}

HINTS = {
    ("apple", "colour"): "use ForgeColor (ForgeColor.text, .secondary, .tertiary, .accent, .onAccent, .card, "
                         ".raised, .charge/.effort/.rest, .onDarkPhoto) instead of a literal colour",
    ("android", "colour"): "use Forge.colors (Forge.colors.text, .textSecondary, .textTertiary, .accent, "
                           ".onAccent, .surface, .inset, .charge/.effort/.rest, .onDark) instead of a literal colour",
    ("apple", "font"): "use a ForgeFont role (ForgeFont.largeTitle, .headerTitle, .section, .cardTitle, "
                       ".figure(_:), .body, .rowLabel, .axis, .caption, .overDate, .editorial; "
                       "ForgeFont.rounded(_:_:) for a sized figure) instead of .system/.custom",
    ("android", "font"): "use a Forge.type role (Forge.type.title1, .title2, .headline, .body, .bodyNumber, "
                         ".subhead, .caption, .captionNumber, .footnote, .overline, .heroNumber) instead of "
                         "fontSize = N.sp or TextStyle(",
    ("apple", "radius"): "use ForgeRadius (ForgeRadius.card, .inner, .control, .button, .panel) instead of a "
                         "numeric corner radius",
    ("android", "radius"): "use ForgeMetrics (ForgeMetrics.cardRadius, .groupedRadius, .innerRadius, "
                           ".controlRadius, .buttonRadius, .panelRadius, .heroRadius) instead of "
                           "RoundedCornerShape(N.dp)",
}

_NUM = r"\d+(?:\.\d+)?"
PATTERNS = {
    ("apple", "colour"): re.compile(
        r"\bColor\(\s*(?:hex|red|white)\s*:|\bUIColor\(|\bColor\.(?:white|black)\b|\b0x[0-9A-Fa-f]{6}(?:[0-9A-Fa-f]{2})?\b"),
    ("android", "colour"): re.compile(
        r"\bColor\(\s*0x[0-9A-Fa-f]+|\bColor\.(?:White|Black)\b|\b0x[0-9A-Fa-f]{6}(?:[0-9A-Fa-f]{2})?\b"),
    ("apple", "font"): re.compile(r"\.font\(\s*(?:Font)?\.(?:system|custom)\(|\bFont\.custom\("),
    ("android", "font"): re.compile(rf"\bfontSize\s*=\s*{_NUM}f?\.sp\b|\bTextStyle\("),
    ("apple", "radius"): re.compile(rf"\bcornerRadius\s*:\s*{_NUM}\b|\.cornerRadius\(\s*{_NUM}\s*[,)]"),
    ("android", "radius"): re.compile(
        rf"\bRoundedCornerShape\(\s*(?:\w+\s*=\s*)?{_NUM}f?\.dp"),
}

# Symbol sizing and canvas text are not text fonts.
APPLE_SYMBOL = re.compile(r"\bImage\(\s*systemName\s*:")
ANDROID_FONT_EXEMPT = re.compile(r"\bIcon\(|\bdrawText\(|\btextMeasurer\b|\bTextMeasurer\b|\bPaint\(|\bpaint\.|"
                                 r"\btextSize\b|\bnativeCanvas\b")
ESCAPE = re.compile(r"\btheme-ok\b(\s*:\s*\S)?")


# ---------------------------------------------------------------------------------------------------------
# Scanning

def platform_of(path: str) -> str | None:
    if any(path.startswith(d) for d in APPLE_DIRS) and path.endswith(".swift"):
        return "apple"
    if any(path.startswith(d) for d in ANDROID_DIRS) and path.endswith(".kt"):
        return "android"
    return None


def is_scanned(path: str) -> bool:
    if platform_of(path) is None:
        return False
    name = path.rsplit("/", 1)[-1]
    if name in TOKEN_FILE_NAMES or name.split(".", 1)[0] in TOKEN_FILE_STEMS:
        return False
    return "/Generated/" not in path


def split_code(text: str) -> list[tuple[str, str]]:
    """Per line: (code with comments and string contents removed, comment text)."""
    out: list[tuple[str, str]] = []
    depth = 0          # nested block comment depth
    triple = False     # inside a \"\"\" string
    for line in text.split("\n"):
        code: list[str] = []
        comment: list[str] = []
        i, n = 0, len(line)
        in_str = False
        while i < n:
            c = line[i]
            if depth:
                if line.startswith("*/", i):
                    depth -= 1
                    i += 2
                elif line.startswith("/*", i):
                    depth += 1
                    i += 2
                else:
                    comment.append(c)
                    i += 1
                continue
            if triple:
                if line.startswith('"""', i):
                    triple = False
                    code.append('"""')
                    i += 3
                else:
                    i += 1
                continue
            if in_str:
                if c == "\\":
                    i += 2
                elif c == '"':
                    in_str = False
                    code.append('"')
                    i += 1
                else:
                    i += 1
                continue
            if line.startswith("//", i):
                comment.append(line[i + 2:])
                break
            if line.startswith("/*", i):
                depth += 1
                i += 2
                continue
            if line.startswith('"""', i):
                triple = True
                code.append('"""')
                i += 3
                continue
            if c == '"':
                in_str = True
                code.append('"')
                i += 1
                continue
            if c == "'":  # Kotlin char literal: '"', '\n'
                m = re.match(r"'(?:\\.|[^'\\])'", line[i:])
                if m:
                    code.append("''")
                    i += m.end()
                    continue
            code.append(c)
            i += 1
        out.append(("".join(code), " ".join(comment)))
    return out


def scan_text(path: str, text: str) -> tuple[dict[str, list[int]], list[int]]:
    """Hits per kind as line numbers (a line repeats once per hit), and lines with a bare `theme-ok`."""
    platform = platform_of(path)
    hits: dict[str, list[int]] = {k: [] for k in KINDS}
    bare: list[int] = []
    if platform is None:
        return hits, bare
    head = ""  # the line a Swift modifier chain hangs from
    for no, (code, comment) in enumerate(split_code(text), start=1):
        stripped = code.strip()
        if platform == "apple":
            if stripped.startswith("."):
                statement = head + " " + code
            else:
                if stripped:
                    head = code
                statement = code
        else:
            statement = code
        line_hits = {k: len(PATTERNS[(platform, k)].findall(code)) for k in KINDS}
        if line_hits["font"]:
            if platform == "apple" and APPLE_SYMBOL.search(statement):
                line_hits["font"] = 0
            elif platform == "android" and ANDROID_FONT_EXEMPT.search(code):
                line_hits["font"] = 0
        if not any(line_hits.values()):
            continue
        esc = ESCAPE.search(comment)
        if esc:
            if esc.group(1):
                continue
            bare.append(no)
        for k, count in line_hits.items():
            hits[k].extend([no] * count)
    return hits, bare


# ---------------------------------------------------------------------------------------------------------
# Sources: working tree, index or a revision

def git(*args: str, root: Path = ROOT) -> str:
    return subprocess.run(["git", *args], cwd=root, capture_output=True, text=True, check=True).stdout


def git_show(spec: str, root: Path = ROOT) -> str | None:
    r = subprocess.run(["git", "show", spec], cwd=root, capture_output=True)
    return r.stdout.decode("utf-8", "replace") if r.returncode == 0 else None


def tree_files(root: Path) -> dict[str, str]:
    files: dict[str, str] = {}
    for d in SCANNED_DIRS:
        base = root / d
        if not base.is_dir():
            continue
        for p in sorted(base.rglob("*")):
            rel = p.relative_to(root).as_posix()
            if p.is_file() and is_scanned(rel) and not any(s in rel for s in ("/build/", "/.build/")):
                files[rel] = p.read_text(encoding="utf-8", errors="replace")
    return files


def unwatched(root: Path, names: list[str] | None = None) -> list[str]:
    """Files that draw a page or a part of one in a folder that is neither scanned nor left out with a reason."""
    if names is None:
        if (root / ".git").exists():
            names = git("ls-files", "--cached", "--others", "--exclude-standard", root=root).splitlines()
        else:
            names = [p.relative_to(root).as_posix() for p in root.rglob("*") if p.is_file()]
    found = []
    for rel in sorted(set(names)):
        draws = DRAWS.get(Path(rel).suffix)
        if draws is None or rel.startswith(SCANNED_DIRS) or rel.startswith(tuple(LEFT_OUT)):
            continue
        if re.search(r"(?:^|/)(?:\w*Tests?|test|androidTest)/", rel) or not (root / rel).is_file():
            continue
        if draws.search((root / rel).read_text(encoding="utf-8", errors="replace")):
            found.append(rel)
    return found


def report_unwatched(found: list[str]) -> int:
    if not found:
        return 0
    print("\ntheme tokens: these files draw in no watched folder, so no theme check would ever see them:\n  "
          + "\n  ".join(found)
          + "\n  Add the folder to APPLE_DIRS or ANDROID_DIRS in Tools/check_theme_tokens.py, or to LEFT_OUT with the\n"
            "  reason why a theme does not reach it.", file=sys.stderr)
    return 1


def rev_files(rev: str, root: Path) -> dict[str, str]:
    names = git("ls-tree", "-r", "--name-only", rev, "--", *[d.rstrip("/") for d in SCANNED_DIRS], root=root)
    files: dict[str, str] = {}
    for rel in names.splitlines():
        if is_scanned(rel):
            text = git_show(f"{rev}:{rel}", root)
            if text is not None:
                files[rel] = text
    return files


def count_files(files: dict[str, str]) -> dict[str, dict[str, int]]:
    counts: dict[str, dict[str, int]] = {}
    for rel, text in files.items():
        hits, _ = scan_text(rel, text)
        c = {k: len(v) for k, v in hits.items() if v}
        if c:
            counts[rel] = c
    return counts


# ---------------------------------------------------------------------------------------------------------
# Baseline

def load_baseline(root: Path, text: str | None = None) -> dict[str, dict[str, int]]:
    if text is None:
        p = root / BASELINE
        if not p.exists():
            return {}
        text = p.read_text(encoding="utf-8")
    return json.loads(text).get("files", {})


def dump_baseline(files: dict[str, dict[str, int]]) -> str:
    clean = {f: {k: files[f][k] for k in KINDS if files[f].get(k)} for f in sorted(files)}
    clean = {f: c for f, c in clean.items() if c}
    doc = {
        "about": "Allowed hardcoded colour/font/radius literals per screen file. Written by "
                 "Tools/check_theme_tokens.py --update-baseline; it only ratchets down.",
        "version": 1,
        "files": clean,
    }
    return json.dumps(doc, indent=2, sort_keys=True, ensure_ascii=False) + "\n"


def ratchet(old: dict[str, dict[str, int]], current: dict[str, dict[str, int]],
            allow_increase: bool) -> tuple[dict[str, dict[str, int]], list[str]]:
    """New allowances: the lower of old and current, or current outright with allow_increase."""
    if allow_increase:
        return current, []
    kept: list[str] = []
    new: dict[str, dict[str, int]] = {}
    for f in sorted(set(old) | set(current)):
        if f not in current:
            continue  # file gone or clean: drop its allowance
        row = {}
        for k in KINDS:
            have = current[f].get(k, 0)
            allowed = old.get(f, {}).get(k, 0)
            if have > allowed:
                kept.append(f"{f}: {k} {have} > allowance {allowed}, not raised")
            row[k] = min(have, allowed)
        new[f] = row
    return new, kept


# ---------------------------------------------------------------------------------------------------------
# Check

def surplus_lines(rel: str, kind: str, new_text: str, old_text: str | None) -> list[int]:
    """Lines whose hit has no twin (same code text) in the old version; all hit lines if none can be told."""
    new_hits, _ = scan_text(rel, new_text)
    lines = new_hits[kind]
    if not old_text:
        return sorted(set(lines))
    new_code = split_code(new_text)
    old_hits, _ = scan_text(rel, old_text)
    old_code = split_code(old_text)
    pool = Counter(old_code[n - 1][0].strip() for n in old_hits[kind])
    fresh = []
    for n in lines:
        key = new_code[n - 1][0].strip()
        if pool[key]:
            pool[key] -= 1
        else:
            fresh.append(n)
    return sorted(set(fresh or lines))


def check(files: dict[str, str], baseline: dict[str, dict[str, int]], old_of, scope: str) -> int:
    failures: list[str] = []
    improved: list[str] = []
    for rel in sorted(files):
        text = files[rel]
        hits, bare = scan_text(rel, text)
        platform = platform_of(rel)
        for k in KINDS:
            have = len(hits[k])
            allowed = baseline.get(rel, {}).get(k, 0)
            if have > allowed:
                lines = surplus_lines(rel, k, text, old_of(rel))
                shown = ", ".join(map(str, lines[:20])) + (" …" if len(lines) > 20 else "")
                msg = [f"  ✖ {rel}: {have} hardcoded {k} literal(s), allowance {allowed}"
                       + (" (new file)" if rel not in baseline else ""),
                       f"      lines: {shown}",
                       f"      fix: {HINTS[(platform, k)]}"]
                bare_here = sorted(set(bare) & set(lines))
                if bare_here:
                    msg.append(f"      note: `// theme-ok` needs a reason (`// theme-ok: why`) on line(s) "
                               f"{', '.join(map(str, bare_here))}")
                failures.append("\n".join(msg))
            elif have < allowed:
                improved.append(f"  IMPROVED {rel}: {k} {have} < allowance {allowed}")
    if improved:
        print("\n".join(improved))
        print("  run `python3 Tools/check_theme_tokens.py --update-baseline` to lower the allowances.")
    if not failures:
        print(f"theme tokens: ok ({scope}, {len(files)} file(s))")
        return 0
    print("", file=sys.stderr)
    print(f"theme tokens: {len(failures)} allowance(s) exceeded ({scope})", file=sys.stderr)
    print("\n".join(failures), file=sys.stderr)
    print(
        "\n  A theme cannot restyle a literal, so new ones go on the tokens named above. A literal that must\n"
        "  stay (white on a photo, a brand mark) carries `// theme-ok: <reason>` on the same line.\n\n"
        "  Whose problem this is: the scan reads only the screen folders and\n"
        f"  {BASELINE}, so a count moves only through a commit that touches the file named above.\n"
        "  If your change touched it, the surplus is yours. If it did not, the base moved: that file was\n"
        "  changed after the baseline was written without passing this gate (--no-verify, a clone without\n"
        "  hooks); the author of that commit brings it back down or records the allowance with\n"
        "  `--update-baseline --allow-increase` and a reason in their commit.",
        file=sys.stderr)
    return 1


def staged_files(root: Path) -> list[str]:
    out = git("diff", "--cached", "--name-only", "--diff-filter=ACMR", root=root)
    return [f for f in out.splitlines() if is_scanned(f)]


def report(files: dict[str, str]) -> None:
    counts = count_files(files)
    per_platform: dict[str, Counter] = defaultdict(Counter)
    per_area: dict[str, Counter] = defaultdict(Counter)
    for rel, c in counts.items():
        platform = platform_of(rel)
        base = next(d for d in SCANNED_DIRS if rel.startswith(d))
        rest = rel[len(base):]
        area = base + (rest.split("/", 1)[0] + "/" if "/" in rest else "")
        per_platform[platform].update(c)
        per_area[area].update(c)
    print(f"{'':52}" + "".join(f"{k:>8}" for k in KINDS))
    for p in sorted(per_platform):
        print(f"{p:52}" + "".join(f"{per_platform[p][k]:>8}" for k in KINDS))
    print()
    for a in sorted(per_area):
        print(f"{a:52}" + "".join(f"{per_area[a][k]:>8}" for k in KINDS))
    total = Counter()
    for c in per_platform.values():
        total.update(c)
    print(f"\n{'total (' + str(len(counts)) + ' files)':52}" + "".join(f"{total[k]:>8}" for k in KINDS))


def main(argv=None, root: Path = ROOT) -> int:
    p = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    mode = p.add_mutually_exclusive_group(required=True)
    mode.add_argument("--check", action="store_true")
    mode.add_argument("--staged", action="store_true")
    mode.add_argument("--update-baseline", action="store_true")
    mode.add_argument("--report", action="store_true")
    p.add_argument("--rev", help="read files from this revision instead of the working tree")
    p.add_argument("--base", default="HEAD", help="--check: revision the surplus lines are compared with")
    p.add_argument("--allow-increase", action="store_true")
    a = p.parse_args(argv)

    if a.staged:
        added = git("diff", "--cached", "--name-only", "--diff-filter=ACMR", root=root).splitlines()
        outside = report_unwatched(unwatched(root, added))
        names = staged_files(root)
        if not names:
            return outside
        files = {f: (git_show(f":{f}", root) or "") for f in names}
        base_text = git_show(f":{BASELINE}", root)
        baseline = load_baseline(root, base_text)
        return check(files, baseline, lambda f: git_show(f"HEAD:{f}", root), "staged files") or outside

    files = rev_files(a.rev, root) if a.rev else tree_files(root)
    if a.report:
        report(files)
        return 0
    if a.update_baseline:
        new, kept = ratchet(load_baseline(root), count_files(files), a.allow_increase)
        (root / BASELINE).parent.mkdir(parents=True, exist_ok=True)
        (root / BASELINE).write_text(dump_baseline(new), encoding="utf-8")
        for line in kept:
            print("  " + line, file=sys.stderr)
        print(f"wrote {BASELINE} ({len([f for f in new if any(new[f].values())])} files)")
        return 0
    outside = 0 if a.rev else report_unwatched(unwatched(root))
    return check(files, load_baseline(root), lambda f: git_show(f"{a.base}:{f}", root),
                 a.rev or "working tree") or outside


if __name__ == "__main__":
    sys.exit(main())
