package com.noop.location

import com.noop.analytics.RouteMath
import com.noop.analytics.RouteMath.LatLng
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

/**
 * Process-level holder for the in-flight GPS workout's route, owned by [com.noop.NoopApplication]
 * and driven by [com.noop.ble.WhoopConnectionService] — NOT by the Activity-scoped AppViewModel.
 *
 * Why this exists: the route used to be collected in `AppViewModel.viewModelScope`, which Android
 * cancels the moment the ViewModel is cleared (screen off / Activity backgrounded). The collection
 * stopped mid-ride and distance froze (#215 — a 2.84 km ride banked as 0.38 km). The track now lives
 * here, at the process level, and the always-on foreground service feeds it from the platform
 * LocationManager, so it survives the UI going away. The ViewModel observes [state] for live display
 * and reads the final [State.track] when ending the workout; it no longer owns the location stream.
 *
 * Distance/pace are derived here (off the same [RouteMath] helpers AppViewModel used) so the running
 * totals are correct even across periods when no UI is observing.
 */
object GpsSession {

    /** A GPS workout's accumulated route. [startMs] anchors pace; [active] gates the service collector.
     *  [sportName] lets the UI rehydrate the active-workout card if the ViewModel was cleared mid-ride. */
    data class State(
        val active: Boolean = false,
        /** GPS runs for a workout that waits for its start ([standBy]): positions are looked at, none is kept. */
        val standingBy: Boolean = false,
        /** While [standingBy]: a position good enough for a route came in. */
        val standByHasFix: Boolean = false,
        val startMs: Long = 0L,
        val sportName: String = "",
        val track: List<LatLng> = emptyList(),
        /** The same fixes as [track] with their times and heights, for [RoutePointStore]. */
        val points: List<RoutePoint> = emptyList(),
        val distanceM: Double = 0.0,
        val paceSecPerKm: Double? = null,
        val paused: Boolean = false,
        val pausedAtMs: Long? = null,
        val pausedDurationMs: Long = 0L,
        /** The next point begins a new piece of the way: what lies between it and the last one is not known and counts no metres (as on the iPhone). */
        val isBroken: Boolean = false,
        /** Read back after the phone had ended the app, and not continued yet: no position is asked for. */
        val isInterrupted: Boolean = false,
    )

    /** Where the running route is kept on disk; null outside the app's own workouts. */
    @Volatile private var trail: WorkoutTrail? = null

    private val _state = MutableStateFlow(State())
    /** The live route, observed by the UI (via AppViewModel) and the service's collect-gate. */
    val state: StateFlow<State> = _state.asStateFlow()

    /** Workouts & GPS test mode (Test Centre): the tagged sink for the .workouts GPS-fix lines, wired by
     *  [com.noop.ble.WhoopConnectionService] (which holds the BLE client + the gate). Default null (inert) so
     *  the route fold is byte-identical when the mode is off. The service ALWAYS checks the WORKOUTS gate
     *  before setting this, so [append] pays nothing extra when off. Diagnostic only - it never changes the
     *  route. The Android LocationTracker pre-filters UPSTREAM, so every appended fix is already ACCEPTED and
     *  the raw pre-filter count is not available at this seam; the gps line passes rawFixes = null (reads
     *  `n/a`) rather than imply an accept rate the platform never measured (the macOS recorder, which sees
     *  the raw stream, passes a real count). L4. */
    var workoutsLog: ((String) -> Unit)? = null

    /**
     * The latest motion evidence from the phone's GPS, for auto-pause (iOS `GpsWorkoutRecorder.onMotion`): stopped
     * when speed plus its accuracy stays under 0.3 m/s, moving when speed minus its accuracy reaches 0.8 m/s. It is
     * kept while paused, since that is when a resume has to be noticed; [tMs] dates it.
     */
    data class Motion(val stationary: Boolean?, val moving: Boolean, val tMs: Long)
    @Volatile var motion: Motion? = null
        private set

    fun noteMotion(m: Motion) { if (_state.value.active) motion = m }

    /** How far the barometer's scale lies from sea level, from the route's first fix that knew. The points carry the
     *  barometer's own heights until [stopWithPoints] moves them all by it, so a late sea level never makes a step. */
    @Volatile private var seaLevelM: Double? = null

    fun noteSeaLevel(offsetM: Double) {
        if (_state.value.active && seaLevelM == null && offsetM.isFinite()) { seaLevelM = offsetM; trail?.seaLevel(offsetM) }
    }

    /**
     * GPS on before the start, for a workout opened on the phone that the strap's double tap begins: Android gives a
     * route only to an app that was on screen when the location began, and the phone is in a pocket by then. [start]
     * takes the running GPS over.
     */
    fun standBy() {
        if (!_state.value.active) _state.value = State(standingBy = true)
    }

