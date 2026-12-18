"""The menu-colour table is one table on both phones (owner, 2026-12-18).

iOS `MenuTopic` (Packages/StrandDesign/Sources/StrandDesign/MenuHues.swift) and Android `MenuTopic`
(android/app/src/main/java/com/noop/ui/forge/ForgeMenuHues.kt) must name the same topics with the same hues,
and each iOS "More about …" footer group (`ForgeAllIn` in StrandiOS/Forge/ForgeNavigation.swift) must not show
one hue twice.
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SWIFT = ROOT / "Packages/StrandDesign/Sources/StrandDesign/MenuHues.swift"
KOTLIN = ROOT / "android/app/src/main/java/com/noop/ui/forge/ForgeMenuHues.kt"
FOOTERS = ROOT / "StrandiOS/Forge/ForgeNavigation.swift"


def swift_table():
    text = SWIFT.read_text(encoding="utf-8")
    body = text[text.index("public var role: AppleInspiredColorRole"):]
    return dict(re.findall(r"case \.(\w+): return \.(\w+)", body[: body.index("public var color")]))


def kotlin_table():
    text = KOTLIN.read_text(encoding="utf-8")
    body = text[text.index("enum class MenuTopic"):]
    return dict(re.findall(r"^\s*(\w+)\(MenuHue\.(\w+)\)", body, re.M))


class MenuHuesParity(unittest.TestCase):
    def test_both_phones_share_one_topic_table(self):
        ios, android = swift_table(), kotlin_table()
        self.assertGreaterEqual(len(ios), 12, "the iOS MenuTopic table was not found")
        self.assertEqual(ios, android)

    def test_no_hue_twice_in_one_footer_group(self):
        ios = swift_table()
        text = FOOTERS.read_text(encoding="utf-8")
        start = text.index("enum ForgeAllIn {")
        body = text[start:text.index("struct ForgeHealthAllIn", start)]
        # Each group is one bracketed list of entries: `[ ... ]` assigned to a var/let or inside ForgeAllInGroup.
        groups = re.split(r"\n\s*(?:var|let) \w+ = \[|ForgeAllInGroup\(title: [^,]+, entries: \[", body)
        checked = 0
        for group in groups[1:]:
            hues = []
            for m in re.finditer(r"topic: \.(\w+)(?:, hue: \.(\w+))?", group.split("ForgeAllInGroup(title")[0]):
                hues.append(m.group(2) or ios[m.group(1)])
            if hues:
                checked += 1
                self.assertEqual(len(hues), len(set(hues)), f"a hue twice in one footer group: {hues}")
        self.assertGreaterEqual(checked, 8, "too few footer groups found; the parser no longer matches the source")


if __name__ == "__main__":
    unittest.main()
