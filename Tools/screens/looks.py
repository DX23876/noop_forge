"""The look and state a capture run is taken in, on top of the page, language and appearance it already varies.

A photo round needs the same page in another theme, at the largest text size, in imperial units, or in a state the
demo data does not show by default (a first day with nothing recorded, a strap out of range). Each of those is one
launch argument on iOS and one preference, setting or Intent extra on Android. They are collected here so both
platforms are asked for the same thing by the same name:

    python3 -m screens.ios_plan --theme lumen --text largest --units imperial --state strap-noPulse ...
    python3 Tools/screens/capture_android.py --theme lumen --text largest --units imperial --state strap-noPulse ...

One run folder holds one look (name the run after it); a run with no option behaves exactly as before.
"""
from __future__ import annotations

from dataclasses import dataclass

THEMES = ("colorful", "lumen", "forge-heat", "anvil", "tarn", "alpine", "oldtown")
TEXT_SIZES = ("normal", "largest")
UNITS = ("metric", "imperial")
STRAP_KINDS = ("well", "noPulse", "outOfRange", "apart", "bluetoothOff", "catchingUp", "justBack")

# The key both phones keep the chosen theme id under (NoopVisualStyle.ForgeColorProfile.storageKey, ForgeTheme.kt KEY).
THEME_KEY = "noop.forgeDesign.colorProfile"
UNITS_KEY = "units.system"
# The name `xcrun simctl ui <udid> content_size` takes. The size is the simulator's own setting, as its appearance is:
# a run that asked for it with the `-UIPreferredContentSizeCategoryName` launch argument was photographed at normal size
# (photo round 2026-12-27).
IOS_CONTENT_SIZE = {"normal": "large", "largest": "accessibility-extra-extra-extra-large"}
ANDROID_LARGEST_SCALE = "2.0"

# state -> (iOS launch arguments, Android Intent extras). None: that phone has no way to show the state.
_FIXED_STATES: dict[str, tuple[list[str] | None, list[str] | None]] = {
    "fresh": (["--demo-fresh"], ["--ez", "demo_fresh", "true"]),
    "widgets": (["--demo-widgets"], ["--ez", "demo_widgets", "true"]),
    "sync": (["--demo-sync"], None),
    "catchup": (["--demo-catchup"], ["--ez", "demo_catchup", "true"]),
    "charging": (["--demo-charging"], None),
    "coach": (["--demo-coach"], None),
    "morning": (["--demo-hour", "8"], None),
    "evening": (["--demo-hour", "21"], None),
}


class LookError(ValueError):
    """The requested look cannot be made on that platform."""


# The setup of a strap, page 1 to 16, by the names both phones take (`SetupStep` in the core, `SetupFlow().pages`).
SETUP_STEPS = ("welcome", "figure", "device", "bluetooth", "scan", "bonded", "profile", "goal", "experience", "trainingDays",
               "equipment", "design", "values", "importData", "notifications", "done")
# How many messages Today's card is given (Android `demo_messages`; "warning" puts an illness warning in front of two).
MESSAGE_COUNTS = ("0", "1", "2", "5", "warning")


# What the meal plan and the shopping list show (iOS `--demo-mealplan`, Android `demo_mealplan`; core `MealPlanDemo.Kind`).
MEAL_PLANS = ("plan", "ticked", "eaten", "gone", "conflict", "lifted", "failed", "fits", "short", "over", "empty", "done", "fasting",
              "fastingDay", "dayOver", "mealsEaten", "nothingSuits", "noGoal", "noFoodTable")


def states() -> list[str]:
    return (list(_FIXED_STATES) + [f"strap-{k}" for k in STRAP_KINDS] + [f"setup-{n}" for n in range(1, len(SETUP_STEPS) + 1)]
            + [f"messages-{k}" for k in MESSAGE_COUNTS] + [f"meals-{k}" for k in MEAL_PLANS])


