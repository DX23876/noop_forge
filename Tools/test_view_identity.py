#!/usr/bin/env python3
"""Siblings must not share one `.id(...)`.

Settings > Training showed "Kettlebells" four times (2026-12-27): one function built four rows and gave each the same
`.id(revision)`. A stack that reads its subviews by id (`Group(subviews:)`, `ForEach`, a lazy stack) then draws one of
them for all. The compiler accepts it and a plain VStack hides it, so the source is checked:

1. a view function that is called more than once must put one of its own arguments (or something made from them) into the
   `.id` it gives its view;
2. one body must not give the same `.id` to two views.
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FOLDERS = ["Strand", "StrandiOS", "StrandiOSShared", "StrandiOSWidgets", "NOOPWatch", "Packages/StrandDesign/Sources"]
DECL = re.compile(r"\b(?:func\s+(\w+)(?:<[^>]*>)?\s*\(|var\s+(\w+)\s*:\s*some\s+View\s*\{)")
WORD = re.compile(r"[A-Za-z_]\w*")


def closing(text, start, opening="(", closer=")"):
    """The index of the bracket that closes the one at `start`; string literals are skipped."""
    depth, i = 0, start
    while i < len(text):
        c = text[i]
        if c == '"':
            i += 1
            while i < len(text) and text[i] != '"':
                i += 2 if text[i] == "\\" and text[i + 1:i + 2] != "(" else 1
        elif c == opening:
            depth += 1
        elif c == closer:
            depth -= 1
            if depth == 0:
                return i
        i += 1
    return len(text) - 1


def without_comments(text):
    return re.sub(r"(?m)(^|\s)//.*$", r"\1", text)


def view_bodies(text):
    """(name, arguments or None for a property, body) of every function or property that builds a view."""
    for m in DECL.finditer(text):
        if m.group(1):
            end = closing(text, m.end() - 1)
            brace = text.find("{", end)
            head = text[end + 1:brace]
            if brace < 0 or not re.search(r"->\s*(some\s+View|AnyView)", head) or "}" in head:
                continue
            args = text[m.end():end]
        else:
            brace, args = m.end() - 1, None
        yield m.group(1) or m.group(2), args, text[brace:closing(text, brace, "{", "}") + 1]


def argument_names(args):
    """The names a function's body knows its arguments by: `_ row: Row, of day: Date` gives row and day."""
    return {m.group(1) for m in re.finditer(r"(\w+)\s*:", args)}


def local_names(body):
    names = set(re.findall(r"\b(?:let|var|for|case)\s+(?:let\s+)?\(?(\w+)", body))
    for inside in re.findall(r"\{\s*(?:\[[^\]]*\]\s*)?\(?([\w\s,]+?)\)?\s+in\b", body):
        names |= set(WORD.findall(inside))
    return names


def ids(body):
    for m in re.finditer(r"\.id\(", body):
        yield re.sub(r"\s+", " ", body[m.end():closing(body, m.end() - 1)]).strip()


def problems(text):
    text = without_comments(text)
    found = []
    for name, args, body in view_bodies(text):
        expressions = list(ids(body))
        for twice in sorted({e for e in expressions if expressions.count(e) > 1}):
            found.append(f"{name}: two views carry .id({twice})")
        if args is None:
            continue
        calls = len(re.findall(r"(?<!func )\b" + re.escape(name) + r"\(", text))
        known = argument_names(args) | local_names(body)
        for e in expressions:
            if calls > 1 and not known & set(WORD.findall(e)):
                found.append(f"{name}: every one of its {calls} views carries the same .id({e})")
    return found


class ViewIdentityTests(unittest.TestCase):
    def test_no_siblings_share_an_id(self):
        found = []
        for folder in FOLDERS:
            for path in sorted((ROOT / folder).rglob("*.swift")):
                found += [f"{path.relative_to(ROOT)}: {p}" for p in problems(path.read_text(encoding="utf-8"))]
        self.assertEqual(found, [], "Put what tells the rows apart into the id, e.g. .id(\"\\(name)-\\(revision)\")")

    def test_it_sees_the_four_kettlebells(self):
        rows = """
        var rows: some View { Stack { row("A", .a); row("B", .b) } }
        func row(_ label: String, _ path: Path) -> some View { Text(label).id(revision) }
        """
        self.assertEqual(len(problems(rows)), 1)
        self.assertEqual(problems(rows.replace(".id(revision)", '.id("\\(label)-\\(revision)")')), [])

    def test_it_sees_two_views_with_one_id_in_a_body(self):
        self.assertEqual(len(problems('var body: some View { VStack { a.id("top"); b.id("top") } }')), 1)
        self.assertEqual(problems('var body: some View { VStack { a.id("top"); b.id("end") } }'), [])


if __name__ == "__main__":
    unittest.main()
