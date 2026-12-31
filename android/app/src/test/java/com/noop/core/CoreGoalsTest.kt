package com.noop.core

import org.junit.Assert.*
import org.junit.Test

/** The goals answer Swift emits (`CoreGoalsTests`): Kotlin must read the goal, its pace and what counted unchanged. */
class CoreGoalsTest {
    @Test fun theSwiftGoalSnapshotKeepsItsPaceAndContributions() {
        val json = javaClass.getResource("/goals/snapshot.json")!!.readText()
        val output = CoreGoals.parse(json)!!
        val goal = output.period.single()
        assertEquals("workouts", goal.metric)
        assertEquals(listOf("training"), goal.contexts)
        val motivation = output.motivation!!
        assertTrue(motivation.badges.isNotEmpty())
        assertTrue(motivation.badges.all { it.title.isNotEmpty() && it.familyTitle.isNotEmpty() })
        assertTrue(output.motivationEnabled)
        assertEquals("week", goal.period)
        assertEquals("active", goal.status)
        assertEquals(3.0, goal.target, 0.0)
        assertEquals(1.0, goal.current, 0.0)
        assertEquals(7, goal.periodDays.size)
        assertEquals(goal.periodDays.size, goal.dayValues.size)
        assertEquals(1, goal.counted.size)
        assertEquals("Running", goal.counted.single().title)
        // The week's columns stack a session by its own length and colour it by its kind.
        assertEquals("cardio", goal.counted.single().kind)
        assertEquals(60.0, goal.counted.single().minutes!!, 0.0)
        assertNotNull(goal.counted.single().startTs)
        assertEquals(goal.periodDays.size, goal.dayReadings.size)
        assertNotNull(goal.paceFraction)
        // Today's goals card draws the goal from here: a track of pieces with both ends named.
        val shape = goal.shape!!
        assertEquals("track", shape.kind)
        assertEquals("0", shape.start)
        assertNotNull(shape.end)
        assertNotNull(shape.figure)
        assertEquals(goal.fraction, shape.fraction!!, 1e-9)
        assertTrue(output.longTerm.isEmpty())
        assertTrue(output.periodLimit > 0)
        assertEquals(listOf("steps", "activeCalories", "sleep"), output.daily.map { it.slot })
        assertTrue(output.daily.all { it.value == null && it.values.isNotEmpty() })
        assertEquals(1, output.spotlight.weekTotal)
    }

    @Test fun theTodayLineIsOptionalAndKeepsTheCoreWording() {
        val sample = org.json.JSONObject(javaClass.getResource("/goals/snapshot.json")!!.readText())
        assertEquals(sample.getString("todayLine"), CoreGoals.parse(sample.toString())!!.todayLine)
        sample.remove("todayLine")
        assertNull(CoreGoals.parse(sample.toString())!!.todayLine)
    }

    @Test fun anErrorAnswerReadsAsNoSnapshot() {
        assertNull(CoreGoals.parse("""{"error":"goalState"}"""))
        assertNull(CoreGoals.parse("null"))
    }

    @Test fun theGoalLinesKeepTheCoreWording() {
        val lines = CoreGoals.parseLines("""{"workout":["Counts toward Runs: 3/4"],"night":[]}""")!!
        assertEquals(listOf("Counts toward Runs: 3/4"), lines.workout)
        assertEquals(emptyList<String>(), lines.night)
        assertEquals(null, CoreGoals.parseLines("""{"error":"goalState"}"""))
        val preview = CoreGoals.parseLines(
            """{"workout":[],"night":[],"preview":[{"text":"This session reaches Workouts: 4/4","reaches":true}]}""")!!
        assertEquals(listOf(CoreGoals.Preview("This session reaches Workouts: 4/4", true)), preview.preview)
    }

    @Test fun theGoalNoticesKeepTheirMessagesAndState() {
        val notices = CoreGoals.parseNotices(
            """{"messages":[{"id":"goal-event-2026-10-28-0","title":"⭐ Daily steps reached","body":"","evening":false}],"state":"{\"day\":\"2026-10-28\"}"}""")!!
        assertEquals(listOf("goal-event-2026-10-28-0"), notices.messages.map { it.id })
        assertEquals("""{"day":"2026-10-28"}""", notices.state)
        assertEquals(null, CoreGoals.parseNotices("""{"error":"goalState"}"""))
    }

