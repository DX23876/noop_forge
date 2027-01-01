package com.noop.ingest

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Test

/** The key of a marker typed in by hand, which must be the one the core gives it in a file. The file itself is read by the core. */
class LabMarkerCsvImportTest {

    @Test fun customMarkerKeyCanonicalizesNfcAndNfdBeforeSlugging() {
        val expected = byteArrayOf(
            0x63, 0x75, 0x73, 0x74, 0x6f, 0x6d, 0x5f, 0x63, 0x61, 0x66,
            0xc3.toByte(), 0xa9.toByte(), 0x5f, 0x6d, 0x61, 0x72, 0x6b, 0x65, 0x72,
        )
        assertArrayEquals(expected, LabMarkerCsvImport.customKey("Caf\u00e9 Marker").toByteArray())
        assertArrayEquals(expected, LabMarkerCsvImport.customKey("Cafe\u0301 Marker").toByteArray())
        assertEquals("custom_apo_b", LabMarkerCsvImport.customKey("Apo B"))
    }

    @Test fun customKeyMirrorsManualEditorSlug() {
        assertEquals("custom_magnesium", LabMarkerCsvImport.customKey("Magnesium"))
        assertEquals("custom_apo_b", LabMarkerCsvImport.customKey("Apo B"))
        assertEquals("", LabMarkerCsvImport.customKey("  ???  "))
    }

    /**
     * Expected literals are the verbatim stdout of Swift `LabMarkerCsvImport.customKey` compiled
     * standalone over [names] (the Swift suite pins the same list). The Unicode numeric cases
     * guard the Android/Swift category boundary from #2351.
     */
    @Test fun customKeyIsPinned() {
        val names = listOf(
            "LYMPH", "LYMPH %", "LYMPH%", "Lymph (%)", "BASO", "BASO %", "% Neutrophils", "NEUT  %", "a%%b", "%", "Apo B", "Magnesium", "  ???  ", "A - B", "Vitamin D (25-OH)", "Caf\u00e9 Marker", "Cafe\u0301 Marker", "MCHC g/dL", "HbA1c (IFCC)", "eGFR mL/min/1.73m²", "Factor Ⅻ", "Vitamin B₁₂", "①%", "½ dose", "³", "2", "𐄇",
        )
        val expected = listOf(
            "custom_lymph", "custom_lymph_pct", "custom_lymph_pct", "custom_lymph_pct", "custom_baso", "custom_baso_pct", "custom_pct_neutrophils", "custom_neut_pct", "custom_a_pctpct_b", "custom_pct", "custom_apo_b", "custom_magnesium", "", "custom_a__b", "custom_vitamin_d_25_oh", "custom_café_marker", "custom_café_marker", "custom_mchc_g_dl", "custom_hba1c_ifcc", "custom_egfr_ml_min_1_73m²", "custom_factor_ⅻ", "custom_vitamin_b₁₂", "custom_①_pct", "custom_½_dose", "custom_³", "custom_2", "custom_𐄇",
        )
        assertEquals(expected, names.map { LabMarkerCsvImport.customKey(it) })
    }
}
