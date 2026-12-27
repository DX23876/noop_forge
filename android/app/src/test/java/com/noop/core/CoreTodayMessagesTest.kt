package com.noop.core

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** `messages.today` answers in the shape the core's `TodayMessages.Card` encodes; its rules are pinned there. */
class CoreTodayMessagesTest {
    private val words = """{"warning":"Warning","done":"Done","next":"Next","open":"Open","undo":"Undo","lessOften":"Less often","turnOff":"Turn this kind off","moved":"In your inbox"}"""

    @Test fun aCardIsReadAndGoesBackAsItCame() {
        val card = """{"id":"advice:2026-12-26","kind":"advice.recovery","title":"Take it easy","body":"Your body is still recovering.","speaker":"charge","warning":false,"page":"advice","time":"8:04","more":"2 more","position":"Message 1 of 3","letter":false,"opens":true,"stands":["advice"]}"""
        val r = CoreTodayMessages.settled(JSONObject("""{"inbox":"i","state":"s","cards":[$card],"words":$words}"""))!!
        assertEquals("i" to "s", r.inbox to r.state)
        val c = r.cards.single()
        assertEquals("charge", c.speaker)
        assertEquals("2 more", c.more)
        assertNull(c.action)
        assertNull(c.picture)
        assertEquals("advice", JSONObject(c.raw).getJSONArray("stands").getString(0))
        assertEquals("In your inbox", r.words.moved)
    }

    @Test fun aBrokenAnswerHasNoCards() {
        assertNull(CoreTodayMessages.settled(JSONObject("""{"error":"found"}""")))
    }
}
