package com.noop.ui.forge

import com.noop.ui.DashboardCard
import com.noop.ui.KeyMetric
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The owner's test (2026-12-27): every tile and card Android can place, hidden or not, leads where the iPhone's leads.
 * `tile_targets.json` is written from the one table (`Strand/Data/TileTargets.swift`, `TileProofTests`); the lists here
 * are the app's own, so a new tile fails by name until both phones have a place for it.
 */
class TileTargetsTest {
    private val shared: Map<String, String> by lazy {
        val o = JSONObject(checkNotNull(javaClass.classLoader?.getResource("tile_targets.json")).readText())
        o.keys().asSequence().associateWith { o.getString(it) }
    }

    /** Android's own tiles, by the names the shared table uses. */
    private val android: Map<String, String> by lazy {
        buildMap {
            val named = setOf(TodayWidget.Kind.Measure, TodayWidget.Kind.Lumen, TodayWidget.Kind.Page)
            for (kind in TodayWidget.Kind.entries - named) {
                val target = checkNotNull(TileTargets.card(kind)) { "the card ${kind.raw} leads nowhere" }
                put("card.${kind.raw}", target.text)
                TileTargets.card(kind, wide = true)?.takeIf { it != target }?.let { put("cardWide.${kind.raw}", it.text) }
            }
            PageCard.entries.forEach { put("pageCard.${it.raw}", TileTargets.pageCard(it).text) }
            LumenPiece.entries.forEach { put("piece.${it.raw}", TileTargets.piece(it).text) }
            for (key in VitalTilePrefs.vitalKeys + VitalTilePrefs.measureKeys) {
                put("vital.$key", checkNotNull(TileTargets.vital(key)) { "the Health tile $key leads nowhere" }.text)
            }
            DashboardCard.entries.forEach { put("dashboard.${it.raw}", TileTargets.dashboard(it).text) }
            for (key in measures) put("measure.$key", TileTargets.measure(key).text)
        }
    }

    /** Every measure a tile can stand on: the gallery's list and the classic Key Metrics. */
    private val measures get() = (TodayWidgets.sections.flatMap { it.second } + KeyMetric.entries.map { it.raw }).map(TileTargets::shownMeasure).toSet()

    @Test fun everyTileLeadsWhereTheIPhonesLeads() {
        android.toSortedMap().forEach { (tile, target) -> assertEquals("the tile $tile leads elsewhere than on the iPhone", shared[tile], target) }
        // The iPhone's active-energy tile is Android's whole burn, which has its own line in the table.
        assertEquals("tiles only the iPhone names", setOf("measure.active_kcal"), shared.keys - android.keys)
    }

    @Test fun everyMeasuresTileLeadsToThatMeasure() {
        for (key in measures) when (val target = TileTargets.measure(key)) {
            is TileTarget.Measure -> assertEquals("the tile $key", key, target.key)
            is TileTarget.Page -> assertTrue("the tile $key opens ${target.dest}",
                key to target.dest in listOf("weight" to MoreDest.Weight, "stress" to MoreDest.Stress, "mood" to MoreDest.Mood,
                                             "energy_kcal" to MoreDest.EnergyDay))
            else -> throw AssertionError("the tile $key opens ${target.text}")
        }
    }

    /** The page a measure opens on this phone is the one of that measure, never the Health page as a whole. */
    @Test fun everyMeasureHasItsPage() {
        val pages = mapOf("hrv" to "hrv", "rhr" to "rhr", "resp_rate" to "resp", "skin_temp" to "skin", "spo2" to "spo2", "steps" to "steps_est",
                          "sleep_total_min" to "sleep", "vo2max" to "vo2max_est", "fitness_age" to "fitness_age", "vitality" to "vitality")
        pages.forEach { (key, page) -> assertEquals(key, MeasurePlace.Vital(page), measurePlace(key)) }
        for (key in listOf("recovery", "strain", "sleep_performance")) assertTrue(key, measurePlace(key) is MeasurePlace.Trend)
        val rest = (measures + "fitness_age").filter { TileTargets.measure(it) is TileTarget.Measure } - pages.keys -
            setOf("recovery", "strain", "sleep_performance")
        // The others open their place in All metrics, under the tile's own name.
        assertEquals(setOf("sleep_debt_min", "hr_zones13_min", "hr_zones45_min", "body_fat", "lean_mass", "calories_in", "protein_g"), rest.toSet())
        rest.forEach { assertEquals(it, MeasurePlace.Explore, measurePlace(it)) }
    }

    @Test fun everyCardThatIsOfferedLeadsSomewhere() {
        DashboardCard.offered.forEach { assertTrue("the card ${it.raw} opens nothing", TileTargets.dashboard(it) !in listOf(TileTarget.Coupled, TileTarget.Here)) }
        // Only a card without a place is left out, and only that one.
        assertEquals(listOf(DashboardCard.COUPLED), DashboardCard.entries - DashboardCard.offered.toSet())
    }

    /** A card that shows a measure reads the one its page is about. */
    @Test fun everyCardStandsOnTheMeasureItOpens() {
        for (card in DashboardCard.offered) {
            val key = dashboardCardKey(card)?.let(TileTargets::shownMeasure) ?: continue
            if (card == DashboardCard.SLEEP) { assertEquals(TodayWidget.SLEEP_KEY, key); continue }
            val shown = if (card == DashboardCard.CALORIES) "energy_kcal" else key
            assertEquals("the card ${card.raw}", TileTargets.dashboard(card), TileTargets.measure(shown))
        }
    }

    @Test fun everyPageOfTheTableIsOneAndroidHas() {
        val pages = MoreDest.entries.map { it.page }.toSet()
        shared.filterValues { it.startsWith("page:") }.forEach { (tile, target) ->
            assertTrue("$tile leads to a page Android does not have, $target", target.removePrefix("page:") in pages)
        }
    }

    @Test fun everyTileHasANameAndASymbol() {
        PageCard.entries.forEach { assertTrue(it.raw, it.title.isNotBlank() && it.sub.isNotBlank()); assertNotNull(it.raw, it.icon) }
        DashboardCard.entries.forEach { assertTrue(it.raw, it.titleRes != 0 && it.subtitleRes != 0); assertNotNull(it.raw, it.icon) }
        LumenPiece.entries.forEach { assertTrue(it.raw, it.gallerySub != 0); assertNotNull(it.raw, it.icon) }
    }
}
