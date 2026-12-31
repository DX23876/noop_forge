package com.noop.ui

import android.content.Context
import com.noop.analytics.RouteMath
import com.noop.analytics.RouteMath.LatLng
import com.noop.ble.TrainingSensorHub
import com.noop.core.CoreAnswer
import com.noop.core.CoreAsk.args
import com.noop.core.CoreFix
import com.noop.core.CoreLiveLine
import com.noop.core.CoreReserve
import com.noop.core.CoreRunning
import com.noop.core.CoreStudio
import com.noop.core.CoreStudio.dbl
import com.noop.core.CoreStudio.objects
import com.noop.core.CoreStudio.str
import com.noop.core.CoreWorkoutKey
import com.noop.core.StudioText
import com.noop.core.SwiftCore
import com.noop.location.GpsSession
import com.noop.location.RoutePoint
import com.noop.ui.AppViewModel.ActiveWorkout
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

/**
 * What a running workout can do beside its recording: follow a route, beat for the steps, count laps on a running track and say
 * what is left for hard riding. The iPhone's `LiveWorkoutExtras`; every decision and every sentence comes from the core.
 *
 * It only reads. The recording never waits for it and gets nothing from it. What was chosen is kept with the start of the workout,
 * so after a restart of the app the same positions are read again and give the same answers, without a sound.
 *
 * Analysis migration required: no.
 */
object LiveExtras {
    /** What comes next on the route: [kind] as the core names it, how far away, and whether it is close enough to act on it. */
    data class NextTurn(val kind: String, val text: String, val inM: Double, val isNear: Boolean)

    /** A way back to the start before the end. */
    data class WayBack(val kind: String, val text: String, val meters: Double, val line: String)

    /** A route as it is followed: [id] as `session:…`, `course:…` or `line:…`, [line] encoded. */
    data class Follow(val id: String, val title: String, val line: String, val reversed: Boolean = false)

    /** What the start panel holds until the workout begins; [lane] on a running track, else null. */
    data class Choice(val follow: Follow? = null, val lane: Int? = null) { val isEmpty get() = follow == null && lane == null }

    data class FollowShown(val follow: Follow, val line: List<LatLng>, val state: String, val text: String, val leftM: Double, val offM: Double?, val turn: Double?,
                           val here: LatLng?, val safety: String, val isRough: Boolean = false, val next: NextTurn? = null,
                           /** Against the wearer's best time over this route. */ val race: String? = null) {
        val isOff get() = state == "off" || state == "wrongWay"
    }

    data class Lap(val number: Int, val text: String, val paceText: String, val note: String?)
    data class TrackShown(val lane: Int, val laneText: String, val title: String, val how: String, val state: String, val tapText: String?, val laps: List<Lap>,
                          val paceText: String?, val pace3Text: String?)

    /** The one line under the clock. */
    data class Line(val kind: String, val text: String, val detail: String?, val isNews: Boolean, val turn: Double? = null,
                    /** The turn that is close ahead. */ val ahead: String? = null)

    data class Shown(val follow: FollowShown? = null, val track: TrackShown? = null, val line: Line? = null)

    private val _shown = MutableStateFlow(Shown())
    val shown: StateFlow<Shown> = _shown.asStateFlow()

    private const val PLAN = "workout.extras"
    /** A start may still ask for the location first. */
    private const val ARM_MS = 120_000L
    private const val NO_LAP_YET = 1e9

    internal class Mark(val ts: Double, val what: String, val lane: Int? = null)
    private data class Plan(val startTs: Long, var follow: Follow? = null, var followFrom: Double? = null, var lane: Int? = null, var trackFrom: Double? = null,
                            val marks: MutableList<Mark> = mutableListOf())

