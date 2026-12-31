package com.noop.ui

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import androidx.core.content.ContextCompat
import com.noop.NoopApplication
import com.noop.analytics.Sport
import com.noop.analytics.StrainScorer
import com.noop.ble.WhoopConnectionService
import com.noop.core.CoreForeground
import com.noop.core.CoreLiveEffort
import com.noop.core.CoreRead
import com.noop.core.CoreStrapWorkout
import com.noop.core.CoreTraining
import com.noop.core.StrapPendingStop
import com.noop.core.StrapWorkoutClock
import com.noop.ingest.HealthConnectWriter
import com.noop.location.GpsSession
import com.noop.tiles.LiveHeartRateTileHold
import com.noop.ui.forge.QuickStartPrefs
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * The running workout, owned by the process. It used to belong to [AppViewModel] and stopped taking the pulse, speaking
 * and pausing by itself once Android cleared the page; the strap can also start and finish a workout with no page at all.
 * The ViewModel and the strap's double tap ([StrapWorkoutControl]) now use the same one. Main thread only.
 */
internal class WorkoutsHost(private val app: NoopApplication) : StrapWorkoutPhone {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val ble = app.ble
    private val profile = ProfileStore.from(app)
    private val prefs = NoopPrefs.of(app)

    /** The heart-rate ceiling's memory, shared with the ViewModel that feeds it: a running episode owns the strap. */
    val hrCeiling = HrCeilingMonitor(app)

    /** The last few readings of the running workout, whose median is its pulse (as [AppViewModel.bpm]). */
    private val pulse = ArrayDeque<Int>()

    val controller = WorkoutsController(
        appContext = app, scope = scope, ble = ble, repository = app.repository, profileStore = profile, live = ble.state,
        hrCeilingMonitor = hrCeiling,
        deviceIdNow = { app.activeDeviceId },
        currentBpm = ::median,
        todayRestingHr = ::todayRestingHr,
        effortRestingHRToday = {
            withContext(Dispatchers.IO) { CoreRead.open(app); CoreLiveEffort.effortRestingHR(logicalDayKeyNow()) }
                ?: StrainScorer.defaultRestingHR
        },
        hcWriteback = { NoopPrefs.hcWriteback(app) },
        buzz = { loops, gate -> if (HapticPrefs.enabled(app, gate)) ble.buzzCue(loops, gate) },
        writebackHealthConnectNow = { everything ->
            scope.launch(Dispatchers.IO) {
                runCatching { HealthConnectWriter.write(app, app.repository, app.activeDeviceId, everything = everything) }
            }
        },
        coreReadsReady = ::coreReadsReady,
        rescoreAfterEdit = { edited ->
            withContext(Dispatchers.IO) {
                com.noop.core.CoreAnalysisMaintenance.rescore(app, app.repository, app.activeDeviceId, editedWorkouts = edited)
            }
        },
    )

    /** The double tap's side of it. */
    val strap = StrapWorkoutControl(this, CoreStrapWorkout, scope)

    /** How many pages' ViewModels are alive. */
    private var pages = 0

    init {
        scope.launch {
            var ran = false
            controller.activeWorkout.map { it?.startMs }.distinctUntilChanged().collectLatest { start ->
                pulse.clear()
                LiveHeartRateTileHold.workout(app, start != null)
                if (start == null) {
                    // Ended, on the phone or by the tap: a finish still held for it has nothing left to do.
                    if (ran) { strap.settle(); releaseLink() }
                    return@collectLatest
                }
                ran = true
                // A workout started another way ends the waiting. After its own start, which takes over the running GPS.
                scope.launch { kotlinx.coroutines.yield(); strap.endReady() }
                ble.state.collect { s ->
                    s.heartRate?.takeIf { it > 0 }?.let { controller.captureWorkoutSample(smoothed(it)) }
                    if (s.heartRate == null && s.rr.isEmpty()) pulse.clear()
                    // The phone may have slept through the timer of a held finish; the strap's pulse wakes it.
                    if (strap.overdue()) strap.settle()
                }
            }
        }
        CoreForeground.addForegroundListener {
            strap.settle()
            strap.expireReady()
            // Android gives a route only to an app that was on screen: one started from the pocket begins now.
            if (GpsSession.state.value.let { it.active && !it.isInterrupted && it.points.isEmpty() }) WhoopConnectionService.start(app)
        }
        // A finish that was held when the process ended.
        if (pendingStop != null) strap.settle()
    }

    /** A workout the process was ended in comes back (#529); one that ran on without a page is already there. */
    fun pageOpened() { pages++; controller.pageOpened() }

    fun pageClosed() { pages = (pages - 1).coerceAtLeast(0); releaseLink() }

