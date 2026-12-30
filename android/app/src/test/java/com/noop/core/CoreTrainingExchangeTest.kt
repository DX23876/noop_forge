package com.noop.core

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class CoreTrainingExchangeTest {
    /** What the core leaves out (no note, no progression, routines present) reads as null, never as the word "null". */
    @Test fun aSheetKeepsMissingWordsMissing() {
        val sheet = CoreTrainingExchange.sheet(JSONObject("""{"title":"Training plan","generated":"g","weekTitle":"w",
            "days":[{"name":"Monday","routines":"Push"}],"empty":null,"footer":"f",
            "routines":[{"id":"1","title":"Push","count":"1 exercises","exercises":[{"name":"Press","sets":"3 work sets","rest":"Rest 90 s","note":null}]}]}"""))!!
        assertEquals(listOf("Monday" to "Push"), sheet.days)
        assertNull(sheet.empty)
        val exercise = sheet.routines.single().exercises.single()
        assertEquals("3 work sets", exercise.sets)
        assertNull(exercise.note)
        assertNull(exercise.progression)
    }
}
