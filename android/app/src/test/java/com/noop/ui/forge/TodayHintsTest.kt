package com.noop.ui.forge

import org.junit.Assert.assertEquals
import org.junit.Test

/** The topics a Momentum message can be muted under, as Apple's `ForgeNotices`. */
class TodayHintsTest {
    @Test fun momentumKindsMapToApplesTopics() {
        assertEquals("bodySignals", TodayNotices.topic("hrvTrend"))
        assertEquals("goals", TodayNotices.topic("streak"))
        assertEquals(null, TodayNotices.topic("recoveryRead"))
        assertEquals(4.0, TodayNotices.severity("critical"), 0.0)
    }

    @Test fun aPicturesNameIsFoundAsAndroidWritesIt() {
        assertEquals("msg_rest_couch_dark", ForgeMessagePictures.resourceName("msg_rest_couch_dark"))
        assertEquals("year_letter_hero", ForgeMessagePictures.resourceName("yearLetterHero"))
        assertEquals("jet_lag_plan_photo", ForgeMessagePictures.resourceName("jetLagPlanPhoto"))
    }
}
