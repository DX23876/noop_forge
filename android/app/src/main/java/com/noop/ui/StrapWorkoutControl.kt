package com.noop.ui

import com.noop.analytics.Sport
import com.noop.analytics.WorkoutSport
import com.noop.core.StrapPendingStop
import com.noop.core.StrapWorkoutClock
import com.noop.core.StrapWorkoutRule
import com.noop.core.StrapWorkoutRule.Answer
import com.noop.core.StrapWorkoutRule.Settlement
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

/** What the double tap needs of the phone; [WorkoutsHost] is the real one, a test brings its own. Main thread. */
internal interface StrapWorkoutPhone {
    val clock: StrapWorkoutClock?
    /** A finish that is still held, on disk. */
    var pendingStop: StrapPendingStop?
    /** The sport chosen in the settings, empty for the last one used, and the last ones used. */
    val chosenSport: String
    val recentSports: List<String>

    /** Reads a workout back that the app was ended in, so a tap finishes it and does not start another. */
    suspend fun restored()
    /** A strength or live session runs. */
    suspend fun busy(): Boolean
    /** Whether [sport] starts with its route: remembered per sport, and only with the permission. */
    fun route(sport: Sport): Boolean
    fun remember(sport: Sport, route: Boolean)
    /** False when nothing was started. */
    fun start(sport: Sport, route: Boolean): Boolean
    /** Pauses the workout at the tap. Returns since when it is paused. */
    fun hold(atMs: Long): Long?
    fun goOn()
    fun finish(atMs: Long)
    fun discard()
    /** GPS running before the start, while a workout is ready. */
    fun standBy(on: Boolean)
    fun buzz(times: Int)
    /** Says that the workout that runs has to end first. */
    fun finishFirst()
    fun log(line: String)
}

/**
 * "Start or finish a workout" as the strap's double tap, the iPhone's `StrapWorkoutControl`: carries out what the core
 * decides, holds a finish open until it can no longer be taken back, and keeps a workout that was opened on the phone
 * ready with GPS running. It lives with the process, so it answers with the app closed.
 */
