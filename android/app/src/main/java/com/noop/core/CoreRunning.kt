package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.Needs
import com.noop.core.CoreAsk.args
import com.noop.ui.ProfileStore
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

/**
 * The running round (`studio.running.*`; core-running.md, 2 to 4, 6 and 8): what one could run, whether one is getting fitter, a
 * way to follow, a beat for the steps, laps on a track. `studio.load` has to have run ([CoreStudio.load]).
 */
object CoreRunning {
    suspend fun outlook(context: Context): CoreAnswer = CoreAsk.ask(context, "studio.running.outlook", JSONObject(), Needs.Studio)

    /** [weather] as [CoreHeat.read] takes it. */
    suspend fun fitness(context: Context, weather: JSONArray? = null, usedToHeat: Boolean? = null): CoreAnswer =
        CoreAsk.ask(context, "studio.running.fitness", args("weather" to weather, "usedToHeat" to usedToHeat), Needs.Studio)

    /** The one sentence for the page Endurance (`text`). */
    suspend fun answer(context: Context): CoreAnswer = CoreAsk.ask(context, "studio.running.answer", JSONObject(), Needs.Studio)

    /** The pace zones, and likely times for a wearer whose runs give no outlook; null with nothing to rest on. */
    suspend fun paces(context: Context): CoreTrainingReports.RunTimes? = withContext(Dispatchers.IO) {
        val profile = ProfileStore.from(context)
        val given = args(CoreFitness.KEY to CoreFitness.stored(context))
        // What the core cannot read itself: a value the wearer entered.
        val day = profile.vo2maxManualDay
        if (profile.vo2maxManual > 0 && !day.isNullOrEmpty()) given.put("manualVO2max", profile.vo2maxManual).put("manualVO2maxDay", day)
        CoreAsk.ask(context, "studio.running.paces", given).json?.let(CoreTrainingReports::runTimes)
    }

    /** [aim] is `quicker` or `hold`; [counted] are the steps of 30 seconds, [oneFoot] when only one foot was counted. */
    suspend fun cadence(context: Context, aim: String? = null, counted: Int? = null, oneFoot: Boolean = false): CoreAnswer =
        CoreAsk.ask(context, "studio.running.cadence", args("aim" to aim, "counted" to counted, "oneFoot" to oneFoot))

    /** Once a second. */
    suspend fun beat(context: Context, target: Int, running: Boolean, paused: Boolean, secondsInStep: Int, cadence: Double? = null, voice: Boolean = false,
                     everySecondStep: Boolean = false): CoreAnswer =
        CoreAsk.ask(context, "studio.running.beat", args("target" to target, "running" to running, "paused" to paused, "secondsInStep" to secondsInStep,
            "cadence" to cadence, "voice" to voice, "everySecondStep" to everySecondStep))

    /** A way to follow; the answer's `token` names it in every later call. */
    object Follow {
        suspend fun open(context: Context, line: String, reversed: Boolean = false): CoreAnswer = CoreAsk.ask(context, "studio.running.follow.open", args("line" to line, "reversed" to reversed))
        suspend fun openCourse(context: Context, courseId: String, reversed: Boolean = false): CoreAnswer =
            CoreAsk.ask(context, "studio.running.follow.open", args("courseId" to courseId, "reversed" to reversed))
        suspend fun openWorkout(context: Context, workout: CoreWorkoutKey, reversed: Boolean = false): CoreAnswer =
            CoreAsk.ask(context, "studio.running.follow.open", workout.into(args("reversed" to reversed)))
        suspend fun fix(context: Context, token: String, fixes: List<CoreFix>): CoreAnswer = CoreAsk.ask(context, "studio.running.follow.fix", args("token" to token, "fixes" to fixes.wire()))
        /** For when no position comes. */
        suspend fun tick(context: Context, token: String): CoreAnswer = CoreAsk.ask(context, "studio.running.follow.tick", args("token" to token))
        /** Races the wearer's best time over this route, where there is one. Reads every recorded way of the sport. */
        suspend fun race(context: Context, token: String, family: String): CoreAnswer =
            CoreAsk.ask(context, "studio.running.follow.race", args("token" to token, "family" to family))
        /** The ways back to the start (`ways`), or `text` when going on is shorter. Only map data on the phone is asked. */
        suspend fun back(context: Context, token: String, family: String, lat: Double, lon: Double): CoreAnswer =
            CoreAsk.ask(context, "studio.running.follow.back", args("token" to token, "family" to family, "lat" to lat, "lon" to lon, "folder" to CoreLoops.folder(context)))
        suspend fun close(context: Context, token: String): CoreAnswer = CoreAsk.ask(context, "studio.running.follow.close", args("token" to token))
    }

    /** Laps on a track; the answer's `token` names them in every later call. */
    object Track {
        suspend fun open(context: Context, lane: Int, lapM: Double? = null, start: Double? = null): CoreAnswer =
            CoreAsk.ask(context, "studio.running.track.open", args("lane" to lane, "lapM" to lapM, "start" to start))
        suspend fun fix(context: Context, token: String, fixes: List<CoreFix>): CoreAnswer = CoreAsk.ask(context, "studio.running.track.fix", args("token" to token, "fixes" to fixes.wire()))
        suspend fun tap(context: Context, token: String, ts: Double): CoreAnswer = CoreAsk.ask(context, "studio.running.track.tap", args("token" to token, "ts" to ts))
        /** Hands over the laps; the page saves them with the workout. */
        suspend fun finish(context: Context, token: String, ts: Double): CoreAnswer = CoreAsk.ask(context, "studio.running.track.finish", args("token" to token, "ts" to ts))
        suspend fun undo(context: Context, token: String): CoreAnswer = CoreAsk.ask(context, "studio.running.track.undo", args("token" to token))
        /** Another lane: counting begins again with its length, the laps before it stay. */
        suspend fun lane(context: Context, token: String, lane: Int, ts: Double): CoreAnswer =
            CoreAsk.ask(context, "studio.running.track.lane", args("token" to token, "lane" to lane, "ts" to ts))
        /** The workout is stored: its laps go beside it, never over the phases of a guided one. */
        suspend fun save(context: Context, token: String, workout: CoreWorkoutKey, endTs: Double): CoreAnswer =
            CoreAsk.ask(context, "studio.running.track.save", workout.into(args("token" to token, "ts" to endTs)))
        suspend fun close(context: Context, token: String): CoreAnswer = CoreAsk.ask(context, "studio.running.track.close", args("token" to token))
    }
}

/** The one extra line during a workout (`liveLine.pick`; core-gaps.md, 3). */
object CoreLiveLine {
    /** Once a second, all but [at] optional: how long off the way, seconds to and since a cue, since a lap, the reserve, whether a beat plays. */
    data class Now(val at: Double, val offRouteFor: Double? = null, val cueIn: Double? = null, val cueSince: Double? = null, val lapSince: Double? = null,
                   val reserve: Double? = null, val beat: Boolean = false, val turn: Boolean = false)

    /** [before] is the last answer's `shown`; [Now.at] a clock that only runs forward. */
    suspend fun pick(context: Context, now: Now, before: JSONObject? = null): CoreAnswer = CoreAsk.ask(context, "liveLine.pick",
        args("at" to now.at, "offRouteFor" to now.offRouteFor, "cueIn" to now.cueIn, "cueSince" to now.cueSince, "lapSince" to now.lapSince,
             "reserve" to now.reserve, "beat" to now.beat, "turn" to now.turn, "before" to before))
}
