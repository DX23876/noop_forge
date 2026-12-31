#!/usr/bin/env python3
"""A plain button takes a tap only on what is drawn. A row with a gap between its text and its arrow did nothing when touched in the
middle, in 47 places (2026-12-31): such a label uses `.plainRow`, or says `contentShape` itself."""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def block_end(text: str, start: int) -> int:
    depth = 0
    for i in range(start, min(len(text), start + 6000)):
        if text[i] == "{":
            depth += 1
        elif text[i] == "}":
            depth -= 1
            if depth == 0:
                return i + 1
    return min(len(text), start + 6000)


def dead_gaps(text: str) -> list[int]:
    """The lines of the plain buttons whose label leaves room that takes no tap."""
    found = []
    for m in re.finditer(r"\bButton\b[^\n{]*\{", text):
        start = m.end() - 1
        end = block_end(text, start)
        label = re.match(r"\s*label:\s*\{", text[end:end + 40])
        if label:
            start, end = end, block_end(text, end + label.end() - 1)
        body = text[start:end]
        modifiers = []
        for line in text[end:end + 500].split("\n"):
            line = line.strip()
            if line.startswith((".", "//")) or (not modifiers and not line):
                modifiers.append(line)
            else:
                break
        after = " ".join(modifiers)
        if ".buttonStyle(.plain)" in after and "contentShape" not in body + after \
                and ("Spacer" in body or "maxWidth: .infinity" in body) and not re.search(r"\.background|glassEffect|\.fill\(", body):
            found.append(text.count("\n", 0, m.start()) + 1)
    return found


class PlainButtonTests(unittest.TestCase):
    def test_every_row_takes_a_tap_in_its_middle(self):
        found = [f"{f.relative_to(ROOT)}:{n}" for folder in ("Strand", "StrandiOS") for f in sorted((ROOT / folder).rglob("*.swift"))
                 for n in dead_gaps(f.read_text(encoding="utf-8"))]
        self.assertEqual(found, [], "use .buttonStyle(.plainRow)")

    def test_the_check_sees_one(self):
        row = 'Button { go() } label: {\n HStack { Text("a"); Spacer(); Image("b") }\n}\n.buttonStyle(.plain)\n'
        self.assertEqual(dead_gaps(row), [1])
        self.assertEqual(dead_gaps(row.replace(".plain)", ".plainRow)")), [])


if __name__ == "__main__":
    unittest.main()