    private fun fix(p: RoutePoint) = CoreFix(p.lat, p.lon, p.tMs / 1000.0, p.accuracyM)

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val lock = Mutex()
    @Volatile private var armed: Triple<Choice, String, Long>? = null
    private var plan: Plan? = null
    private var followToken: String? = null
    private var sport: String? = null
    private var trackToken: String? = null
    private var cursor = 0
    private var trackCursor = 0
    private var markCursor = 0
    private var lapAt: Double? = null
    private var offSince: Double? = null
    private var resumedAtMs = 0L
    private var lastFixMs = 0L
    private var before: JSONObject? = null
    private var family: Pair<String, String?>? = null
    private var reserve: JSONObject? = null
    private var askedReserve = false
    private var course: JSONObject? = null
    private var usual: Int? = null
    private var usualFor: String? = null
    private var beating: Int? = null
    private var ticks = 0
    // Made when a beat is first asked for: it holds a handler and a receiver nobody else needs.
    private val player by lazy { StepBeatPlayer() }

    /** What the loop of the workout lends: its voice, and the ways it may be felt. */
    class Out(val voice: WorkoutVoice, val buzz: (Int) -> Unit, val tap: () -> Unit)

    // Before the start

    /** The start button was pressed: the workout that begins next takes the choice along. */
    fun arm(choice: Choice, sport: String) { armed = if (choice.isEmpty) null else Triple(choice, sport, System.currentTimeMillis()) }

    // While it runs

    /** Asked once a second for as long as a workout runs, also with the screen locked. */
    suspend fun tick(context: Context, w: ActiveWorkout, out: Out) = lock.withLock {
        if (!SwiftCore.available) return@withLock
        val nowMs = System.currentTimeMillis(); val now = nowMs / 1000.0
        if (plan?.startTs != w.startMs / 1000) begin(context, w)
        ticks += 1
        if (w.pausedAtMs != null) resumedAtMs = nowMs
        read(context, w, now, out)
        val stands = GpsSession.motion?.let { nowMs - it.tMs < 30_000 && it.stationary == true } == true
        // No position for a while: the core says so once.
        if (w.pausedAtMs == null && w.gpsEnabled && !stands && nowMs - resumedAtMs > 25_000 && nowMs - lastFixMs > 5_000)
            followToken?.let { showFollow(context, CoreRunning.Follow.tick(context, it), now, out) }
        val kind = familyOf(w.sport.name)
        readReserve(context, isRide = kind == "cycling", now = now)
        beat(context, w, isRun = kind == "running", stands = stands, out = out)
        pick(context, now)
    }

    private suspend fun begin(context: Context, w: ActiveWorkout) {
        close(context)
        sport = w.sport.name
        val startTs = w.startMs / 1000
        val kept = read(context)?.takeIf { it.startTs == startTs }
        plan = kept ?: Plan(startTs).also { fresh ->
            armed?.takeIf { (_, sport, at) -> sport == w.sport.name && System.currentTimeMillis() - at < ARM_MS && w.startMs >= at - 2_000 }?.let { (choice, _, _) ->
                if (w.gpsEnabled) choice.follow?.let { fresh.follow = it; fresh.followFrom = startTs.toDouble() }
                choice.lane?.let { fresh.lane = it; fresh.trackFrom = startTs.toDouble() }
            }
            keep(context, fresh)
        }
        armed = null
        resumedAtMs = System.currentTimeMillis(); lastFixMs = resumedAtMs
        // After a restart no page has loaded the core's training part yet.
        if (plan?.follow != null || plan?.lane != null) CoreStudio.load(context)
        openFollow(context); openTrack(context)
    }

    private suspend fun close(context: Context) {
        followToken?.let { CoreRunning.Follow.close(context, it) }; trackToken?.let { CoreRunning.Track.close(context, it) }
        followToken = null; trackToken = null; plan = null; cursor = 0; trackCursor = 0; markCursor = 0; lapAt = null; offSince = null; before = null
        reserve = null; askedReserve = false; course = null; usual = null; usualFor = null; beating = null; ticks = 0
        _shown.value = Shown()
    }

