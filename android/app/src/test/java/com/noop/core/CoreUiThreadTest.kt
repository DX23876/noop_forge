package com.noop.core

import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

/** What keeps the core away from Android's UI thread (issue #215). */
class CoreUiThreadTest {
    @After fun clean() = CoreUiThreadCalls.clearForTest()

    /** libdispatch binds the main actor to the thread that loads it, so that thread may not be the caller's. */
    @Test fun theCoreLoadsOnItsOwnThread() {
        var loadedOn: Thread? = null
        var installed = false
        val answer = CoreMainThread.start(load = { loadedOn = Thread.currentThread(); false }, install = { installed = true; 0 })
        assertFalse("a build without the core says so", answer)
        assertEquals(CoreMainThread.NAME, loadedOn?.name)
        assertTrue(loadedOn !== Thread.currentThread())
        assertFalse("nothing to hook up without the core", installed)
    }

    @Test fun aTextIsAskedOnceAndForgottenWithTheLanguage() {
        val cache = StudioTextCache()
        var asked = 0
        assertEquals("one", cache.get("a") { asked++; "one" })
        assertEquals("one", cache.get("a") { asked++; "two" })
        assertEquals(1, asked)
        cache.clear()
        assertEquals("two", cache.get("a") { asked++; "two" })
        assertNull("no answer is not kept", cache.get("b") { null })
        assertEquals("later", cache.get("b") { "later" })
    }

    @Test fun aTextAskedBeforeALanguageChangeIsNotKept() {
        val cache = StudioTextCache()
        assertEquals("old words", cache.get("a") { cache.clear(); "old words" })
        assertEquals("new words", cache.get("a") { "new words" })
    }

    @Test fun theTextsReadLongestAgoLeaveFirst() {
        val cache = StudioTextCache(limit = 2)
        cache.get("a") { "a" }; cache.get("b") { "b" }
        cache.get("a") { "never asked" }
        cache.get("c") { "c" }
        assertEquals("a", cache.get("a") { "asked again" })
        assertEquals("asked again", cache.get("b") { "asked again" })
    }

    /** A background thread that waits for the core holds up no page that has its words already. */
    @Test fun oneSlowTextHoldsUpNoOther() {
        val cache = StudioTextCache()
        cache.get("known") { "known" }
        val asking = CountDownLatch(1); val release = CountDownLatch(1); val read = CountDownLatch(1)
        thread(isDaemon = true) { cache.get("slow") { asking.countDown(); release.await(10, TimeUnit.SECONDS); "slow" } }
        assertTrue(asking.await(10, TimeUnit.SECONDS))
        thread(isDaemon = true) { cache.get("known") { "never asked" }; read.countDown() }
        try { assertTrue("the known text waited", read.await(5, TimeUnit.SECONDS)) } finally { release.countDown() }
    }

    @Test fun aLongCallOnTheUiThreadNamesItselfOncePerNewLongest() {
        assertNull(CoreUiThreadCalls.line("day.page", CoreUiThreadCalls.LONG_MS - 1))
        assertEquals("core call on the UI thread: day.page took 900 ms", CoreUiThreadCalls.line("day.page", 900))
        assertNull("no longer than one already told", CoreUiThreadCalls.line("day.page", 900))
        assertEquals("core call on the UI thread: day.page took 5001 ms", CoreUiThreadCalls.line("day.page", 5001))
    }
}