@dataclass(frozen=True)
class Look:
    theme: str | None = None
    text: str = "normal"
    units: str | None = None
    state: str | None = None

    def __post_init__(self) -> None:
        if self.theme is not None and self.theme not in THEMES:
            raise LookError(f"theme must be one of {THEMES}")
        if self.text not in TEXT_SIZES:
            raise LookError(f"text must be one of {TEXT_SIZES}")
        if self.units is not None and self.units not in UNITS:
            raise LookError(f"units must be one of {UNITS}")
        if self.state is not None and self.state not in states():
            raise LookError(f"state must be one of {states()}")

    @property
    def is_default(self) -> bool:
        return self == Look()

    @property
    def setup_page(self) -> int | None:
        return int(self.state.split("-", 1)[1]) if self.state and self.state.startswith("setup-") else None

    @property
    def messages(self) -> str | None:
        return self.state.split("-", 1)[1] if self.state and self.state.startswith("messages-") else None

    @property
    def meals(self) -> str | None:
        return self.state.split("-", 1)[1] if self.state and self.state.startswith("meals-") else None

    @property
    def strap_kind(self) -> str | None:
        return self.state.split("-", 1)[1] if self.state and self.state.startswith("strap-") else None

    # --- iOS -------------------------------------------------------------------------------------------------

    def ios_run_args(self) -> list[str]:
        """Arguments for every launch of the run. `-key value` pairs land in the app's argument domain, which
        UserDefaults and @AppStorage read before the stored value."""
        out: list[str] = []
        if self.theme:
            out += [f"-{THEME_KEY}", self.theme]
        if self.units:
            out += [f"-{UNITS_KEY}", self.units]
        return out

    def ios_content_size(self) -> str:
        """The text size run_ios.sh sets on the simulator before the run (`python3 -m screens.looks --ios-content-size`)."""
        return IOS_CONTENT_SIZE[self.text]

    def ios_page_args(self, args: list[str]) -> list[str]:
        """The page's own launch arguments with the state applied (a fresh start drops the seed)."""
        if not self.state:
            return list(args)
        if self.strap_kind:
            return list(args) + ["--demo-strap", self.strap_kind]
        if self.setup_page:
            return list(args) + ["--onboarding-step", SETUP_STEPS[self.setup_page - 1]]
        if self.meals:
            return list(args) + ["--demo-mealplan", self.meals]
        if self.messages is not None:
            raise LookError(f"state {self.state!r} has no iPhone demo start (the iPhone shows the stack with 'coach'); capture it by hand")
        extra = _FIXED_STATES[self.state][0]
        assert extra is not None
        if self.state == "fresh":
            return [a for a in args if a not in ("--demo-data", "--demo-seed")] + extra
        return list(args) + extra

    # --- Android ---------------------------------------------------------------------------------------------

    def android_prefs(self) -> dict[str, str | None]:
        """String preferences written to noop_prefs before the cold start."""
        out: dict[str, str | None] = {}
        if self.theme:
            out[THEME_KEY] = self.theme
        if self.units:
            out[UNITS_KEY] = self.units
        return out

    def android_font_scale(self) -> str:
        return ANDROID_LARGEST_SCALE if self.text == "largest" else "1.0"

    def android_extras(self) -> list[str]:
        if not self.state:
            return []
        if self.strap_kind:
            return ["--es", "demo_strap", self.strap_kind]
        if self.setup_page:
            return ["--es", "demo_setup", SETUP_STEPS[self.setup_page - 1]]
        if self.messages is not None:
            return ["--es", "demo_messages", self.messages]
        if self.meals:
            return ["--es", "demo_mealplan", self.meals]
        extra = _FIXED_STATES[self.state][1]
        if extra is None:
            raise LookError(f"state {self.state!r} has no Android demo start (ForgeDemoStart); capture it by hand")
        return list(extra)

    @property
    def android_needs_clear(self) -> bool:
        """A fresh start only works in a process that has not seeded yet: clear the app's data first."""
        return self.state == "fresh"


# The theme an iPhone run is photographed in unless told otherwise; an Android run takes it by default, so that a page
# and its twin are held side by side in one look (photo round 2026-12-27).
PAIR_THEME = "lumen"


def add_arguments(ap, theme: str | None = None) -> None:
    ap.add_argument("--theme", choices=THEMES, default=theme,
                    help=f"theme id to capture in (default: {theme or 'what the app has'})")
    ap.add_argument("--text", choices=TEXT_SIZES, default="normal", help="text size: normal or the largest the system offers")
    ap.add_argument("--units", choices=UNITS, default=None, help="unit system (default: metric)")
    ap.add_argument("--state", choices=states(), default=None,
                    help="a state the demo data can be put in (iOS: launch flag, Android: Intent extra where one exists)")


def from_args(args) -> Look:
    return Look(getattr(args, "theme", None), getattr(args, "text", "normal"), getattr(args, "units", None),
                getattr(args, "state", None))


def main(argv: list[str] | None = None) -> int:
    import argparse

    ap = argparse.ArgumentParser(description="What a look asks of the simulator itself.")
    ap.add_argument("--ios-content-size", action="store_true", required=True,
                    help="print the text size for `xcrun simctl ui <udid> content_size`")
    add_arguments(ap)
    print(from_args(ap.parse_args(argv)).ios_content_size())
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