    private suspend fun openFollow(context: Context) {
        followToken?.let { CoreRunning.Follow.close(context, it) }
        followToken = null; offSince = null
        val f = plan?.follow
        val open = f?.let { CoreRunning.Follow.open(context, it.line, it.reversed).json }
        if (f == null || open == null) { _shown.update { it.copy(follow = null) }; return }
        followToken = open.str("token")
        cursor = 0
        val line = runCatching { RouteMath.decode(open.optString("line")) }.getOrDefault(emptyList())
        _shown.update { it.copy(follow = FollowShown(f, line, "noSignal", open.optString("text"), open.optDouble("meters", 0.0), null, null, null, open.optString("safety"))) }
        apply(open)
        race(context)
    }

    /** The best time over this route is looked for beside the workout; until it is there nothing is raced. */
    private fun race(context: Context) {
        val token = followToken ?: return
        val family = sport?.let(::familyOf) ?: return
        scope.launch {
            val json = CoreRunning.Follow.race(context, token, family).json ?: return@launch
            lock.withLock { if (followToken == token) apply(json) }
        }
    }

    /** The ways back to the start, the shortest first, or the core's sentence that there is no shorter one. */
    suspend fun waysBack(context: Context): Pair<List<WayBack>, String?> {
        val token = followToken; val here = _shown.value.follow?.here; val family = sport?.let(::familyOf)
        if (token == null || here == null || family == null) return emptyList<WayBack>() to null
        val json = CoreRunning.Follow.back(context, token, family, here.lat, here.lon).json ?: return emptyList<WayBack>() to null
        return json.optJSONArray("ways").objects().map { WayBack(it.optString("kind"), it.optString("text"), it.optDouble("meters", 0.0), it.optString("line")) } to json.str("text")
    }

    private suspend fun openTrack(context: Context) {
        trackToken?.let { CoreRunning.Track.close(context, it) }
        trackToken = null; lapAt = null; trackCursor = 0; markCursor = 0
        val p = plan ?: return; val lane = p.lane; val from = p.trackFrom
        val open = if (lane == null || from == null) null else CoreRunning.Track.open(context, lane, start = from).json
        if (open == null) { _shown.update { it.copy(track = null) }; return }
        trackToken = open.str("token")
        _shown.update { it.copy(track = TrackShown(lane!!, open.optString("laneText"), open.optString("title"), open.optString("how"), "waiting", null, emptyList(), null, null)) }
        showTrack(open)
    }

    /** The positions the recording took since the last second. After a restart all of them, and the taps between them. */
    private suspend fun read(context: Context, w: ActiveWorkout, now: Double, out: Out) {
        val p = plan ?: return
        val points = GpsSession.state.value.takeIf { w.gpsEnabled && it.startMs == w.startMs }?.points ?: emptyList()
        if (points.size < cursor) cursor = points.size
        if (points.size < trackCursor) trackCursor = points.size
        points.lastOrNull()?.let { last -> lastFixMs = maxOf(lastFixMs, last.tMs) }
        followToken?.let { token ->
            val from = p.followFrom ?: 0.0
            val news = points.subList(cursor, points.size).map(::fix).filter { it.ts >= from }
            cursor = points.size
            if (news.isNotEmpty()) showFollow(context, CoreRunning.Follow.fix(context, token, news), now, out, isOld = now - news.first().ts > 20,
                                              here = news.last().let { LatLng(it.lat, it.lon) }, isRough = (news.last().accuracyM ?: 0.0) > LiveFollowText.ROUGH_M)
        }
        trackToken?.let { token ->
            val from = p.trackFrom ?: 0.0
            val news = points.subList(trackCursor, points.size).map(::fix).filter { it.ts >= from }
            trackCursor = points.size
            var rest = news
            while (markCursor < p.marks.size) {
                val m = p.marks[markCursor]
                feed(context, token, rest.takeWhile { it.ts <= m.ts }, now, out)
                rest = rest.dropWhile { it.ts <= m.ts }
                apply(context, token, m)
                markCursor += 1
            }
            feed(context, token, rest, now, out)
        }
    }

