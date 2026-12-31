package com.noop.ui.forge

import com.noop.ui.UnitSystem
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The scale of a drawing: always a round length, never longer than the room there is. */
class ScaleLengthTest {
    private fun metric(meters: Double) = ScaleLength.fitting(meters, UnitSystem.METRIC)
    private fun imperial(meters: Double) = ScaleLength.fitting(meters, UnitSystem.IMPERIAL)

    @Test fun `metres and kilometres are round`() {
        assertEquals(50.0, metric(99.0)!!.meters, 1e-6)
        assertEquals(100.0, metric(100.0)!!.meters, 1e-6)
        assertEquals(500.0, metric(999.0)!!.meters, 1e-6)
        assertEquals(1_000.0, metric(1_000.0)!!.meters, 1e-6)
        assertEquals(20_000.0, metric(49_000.0)!!.meters, 1e-6)
        assertEquals("200 m", metric(430.0)!!.text(UnitSystem.METRIC))
        assertEquals("2 km", metric(3_000.0)!!.text(UnitSystem.METRIC))
    }

    @Test fun `yards and miles are round in their own unit`() {
        assertEquals("100 yd", imperial(150.0)!!.text(UnitSystem.IMPERIAL))
        assertEquals(1_609.344, imperial(1_609.344)!!.meters, 1e-6)
        assertEquals("1 mi", imperial(2_500.0)!!.text(UnitSystem.IMPERIAL))
        assertEquals(160.9344, imperial(160.9344)!!.meters, 1e-6)
    }

    @Test fun `it is never longer than the room and too little room has none`() {
        var room = 5.0
        while (room < 200_000) {
            for (scale in listOfNotNull(metric(room), imperial(room))) assert(scale.meters <= room * 1.00001 && scale.meters > room / 2.6)
            room *= 1.07
        }
        assertNull(metric(3.0))
        assertNull(metric(Double.NaN))
    }
}