    fun endStandBy() {
        if (_state.value.standingBy) _state.value = State()
    }

    /** Begin a route for [sportName]'s workout started at [startMs]. A re-arm just resets the track. [trail] keeps it on disk; the caller began it. */
    fun start(startMs: Long, sportName: String, trail: WorkoutTrail? = null) {
        this.trail = trail
        motion = null
        seaLevelM = null
        _state.value = State(active = true, startMs = startMs, sportName = sportName)
    }

    /** Takes up a route that was read back. It stands paused since [pausedAtMs], and nothing is recorded until [resume]. */
    fun restore(kept: WorkoutTrail.Kept, pausedAtMs: Long, pausedDurationMs: Long, trail: WorkoutTrail) {
        this.trail = trail
        motion = null
        seaLevelM = kept.seaLevelM
        val track = kept.points.map { LatLng(it.lat, it.lon) }
        val meters = RouteMath.totalMeters(track) - kept.breaks.sumOf { RouteMath.haversineMeters(track[it - 1], track[it]) }
        val seconds = (pausedAtMs - kept.startMs - pausedDurationMs) / 1000.0
        _state.value = State(active = true, startMs = kept.startMs, sportName = kept.sport, track = track, points = kept.points, distanceM = meters,
                             paceSecPerKm = RouteMath.paceSecPerKm(meters, seconds), paused = true, pausedAtMs = pausedAtMs, pausedDurationMs = pausedDurationMs,
                             isInterrupted = true)
    }

    /** Writes what the disk does not hold yet, at a lap. */
    fun keep() { trail?.flush() }

    /** Fold one accepted fix into the route, recomputing distance + pace. No-op when not active. */
    fun append(point: RoutePoint) {
        val s = _state.value
        if (s.standingBy) { if (!s.standByHasFix) _state.value = s.copy(standByHasFix = true); return }
        if (!s.active || s.paused) return
        val track = s.track + LatLng(point.lat, point.lon)
        val last = s.track.lastOrNull()
        val dist = s.distanceM + if (last == null || s.isBroken) 0.0 else RouteMath.haversineMeters(last, track.last())
        val secs = (System.currentTimeMillis() - s.startMs - s.pausedDurationMs) / 1000.0
        _state.value = s.copy(track = track, points = s.points + point, distanceM = dist,
            paceSecPerKm = RouteMath.paceSecPerKm(dist, secs), isBroken = false)
        trail?.point(point)
        // Workouts & GPS test mode: one GPS-fix-progress line per accepted fix, only when the service wired a
        // sink (the WORKOUTS gate was on). The LocationTracker pre-filters UPSTREAM, so the raw pre-filter
        // count is not available at this seam (every fix here is already accepted). Pass rawFixes = null so
        // the line reads `rawFixes=n/a` instead of `rawFixes == accepted`, which would falsely imply a 100%
        // accept rate the platform never actually measured (macOS, which sees the raw stream, passes a real
        // count). L4.
        workoutsLog?.invoke(
            com.noop.analytics.WorkoutsTrace.gpsLine(
                rawFixes = null, acceptedPoints = track.size, distanceM = dist,
            ),
        )
    }

    /** The height above the sea at the newest point; null while the phone does not know how its barometer's scale lies to it. */
    fun seaLevelHeightM(): Double? = seaLevelM?.let { shift -> _state.value.points.lastOrNull()?.altitudeM?.plus(shift) }

    /** End the route and clear it. Returns the final accumulated track for the saved WorkoutRow. */
    fun stop(): List<LatLng> = stopWithPoints().first

    /** End the route and clear it, returning the track and its measured points. */
    fun stopWithPoints(): Pair<List<LatLng>, List<RoutePoint>> {
        val s = _state.value
        _state.value = State()
        val shift = seaLevelM ?: 0.0
        seaLevelM = null
        // The trail stays until the finished recording is kept elsewhere; its owner clears it.
        trail?.flush(); trail = null
        return s.track to s.points.map { p -> p.copy(altitudeM = p.altitudeM?.plus(shift)) }
    }

    fun pause(atMs: Long = System.currentTimeMillis()) {
        val s = _state.value
        if (s.active && !s.paused) {
            _state.value = s.copy(paused = true, pausedAtMs = atMs)
            trail?.flush()
        }
    }

    fun resume() {
        val s = _state.value
        if (s.active && s.paused) {
            val added = s.pausedAtMs?.let { System.currentTimeMillis() - it } ?: 0L
            _state.value = s.copy(paused = false, pausedAtMs = null,
                pausedDurationMs = s.pausedDurationMs + added, isBroken = true, isInterrupted = false)
            trail?.broken()
        }
    }
}
