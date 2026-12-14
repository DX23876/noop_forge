package com.noop.notif

import android.app.Application
import android.app.Notification
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import com.noop.ui.BuzzPattern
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
    fun callAlertsRequireAnExplicitIncomingType() {
        val notification = Notification().apply {
            category = Notification.CATEGORY_CALL
            extras = Bundle()
        }
        assertEquals(CallNotification.OTHER_CALL, callNotification(notification))

        notification.extras.putInt(Notification.EXTRA_CALL_TYPE, Notification.CallStyle.CALL_TYPE_ONGOING)
        assertEquals(CallNotification.OTHER_CALL, callNotification(notification))

        notification.extras.putInt(Notification.EXTRA_CALL_TYPE, Notification.CallStyle.CALL_TYPE_INCOMING)
        notification.flags = Notification.FLAG_ONGOING_EVENT or Notification.FLAG_FOREGROUND_SERVICE
        assertEquals(CallNotification.INCOMING, callNotification(notification))

        notification.flags = Notification.FLAG_GROUP_SUMMARY
        assertEquals(CallNotification.OTHER_CALL, callNotification(notification))
    }

    @Test
    fun dismissalTracksIndividualPostsAndUpdatesShareTheEightSecondTimer() {
        val timer = DismissalAlerts(Handler(main))
        var allowed = true
        fun post(key: String) = timer.start(key, { allowed }) { bursts.add(BuzzPattern.UntilDismissed.loops) }
        post("a")
        post("a")
        post("b")
        timer.remove("a")
        shadowOf(main).idleFor(Duration.ofMillis(7999))
        assertEquals(listOf(3), bursts)
        shadowOf(main).idleFor(Duration.ofMillis(1))
        assertEquals(listOf(3, 3), bursts)
        timer.remove("b")
        shadowOf(main).idleFor(Duration.ofSeconds(8))
        assertEquals(listOf(3, 3), bursts)
        post("c")
        allowed = false
        shadowOf(main).idleFor(Duration.ofSeconds(8))
        allowed = true
        shadowOf(main).idleFor(Duration.ofSeconds(8))
        assertEquals(listOf(3, 3, 3), bursts)
    }

    @Test
    fun untilDismissedKeepsBuzzingWhenAndroidLeavesTheNotificationInPlace() {
        val timer = DismissalAlerts(Handler(main))
        val dismissed = mutableListOf<String>()
        timer.start("call", { true }, onDismiss = { dismissed.add("call") }) { bursts.add(3) }
        assertFalse(timer.onDoubleTap(dismissAndroidNotification = false))
        assertTrue(timer.onDoubleTap(dismissAndroidNotification = true))
        shadowOf(main).idleFor(Duration.ofSeconds(8))
        assertEquals(listOf(3, 3), bursts)
        assertEquals(listOf("call"), dismissed)
        timer.remove("call")
        shadowOf(main).idleFor(Duration.ofSeconds(8))
        assertEquals(listOf(3, 3), bursts)
    }

    @Test
    fun strapTapDismissesTheNotificationDrivingUntilTapped() {
        val dismissed = mutableListOf<String>()
        alert.play(onDismiss = { dismissed.add("older") }) { BuzzPattern.UntilTapped }
        alert.play(onDismiss = { dismissed.add("current") }) { BuzzPattern.UntilTapped }
        assertTrue(alert.onDoubleTap(dismissAndroidNotification = true))
        assertFalse(alert.onDoubleTap(dismissAndroidNotification = true))
        shadowOf(main).idleFor(Duration.ofSeconds(4))
        assertEquals(listOf("current"), dismissed)
        assertEquals(listOf(1), bursts)
    }

    @Test
    fun untilTappedStopsEvenWhenAndroidDismissalIsOff() {
        val dismissed = mutableListOf<String>()
        alert.play(onDismiss = { dismissed.add("message") }) { BuzzPattern.UntilTapped }
        assertTrue(alert.onDoubleTap(dismissAndroidNotification = false))
        shadowOf(main).idleFor(Duration.ofSeconds(4))
        assertTrue(dismissed.isEmpty())
        assertEquals(listOf(1), bursts)
    }

    @Test
    fun delayedCallbacksStayOnTheOriginalScheduleAndSkipMissedPulses() {
        val first = 10_000L
        val next = RepeatingWristAlert.nextPulseAt(first, first + 150)
        assertEquals(12_000L, next)
        assertEquals(14_000L, RepeatingWristAlert.nextPulseAt(next, next + 350))
        // Almost a whole interval late. Avoid buzzing again only 50 ms later.
        assertEquals(16_000L, RepeatingWristAlert.nextPulseAt(next, 13_950L))
        assertEquals(22_000L, RepeatingWristAlert.nextPulseAt(next, 20_400L))
    }

    @Test
    fun changingPatternStopsTheTimerWithoutPlayingTheNewPattern() {
        var pattern: BuzzPattern = BuzzPattern.UntilTapped
        alert.play { pattern }
        pattern = BuzzPattern.Triple
        shadowOf(main).idleFor(Duration.ofSeconds(4))
        assertEquals(listOf(1), bursts)
        assertFalse(alert.stop())
    }

    @Test
    fun otherChannelsCanPlayOnceWithoutReplacingTheRepeatingSource() {
        alert.play { BuzzPattern.UntilTapped }
        alert.play { null }
        alert.play { BuzzPattern.Custom(8) }
        shadowOf(main).idleFor(Duration.ofSeconds(2))
        assertEquals(listOf(1, 8, 1), bursts)
        assertTrue(alert.stop())
    }

    @Test
    fun updatesShareOneTimerAndOnlyTheFirstTapIsConsumed() {
        assertFalse(alert.stop())
        alert.play { BuzzPattern.UntilTapped }
        alert.play { BuzzPattern.UntilTapped }
        assertEquals(listOf(1), bursts)
        shadowOf(main).idleFor(Duration.ofMillis(1_999))
        assertEquals(listOf(1), bursts)
        shadowOf(main).idleFor(Duration.ofMillis(1))
        assertEquals(listOf(1, 1), bursts)
        shadowOf(main).idleFor(Duration.ofSeconds(2))
        assertEquals(listOf(1, 1, 1), bursts)
        assertTrue(alert.stop())
        assertFalse(alert.stop())
        shadowOf(main).idleFor(Duration.ofSeconds(12))
        assertEquals(listOf(1, 1, 1), bursts)
    }

    @Test
    fun checksEligibilityOncePerPulse() {
        var checks = 0
        alert.play { if (++checks <= 2) BuzzPattern.UntilTapped else null }
        assertEquals(1, checks)
        shadowOf(main).idleFor(Duration.ofSeconds(6))
        assertEquals(3, checks)
        assertEquals(listOf(1, 1), bursts)
        assertFalse(alert.stop())
    }

    @Test
    fun losingEligibilityStopsPulsesAndDoesNotRestartOnReconnect() {
        var allowed = false
        alert.play { if (allowed) BuzzPattern.UntilTapped else null }
        assertTrue(bursts.isEmpty())
        allowed = true
        alert.play { if (allowed) BuzzPattern.UntilTapped else null }
        assertEquals(listOf(1), bursts)
        allowed = false
        shadowOf(main).idleFor(Duration.ofSeconds(2))
        allowed = true
        shadowOf(main).idleFor(Duration.ofSeconds(6))
        assertEquals(listOf(1), bursts)
        assertFalse(alert.stop())
    }
}
