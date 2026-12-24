package com.noop.protocol

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Event 63 on a WHOOP 4.0, the battery-gauge record. Twin of Swift ExtendedBatteryEventTests (same frames). */
class ExtendedBatteryEventTest {
    private val discharging = "aa2c005230013f0080e14e6800001c00016aff6bffec0e0c0128000f05c60321120200000101001a000000005a8331b5"
    private val charging = "aa2c005230013f0080e14e6800001c00011450324b35110c0128000f05c60321120200000101001a0000000062731df5"
    private val declares27 = "aa2c005230013f0080e14e6800001b00016aff6bffec0e0c0128000f05c60321120200000101001a00000000622a1300"
    private val event319 = "aa2c005230013f0180e14e6800001c00016aff6bffec0e0c0128000f05c60321120200000101001a000000004594c135"
    private val shortBody = "aa2400fa30013f0080e14e6800001c00016aff6bffec0e0c0128000f05c6032112020000a27b66f0"
    private val noVoltage = "aa2c005230013f0080e14e6800001c00010000000000000c0128000f05c60321120200000101001a00000000f7405756"
    private val failed98 = "aa2400fa24c6620d000165006bff820f0c0128000f05e90321120200010100001a0000005b884b59"
    private val real98 = "aa2400fa24c6620d010165006bff820f0c0128000f05e90321120200010100001a0000004675fe58"
    private val keys = listOf("gauge_current_raw", "gauge_avg_current_raw", "gauge_mV", "gauge_temp_c_x10", 
        "gauge_throughput_count", "gauge_charge_mah_x10", "gauge_capacity_permille")

    private fun parsed(hex: String): Map<String, Any?> {
        val bytes = ByteArray(hex.length / 2) {
            ((hex[it * 2].digitToInt(16) shl 4) or hex[it * 2 + 1].digitToInt(16)).toByte()
        }
        val frame = Framing.parseFrame(bytes, DeviceFamily.WHOOP4)
        assertTrue(frame.ok)
        return frame.parsed
    }

    private fun values(hex: String) = parsed(hex).let { p -> keys.map { p[it] } }

    @Test
    fun recordsDecode() {
        assertEquals(listOf(-150, -149, 3820, 268, 40, 1295, 966), values(discharging))
        assertEquals(listOf(20500, 19250, 4405, 268, 40, 1295, 966), values(charging))
    }

    @Test
    fun noBatterySample() {
        for (key in listOf("battery_mV", "battery_pct")) assertNull(key, parsed(charging)[key])
    }

    @Test
    fun otherFramesDecodeNoField() {
        for (hex in listOf(declares27, event319, shortBody, noVoltage, failed98)) {
            assertEquals(hex, keys.map { null }, values(hex))
        }
    }

    @Test
    fun command98CarriesTheSameRecord() {
        assertEquals(listOf(101, -149, 3970, 268, 40, 1295, 1001), values(real98))
    }
}
