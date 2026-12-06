"""parity_shots.sh names only start routes that iOS's RootTabView and the Android debug start route both know.

A route renamed on iOS fails here instead of producing a blank screenshot.
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPT = ROOT / "Tools" / "parity_shots.sh"
SWIFT = ROOT / "StrandiOS" / "App" / "RootTabView.swift"
KOTLIN = ROOT / "android/app/src/main/java/com/noop/ui/forge/ForgeDemoStart.kt"


def script_list(name):
    m = re.search(rf'^{name}="([^"]+)"', SCRIPT.read_text(), re.M)
    assert m, f"{name} not found in {SCRIPT.name}"
    return m.group(1).split()


def swift_literals():
    return set(re.findall(r'"([a-z][a-z0-9-]*)"', SWIFT.read_text()))


def swift_tabs():
    m = re.search(r'let demoTabs = \[(.*?)\]', SWIFT.read_text(), re.S)
    assert m, "demoTabs table not found in RootTabView.swift"
    return set(re.findall(r'"([a-z]+)"\s*:', m.group(1)))


class ParityShotsTests(unittest.TestCase):
    def test_default_lists_parse(self):
        self.assertGreaterEqual(len(script_list("DEFAULT_TABS")), 6)
        self.assertGreaterEqual(len(script_list("DEFAULT_ROUTES")), 10)

    def test_tabs_exist_in_ios_tab_table(self):
        missing = [t for t in script_list("DEFAULT_TABS") if t not in swift_tabs()]
        self.assertEqual(missing, [], "tab names missing from RootTabView demoTabs")

    def test_routes_exist_in_ios_route_tables(self):
        literals = swift_literals()
        missing = [r for r in script_list("DEFAULT_ROUTES") if r not in literals]
        self.assertEqual(missing, [], "route names missing from RootTabView.swift")

    def test_android_route_names_exist_on_ios(self):
        text = KOTLIN.read_text()
        names = set(re.findall(r'"([a-z][a-z0-9-]*)"\s+to\b', text))
        names |= set(re.findall(r'key == "([a-z][a-z0-9-]*)"', text))
        self.assertGreater(len(names), 30)
        literals = swift_literals()
        self.assertEqual([n for n in sorted(names) if n not in literals], [],
                         "Android start-route names that iOS does not have")

    def test_android_opens_every_default_route_or_is_listed(self):
        # Routes Android cannot open yet are reported by the tool's author, not silently dropped: this
        # pins the known gap so a new one shows up as a failure.
        text = KOTLIN.read_text()
        known = set(re.findall(r'"([a-z][a-z0-9-]*)"\s+to\b', text)) | set(re.findall(r'key == "([a-z][a-z0-9-]*)"', text))
        unopened = [r for r in script_list("DEFAULT_ROUTES") if r not in known]
        self.assertEqual(unopened, [])


if __name__ == "__main__":
    unittest.main()
