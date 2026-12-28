package com.noop.ingest

import com.noop.core.CoreFood
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** An entry removed before its record was linked is found by the id the record itself carries. */
class FoodHealthConnectRecordIdTest {
    private fun entries(json: String) = CoreFood.logged(JSONObject(json))

    @Test fun `a record is found again by the id it was written with`() {
        val entry = entries("""{"entries":[{"id":"a","loggedAt":1000,"day":"2026-12-28","name":"Oats","totals":{"energy_kcal":300}}],"cart":"c1"}""")
        assertEquals("c1", entry.cart)
        val single = entry.entries.single()
        assertNull(single.healthId)
        assertEquals(FoodHealthConnect.record(single).metadata.clientRecordId, FoodHealthConnect.clientId(single))
    }

    @Test fun `the entries of a pot portion share its one record`() {
        val portion = entries("""{"entries":[
            {"id":"a","loggedAt":1000,"day":"2026-12-28","name":"Rice","portionId":"p","totals":{"energy_kcal":300}},
            {"id":"b","loggedAt":1000,"day":"2026-12-28","name":"Beans","portionId":"p","totals":{"energy_kcal":200}}]}""").entries
        val written = FoodHealthConnect.portionRecord("p", portion, "Pot").metadata.clientRecordId
        assertEquals(setOf(written), portion.map(FoodHealthConnect::clientId).toSet())
    }

    @Test fun `a refused save has no entries and no cart`() {
        val refused = entries("""{"error":"invalid"}""")
        assertEquals(emptyList<CoreFood.Entry>(), refused.entries)
        assertNull(refused.cart)
    }
}
