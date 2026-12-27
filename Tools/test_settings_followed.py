"""A page that shows a setting follows it (DX23876/noop_forge#194).

Since `@AppStorage` is `StoredSetting`, a view is rebuilt only by the settings it names. A page that reads one straight
from `UserDefaults`, or through a helper, and names it nowhere keeps the old value for as long as it is open: change the
units and a page behind the settings still shows the old ones. `settings_followed.py` looks for such pages. What it cannot
see (a value handed down, a read inside a model) is written at its top.
"""
from __future__ import annotations

import unittest

import settings_followed as tool

HELPERS = """
enum Units {
    static let key = "units.system"
    static let kiloKey = "step.kg", poundKey = "step.lb"
    static func metric() -> Bool { UserDefaults.standard.string(forKey: key) == "metric" }
    static func word() -> String { metric() ? "kg" : "lb" }
    static var step: Double {
        let key = metric() ? kiloKey : poundKey
        return UserDefaults.standard.double(forKey: key)
    }
    static func setSystem(_ v: String) -> Bool { let old = UserDefaults.standard.string(forKey: key); return old == v }
}
enum Other {
    private enum K { static let key = "other.key" }
    static var on: Bool { UserDefaults.standard.bool(forKey: K.key) }
}
"""


def keys(view: str, helpers: str = HELPERS) -> list[str]:
    rows = tool.findings({"Helpers.swift": helpers, "Page.swift": view}, {"Page.swift"})
    return sorted({key for _, _, _, key in rows})


class SettingsFollowedTest(unittest.TestCase):
    def test_every_page_follows_what_it_shows(self) -> None:
        rows = tool.findings(*tool.load())
        self.assertEqual([], [f"{f}:{n}: {view} shows {key}" for f, n, view, key in rows],
                         "name the setting in the view: @FollowsSettings(key) private var followed")

    def test_the_repository_is_really_read(self) -> None:
        sources, views = tool.load()
        self.assertGreater(len(views), 800)
        settings = tool.Settings({name: tool.strip_comments(text) for name, text in sources.items()})
        self.assertIn('"units.system"', settings.helpers["UnitPrefs.currentSystem"])
        self.assertIn('"clockFormatPreference"', settings.helpers["AppClock.uses24Hour"])
        # Without the line that names it a page of today is found.
        page = "StrandiOS/Forge/ForgeSleepView.swift"
        sources[page] = sources[page].replace("@FollowsSettings", "@Ignored")
        self.assertIn('"sleep.suppressedWakeDays"', {row[3] for row in tool.findings(sources, views) if row[0] == page})

    def test_a_direct_read_and_one_through_a_helper_are_found(self) -> None:
        self.assertEqual(['"a.b"'], keys(
            'struct P: View {\n    var body: some View { Text(UserDefaults.standard.string(forKey: "a.b") ?? "") }\n}'))
        self.assertEqual(['"units.system"'], keys(
            'struct P: View {\n    var body: some View { row }\n    private var row: some View { Text(Units.word()) }\n}'))
        self.assertEqual(['"step.kg"', '"step.lb"', '"units.system"'], keys(
            'struct P: View {\n    var body: some View { Text("\\(Units.step)") }\n}'))
        self.assertEqual(['"other.key"'], keys('struct P: View {\n    var body: some View { Text(Other.on ? "a" : "b") }\n}'))

    def test_a_read_in_an_extension_belongs_to_the_page(self) -> None:
        page = "struct P: View {\n    %s\n    var body: some View { row }\n}\n" \
               "extension P {\n    var row: some View { Text(Units.word()) }\n}"
        self.assertEqual(['"units.system"'], keys(page % ""))
        self.assertEqual([], keys(page % "@AppStorage(Units.key) private var raw = \"\""))

    def test_a_named_setting_is_followed(self) -> None:
        for line in ('@AppStorage("units.system") private var raw = ""', "@AppStorage(Units.key) var raw = 0",
                     "@FollowsSettings(Units.key) private var followed",
                     '@FollowsSettings(\n        "x.y",\n        "units.system") private var followed'):
            self.assertEqual([], keys(f"struct P: View {{\n    {line}\n    var body: some View {{ Text(Units.word()) }}\n}}"), line)

    def test_a_setting_of_the_whole_app_needs_any_line(self) -> None:
        helpers = HELPERS + "enum Wide {\n    static func go() { FollowsSettings.everywhere([Units.key]) }\n}\n"
        page = "struct P: View {\n    %s\n    var body: some View { Text(Units.word()) }\n}"
        self.assertEqual(['"units.system"'], keys(page % "", helpers))
        self.assertEqual([], keys(page % "@FollowsSettings private var followed", helpers))
        self.assertEqual([], keys(page % '@AppStorage("a") private var a = 0', helpers))

    def test_what_a_rebuild_does_not_evaluate_is_left_out(self) -> None:
        for body in ("Button(\"x\") { print(Units.word()) }", "Text(\"x\").onAppear { print(Units.word()) }",
                     "Text(\"x\").task(id: day) { print(Units.word()) }", "Text(\"x\") // Units.word()",
                     "Text(\"x\").onTapGesture { _ = Units.setSystem(\"a\") }"):
            self.assertEqual([], keys(f"struct P: View {{\n    var body: some View {{ {body}\n    }}\n}}"), body)
        self.assertEqual([], keys("struct P: View {\n    @State private var word = Units.word()\n"
                                  "    var body: some View { Text(word) }\n    func save() { print(Units.word()) }\n}"))

    def test_an_exemption_still_stands_for_something(self) -> None:
        """An exemption whose page or reading is gone is taken out with it."""
        kept, tool.EXEMPT = tool.EXEMPT, {}
        try:
            rows = {(view, key) for _, _, view, key in tool.findings(*tool.load())}
        finally:
            tool.EXEMPT = kept
        for view, key in kept:
            self.assertTrue(any(view in ("*", v) and key in ("*", k) for v, k in rows), (view, key))


if __name__ == "__main__":
    unittest.main()
