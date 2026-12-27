package com.noop.ui.forge

import com.noop.R
import com.noop.ui.StepsCalibrationFormat
import org.junit.Assert.assertEquals
import org.junit.Test

class ForgeSettingsStrapTest {
    @Test
    fun theConfidenceWordsFollowTheClassicThirds() {
        val words = mapOf(R.string.fsp2_confidence_low to "Low", R.string.fsp2_confidence_medium to "Medium",
                          R.string.fsp2_confidence_high to "High")
        for (c in listOf(0.0, 0.2, 0.33, 0.34, 0.5, 0.66, 0.67, 0.9, 1.0)) {
            assertEquals("confidence=$c", StepsCalibrationFormat.confidenceLabel(c), words.getValue(strapConfidenceRes(c)))
        }
    }
}