    private suspend fun feed(context: Context, token: String, fixes: List<CoreFix>, now: Double, out: Out) {
        if (fixes.isEmpty()) return
        val json = CoreRunning.Track.fix(context, token, fixes).json ?: return
        val events = json.optJSONArray("events") ?: JSONArray()
        val isOld = now - fixes.first().ts > 20
        showTrack(json)
        for (i in 0 until events.length()) when (events.optString(i)) {
            "lap" -> {
                lapAt = fixes.last().ts
                GpsSession.keep()
                if (!isOld) { _shown.value.track?.laps?.lastOrNull()?.let { out.voice.guidance(it.text) }; out.tap(); out.buzz(1) }
            }
            "noLoop" -> if (!isOld) { json.str("text")?.let { out.voice.guidance(it) }; out.tap() }
        }
    }

    private suspend fun apply(context: Context, token: String, m: Mark) {
        val had = _shown.value.track?.laps?.size ?: 0
        val json = when (m.what) {
            "tap" -> CoreRunning.Track.tap(context, token, m.ts).json
            "undo" -> CoreRunning.Track.undo(context, token).json
            else -> m.lane?.let { lane -> CoreRunning.Track.lane(context, token, lane, m.ts).json?.also { _shown.update { s -> s.copy(track = s.track?.copy(lane = lane)) } } }
        } ?: return
        showTrack(json)
        if ((_shown.value.track?.laps?.size ?: 0) > had) lapAt = m.ts
    }

    // Shown and said

    private fun apply(json: JSONObject, here: LatLng? = null, isRough: Boolean? = null) {
        val r = json.optJSONObject("reading") ?: return
        _shown.update { s ->
            s.copy(follow = s.follow?.let { f ->
                f.copy(state = r.optString("state"), text = json.optString("text"), leftM = r.dbl("leftM") ?: f.leftM, offM = r.dbl("offM"), turn = r.dbl("turn"), here = here ?: f.here, isRough = isRough ?: f.isRough,
                    next = json.optJSONObject("next")?.let { NextTurn(it.optString("kind"), it.optString("text"), it.optDouble("inM", 0.0), it.optBoolean("isNear")) },
                    race = json.str("raceText"))
            })
        }
    }

    private fun showFollow(context: Context, answer: CoreAnswer, now: Double, out: Out, isOld: Boolean = false, here: LatLng? = null, isRough: Boolean? = null) {
        val json = answer.json ?: return
        apply(json, here, isRough)
        offSince = if (_shown.value.follow?.isOff == true) offSince ?: now else null
        if (isOld) return
        json.optJSONArray("events").objects().forEach { e ->
            val say = e.optString("say")
            val key = e.optString("key")
            // A turn is felt as well: once, not to be mistaken for the two of a wrong way.
            if (key.startsWith("follow.say.turn.")) { out.voice.guidance(say); out.tap(); out.buzz(1); return@forEach }
            if (key.startsWith("follow.say.race.")) { out.voice.guidance(say); return@forEach }
            when (key) {
                // The two that ask for something are also felt, and come as a message while the app is not in front.
                "follow.say.left", "follow.say.left.miles", "follow.say.wrongWay" -> { out.voice.warn(say); out.tap(); out.buzz(2) }
                else -> { out.voice.guidance(say); out.tap() }
            }
        }
    }

    private fun showTrack(json: JSONObject) = _shown.update { s ->
        s.copy(track = s.track?.let { t -> t.copy(
            laneText = json.str("laneText") ?: t.laneText, state = json.optString("state"), tapText = json.str("text"),
            laps = json.optJSONArray("laps").objects().map { Lap(it.optInt("number"), it.optString("text"), it.optString("paceText"), it.str("note")) },
            paceText = json.str("paceText"), pace3Text = json.str("pace3Text")) })
    }

    // Changed on the way

    fun startFollowing(context: Context, follow: Follow) = change(context) { p ->
        p.follow = follow; p.followFrom = System.currentTimeMillis() / 1000.0 - 5
        keep(context, p)
        openFollow(context)
    }

