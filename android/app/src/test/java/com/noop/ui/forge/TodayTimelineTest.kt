package com.noop.ui.forge

import com.noop.core.CoreBody
import com.noop.core.CoreMoments
import com.noop.core.CoreRead
import com.noop.core.CoreTimeline
import com.noop.data.WorkoutRow
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The core decides what stands on Today's rail (`CoreTimelineTests`, `ForgeTimelineTests`); these hold what the page does
 *  with its answer and what it hands over. */
class TodayTimelineTest {
    private val answer = """
        {"today":"2026-11-09","hasHeartRate":true,"coachReady":true,"lowCharge":false,"morningLine":"A good day for training.",
         "usual":{"100|Running":"12 above usual"},"explanations":{"morning":"Two sentences."},
         "days":[
          {"id":"2026-11-09","date":1000.0,"blocks":[
            {"id":"n1","rows":false,"entries":[{"id":"n1","date":900.0,"kind":"coach","title":"Sleep first","detail":"Body","timed":true,
              "sourceId":"A1","origin":"afterWorkout","noteKind":"afterWorkout","replies":["Why?"],"workoutId":"100|Running",
              "followUps":[{"question":"Why?","answer":"Because."}],"outdated":true,"memory":false,"rating":-1,"read":["sleep"],"walkIds":[]}]},
            {"id":"r1","rows":true,"entries":[
              {"id":"workout-1","date":800.0,"kind":"workout","title":"Running","detail":"","timed":true,"sourceId":"100|Running","replies":[],"followUps":[],"read":[],"walkIds":[],"outdated":false,"memory":false,"rating":0},
              {"id":"moment-700","date":700.0,"kind":"moment","title":"","detail":"Stairs","value":121,"timed":true,"sourceId":"700","replies":[],"followUps":[],"read":[],"walkIds":[],"outdated":false,"memory":false,"rating":0}]},
            {"id":"w1","rows":false,"entries":[{"id":"w1","date":600.0,"kind":"wake","title":"","detail":"","value":440,"timed":true,"replies":[],"followUps":[],"read":[],"walkIds":[],"outdated":false,"memory":false,"rating":0}]},
            {"id":"r2","rows":true,"entries":[{"id":"weight-1","date":500.0,"kind":"weight","title":"","detail":"","value":80.5,"timed":false,"replies":[],"followUps":[],"read":[],"walkIds":[],"outdated":false,"memory":false,"rating":0}]}]},
          {"id":"2026-11-08","date":10.0,"blocks":[{"id":"e1","rows":false,"entries":[{"id":"e1","date":9.0,"kind":"dayEnd","title":"","detail":"Tomorrow: Running","timed":true,"sessions":2,"bedtime":5.0,"replies":[],"followUps":[],"read":[],"walkIds":[],"outdated":false,"memory":false,"rating":0}]}]}]}
    """.trimIndent()

    private val timeline = CoreTimeline.parse(JSONObject(answer))!!

    @Test fun readsTheCoresAnswer() {
        val note = timeline.days[0].blocks[0].entries.single()
        assertEquals("coach", note.kind)
        assertEquals("afterWorkout", note.noteKind)
        assertEquals(listOf("Why?" to "Because."), note.followUps)
        assertEquals(-1, note.rating)
        assertTrue(note.outdated)
        assertNull(note.wake)
        val end = timeline.days[1].blocks.single().entries.single()
        assertEquals(2, end.sessions)
        assertEquals(5L, end.bedtime)
        assertFalse(timeline.days[0].blocks[3].entries.single().timed)
        assertEquals("12 above usual", timeline.usual["100|Running"])
        assertEquals("Two sentences.", timeline.explanations["morning"])
    }

    @Test fun closedShowsTodaysNewestThreeBlocksAndOpenEverything() {
        val closed = TodayTimeline.shown(timeline, open = false)
        assertEquals(listOf("2026-11-09"), closed.map { it.id })
        assertEquals(listOf("n1", "r1", "w1"), closed.single().blocks.map { it.id })
        val open = TodayTimeline.shown(timeline, open = true)
        assertEquals(listOf(4, 1), open.map { it.blocks.size })
    }

    @Test fun whatWasPutAwayLeavesAtOnceAndMakesRoomForTheNext() {
        val left = TodayTimeline.shown(timeline, open = false, gone = setOf("n1", "moment-700"))
        assertEquals(listOf("r1", "w1", "r2"), left.single().blocks.map { it.id })
        assertEquals(listOf("workout-1"), left.single().blocks.first().entries.map { it.id })
    }

    @Test fun handsOverTheRowsAndLeavesOutSessionsOlderThanFourMonths() {
        fun workout(start: Long) = WorkoutRow(deviceId = "d", startTs = start, endTs = start + 1_800, sport = "Running", source = "strap", strain = 40.0)
        val now = 1_800_000_000L
        val args = CoreTimeline.args(
            now, workouts = listOf(workout(now - 7_200), workout(now - 200 * 86_400L)), nights = listOf(Triple(1L, 2L, 440.0)),
            naps = listOf(CoreRead.Nap(3L, 4L, 25.0)), weighIns = emptyList<CoreBody.Reading>(), ecgs = emptyList(), fasts = emptyList(),
            moments = listOf(CoreMoments.Line(700, null, 121)), bedtime = null, sleepDebtGrows = false, adviceId = null, coachOn = true,
            charge = 60.0, ownCharge = null, effortScale = "hundred", drinkTimes = mapOf("2027-01-15" to now - 600))
        assertEquals(now - 600, args.getJSONObject("drinkTimes").getLong("2027-01-15"))
        val sessions = args.getJSONArray("workouts")
        assertEquals(1, sessions.length())
        assertEquals(40.0, sessions.getJSONObject(0).getDouble("effort"), 0.0)
        assertEquals(440.0, args.getJSONArray("nights").getJSONObject(0).getDouble("asleep"), 0.0)
        val moment = args.getJSONArray("moments").getJSONObject(0)
        assertEquals(121, moment.getInt("pulse"))
        assertFalse(moment.has("note"))
        assertEquals(60.0, args.getDouble("charge"), 0.0)
        assertFalse(args.has("ownCharge"))
        assertEquals("${now - 7_200}|Running", CoreTimeline.workoutId(workout(now - 7_200)))
    }

    @Test fun aListsDashesReadAsBullets() {
        assertEquals("Today:\n• Sleep\n• 5 - 6 km", bulleted("Today:\n- Sleep\n  * 5 - 6 km"))
    }

    @Test fun aNightWithoutStagesIsItsLengthLessTheTimeAwake() {
        fun night(minutes: Map<String, Double>?) = CoreRead.Night(0L, 28_800L, null, null, null, false, emptyList(), minutes)
        assertEquals(440.0, TodayTimeline.asleep(night(mapOf("deep" to 90.0, "rem" to 100.0, "light" to 250.0, "wake" to 20.0))), 0.001)
        assertEquals(460.0, TodayTimeline.asleep(night(mapOf("wake" to 20.0))), 0.001)
        assertEquals(480.0, TodayTimeline.asleep(night(null)), 0.001)
    }

    @Test fun writesHoursAndMinutes() {
        assertEquals("7:26", TodayTimeline.hoursMinutes(446.0))
        assertEquals("0:05", TodayTimeline.hoursMinutes(4.6))
    }
}
