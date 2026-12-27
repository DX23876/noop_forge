package com.noop.ingest

import com.noop.core.CoreFoodAhead
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.time.ZoneOffset

/** A supplement in Health Connect: the label's amounts under the intake's own id, and nothing for fish oil alone. */
class FoodHealthConnectSupplementTest {
    @Test fun aSupplementCarriesItsLabelAndItsId() {
        val record = FoodHealthConnect.supplementRecord(
            CoreFoodAhead.Intake("abc", "D3 + Zinc", 1_798_369_200, mapOf("vitamin_d_ug" to 25.0, "zinc_mg" to 10.0)), ZoneOffset.UTC)!!
        assertEquals("noop-supplement-abc", record.metadata.clientRecordId)
        assertEquals("D3 + Zinc", record.name)
        assertEquals(0.000025, record.vitaminD!!.inGrams, 1e-12)
        assertEquals(0.01, record.zinc!!.inGrams, 1e-12)
        assertNull(record.energy)
    }

    @Test fun fishOilAloneHasNoFieldThere() {
        assertNull(FoodHealthConnect.supplementRecord(CoreFoodAhead.Intake("x", "Omega 3", 1_798_369_200, mapOf("epa_g" to 0.5)), ZoneOffset.UTC))
    }
}