    fun stopFollowing(context: Context) = change(context) { p -> p.follow = null; p.followFrom = null; keep(context, p); openFollow(context) }

    fun stopTrack(context: Context) = change(context) { p -> p.lane = null; p.trackFrom = null; p.marks.clear(); keep(context, p); openTrack(context) }
    fun tapLap(context: Context) = mark(context, "tap")
    fun undoLap(context: Context) = mark(context, "undo")
    /** Counting begins again with the length of the other lane; the laps before stay. */
    fun changeLane(context: Context, lane: Int) = mark(context, "lane", lane)

    private fun mark(context: Context, what: String, lane: Int? = null) {
        val at = System.currentTimeMillis() / 1000.0
        change(context) { p ->
            val token = trackToken ?: return@change
            val m = Mark(at, what, lane)
            p.marks += m
            keep(context, p)
            GpsSession.keep()
            // The marks before it were applied with the positions; this one goes at once.
            if (markCursor == p.marks.size - 1) { apply(context, token, m); markCursor += 1 }
        }
    }

    private fun change(context: Context, run: suspend (Plan) -> Unit) {
        scope.launch { lock.withLock { plan?.let { run(it) }; pick(context, System.currentTimeMillis() / 1000.0) } }
    }

    /** The lane and the taps of that workout, for [saveLaps]; null when it was not on a track. */
    fun track(context: Context, startTs: Long): String? =
        read(context)?.takeIf { it.startTs == startTs && it.lane != null && it.trackFrom != null }?.let { json(it.copy(follow = null, followFrom = null)).toString() }

    /**
     * The workout is stored: the laps of the track go beside it. They are counted again from the recording's own positions and taps,
     * the same way after a restart as at once, and saving them twice changes nothing.
     */
    suspend fun saveLaps(context: Context, track: String, key: CoreWorkoutKey, points: List<RoutePoint>, endTs: Double) {
        val p = parsed(track) ?: return
        val lane = p.lane ?: return; val from = p.trackFrom ?: return
        withContext(Dispatchers.IO) { CoreStudio.load(context) }
        val token = CoreRunning.Track.open(context, lane, start = from).json?.str("token") ?: return
        for (step in replay(points.map(::fix).filter { it.ts >= from }, p.marks)) {
            val m = step.mark
            if (m == null) { CoreRunning.Track.fix(context, token, step.fixes); continue }
            when (m.what) {
                "tap" -> CoreRunning.Track.tap(context, token, m.ts)
                "undo" -> CoreRunning.Track.undo(context, token)
                else -> if (m.lane != null) CoreRunning.Track.lane(context, token, m.lane, m.ts)
            }
        }
        CoreRunning.Track.save(context, token, key, endTs)
    }

    internal class Step(val fixes: List<CoreFix> = emptyList(), val mark: Mark? = null)

    /** Positions and taps in the order in which they happened. */
    internal fun replay(fixes: List<CoreFix>, marks: List<Mark>): List<Step> {
        var rest = fixes
        return buildList {
            for (m in marks) {
                val before = rest.takeWhile { it.ts <= m.ts }
                if (before.isNotEmpty()) add(Step(before))
                rest = rest.drop(before.size)
                add(Step(mark = m))
            }
            if (rest.isNotEmpty()) add(Step(rest))
        }
    }

    /** The workout that began at [startTs] is over, saved or thrown away: nothing of it stays here. */
    fun over(context: Context, startTs: Long) {
        scope.launch { lock.withLock {
            if (plan?.startTs == startTs) { player.stop(); close(context) }
            if (read(context)?.startTs == startTs) NoopPrefs.of(context).edit().remove(PLAN).apply()
        } }
    }

    // The reserve and the beat

    private fun familyOf(sport: String): String? {
        family?.takeIf { it.first == sport }?.let { return it.second }
        val found = SwiftCore.call("workout.voice.sport", JSONObject().put("sport", sport).toString())?.let { runCatching { JSONObject(it).str("family") }.getOrNull() }
        family = sport to found
        return found
    }

