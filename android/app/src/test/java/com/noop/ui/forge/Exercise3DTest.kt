package com.noop.ui.forge

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/** The turnable figure on Android stands on the iPhone's own files, and its page reaches nothing else. */
class Exercise3DTest {
    private val folder: File = generateSequence(File(System.getProperty("user.dir") ?: ".").canonicalFile) { it.parentFile }
        .map { File(it, "Exercise3D") }.first { it.isDirectory }

    @Test fun everyListedMovementIsThere() {
        val index = JSONObject(File(folder, "index.json").readText())
        val names = index.keys().asSequence().map { index.getString(it) }.toList()
        assertTrue(names.isNotEmpty())
        val places = JSONObject(File(folder, "moves.json").readText())
        val size = File(folder, "moves.bin").length()
        names.forEach { assertTrue(it, places.getJSONArray(it).let { p -> p.getLong(0) + p.getLong(1) } <= size) }
    }

    @Test fun onlyThePagesOwnFilesAreAnswered() {
        assertEquals("Exercise3D/index.html", exercise3DAsset("https://forge3d.invalid/index.html"))
        assertEquals("Exercise3D/moves.bin", exercise3DAsset("https://forge3d.invalid/moves.bin"))
        assertEquals("Exercise3D/figure.bin.gzip", exercise3DAsset("https://forge3d.invalid/figure.bin.gz"))
        listOf("https://forge3d.invalid/", "https://example.com/index.html", "https://forge3d.invalid/../core.json",
               "https://forge3d.invalid/%2e%2e/core.json", "http://forge3d.invalid/index.html", "file:///android_asset/index.html")
            .forEach { assertNull(it, exercise3DAsset(it)) }
    }

    /** The page speaks to both phones and may load from its own folder alone. */
    @Test fun thePageKnowsBothPhones() {
        val app = File(folder, "app.js").readText()
        assertTrue("messageHandlers?.forge3d" in app && "forge3dAndroid" in app)
        val policy = File(folder, "index.html").readText().substringAfter("Content-Security-Policy").substringBefore(">")
        assertTrue(policy, "default-src 'none'" in policy && "script-src forge3d: 'self'" in policy && "connect-src forge3d: 'self'" in policy)
    }
}
