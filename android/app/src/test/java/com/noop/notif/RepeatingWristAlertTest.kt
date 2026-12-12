package com.noop.notif

import android.app.Application
import android.os.Handler
import android.os.Looper
import java.time.Duration
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.LooperMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], manifest = Config.NONE, application = Application::class)
@LooperMode(LooperMode.Mode.PAUSED)
class RepeatingWristAlertTest {
    private val main = Looper.getMainLooper()
    private val bursts = mutableListOf<Int>()
    private val alert = RepeatingWristAlert(Handler(main)) { bursts.add(it) }

    @Test
    fun customCountBeyondTheStrapLimitStopsOnTheRequestedPulse() {
        alert.start(count = 12) { true }
        assertEquals(1, bursts.sum())
        shadowOf(main).idleFor(Duration.ofSeconds(10))
        assertEquals(11, bursts.sum())
        shadowOf(main).idleFor(Duration.ofSeconds(5))
        assertEquals(List(12) { 1 }, bursts)
        assertFalse(alert.stop())
    }

    @Test
    fun finiteAlertCannotShortenUntilTapped() {
        alert.start { true }
        alert.start(count = 9) { true }
        shadowOf(main).idleFor(Duration.ofSeconds(10))
        assertEquals(List(6) { 2 }, bursts)
        assertTrue(alert.stop())
    }

    @Test
    fun updatesShareOneTimerAndOnlyTheFirstTapIsConsumed() {
        assertFalse(alert.stop())
        alert.start { true }
        alert.start { true }
        assertEquals(listOf(2), bursts)
        shadowOf(main).idleFor(Duration.ofMillis(1_999))
        assertEquals(listOf(2), bursts)
        shadowOf(main).idleFor(Duration.ofMillis(1))
        assertEquals(listOf(2, 2), bursts)
        shadowOf(main).idleFor(Duration.ofSeconds(2))
        assertEquals(listOf(2, 2, 2), bursts)
        assertTrue(alert.stop())
        assertFalse(alert.stop())
        shadowOf(main).idleFor(Duration.ofSeconds(12))
        assertEquals(listOf(2, 2, 2), bursts)
    }

    @Test
    fun losingEligibilityStopsPulsesAndDoesNotRestartOnReconnect() {
        var allowed = false
        alert.start { allowed }
        assertTrue(bursts.isEmpty())
        allowed = true
        alert.start { allowed }
        assertEquals(listOf(2), bursts)
        allowed = false
        shadowOf(main).idleFor(Duration.ofSeconds(2))
        allowed = true
        shadowOf(main).idleFor(Duration.ofSeconds(6))
        assertEquals(listOf(2), bursts)
        assertFalse(alert.stop())
    }
}
