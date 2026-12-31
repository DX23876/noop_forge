"""Every page of the iPhone keeps its content out from under the back button and the clock (2026-12-27).

The week report built a `ScrollView` of its own and named itself only in its content: scrolled, its rings and texts ran
readable behind the back button, while every page beside it faded out under a bar with its name. So a view with a
vertical `ScrollView` of its own takes one of the shared tops:

- `ScreenScaffold`, which has the top built in,
- `pageTopColumn` + `pageTopBar` (ScreenScaffold.swift) for a shared page with a scroll view of its own,
- `ForgeDetailHeader` + `forgeDetailBar` for a page of the new design,
- `settingsHeader`, `studioPhotoPage`, or a plain `navigationTitle`, whose name always stands in the bar,
- `ForgeStatusBarScrim` on a tab's own page.

A new view that is none of these is a part of a page, or a sheet with a head of its own: it goes into `PARTS` with its
reason. The check reads source, so it cannot tell whether the page looks right; the photo round does that.
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FOLDERS = ("StrandiOS/Forge", "StrandiOS/IntervalsICU", "StrandiOS/Push", "Strand/Screens")

TOPS = re.compile(r"\bScreenScaffold\(|\.pageTopBar\(|\.forgeDetailBar\(|\.settingsHeader\(|\.studioPhotoPage\("
                  r"|\bForgeStatusBarScrim\(|\.toolbarBackground\(heroGone|\.ownNameTitle\(")
NAV_TITLE = re.compile(r"\.navigationTitle\((.*)")
EMPTY_TITLE = re.compile(r'^""\)|^Text\(verbatim: ""\)|\? (?:Text\(verbatim: )?""')
TYPE = re.compile(r"^(?:@\w+(?:\([^)\n]*\))?\s+)*(?:(?:private|fileprivate|public|internal|final)\s+)*"
                  r"(struct|class|enum|extension|actor)\s+(\w+)", re.M)

# Views with a scroll view that are no page of their own: what they are.
PARTS = {
    # The rows and cards a page is built of, and one short sheet that hangs off a card.
    "DietBurnCard": "short explainer sheet, no bar",
    "ExplainerRows": "short explainer sheet",
    "EcgInfoButton": "short explainer sheet",
    "SettingsInfoBubble": "popover",
    "ReportBundleText": "text box inside a page",
    # Tabs and full-screen pages with a head of their own.
    "ForgeTodayView": "draws its own edges (ForgeTodayEdges)",
    "CoachView": "the chat's header lies on a safe-area inset",
    "TrendsDashboardView": "classic design only",
    "LiveWorkoutElevationPage": "page of the live workout, under its header",
    "LiveWorkoutMetricsPage": "page of the live workout, under its header",
    "LiveWorkoutSectionsPage": "page of the live workout, under its header",
    "LiveWorkoutZonesPage": "page of the live workout, under its header",
    "StudioCompletionView": "last step of the guided session, no bar",
    "RhythmConsentGate": "one question, no bar",
    "StoreNoticePage": "covers the whole app while the store is closed, no bar; it ends below the status bar",
    "PlanPauseStep": "last step of the status sheet, no bar; its first line is its head",
    # Sheets whose head stands above the scroll view, so nothing scrolls under it.
    "AddDeviceWizard": "fixed head",
    "AppleWatchSetupView": "fixed head",
    "CoachGoalOnboardingFlow": "fixed progress head",
    "DiagnosticsSheet": "fixed head",
    "HRZoneEditorSheet": "fixed head",
    "HowNoopWorksView": "fixed head",
    "ScoringGuideView": "fixed head",
    "SettingsPageContent": "fixed head",
    "StepsCalibrationSheet": "fixed head",
    "StudioBuilderView": "fixed progress head",
    "UpdatesInboxView": "fixed head",
    "WhatsNewView": "fixed head",
    # Sheets below the status bar with nothing over them.
    "ForgeLogSheet": "sheet without a bar",
    "SkillPlaceSheet": "sheet without a bar",
    "ManualWorkoutSheet": "sheet without a bar",
    "TrendsReportSheet": "sheet without a bar",
    "CoachLetterView": "a letter that fills its sheet",
    "SharedActivityStatusSheet": "sheet without a bar",
    "MovementDrillSheet": "short sheet with only Done above it; its first line is its head",
    "StudioDrillStage": "the steps of one drill inside the guided session, under its header",
    "YesterdayCheckSheet": "as tall as its one card",
    "ChoiceSheetPage": "a question and its answers, as tall as its rows",
}

# Drawings kept to compare designs (debug builds only) and the read-outs of the Test Centre's probes: a box of text
# between a heading and its buttons.
NOT_SHIPPED = re.compile(r"^Proto|Harness$|DemoHost$|ProbeResultView$")


def types(text):
    """(name, source) of every top-level type of a file; its extensions in the file count to it."""
    marks = [(m.start(), m.group(2)) for m in TYPE.finditer(text)]
    out = {}
    for i, (start, name) in enumerate(marks):
        end = marks[i + 1][0] if i + 1 < len(marks) else len(text)
        out[name] = out.get(name, "") + text[start:end]
    return out


def scrolls_vertically(source):
    return any(not source[m.end():].lstrip().startswith("(.horizontal")
               for m in re.finditer(r"\bScrollView\b(?=\s*[({])", source))


def has_top(source):
    if TOPS.search(source):
        return True
    return any(not EMPTY_TITLE.search(m.group(1)) for m in NAV_TITLE.finditer(source))


def without_top():
    found = {}
    for folder in FOLDERS:
        for path in sorted((ROOT / folder).rglob("*.swift")):
            text = re.sub(r"^\s*//.*$", "", path.read_text(encoding="utf-8"), flags=re.M).split("\n#Preview")[0]
            for name, source in types(text).items():
                if name in ("ScreenScaffold", "View") or NOT_SHIPPED.search(name):
                    continue
                if scrolls_vertically(source) and not has_top(source):
                    found[name] = path.relative_to(ROOT).as_posix()
    return found


class PageTopsTests(unittest.TestCase):
    def test_every_page_takes_a_shared_top(self):
        missing = {n: p for n, p in without_top().items() if n not in PARTS}
        self.assertEqual(missing, {}, "these views scroll without a shared top (see this file's head)")

    def test_the_list_of_parts_is_current(self):
        self.assertEqual(sorted(set(PARTS) - set(without_top())), [], "no longer needed in PARTS")

    def test_the_check_sees_the_fault_it_is_for(self):
        bare = "struct A: View {\n var body: some View { ScrollView { Text(\"x\") }.navigationTitle(\"\") }\n}\n"
        self.assertTrue(scrolls_vertically(bare))
        self.assertFalse(has_top(bare))
        self.assertTrue(has_top(bare.replace('""', '"Week"')))
        self.assertFalse(scrolls_vertically("ScrollView(.horizontal) { }"))


if __name__ == "__main__":
    unittest.main()
