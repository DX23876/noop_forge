package com.noop.ble

import android.content.SharedPreferences
import com.noop.ui.NoopPrefs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment

/** The times are those of DX23876/noop_forge#165: 07:00 was sent twice and the strap kept answering 11:00. */
@RunWith(RobolectricTestRunner::class)
class AlarmRefusalsTest {
    private val sevenFirst = 1_798_059_600L
    private val elevenFirst = 1_798_074_000L
    private val sevenSecond = 1_798_146_000L
    private val elevenSecond = 1_798_160_401L

    private lateinit var prefs: SharedPreferences
    private var now = 1_000L

    @Before fun clear() {
        prefs = NoopPrefs.of(RuntimeEnvironment.getApplication())
        prefs.edit().clear().commit()
    }

    /** What `WhoopBleClient.recordAlarmArm` stores for one alarm. */
    private fun arm(epoch: Long, device: String = "a", answerExpected: Boolean = true) {
        val editor = prefs.edit()
        AlarmRefusals.onArm(prefs, editor, device, answerExpected)
        editor.putLong("alarm.lastArmSentEpoch", epoch).putString("alarm.lastArmDeviceId", device)
            .putLong("alarm.lastArmAt", ++now).commit()
    }

    private fun answer(epoch: Long?, device: String = "a") = AlarmRefusals.onReadback(prefs, epoch, device, ++now)
    private val count get() = prefs.getInt(AlarmRefusals.KEY, 0)

    @Test fun theReportedCaseWarnsAtTheSecondRefusal() {
        arm(sevenFirst)
        assertTrue(answer(elevenFirst))
        assertFalse("one wrong answer can be a late one", AlarmRefusals.shouldWarn(prefs))
        arm(sevenSecond)
        assertTrue(answer(elevenSecond))
        assertTrue(AlarmRefusals.shouldWarn(prefs))
    }

    @Test fun noAlarmStoredIsARefusalToo() {
        repeat(2) { arm(sevenFirst); assertTrue(answer(null)) }
        assertTrue(AlarmRefusals.shouldWarn(prefs))
    }

    @Test fun anAcceptedAlarmEndsTheWarning() {
        repeat(2) { arm(sevenFirst); answer(elevenFirst) }
        arm(sevenSecond)
        assertFalse(answer(sevenSecond + 1))
        assertEquals(0, count)
    }

    @Test fun aWriteBluetoothDroppedIsNoRefusal() {
        arm(sevenFirst)
        AlarmRefusals.onArmDropped(prefs)
        assertFalse(answer(elevenFirst))
        assertEquals(0, count)
    }

    @Test fun oneAlarmCountsOnce() {
        arm(sevenFirst)
        answer(elevenFirst)
        assertFalse("a check the wearer asked for", answer(elevenFirst))
        assertFalse("nothing stored after it rang", answer(null))
        assertEquals(1, count)
    }

    @Test fun aRefusedAlarmSentAgainGetsItsOwnAnswer() {
        arm(sevenFirst)
        assertTrue(answer(elevenFirst))
        AlarmRefusals.onRepeat(prefs)
        assertTrue(answer(null))
        assertTrue(AlarmRefusals.shouldWarn(prefs))
        AlarmRefusals.onRepeat(prefs)
        AlarmRefusals.onArmDropped(prefs)
        assertFalse("the repeat never reached the strap", answer(elevenFirst))
        assertEquals(2, count)
    }

    @Test fun switchingTheAlarmOffEndsTheWarning() {
        repeat(2) { arm(sevenFirst); answer(elevenFirst) }
        AlarmRefusals.onDisarm(prefs)
        assertFalse(AlarmRefusals.shouldWarn(prefs))
        assertFalse(answer(null))
        assertEquals(0, count)
    }

    @Test fun anotherStrapStartsAtZero() {
        repeat(2) { arm(sevenFirst); answer(elevenFirst) }
        arm(sevenFirst, device = "b", answerExpected = false)
        assertFalse(AlarmRefusals.shouldWarn(prefs))
    }

    @Test fun anAnswerFromAnotherStrapSaysNothing() {
        arm(sevenFirst)
        assertFalse(answer(elevenFirst, device = "b"))
        assertEquals(0, count)
    }

    /** What the page names, from what the client stored. */
    @Test fun theHeldTimeIsNamedBesideTheWantedOne() {
        val answeredMs = 1_798_037_365_000L
        fun stored(epoch: Long) = prefs.edit().putLong("alarm.lastArmSentEpoch", sevenFirst)
            .putString("alarm.lastArmDeviceId", "a").putLong("alarm.lastArmAt", answeredMs - 1_000)
            .putLong("alarm.lastReportedEpoch", epoch).putString("alarm.lastReportedDeviceId", "a")
            .putLong("alarm.lastReportedAt", answeredMs).commit()
        assertEquals("nothing stored yet", null, AlarmRefusals.answer(prefs, answeredMs))
        stored(elevenFirst)
        assertEquals(AlarmRefusals.Answer(elevenFirst, sevenFirst), AlarmRefusals.answer(prefs, answeredMs))
        assertFalse(AlarmRefusals.strapRefuses(prefs, answeredMs + 5_000))
        assertTrue(AlarmRefusals.strapRefuses(prefs, answeredMs + 31_000))
        stored(0)
        assertEquals(AlarmRefusals.Answer(null, sevenFirst), AlarmRefusals.answer(prefs, answeredMs))
        stored(sevenFirst + 1)
        assertFalse(AlarmRefusals.strapRefuses(prefs, answeredMs + 31_000))
    }
}
