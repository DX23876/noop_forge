"""The look of a capture run (screens/looks.py): theme, text size, units and demo state, on both phones."""
from __future__ import annotations

import sys
import re
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from screens import android_prefs, ios_plan, looks, registry  # noqa: E402


class LookTest(unittest.TestCase):
    def test_default_look_changes_nothing(self):
        look = looks.Look()
        self.assertTrue(look.is_default)
        self.assertEqual(look.ios_run_args(), [])
        self.assertEqual(look.android_prefs(), {})
        self.assertEqual(look.android_extras(), [])
        self.assertEqual(look.android_font_scale(), "1.0")
        self.assertEqual(look.ios_page_args(["--demo-data", "--demo-tab", "today"]), ["--demo-data", "--demo-tab", "today"])

    def test_ios_arguments_go_into_the_argument_domain(self):
        args = looks.Look("lumen", "largest", "imperial").ios_run_args()
        self.assertEqual(args[:4], ["-noop.forgeDesign.colorProfile", "lumen", "-units.system", "imperial"])
        self.assertNotIn("-UIPreferredContentSizeCategoryName", args, "it had no effect: the simulator's own setting counts")

    def test_the_largest_text_is_set_on_the_simulator(self):
        self.assertEqual(looks.Look(text="largest").ios_content_size(), "accessibility-extra-extra-extra-large")
        self.assertEqual(looks.Look().ios_content_size(), "large")
        script = (Path(__file__).resolve().parent / "screens/run_ios.sh").read_text(encoding="utf-8")
        self.assertIn('content_size "$CONTENT_SIZE"', script)
        self.assertIn("trap ", script)

    def test_a_capture_opens_the_page_not_its_introduction(self):
        for key in ("-food.setup.done", "-goals.introSeen", "-energy.onboarding.seen"):
            at = ios_plan.CAPTURE_ARGS.index(key)
            self.assertEqual(ios_plan.CAPTURE_ARGS[at + 1], "YES")

    def test_android_writes_the_same_keys(self):
        look = looks.Look("anvil", "largest", "imperial")
        self.assertEqual(look.android_prefs(), {"noop.forgeDesign.colorProfile": "anvil", "units.system": "imperial"})
        self.assertEqual(look.android_font_scale(), "2.0")
        xml = android_prefs.capture_prefs("", "de", look.android_prefs())
        self.assertIn('name="noop.forgeDesign.colorProfile">anvil<', xml)

    def test_fresh_drops_the_seed_on_ios_and_clears_on_android(self):
        look = looks.Look(state="fresh")
        self.assertEqual(look.ios_page_args(["--demo-data", "--demo-tab", "today"]), ["--demo-tab", "today", "--demo-fresh"])
        self.assertEqual(look.android_extras(), ["--ez", "demo_fresh", "true"])
        self.assertTrue(look.android_needs_clear)

    def test_strap_state_exists_on_both_phones(self):
        look = looks.Look(state="strap-noPulse")
        self.assertEqual(look.ios_page_args(["--demo-data"]), ["--demo-data", "--demo-strap", "noPulse"])
        self.assertEqual(look.android_extras(), ["--es", "demo_strap", "noPulse"])

    def test_a_state_without_an_android_start_says_so(self):
        with self.assertRaises(looks.LookError):
            looks.Look(state="sync").android_extras()
        self.assertEqual(looks.Look(state="sync").ios_page_args(["--demo-data"]), ["--demo-data", "--demo-sync"])

    def test_a_sync_at_forty_percent_is_a_state_on_both_phones(self):
        look = looks.Look(state="catchup")
        self.assertEqual(look.ios_page_args(["--demo-data"]), ["--demo-data", "--demo-catchup"])
        self.assertEqual(look.android_extras(), ["--ez", "demo_catchup", "true"])

    def test_the_widget_board_is_a_state_on_both_phones(self):
        look = looks.Look(state="widgets")
        self.assertEqual(look.ios_page_args(["--demo-data"]), ["--demo-data", "--demo-widgets"])
        self.assertEqual(look.android_extras(), ["--ez", "demo_widgets", "true"])

    def test_setup_page_and_message_stack(self):
        look = looks.Look(state="setup-4")
        self.assertEqual(look.ios_page_args(["--demo-data"]), ["--demo-data", "--onboarding-step", "bluetooth"])
        self.assertEqual(look.android_extras(), ["--es", "demo_setup", "bluetooth"])
        self.assertEqual(looks.Look(state="messages-5").android_extras(), ["--es", "demo_messages", "5"])
        with self.assertRaises(looks.LookError):
            looks.Look(state="messages-5").ios_page_args([])

    def test_the_meal_plan_states_are_the_cores_and_exist_on_both_phones(self):
        look = looks.Look(state="meals-fastingDay")
        self.assertEqual(look.ios_page_args(["--demo-data"]), ["--demo-data", "--demo-mealplan", "fastingDay"])
        self.assertEqual(look.android_extras(), ["--es", "demo_mealplan", "fastingDay"])
        core = (Path(__file__).resolve().parents[1] / "Packages/StrandCore/Sources/StrandCore/Food/Plan/MealPlanDemo.swift").read_text(encoding="utf-8")
        kinds = [k.strip() for line in core.split("enum Kind", 1)[1].split("}", 1)[0].splitlines() if line.strip().startswith("case ")
                 for k in line.strip()[5:].split(",")]
        self.assertEqual(list(looks.MEAL_PLANS), kinds)

    def test_setup_steps_are_the_strap_walk_of_the_core(self):
        """The walk itself is written out in the core's own test, so the two lists are held against each other."""
        text = (Path(__file__).resolve().parents[1] / "Packages/StrandCore/Tests/StrandCoreTests/SetupFlowTests.swift").read_text(encoding="utf-8")
        walk = re.search(r"XCTAssertEqual\(SetupFlow\(\)\.pages, \[(.*?)\]\)", text, re.S)[1]
        self.assertEqual(list(looks.SETUP_STEPS), re.findall(r"\.(\w+)", walk))

    def test_unknown_values_are_refused(self):
        for kwargs in ({"theme": "neon"}, {"text": "huge"}, {"units": "stone"}, {"state": "asleep"}):
            with self.assertRaises(looks.LookError):
                looks.Look(**kwargs)

    def test_the_plan_carries_the_look(self):
        reg = registry.load()
        plan = ios_plan.build_plan(reg, Path("/tmp/run"), ids=["tab:today"], langs="en", look=looks.Look("lumen", state="fresh"))
        self.assertEqual(plan["look"]["theme"], "lumen")
        self.assertIn("lumen", plan["runs"][0]["args"])
        self.assertIn("--demo-fresh", plan["pages"][0]["args"])
        self.assertNotIn("--demo-data", plan["pages"][0]["args"])

    def test_the_strap_kinds_are_the_demo_kinds(self):
        text = (Path(__file__).resolve().parents[1] / "Strand/Data/StrapHealthText.swift").read_text(encoding="utf-8")
        for kind in looks.STRAP_KINDS:
            self.assertIn(f'"{kind}"', text, kind)

    def test_the_theme_key_is_the_one_both_phones_store(self):
        root = Path(__file__).resolve().parents[1]
        self.assertIn(f'storageKey = "{looks.THEME_KEY}"',
                      (root / "Packages/StrandDesign/Sources/StrandDesign/NoopVisualStyle.swift").read_text(encoding="utf-8"))
        self.assertIn(f'KEY = "{looks.THEME_KEY}"',
                      (root / "android/app/src/main/java/com/noop/ui/forge/ForgeTheme.kt").read_text(encoding="utf-8"))
        self.assertIn(f'static let systemKey = "{looks.UNITS_KEY}"', (root / "Strand/Data/Units.swift").read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