    @Test fun theSetupKeepsWhatOneTapAddsAndTheLimit() {
        val setup = CoreGoals.parseSetup(
            """{"metrics":[],"openCount":1,"periodLimit":6,"limitLine":"Full","suggestions":[{"period":"week","metric":"workouts","target":3,
                "title":"Workouts","line":"3 workouts · usually 3","goalTitle":"3 workouts","exists":false,"warns":false}],
                "packs":[{"id":"run","period":"week","title":"Build running","icon":"figure.run","goals":[{"metric":"distance","target":20,
                "sports":["Running"],"title":"20 km","exists":true}]}]}""")!!
        assertEquals("3 workouts · usually 3", setup.suggestions.single().line)
        assertNull(setup.suggestions.single().threshold)
        assertEquals("Full", setup.limitLine)
        assertEquals(listOf("Running"), setup.packs.single().goals.single().sports)
        assertTrue(setup.packs.single().goals.single().exists)
    }

    @Test fun theAmountPageKeepsTheWeeksAndTheLevels() {
        val read = CoreGoals.parseAmount(
            """{"history":[90,120.5],"usual":105,"easy":90,"recommended":120,"ambitious":150,"sports":[{"id":"Running","title":"Laufen"}]}""")!!
        assertEquals(listOf(90.0, 120.5), read.history)
        assertEquals(120.0, read.recommended!!, 0.0)
        assertEquals(listOf("Running" to "Laufen"), read.sports)
        assertNull(read.guideline)
        assertNull(CoreGoals.parseAmount("""{"history":[],"sports":[]}""")!!.easy)
        assertNull(CoreGoals.parseAmount("null"))
    }

    @Test fun aTypedTargetTakesCommaAndPointAndRefusesTheRest() {
        assertEquals(137.0, com.noop.ui.forge.typedAmount("137", false)!!, 0.0)
        assertEquals(42.3, com.noop.ui.forge.typedAmount("42,25", true)!!, 1e-9)
        for (text in listOf("1.500", "1,500", "1'500")) assertEquals(1500.0, com.noop.ui.forge.typedAmount(text, false)!!, 0.0)
        assertEquals(5.3, com.noop.ui.typedNumber(" 5,3 ")!!, 1e-9)
        assertEquals(150.0, com.noop.ui.forge.typedAmount("١٥٠", false)!!, 0.0)
        for (text in listOf("", "0", "-3", "abc", "1.2.3")) assertNull(com.noop.ui.forge.typedAmount(text, true))
    }

    @Test fun minusAndPlusLandOnRoundSteps() {
        assertEquals(150.0, com.noop.ui.forge.nextStep(137.0, 15.0, true), 1e-9)
        assertEquals(135.0, com.noop.ui.forge.nextStep(137.0, 15.0, false), 1e-9)
        assertEquals(165.0, com.noop.ui.forge.nextStep(150.0, 15.0, true), 1e-9)
        assertEquals(135.0, com.noop.ui.forge.nextStep(150.0, 15.0, false), 1e-9)
    }

    @Test fun thePagesQuestionsKeepTheirKindAndWords() {
        val sample = org.json.JSONObject(javaClass.getResource("/goals/snapshot.json")!!.readText())
        sample.put("crowded", true).put("offers", org.json.JSONArray("""[{"kind":"link","goalId":"A","text":"Add one?"}]"""))
        val output = CoreGoals.parse(sample.toString())!!
        assertEquals(listOf(CoreGoals.Offer("link", "A", "Add one?")), output.offers)
        assertTrue(output.crowded)
    }

    @Test fun theBoardAroundTheGoalsIsRead() {
        val board = CoreGoals.parse(javaClass.getResource("/goals/snapshot.json")!!.readText())!!.board!!
        assertTrue(board.reviews.all { it.period == "week" || it.period == "month" })
        val form = CoreGoalActions.Form("steps", "Walk", 9_000, 7.5, 500, "", true, 20, false, listOf(2), emptyList(), "ongoing", null,
                                        true, false, "", true)
        assertTrue(form.canSave)
        assertFalse(form.copy(weekdays = emptyList()).canSave)
        assertFalse(org.json.JSONObject(form.json()).has("endsOn"))
    }
}
