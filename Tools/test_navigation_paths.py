#!/usr/bin/env python3
"""A page opened by a destination link must not hold value links.

The tabs' stacks are bound to a path. A page pushed by `NavigationLink { Page() }` or `navigationDestination(isPresented:)` is
not on that path, so a `NavigationLink(value:)` inside it opens its page BELOW the visible one: the tap seems to do
nothing. "Pause the plan" was dead this way until 2026-12-31. Inside such a page use a destination link, or put the page
itself on the path (`ForgeRoute`, `\\.forgeOpen`).

It reads names, not types: a link one view passes to another as a closure is not seen.
"""
import re
import subprocess
import unittest
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
#: Views whose value links are not drawn when they stand in an off-path page, with the reason.
FINE = {"BadgesCard": "GoalBadgesView draws it with showsAllLink: false"}
#: Files whose links are left alone, with the reason.
CLASSIC = {"Strand/Screens/TrainingHubView.swift": "the classic design, whose pages were built around these links",
           "Strand/Screens/DashboardExtraSectionsToggleList.swift": "the classic design's cards",
           "Strand/Screens/SettingsView+Device.swift": "YourDataView opens its settings pages by destination links itself"}


def closing(text: str, start: int) -> int:
    depth = 0
    for i in range(start, len(text)):
        depth += {"{": 1, "}": -1}.get(text[i], 0)
        if depth == 0:
            return i
    return len(text)


def buried_links(texts: dict) -> list:
    bodies, off_path = defaultdict(list), defaultdict(set)
    for text in texts.values():
        for m in re.finditer(r"^(?:private |fileprivate |public )?struct (\w+)[^\n{]*\{", text, re.M):
            bodies[m[1]].append(text[m.start():closing(text, m.end() - 1)])
    for name, text in texts.items():
        if name in CLASSIC:
            continue
        for m in re.finditer(r"NavigationLink\s*\{|navigationDestination\((?:isPresented|item):[^)]*\)\s*\{", text):
            start = text.index("{", m.start())
            for view in re.findall(r"\b([A-Z]\w+)\s*[({]", text[start:closing(text, start)]):
                if view in bodies:
                    off_path[view].add(name)

    def reach(view, seen, depth=0):
        if view in seen or view in FINE or depth > 3:
            return set()
        seen.add(view)
        found = set()
        for body in bodies.get(view, []):
            if "NavigationLink(value:" in body:
                found.add(view)
            for child in set(re.findall(r"\b([A-Z]\w+)\s*[({]", body)):
                found |= reach(child, seen, depth + 1)
        return found

    return sorted(f"{view} (opened in {min(where)}) holds a value link in {inner}"
                  for view, where in off_path.items() for inner in reach(view, set()))


class NavigationPathsTest(unittest.TestCase):
    def test_no_value_link_in_an_off_path_page(self):
        files = subprocess.run(["git", "ls-files", "StrandiOS/*.swift", "Strand/*.swift"], cwd=ROOT, capture_output=True, text=True,
                               check=True).stdout.split("\n")
        texts = {f: (ROOT / f).read_text(encoding="utf-8") for f in files if f and (ROOT / f).exists()}
        self.assertGreater(len(texts), 200)
        self.assertEqual(buried_links(texts), [])

    def test_a_buried_link_is_found(self):
        page = "struct Page: View {\n  var body: some View { Row() }\n}\nstruct Row: View {\n  var body: some View { NavigationLink(value: X.a) { T() } }\n}\n"
        self.assertEqual(len(buried_links({"a": page + "struct Root: View {\n var body: some View { NavigationLink { Page() } label: { T() } }\n}\n"})), 1)
        self.assertEqual(buried_links({"a": page}), [])


if __name__ == "__main__":
    unittest.main()