    private suspend fun readReserve(context: Context, isRide: Boolean, now: Double) {
        if (!isRide || ticks % 3 != 0) return
        val known = reserve
        if (known == null) {
            if (askedReserve || TrainingSensorHub.live.value.powerWatts == null) return
            askedReserve = true
            val start = plan?.startTs
            // Goes through weeks of rides, so not in the second that belongs to the workout.
            scope.launch {
                val found = CoreReserve.read(context).json?.optJSONObject("reserve") ?: return@launch
                lock.withLock { if (plan?.startTs == start) reserve = found }
            }
            return
        }
        course = CoreReserve.live(context, known, now).json
    }

    private suspend fun beat(context: Context, w: ActiveWorkout, isRun: Boolean, stands: Boolean, out: Out) {
        if (!isRun || !StepBeatPrefs.on(context)) { if (beating != null) { beating = null; player.stop() }; return }
        val asked = "${StepBeatPrefs.aim(context)}|${StepBeatPrefs.steps(context)}|${StepBeatPrefs.oneFoot(context)}"
        if (usualFor != asked) {
            usualFor = asked
            usual = StepBeatPrefs.read(context)?.takeIf { it.str("state") == "ready" }?.optInt("target")
        }
        val target = usual ?: run { beating = null; player.stop(); return }
        val paused = w.pausedAtMs != null || stands
        val elapsed = ActiveWorkoutClock.activeElapsedSeconds(w.startMs, w.pausedAtMs, w.pausedDurationMs, System.currentTimeMillis())
        val guide = w.guide?.takeIf { it.hasPlan }
        val answer = CoreRunning.beat(context, target, running = guide?.isWork ?: true, paused = paused, secondsInStep = guide?.phaseSeconds?.toInt() ?: elapsed.toInt(),
            cadence = TrainingSensorHub.live.value.cadence?.toDouble(), voice = out.voice.isSpeaking, everySecondStep = StepBeatPrefs.everySecond(context)).json
        val interval = answer?.dbl("interval")
        beating = target.takeIf { interval != null }
        if (interval != null && out.voice.mayBeHeard()) player.play(context, interval) else player.stop()
    }

    private suspend fun pick(context: Context, now: Double) {
        val s = _shown.value
        val left = course?.dbl("left")
        val answer = CoreLiveLine.pick(context, CoreLiveLine.Now(at = now, offRouteFor = offSince?.let { now - it }, turn = s.follow?.next?.isNear == true, lapSince = s.track?.let { lapAt?.let { at -> now - at } ?: NO_LAP_YET },
            reserve = left, beat = beating != null), before).json
        val shown = answer?.let { it.optJSONObject("shown") ?: it.takeIf { o -> o.has("kind") } }
        before = shown
        val news = shown?.optBoolean("isNews") ?: false
        val line = when (shown?.str("kind")) {
            "offRoute" -> s.follow?.let { Line("offRoute", it.text, LiveFollowText.where(context, it), news, it.turn) }
            "turn" -> s.follow?.next?.let { Line("turn", it.text, LiveFollowText.far(context, it), news, ahead = it.kind) }
            "lap" -> s.track?.let { t -> t.laps.lastOrNull()?.let { Line("lap", it.text, t.paceText, news) } ?: Line("lap", StudioText.t("Lap %lld is running", 1), null, false) }
            "reserve" -> course?.let { c -> c.str("tooLowText")?.let { Line("reserve", it, null, news) } ?: Line("reserve", c.optString("text"), c.str("silentText") ?: c.str("lastsText"), news) }
            "beat" -> beating?.let { Line("beat", StudioText.t("Beat %lld a minute", it), null, false) }
            else -> null
        }
        if (line != s.line) _shown.update { it.copy(line = line) }
    }

    // Kept

    private fun keep(context: Context, p: Plan) = NoopPrefs.of(context).edit().putString(PLAN, json(p).toString()).apply()

