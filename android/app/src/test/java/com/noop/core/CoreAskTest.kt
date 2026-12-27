package com.noop.core

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** What an answer of the core is read as ([CoreAnswer]) and how arguments are put together. */
class CoreAskTest {
    @Test fun anAnswerARefusalAndAFailureAreThreeThings() {
        val told = CoreAnswer.parse("""{"days":3}""")
        assertTrue(told.ok); assertNull(told.refusal); assertEquals(3, told.json?.getInt("days"))
        val refused = CoreAnswer.parse("""{"error":"refused","refusal":"outside","refusalText":"Stay within the workout."}""")
        assertFalse(refused.ok); assertFalse(refused.failed)
        assertEquals("outside", refused.refusal); assertEquals("Stay within the workout.", refused.refusalText)
        assertTrue(CoreAnswer.parse("""{"error":"read"}""").failed)
        // A refusal that comes with content is content: the page reads it from there.
        assertTrue(CoreAnswer.parse("""{"refusal":"noPower","text":"No power."}""").ok)
    }

    @Test fun aListIsRowsAndNothingIsNothing() {
        assertEquals(2, CoreAnswer.parse("""[{"id":"a"},{"id":"b"}]""").rows?.length())
        for (nothing in listOf(null, "", "null")) {
            val answer = CoreAnswer.parse(nothing)
            assertFalse(answer.ok); assertFalse(answer.failed); assertNull(answer.refusal)
        }
    }

    @Test fun whatIsMissingIsLeftOutAndNullTakesAway() {
        val args = CoreAsk.args("id" to null, "name" to "Home", "hot" to JSONObject.NULL, "days" to listOf(1, 3), "weights" to mapOf("a" to 40.0))
        assertFalse(args.has("id")); assertTrue(args.isNull("hot"))
        assertEquals("Home", args.getString("name")); assertEquals(3, args.getJSONArray("days").getInt(1)); assertEquals(40.0, args.getJSONObject("weights").getDouble("a"), 0.0)
    }
}
