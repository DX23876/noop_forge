package com.noop.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

/**
 * The `settings.json` half of #1000 ("restore doesn't bring back settings/weight/height"): the pure
 * whitelist/JSON codec, plus the REAL ZIP container round trip through the same
 * [DataBackup.writeBackupZip] / [DataBackup.stageBackupSqlite] pair the live export/import uses.
 * Plain JVM (real org.json + java.util.zip, no Robolectric); the SharedPreferences apply/snapshot
 * bridge needs a Context and is covered by the shared restore path at the platform level.
 *
 * Twin of the Apple `BackupSettingsTests` in Packages/WhoopStore — the canonical keys and kinds
 * asserted here are the cross-platform contract, so a drift on either side fails one of the twins.
 */
class BackupSettingsCodecTest {

    @get:Rule val tmp = TemporaryFolder()

    // ── Codec: encode/decode round trip ──────────────────────────────────────────

    @Test fun encodeDecodeRoundTripsEveryWhitelistedKey() {
        val values = mapOf(
            "profile.age" to 34,
            "profile.sex" to "female",
            "profile.weightKg" to 62.5,
            "profile.heightCm" to 168.0,
            "profile.waistCm" to 71.0,
            "profile.hrMax" to 191,
            "profile.hrZoneThresholds" to "95,118,142,168,184",
            "units.system" to "imperial",
            "units.distance" to "metric",
            "units.temperature" to "celsius",
            "effort.scale" to "whoop",
            "dayCycle.mode" to "sleep_onset",
            "sleep.stagerMethod" to "v2",
            "sleep.stagingRecipe" to "trained",
            // #today-hosted-cards: the one layout pref carried, a JSON [String] stored under the String kind.
            "today.hostedCards" to "[\"sleep.sleepMarks\"]",
            // #1361: custom journal behaviours, a newline-joined name list — the embedded newline must
            // survive the JSON round-trip (and stay byte-identical to the Apple value).
            "journal.customBehaviors" to "Cold plunge\nMagnesium",
        )
        val json = requireNotNull(BackupSettingsCodec.encode(values))
        val back = BackupSettingsCodec.decode(json)

        assertEquals(34, back["profile.age"])
        assertEquals("female", back["profile.sex"])
        assertEquals(62.5, back["profile.weightKg"])
        assertEquals(168.0, back["profile.heightCm"])
        assertEquals(71.0, back["profile.waistCm"])
        assertEquals(191, back["profile.hrMax"])
        assertEquals("95,118,142,168,184", back["profile.hrZoneThresholds"])
        assertEquals("imperial", back["units.system"])
        assertEquals("metric", back["units.distance"])
        assertEquals("celsius", back["units.temperature"])
        assertEquals("whoop", back["effort.scale"])
        assertEquals("sleep_onset", back["dayCycle.mode"])
        assertEquals("v2", back["sleep.stagerMethod"])
        assertEquals("trained", back["sleep.stagingRecipe"])
        assertEquals("[\"sleep.sleepMarks\"]", back["today.hostedCards"])
        assertEquals("Cold plunge\nMagnesium", back["journal.customBehaviors"])
        assertEquals(values.size, back.size)
    }

    @Test fun crossPlatformShapedJsonDecodes() {
        // What the Apple exporter writes (JSONSerialization, sorted keys, integral doubles possible).
        val appleJson = """{"profile.age":34.0,"profile.hrMax":191,"profile.sex":"male","profile.weightKg":80,"units.system":"metric"}"""
        val back = BackupSettingsCodec.decode(appleJson)
        assertEquals("Integral JSON numbers must land as Int for int-kind keys", 34, back["profile.age"])
        assertEquals(191, back["profile.hrMax"])
        assertEquals("A bare JSON int must land as Double for double-kind keys", 80.0, back["profile.weightKg"])
        assertEquals("male", back["profile.sex"])
        assertEquals("metric", back["units.system"])
    }

    // ── Codec: whitelist + type enforcement ──────────────────────────────────────

    @Test fun nonWhitelistedKeysAreDroppedOnEncodeAndDecode() {
        val json = requireNotNull(
            BackupSettingsCodec.encode(
                mapOf(
                    "profile.age" to 30,
                    "device.peripheralId" to "AA:BB:CC:DD:EE:FF",
                    "sync.cursor" to 12345,
                ),
            ),
        )
        assertFalse(json.contains("peripheralId"))
        assertFalse(json.contains("cursor"))

        val back = BackupSettingsCodec.decode("""{"profile.age": 28, "injected.key": "evil"}""")
        assertNull(back["injected.key"])
        assertEquals(28, back["profile.age"])
    }

    /** The energy plan's settings, the diet plan and the Food page's goal cross a backup (2026-11-28). */
    @Test fun energyAndFoodSettingsRideTheWhitelist() {
        val json = requireNotNull(BackupSettingsCodec.encode(mapOf(
            "energy.bmrFormulaLog" to "[{\"day\":\"2026-11-01\",\"formula\":\"measured\"}]",
            "energy.scaleCorrection" to "{\"status\":\"active\"}",
            "food.plan" to "{\"form\":\"mediterranean\"}",
            "food.goal.kcal" to 2300.0,
            "food.goal.nutrients" to "salt_g:max:3.0",
            "food.charts" to "salt_g|weight|90",
            "training.weightUnit" to "pounds",
        )))
        val back = BackupSettingsCodec.decode(json)
        assertEquals("{\"form\":\"mediterranean\"}", back["food.plan"])
        assertEquals(2300.0, back["food.goal.kcal"])
        assertEquals("salt_g:max:3.0", back["food.goal.nutrients"])
        assertEquals("salt_g|weight|90", back["food.charts"])
        assertEquals("pounds", back["training.weightUnit"])
        assertEquals("{\"status\":\"active\"}", back["energy.scaleCorrection"])
        assertNull(BackupSettingsCodec.decode("""{"food.goal.kcal": "lots"}""")["food.goal.kcal"])
    }

