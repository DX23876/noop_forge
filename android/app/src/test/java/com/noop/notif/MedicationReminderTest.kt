package com.noop.notif

import org.json.JSONArray
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class MedicationReminderTest {
    private val days = JSONArray("""[{"day":"2026-12-27","doses":[{"minute":480,"isDue":false},{"minute":1200,"isDue":false}]},
        {"day":"2026-12-26","doses":[{"minute":480,"isDue":true},{"minute":1200,"isDue":false}]}]""")

    /** An alarm that comes late only speaks while its own dose is open. */
    @Test fun aLateAlarmAsksForItsOwnDose() {
        assertTrue(MedicationReminder.isDue(days, "2026-12-26", 480))
        assertFalse(MedicationReminder.isDue(days, "2026-12-26", 1200))
        assertFalse(MedicationReminder.isDue(days, "2026-12-27", 480))
        assertFalse(MedicationReminder.isDue(days, null, -1))
    }

    @Test fun nothingOpenTakesTheNotificationAway() {
        assertTrue(MedicationReminder.anyDue(days))
        assertFalse(MedicationReminder.anyDue(JSONArray("[]")))
    }
}
