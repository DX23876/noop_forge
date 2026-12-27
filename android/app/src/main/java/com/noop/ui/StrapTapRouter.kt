package com.noop.ui

import com.noop.NoopApplication
import com.noop.analytics.SleepMark
import com.noop.ble.WhoopBleClient
import com.noop.core.CoreMoments
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch

/**
 * What a double tap on the strap does, for the whole process. The page's ViewModel used to act on it, so nothing
 * happened with the app closed; the connection service starts this too ([attach]), and there is one listener whoever
 * asks first, so a tap is never answered twice. The Bluetooth client has already left out an event that came twice and
 * one that stopped a wrist alert (`LiveState.doubleTaps`), in the iPhone's order (`AppModel.handleDoubleTap`).
 */
internal object StrapTapRouter {
    /** Set by a strength session while its page is open: the tap logs the next set, before anything chosen here. */
    @Volatile var strengthSet: (() -> Unit)? = null

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var attached = false

    /** Main thread. A tap from before this is not acted on. */
    fun attach(app: NoopApplication) {
        if (attached) return
        attached = true
        val ble = app.ble
        val taps = NewTaps(ble.state.value.doubleTaps)
        scope.launch {
            ble.state.map { it.doubleTaps }.distinctUntilChanged().collect { if (taps.isNew(it)) act(app, ble) }
        }
    }

    /** Only a higher count is a new tap: the live state is rebuilt between links and also changes for other reasons. */
    internal class NewTaps(private var handled: Long) {
        fun isNew(count: Long): Boolean = (count > handled).also { if (it) handled = count }
    }

    private fun act(app: NoopApplication, ble: WhoopBleClient) {
        strengthSet?.let { logSet ->
            ble.externalLog("Double-tap -> strength session: next set")
            logSet()
            return
        }
        val action = chosen(app)
        if (action == DoubleTapAction.NONE) return
        ble.externalLog("Double-tap -> ${action.label}")
        run(app, action)
    }

    fun chosen(app: NoopApplication): DoubleTapAction =
        DoubleTapAction.fromRaw(NoopPrefs.of(app).getString(DoubleTapAction.PREF_KEY, null))

    /** Everything it does stays on the strap and in the app; the iPhone's shortcut and the Mac's lock have no twin. */
    fun run(app: NoopApplication, action: DoubleTapAction) {
        val ble = app.ble
        when (action) {
            DoubleTapAction.NONE -> {}
            DoubleTapAction.BUZZ_BACK -> ble.buzz(1)
            DoubleTapAction.MARK_MOMENT -> markMoment(app, ble)
            DoubleTapAction.SLEEP_MARK -> markSleep(app, ble)
            DoubleTapAction.HAPTIC_CLOCK -> ble.buzzTimeNow(is24h = localeUses24HourClock())
            DoubleTapAction.WORKOUT -> app.workouts.strap.tap()
        }
    }

    /** Marks a moment with a confirming buzz: kept in [MomentsStore] at once, then moved into the core, where the
     *  timeline and the full day read it (iOS `AppModel.markMoment`). */
    private fun markMoment(app: NoopApplication, ble: WhoopBleClient) {
        val clock = java.text.DateFormat.getTimeInstance(java.text.DateFormat.SHORT).format(java.util.Date())
        ble.externalLog("Moment marked @ $clock")
        MomentsStore.add(app, System.currentTimeMillis())
        scope.launch(Dispatchers.IO) { CoreMoments.takeOver(app) }
        ble.buzz(1)
    }

    /** Record a "sleep mark" via the existing [SleepMark] analytics + the shareable strap log, with a
     *  confirming buzz — the same logging-only path the Sleep screen's mark card uses (#461). A double-tap
     *  can't pick bedtime vs wake, so it defaults to bedtime ([SleepMark.nowDefault]). */
    private fun markSleep(app: NoopApplication, ble: WhoopBleClient) {
        val mark = SleepMark.nowDefault()
        ble.externalLog(mark.logLine())
        ble.buzz(1)
        scope.launch {
            // Use the SAME "my-whoop" series source the Sleep screen's mark card writes (SleepScreen.kt)
            // and reads back from, so a double-tap mark lands in the same place a tapped one does.
            runCatching { app.repository.upsertMetricSeries(listOf(mark.metricPoint("my-whoop"), mark.instantRow("my-whoop"))) }
        }
    }

    /** Whether the device's locale formats time on a 24-hour clock — drives the Haptic Clock's hour
     *  encoding so a double-tap buzzes the time the way the user reads it. Mirrors macOS
     *  AppModel.localeUses24HourClock. */
    private fun localeUses24HourClock(): Boolean {
        val pattern = (java.text.DateFormat.getTimeInstance(java.text.DateFormat.SHORT) as? java.text.SimpleDateFormat)
            ?.toPattern() ?: "h:mm a"
        return !pattern.contains('a', ignoreCase = true)
    }
}