    /** How the wearer arranged the app crosses a backup under the iPhone's keys and kinds. */
    @Test fun theArrangementCrossesABackup() {
        val json = requireNotNull(BackupSettingsCodec.encode(mapOf(
            "today.header" to "sentence", "today.scoreOrder" to "effort,charge,rest", "tabs.choice" to "coach", "haptics.level" to "subtle",
            "today.showsTimeline" to false, "today.tilesBelowTimeline" to true,
            "today.widgets" to """[{"id":"a","kind":"goals"}]""",
        )))
        val back = BackupSettingsCodec.decode(json)
        assertEquals("sentence", back["today.header"])
        assertEquals("coach", back["tabs.choice"])
        assertEquals("effort,charge,rest", back["today.scoreOrder"])
        assertEquals("subtle", back["haptics.level"])
        assertEquals(false, back["today.showsTimeline"])
        assertEquals(true, back["today.tilesBelowTimeline"])
        assertEquals("""[{"id":"a","kind":"goals"}]""", back["today.widgets"])
        assertTrue(BackupSettingsBridge.PLAIN_STRING_KEYS.containsAll(listOf("today.header", "today.scoreOrder", "tabs.choice", "haptics.level")))
    }

    /** What was turned on under Extras crosses a backup; the lock of those pages never does. */
    @Test fun extrasCrossABackupAndTheirLockDoesNot() {
        val json = requireNotNull(BackupSettingsCodec.encode(mapOf(
            "extras.sober" to true, "extras.medication" to false, "extras.figure" to true, "lock.sober" to false)))
        val back = BackupSettingsCodec.decode(json)
        assertEquals(true, back["extras.sober"])
        assertEquals(false, back["extras.medication"])
        assertEquals(true, back["extras.figure"])
        assertTrue(BackupSettingsCodec.WHITELIST.keys.none { it.startsWith("lock.") })
        assertEquals("extras.sober", BackupSettingsBridge.BOOL_KEYS["extras.sober"])
    }

    /**
     * Tester report 2026-12-15: an activity the Mac detected was never detected on the phone the backup was restored
     * onto. Detection is the shared core on every platform but runs only while its switch is on, and the switch was
     * per install, off by default and not in the backup. It now crosses as a JSON boolean, with the walk switch and
     * the level; the notification switch stays per device.
     */
    @Test fun activityDetectionSettingsCrossABackup() {
        val json = requireNotNull(BackupSettingsCodec.encode(mapOf(
            "activity.detect" to true,
            "activity.walks" to false,
            "activity.level" to "onlyClear",
            "noop.activityDetection.notifications" to false,
        )))
        assertTrue(json, json.contains("\"activity.detect\":true"))
        assertFalse(json.contains("notifications"))
        val back = BackupSettingsCodec.decode(json)
        assertEquals(true, back["activity.detect"])
        assertEquals(false, back["activity.walks"])
        assertEquals("onlyClear", back["activity.level"])

        // What the Apple exporter writes decodes the same; a number or a string never passes as a switch.
        val apple = BackupSettingsCodec.decode("""{"activity.detect":true,"activity.level":"balanced"}""")
        assertEquals(true, apple["activity.detect"])
        assertEquals("balanced", apple["activity.level"])
        val crafted = BackupSettingsCodec.decode("""{"activity.detect": 1, "activity.walks": "true"}""")
        assertNull(crafted["activity.detect"])
        assertNull(crafted["activity.walks"])
        assertTrue(BackupSettingsBridge.ACTIVITY_LEVELS.containsAll(listOf("more", "balanced", "onlyClear")))
    }

    @Test fun wrongTypedValuesAreDroppedNotCoerced() {
        val back = BackupSettingsCodec.decode(
            """{"profile.age": true, "profile.sex": 5, "profile.weightKg": "heavy", "profile.hrMax": 185}""",
        )
        assertNull("JSON true must never become age 1", back["profile.age"])
        assertNull(back["profile.sex"])
        assertNull(back["profile.weightKg"])
        assertEquals("Valid siblings still decode", 185, back["profile.hrMax"])
    }

    @Test fun garbageDecodesToEmptyAndEmptyEncodesToNull() {
        assertTrue(BackupSettingsCodec.decode("not json at all").isEmpty())
        assertTrue(BackupSettingsCodec.decode("[1,2,3]").isEmpty())
        assertNull(BackupSettingsCodec.encode(emptyMap()))
        assertNull(BackupSettingsCodec.encode(mapOf("unrelated.key" to 1)))
    }

    // ── Container: settings entry round-trips through the real ZIP layer ─────────

    /** The 16-byte SQLite magic, so the staged file passes the importer's header validation. */
    private val sqliteMagic = byteArrayOf(
        0x53, 0x51, 0x4C, 0x69, 0x74, 0x65, 0x20, 0x66,
        0x6F, 0x72, 0x6D, 0x61, 0x74, 0x20, 0x33, 0x00,
    )

    private fun fakeSqlite(payload: String): File {
        val f = tmp.newFile()
        f.outputStream().use { it.write(sqliteMagic); it.write(payload.toByteArray()) }
        return f
    }




}
