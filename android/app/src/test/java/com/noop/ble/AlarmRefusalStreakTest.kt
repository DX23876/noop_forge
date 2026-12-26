package com.noop.ble

import com.noop.ui.NoopPrefs
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment

/** The refusals behind the Alarms page's warning belong to the strap that refused. */
@RunWith(RobolectricTestRunner::class)
class AlarmRefusalStreakTest {
    private fun refusalsAfterAnArmFor(device: String): Int {
        val prefs = NoopPrefs.of(RuntimeEnvironment.getApplication())
        prefs.edit().clear().putString("alarm.lastArmDeviceId", "a").putInt(WhoopBleClient.ALARM_REJECT_STREAK, 2).commit()
        val editor = prefs.edit()
        WhoopBleClient.dropOtherStrapsRefusals(prefs, editor, device)
        editor.commit()
        return prefs.getInt(WhoopBleClient.ALARM_REJECT_STREAK, 0)
    }

    @Test fun theSameStrapKeepsItsRefusals() = assertEquals(2, refusalsAfterAnArmFor("a"))

    @Test fun anotherStrapStartsAtZero() = assertEquals(0, refusalsAfterAnArmFor("b"))
}
