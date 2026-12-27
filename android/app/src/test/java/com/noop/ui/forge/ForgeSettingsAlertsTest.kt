package com.noop.ui.forge

import com.noop.R
import com.noop.ui.NotifApp
import com.noop.ui.filterNotificationApps
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Settings › Strap Actions and Notifications (Android parity, package 3). The rules behind the heart-rate ceiling and
 * the Training Load alert are the shared core's and are tested there (`CoreAlertsTests`); here the pages are the Forge
 * pages, with the screens they open one level down,.
 */
class ForgeSettingsAlertsTest {

    @Test
    fun strapActionsAndNotificationsAreForgePagesNotHostedClassicScreens() {
        assertFalse(ForgeSettingsPage.StrapActions.hosted)
        assertFalse(ForgeSettingsPage.Notifications.hosted)
        assertFalse(ForgeSettingsPage.WristAlerts.hosted)
        assertFalse(ForgeSettingsPage.QuietHours.hosted)
    }

    @Test
    fun setCompletionSearchOpensTraining() {
        val entry = matchingSettingsEntries("complete a set") { "" }.single()
        assertEquals(ForgeSettingsPage.Training, entry.page)
        assertEquals(R.string.forge_tap_setting, entry.titleRes)
        assertTrue(matchingSettingsEntries("double-tap") { "" }.any { it.page == ForgeSettingsPage.StrapActions })
    }

    @Test
    fun searchSeparatesPhoneNotificationsFromWristControls() {
        fun destination(title: Int) = SETTINGS_SEARCH_ENTRIES.single { it.titleRes == title }.page
        assertEquals(ForgeSettingsPage.Notifications, destination(R.string.alerts_reminders_title))
        assertEquals(ForgeSettingsPage.Notifications, destination(R.string.training_notifications))
        assertEquals(ForgeSettingsPage.WristAlerts, destination(R.string.fsp3_wrist_apps))
        assertEquals(ForgeSettingsPage.StrapActions, destination(R.string.training_wrist_alerts))
        for (query in listOf("interval timer", "live session cues", "workout start")) {
            assertTrue(matchingSettingsEntries(query) { "" }.any {
                it.page == ForgeSettingsPage.StrapActions && it.titleRes == R.string.training_wrist_alerts
            })
        }
    }

    /** Controls with one home (2026-12-27): the search leads there by the words of the page they left. */
    @Test
    fun searchLeadsToTheOneHomeOfAControl() {
        fun pages(word: String) = SETTINGS_SEARCH_ENTRIES.filter { word in it.keywords }.map { it.page }
        assertEquals(listOf(ForgeSettingsPage.LanguageUnits), pages("weight unit"))
        assertEquals(listOf(ForgeSettingsPage.Coach), pages("forget saved key"))
        assertEquals(listOf(ForgeSettingsPage.TodayTrends), pages("floating button"))
        assertEquals(listOf(ForgeSettingsPage.Notifications), pages("journal reminder"))
        assertEquals(listOf(ForgeSettingsPage.Appearance), pages("card transparency"))
        // The homes the iPhone gives them (2026-12-27).
        for (word in listOf("illness", "sync reminder", "fertile days", "stress check-ins", "training load alert",
                            "heart-rate ceiling", "inactivity")) assertEquals(word, listOf(ForgeSettingsPage.Notifications), pages(word))
        assertEquals(listOf(ForgeSettingsPage.Training), pages("session rating"))
        assertEquals(listOf(ForgeSettingsPage.Profile), pages("cycle awareness"))
        assertEquals(listOf(ForgeSettingsPage.Calculations), pages("nap detection"))
        assertEquals(listOf(ForgeSettingsPage.Lab), pages("sleep stage method"))
        assertEquals(listOf(ForgeSettingsPage.Lab), pages("heart rhythm"))
    }

    @Test
    fun targetZoneShortcutAndSearchOpenTheBuzzesOfASession() {
        assertEquals(ForgeSettingsPage.StrapActions, NotificationTarget.TargetZone.page)
        val entry = matchingSettingsEntries("target zone") { "" }.single()
        assertEquals(ForgeSettingsPage.StrapActions, entry.page)
        assertEquals(R.string.target_zone_wrist_alerts, entry.titleRes)
    }

    @Test
    fun reminderSearchMatchesFeatureDestinations() {
        for ((query, page) in mapOf(
            "session rating" to ForgeSettingsPage.Training,
            "daily weigh-in" to ForgeSettingsPage.Notifications,
            "weekly measurement" to ForgeSettingsPage.Notifications,
            "journal reminder" to ForgeSettingsPage.Notifications,
            "ask about yesterday" to ForgeSettingsPage.Notifications,
            "goal notifications" to ForgeSettingsPage.Goals,
        )) {
            assertEquals(query, page, matchingSettingsEntries(query) { "" }.single().page)
        }
    }

    @Test
    fun windDownShortcutDoesNotTriggerOrConsumeAddSleep() {
        SleepArrival.requestWindDown()
        try {
            assertFalse(SleepArrival.consume())
            assertTrue(SleepArrival.windDown)
            SleepArrival.requestAdd()
            SleepArrival.finishWindDown()
            assertFalse(SleepArrival.windDown)
            assertTrue(SleepArrival.consume())
        } finally {
            SleepArrival.finishWindDown()
            SleepArrival.consume()
        }
    }

    @Test
    fun quietHoursHasItsOwnMenuAndSearchResults() {
        val pages = HUB_GROUPS.single { it.first == R.string.forge_settings_group_notifications_alerts }.second
        assertEquals(listOf(ForgeSettingsPage.Notifications, ForgeSettingsPage.WristAlerts, ForgeSettingsPage.QuietHours), pages)
        for (query in listOf("quiet hours", "do not disturb", "bedtime")) {
            val hits = matchingSettingsEntries(query) { "" }
            assertTrue(hits.any { it.page == ForgeSettingsPage.QuietHours })
            assertEquals(query == "do not disturb", hits.any { it.page == ForgeSettingsPage.WristAlerts })
        }
    }

    @Test
    fun breathingPacerAndSupportAreSearchableInTheirNewGroups() {
        val pacer = matchingSettingsEntries("breathing pacer") { "" }.single()
        assertEquals(R.string.breathing_wrist_alerts, pacer.titleRes)
        assertTrue(matchingSettingsEntries("support") { "" }.any { it.page == ForgeSettingsPage.Notifications })
    }

    @Test
    fun appSearchMatchesNamesAndPackagesWithoutChangingDisplayOrder() {
        val own = NotifApp("io.noop", "NOOP Forge")
        val tracker = NotifApp("com.example.simpletimetracker", "Simple Time Tracker")
        val apps = listOf(own, tracker, NotifApp("io.other", "Time"))
        assertEquals(apps, filterNotificationApps(apps, "  "))
        assertEquals(apps.drop(1), filterNotificationApps(apps, " TiMe "))
        assertEquals(listOf(tracker), filterNotificationApps(apps, "simpletimetracker"))
        assertTrue(filterNotificationApps(apps, "unlisted").isEmpty())
    }

    @Test
    fun theScreensBelowThePagesAreRegisteredSoTheyCanBeOpenedAndRestored() {
        val names = ForgeSettingsSub.entries.map { it.name }
        assertTrue(names.containsAll(listOf("WristAlerts", "Rhythm")))
        assertFalse("NapDetection" in names) // Sleep hosts nap review directly.
        assertFalse(ForgeSettingsSub.WristAlerts.closes)
    }
}