    private fun json(p: Plan): JSONObject {
        val json = args("startTs" to p.startTs, "followFrom" to p.followFrom, "lane" to p.lane, "trackFrom" to p.trackFrom)
        p.follow?.let { json.put("follow", args("id" to it.id, "title" to it.title, "line" to it.line, "reversed" to it.reversed)) }
        json.put("marks", JSONArray(p.marks.map { args("ts" to it.ts, "what" to it.what, "lane" to it.lane) }))
        return json
    }

    private fun read(context: Context): Plan? = NoopPrefs.of(context).getString(PLAN, null)?.let(::parsed)

    private fun parsed(text: String): Plan? {
        val o = runCatching { JSONObject(text) }.getOrNull() ?: return null
        return Plan(o.optLong("startTs"), o.optJSONObject("follow")?.let { Follow(it.optString("id"), it.optString("title"), it.optString("line"), it.optBoolean("reversed")) },
                    o.dbl("followFrom"), if (o.has("lane")) o.optInt("lane") else null, o.dbl("trackFrom"),
                    o.optJSONArray("marks").objects().map { Mark(it.optDouble("ts"), it.optString("what"), if (it.has("lane")) it.optInt("lane") else null) }.toMutableList())
    }
}

/** What the card and the line say beside the sentences of the core. */
object LiveFollowText {
    /** Worse than this many metres the arrow can point the wrong way. */
    const val ROUGH_M = 25.0

    /** "80 m" to the next turn, in tens. From a kilometre on as every distance. */
    fun far(context: Context, t: LiveExtras.NextTurn): String = UnitPrefs.distanceSystem(context).let {
        if (t.inM >= 1_000) UnitFormatter.distanceFromMeters(t.inM, it) else UnitFormatter.elevationFromMeters(Math.round(t.inM / 10) * 10.0, it)
    }

    /** "60 m to your right", or the metres alone while the direction is not known. */
    fun where(context: Context, f: LiveExtras.FollowShown): String? {
        val off = f.offM ?: return null
        val far = UnitFormatter.elevationFromMeters(Math.round(off / 5) * 5.0, UnitPrefs.distanceSystem(context))
        val turn = f.turn ?: return far
        return when {
            turn in -45.0..45.0 -> StudioText.t("%@ ahead of you", far)
            turn in 45.0..135.0 -> StudioText.t("%@ to your right", far)
            turn in -135.0..-45.0 -> StudioText.t("%@ to your left", far)
            else -> StudioText.t("%@ behind you", far)
        }
    }
}

/** The choices for the beat, under the iPhone's keys. Off until switched on. */
object StepBeatPrefs {
    const val ON = "workout.beat.enabled"
    const val AIM = "workout.beat.aim"
    const val STEPS = "workout.beat.counted"
    const val ONE_FOOT = "workout.beat.oneFoot"
    const val EVERY_SECOND = "workout.beat.everySecond"
    fun on(c: Context) = NoopPrefs.of(c).getBoolean(ON, false)
    fun aim(c: Context): String = NoopPrefs.of(c).getString(AIM, null) ?: "hold"
    fun steps(c: Context) = NoopPrefs.of(c).getInt(STEPS, 0)
    fun oneFoot(c: Context) = NoopPrefs.of(c).getBoolean(ONE_FOOT, false)
    fun everySecond(c: Context) = NoopPrefs.of(c).getBoolean(EVERY_SECOND, false)

    /** `studio.running.cadence`: what the runs say, and only without enough of them what the wearer counted. */
    suspend fun read(c: Context): JSONObject? {
        withContext(Dispatchers.IO) { CoreStudio.load(c) }
        val fromRuns = CoreRunning.cadence(c, aim(c)).json ?: return null
        val steps = steps(c)
        if (fromRuns.str("state") == "ready" || steps <= 0) return fromRuns
        return CoreRunning.cadence(c, aim(c), counted = steps, oneFoot = oneFoot(c)).json ?: fromRuns
    }
}