    /**
     * Without "Keep connected in the background" the strap is let go when the last page closes, but not under a workout
     * whose route still runs, nor while one waits for the double tap: then once that is over. An interrupted one waits for
     * the wearer and needs no strap.
     */
    private fun releaseLink() {
        if (pages > 0 || NoopPrefs.backgroundConnection(app)) return
        if (controller.activeWorkout.value?.let { it.gpsEnabled && it.interruptedAtMs == null } == true || strap.ready.value != null) return
        ble.disconnect()
    }

    private fun smoothed(raw: Int): Int {
        pulse.addLast(raw)
        while (pulse.size > PULSE_WINDOW) pulse.removeFirst()
        return median() ?: raw
    }

    private fun median(): Int? = pulse.sorted().let { it.getOrNull(it.size / 2) }

    /** Today's shown resting heart rate, by the day Today shows (`resolveTodayRow`). */
    private suspend fun todayRestingHr(): Double? = withContext(Dispatchers.IO) {
        runCatching {
            resolveTodayRow(app.repository.recentDaysMergedFlow(app.activeDeviceId).first(), logicalDayKeyNow(),
                            java.time.LocalDate.now().toString())?.restingHr?.toDouble()
        }.getOrNull()
    }

    /** The core's lists, once its input lanes hold the imports ([AppViewModel.mergedDays] reads them the same way). */
    private suspend fun coreReadsReady(): Boolean {
        if (!com.noop.core.CoreDailyRows.coreReads(app)) return false
        if (!com.noop.core.CoreInputLanes.ready) {
            runCatching { app.repository.ensureSharedJournalHydration() }
                .onFailure { if (it is kotlin.coroutines.cancellation.CancellationException) throw it }
        }
        return com.noop.core.CoreInputLanes.ready
    }

    // MARK: - The double tap's phone

    override val clock: StrapWorkoutClock?
        get() = controller.activeWorkout.value?.strapClock

    override var pendingStop: StrapPendingStop?
        get() = StrapPendingStop.decode(prefs.getString(PENDING_STOP_KEY, null))
        // Written at once: the process may be gone before a write in the background ran.
        set(value) { prefs.edit().putString(PENDING_STOP_KEY, value?.encoded()).commit() }

    override val chosenSport: String get() = chosenSport(app)
    override val recentSports: List<String> get() = RecentSportsPrefs.recent(app)

    override suspend fun restored() = controller.restoreInterruptedWorkout()

    override suspend fun busy(): Boolean {
        if (LiveSessionRunner.active.value != null) return true
        return withContext(Dispatchers.IO) { CoreRead.open(app); CoreTraining.draft() != null }
    }

    override fun route(sport: Sport): Boolean =
        QuickStartPrefs.route(app, sport) &&
            ContextCompat.checkSelfPermission(app, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED

    override fun remember(sport: Sport, route: Boolean) = QuickStartPrefs.setRoute(app, sport.name, route)

    override fun start(sport: Sport, route: Boolean): Boolean {
        controller.startWorkout(sport, gpsEnabled = route, targetZone = QuickStartPrefs.targetZone(app, sport.name), fromStrap = true)
        if (controller.activeWorkout.value == null) return false
        RecentSportsPrefs.record(app, sport.name)
        return true
    }

    override fun hold(atMs: Long): Long? = controller.holdWorkout(atMs)
    override fun goOn() { if (clock?.pausedAtMs != null) controller.toggleWorkoutPause() }
    override fun finish(atMs: Long) = controller.endWorkout(atMs, fromStrap = true)
    override fun discard() = controller.discardWorkout()

    override fun standBy(on: Boolean) {
        if (on) {
            GpsSession.standBy()
            WhoopConnectionService.start(app)
        } else if (GpsSession.state.value.standingBy) {
            GpsSession.endStandBy()
            if (!NoopPrefs.backgroundConnection(app)) WhoopConnectionService.stop(app)
        }
        if (!on && controller.activeWorkout.value == null) releaseLink()
    }

    override fun buzz(times: Int) { if (times > 0) ble.buzz(times) }
    override fun finishFirst() = android.widget.Toast.makeText(
        app, com.noop.core.StudioText.t("Finish or discard the current workout first."), android.widget.Toast.LENGTH_LONG).show()
    override fun log(line: String) = ble.externalLog(line)

    companion object {
        private const val PULSE_WINDOW = 5
        private const val PENDING_STOP_KEY = "workout.strapStop.pending"
        private const val SPORT_KEY = "noop.doubleTapWorkoutSport"

        /** The sport the double tap starts, empty for the last one used. */
        fun chosenSport(context: Context): String = NoopPrefs.of(context).getString(SPORT_KEY, null).orEmpty()
        fun setChosenSport(context: Context, name: String) = NoopPrefs.of(context).edit().putString(SPORT_KEY, name).apply()
    }
}
