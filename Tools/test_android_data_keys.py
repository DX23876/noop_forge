"""Android pages reload on the kinds of data they read (`rememberDataKey`), not on every sync (DX23876/noop_forge#119).

`CoreShadow.dataRevision` moves on every write, also when a sync only banked heart rate. A page that draws stored
figures names its kinds instead. What is listed here reads raw heart rate, the coach's rows or something else no
counter covers; the number is how many places in the file may follow the one counter.
"""
import re
import unittest
from pathlib import Path

UI = Path(__file__).resolve().parent.parent / "android/app/src/main/java/com/noop/ui"
FOLLOWS = re.compile(r"\bdataRevision\.collectAsState\(\)")

ALLOWED = {
    "HealthScreen.kt": 2,
    "ForgeCycle.kt": 1,
    "ForgeDataKey.kt": 1,
    "ForgeDayHeartCard.kt": 1,
    "ForgeDayPage.kt": 2,
    "ForgeDietProgress.kt": 1,
    "ForgeFasting.kt": 1,
    "ForgeFood.kt": 1,
    "ForgeFoodEnergyWater.kt": 1,
    "ForgeGoals.kt": 1,
    "ForgeHealthNewDesign.kt": 1,
    "ForgeHealthTab.kt": 1,
    "ForgeHeartRecoveryCard.kt": 1,
    "ForgeMarkedMoments.kt": 1,
    "ForgeMetricIndex.kt": 1,
    "ForgeMomentum.kt": 1,
    "ForgeRoot.kt": 1,
    "ForgeScoreDay.kt": 1,
    "ForgeScorePages.kt": 1,
    "ForgeSleep.kt": 1,
    "ForgeSleepStageGraph.kt": 1,
    "ForgeStageLanes.kt": 1,
    "ForgeStrengthOffers.kt": 1,
    "ForgeStrengthOverview.kt": 1,
    "ForgeToday.kt": 6,
    "ForgeTodayCoach.kt": 1,
    "ForgeTodayExtras.kt": 2,
    "ForgeTodayHero.kt": 1,
    "ForgeTodayHints.kt": 1,
    "ForgeTodayMessages.kt": 1,
    "ForgeTodayMetrics.kt": 1,
    "ForgeTodayTimeline.kt": 1,
    "ForgeTodayWidgets.kt": 3,
    "ForgeTrainingGuidance.kt": 1,
    "ForgeTrainingLoadCard.kt": 1,
    "ForgeTrends.kt": 1,
    "ForgeWeekPlan.kt": 1,
    "ForgeWeeklyReport.kt": 1,
    "ForgeWhatIsComing.kt": 1,
    "LumenHeartCards.kt": 1,
    "LumenTiles.kt": 4,
}


class AndroidDataKeys(unittest.TestCase):
    def test_pages_name_the_data_they_read(self):
        found = {}
        for path in sorted(UI.rglob("*.kt")):
            n = len(FOLLOWS.findall(path.read_text(encoding="utf-8")))
            if n:
                found[path.name] = n
        self.assertEqual(found, ALLOWED, "a page that reads stored figures uses rememberDataKey(...); one that needs "
                                         "every change is listed here with its number of places")


if __name__ == "__main__":
    unittest.main()
