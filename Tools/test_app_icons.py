"""Every app icon of the shared list (`AppIconCatalog`, StrandCore) is there on both phones.

A name that is missing in one place fails quietly: iOS answers "couldn't change the icon", Android would switch the
only launcher entry off for one that does not exist. So the list, the iPhone's asset catalogue and `project.yml`,
Android's manifest, its mipmaps and `LauncherIcon` have to name the same icons.
"""
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CATALOG = ROOT / "Packages/StrandCore/Sources/StrandCore/AppIconCatalog.swift"
ASSETS = ROOT / "StrandiOS/Resources/Assets.xcassets"
RES = ROOT / "android/app/src/main/res"


class AppIconsTest(unittest.TestCase):
    def setUp(self):
        text = CATALOG.read_text(encoding="utf-8")
        self.rows = re.findall(r'Choice\(id: "(\w+)", appleIcon: (?:"([\w-]+)"|nil), androidAlias: "([\w.]+)"\)', text)
        self.assertGreaterEqual(len(self.rows), 6)

    def test_the_iphone_ships_every_icon(self):
        project = (ROOT / "project.yml").read_text(encoding="utf-8")
        block = project[project.index("CFBundleAlternateIcons:"):project.index("NSSupportsLiveActivities")]
        declared = set(re.findall(r"^ +(AppIcon-\w+):$", block, re.M))
        self.assertEqual(declared, {apple for _, apple, _ in self.rows if apple})
        for id_, apple, _ in self.rows:
            for folder in (f"{apple or 'AppIcon'}.appiconset", f"icon-preview-{id_}.imageset"):
                contents = json.loads((ASSETS / folder / "Contents.json").read_text(encoding="utf-8"))
                files = [i["filename"] for i in contents["images"] if "filename" in i]
                self.assertTrue(files, folder)
                for name in files:
                    self.assertTrue((ASSETS / folder / name).is_file(), f"{folder}/{name}")

    def test_android_has_one_entry_for_every_icon(self):
        manifest = (ROOT / "android/app/src/main/AndroidManifest.xml").read_text(encoding="utf-8")
        entries = re.findall(r'<activity-alias\s+android:name="(com\.noop\.Icon\w+)".*?android:enabled="(\w+)".*?'
                             r'android:icon="@mipmap/(\w+)".*?</activity-alias>', manifest, re.S)
        aliases = [alias for _, _, alias in self.rows]
        self.assertEqual({name for name, _, _ in entries}, set(aliases))
        self.assertEqual([name for name, enabled, _ in entries if enabled == "true"], [aliases[0]])
        switch = (ROOT / "android/app/src/main/java/com/noop/ui/LauncherIcon.kt").read_text(encoding="utf-8")
        drawn = re.findall(r'"(com\.noop\.Icon\w+)" to R\.mipmap\.(\w+)', switch)
        self.assertEqual([name for name, _ in drawn], aliases)
        self.assertEqual(dict(drawn), {name: icon for name, _, icon in entries})
        for _, icon in drawn:
            layers = (RES / f"mipmap-anydpi-v26/{icon}.xml").read_text(encoding="utf-8")
            for layer in ("background", "foreground", "monochrome"):
                name = re.search(rf'<{layer} android:drawable="@drawable/(\w+)"', layers)
                self.assertIsNotNone(name, f"{icon}: {layer}")
                self.assertTrue(list(RES.glob(f"drawable*/{name.group(1)}.*")), f"{icon}: {name.group(1)}")

    def test_notifications_never_lead_to_an_entry_that_can_be_switched_off(self):
        activity = (ROOT / "android/app/src/main/java/com/noop/ui/MainActivity.kt").read_text(encoding="utf-8")
        body = activity.split("fun appLaunchIntent(", 1)[1].split("\n\n", 1)[0]
        self.assertIn("MainActivity::class.java", body)
        self.assertNotIn("getLaunchIntentForPackage", body)


if __name__ == "__main__":
    unittest.main()
