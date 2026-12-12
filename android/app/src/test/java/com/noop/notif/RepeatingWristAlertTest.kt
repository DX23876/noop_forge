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
    private var pulses = 0
    private val alert = RepeatingWristAlert(Handler(main)) { pulses++ }

    @Test
    fun customCountBeyondTheStrapLimitStopsOnTheRequestedPulse() {
        alert.start(count = 12) { true }
        assertEquals(1, pulses)
        shadowOf(main).idleFor(Duration.ofSeconds(10))
        assertEquals(11, pulses)
        shadowOf(main).idleFor(Duration.ofSeconds(5))
        assertEquals(12, pulses)
        assertFalse(alert.stop())
    }

    @Test
    fun finiteAlertCannotShortenUntilTapped() {
        alert.start { true }
        alert.start(count = 9) { true }
        shadowOf(main).idleFor(Duration.ofSeconds(10))
        assertEquals(11, pulses)
        assertTrue(alert.stop())
    }

    @Test
    fun updatesShareOneTimerAndOnlyTheFirstTapIsConsumed() {
        assertFalse(alert.stop())
        alert.start { true }
        alert.start { true }
        assertEquals(1, pulses)
        shadowOf(main).idleFor(Duration.ofMillis(999))
        assertEquals(1, pulses)
        shadowOf(main).idleFor(Duration.ofMillis(1))
        assertEquals(2, pulses)
        shadowOf(main).idleFor(Duration.ofSeconds(1))
        assertEquals(3, pulses)
        assertTrue(alert.stop())
        assertFalse(alert.stop())
        shadowOf(main).idleFor(Duration.ofSeconds(12))
        assertEquals(3, pulses)
    }

    @Test
    fun losingEligibilityStopsPulsesAndDoesNotRestartOnReconnect() {
        var allowed = false
        alert.start { allowed }
        assertEquals(0, pulses)
        allowed = true
        alert.start { allowed }
        assertEquals(1, pulses)
        allowed = false
        shadowOf(main).idleFor(Duration.ofSeconds(1))
        allowed = true
        shadowOf(main).idleFor(Duration.ofSeconds(6))
        assertEquals(1, pulses)
        assertFalse(alert.stop())
    }
}