internal class StrapWorkoutControl(
    private val phone: StrapWorkoutPhone,
    private val rule: StrapWorkoutRule,
    private val scope: CoroutineScope,
    private val now: () -> Long = System::currentTimeMillis,
    private val calls: CoroutineDispatcher = Dispatchers.Default,
) {
    /** A workout opened on the phone that starts with the next double tap. */
    data class Ready(val sport: Sport, val route: Boolean, val endsAtMs: Long)

    private val _ready = MutableStateFlow<Ready?>(null)
    val ready: StateFlow<Ready?> = _ready.asStateFlow()

    private val _startToShow = MutableStateFlow(false)
    /** A workout the tap started that no page has shown yet; the app opens on it, as the iPhone does. */
    val startToShow: StateFlow<Boolean> = _startToShow.asStateFlow()
    fun startShown() { _startToShow.value = false }

    /** One tap, settlement or start at a time, in the order they came: each asks the core and waits for it. */
    private val turn = Mutex()
    private var startedByTap: Pair<Long, Long>? = null
    private var stopTimer: Job? = null
    private var readyTimer: Job? = null

    fun tap(atMs: Long = now()): Job = scope.launch { turn.withLock { answer(atMs) } }

    /** Carries out a finish whose time is up. Asked by its timer, by the next tap, by every return to the app, by the
     *  strap's heart rate and after a new start of the process, so the workout always ends at the tap. */
    fun settle(): Job = scope.launch { turn.withLock { if (phone.pendingStop != null) { phone.restored(); settleAt(now()) } } }

    /** Whether a finish is held longer than any tap could still take it back. Cheap enough to ask every second. */
    fun overdue(): Boolean = phone.pendingStop?.let { now() - it.tappedAtMs > OVERDUE_MS } == true

    private suspend fun answer(atMs: Long) {
        phone.restored()
        settleAt(atMs)
        val clock = phone.clock
        if (startedByTap?.first != clock?.startMs) startedByTap = null
        val busy = phone.busy()
        val stop = phone.pendingStop
        val startedAt = startedByTap?.second
        val reply = withContext(calls) { rule.answer(clock != null, startedAt, stop, busy, atMs) }
        if (reply == null || !carryOut(reply.answer, atMs)) {
            phone.log("Double-tap workout: nothing done (${reply?.answer?.raw ?: "no core"})")
            return
        }
        phone.buzz(reply.buzzes)
        phone.log("Double-tap workout: ${reply.answer.raw}")
    }

    private suspend fun carryOut(answer: Answer, atMs: Long): Boolean {
        when (answer) {
            Answer.NOTHING -> return false
            Answer.START -> {
                val waiting = _ready.value
                val sport = waiting?.sport ?: chosen() ?: return false
                if (!phone.start(sport, waiting?.route ?: phone.route(sport))) return false
                val clock = phone.clock ?: return false
                endReady()
                startedByTap = clock.startMs to atMs
                _startToShow.value = true
            }
            Answer.FINISH -> {
                val clock = phone.clock ?: return false
                val pausedAt = phone.hold(atMs) ?: return false
                startedByTap = null
                phone.pendingStop = StrapPendingStop(clock.startMs, atMs, pausedAt,
                                                     wasPaused = clock.pausedAtMs != null && !clock.pausedAutomatically)
                waitForSettlement()
            }
            Answer.GO_ON -> {
                val wasPaused = phone.pendingStop?.wasPaused == true
                clearPendingStop()
                if (!wasPaused) phone.goOn()
            }
            Answer.TAKE_BACK_START -> {
                startedByTap = null
                phone.discard()
            }
        }
        return true
    }

    private suspend fun chosen(): Sport? {
        val chosen = phone.chosenSport
        val recent = phone.recentSports
        val name = withContext(calls) { rule.sport(chosen, recent) } ?: return null
        return WorkoutSport.all.firstOrNull { it.name == name }
    }

    private suspend fun settleAt(atMs: Long) {
        val stop = phone.pendingStop ?: return
        val clock = phone.clock
        when (withContext(calls) { rule.settle(stop, clock, atMs) }) {
            // Without an answer the workout stays paused at the tap and the finish is asked for again.
            null, Settlement.WAIT -> if (stopTimer?.isActive != true) waitForSettlement()
            Settlement.FINISH -> { clearPendingStop(); phone.finish(stop.tappedAtMs) }
            Settlement.DISCARD -> {
                clearPendingStop()
                phone.discard()
                phone.log("Double-tap workout: under a minute, not kept")
            }
            Settlement.DROP -> clearPendingStop()
        }
    }

    private fun waitForSettlement() {
        stopTimer?.cancel()
        stopTimer = scope.launch {
            delay((withContext(calls) { rule.limits() }?.undoMs ?: OVERDUE_MS) + 200)
            stopTimer = null
            settle()
        }
    }

    private fun clearPendingStop() {
        stopTimer?.cancel()
        stopTimer = null
        phone.pendingStop = null
    }

    // MARK: - Ready

    /** Opens [sport] to wait for the tap. */
    fun getReady(sport: Sport, route: Boolean): Job = scope.launch {
        turn.withLock {
            phone.restored()
            if (phone.clock != null || phone.busy()) { phone.finishFirst(); return@withLock }
            val limits = withContext(calls) { rule.limits() } ?: return@withLock
            phone.remember(sport, route)
            _ready.value = Ready(sport, route, now() + limits.readyMs)
            if (route) phone.standBy(true)
            readyTimer?.cancel()
            readyTimer = scope.launch { delay(limits.readyMs); expireReady() }
        }
    }

    /** Starts the waiting workout from the phone, as the double tap would. */
    fun startReady() { if (_ready.value != null) tap() }

    fun endReady() {
        readyTimer?.cancel()
        readyTimer = null
        if (_ready.value == null) return
        _ready.value = null
        phone.standBy(false)
    }

    fun expireReady() { _ready.value?.let { if (now() >= it.endsAtMs) endReady() } }

    private companion object {
        /** Past the core's time to take a tap back (`StrapWorkoutTap.undoSeconds`); it only says when to ask the core. */
        const val OVERDUE_MS = 11_000L
    }
}
