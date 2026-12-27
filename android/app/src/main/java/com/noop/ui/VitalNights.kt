package com.noop.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.noop.core.CoreTile
import com.noop.data.DailyMetric

/**
 * The daily rows with the night vitals as the core resolves them (`NightVitals`), and the days whose blood oxygen the
 * strap measured itself. Today's tiles and the page behind each vital read the same `CoreTile.history`, so the Health
 * tab, the Vitals page and Today cannot name different figures for one night, nor miss one the others show.
 */
internal data class VitalNights(val rows: List<DailyMetric>, val strapOxygenDays: Set<String>) {
    companion object { val none = VitalNights(emptyList(), emptySet()) }
}

/** The core's key of each night vital a daily row carries. */
internal val NIGHT_VITAL_KEYS = listOf("hrv", "rhr", "resp_rate", "spo2")

/**
 * [rows] with each night vital taken from [nights], keyed as [NIGHT_VITAL_KEYS]. A measure the core has no nights for
 * keeps the rows' own column. A night with a vital and no daily row (the strap's blood oxygen alone) gets a row.
 */
internal fun vitalNights(rows: List<DailyMetric>, nights: Map<String, CoreTile.History>): VitalNights {
    val read = nights.filterValues { !it.isEmpty }
    if (read.isEmpty()) return VitalNights(rows, emptySet())
    val byKey = read.mapValues { (_, h) -> h.days.zip(h.values).toMap() }
    val owner = rows.lastOrNull()?.deviceId.orEmpty()
    val known = rows.map { it.day }.toSet()
    val added = byKey.values.flatMap { it.keys }.toSet().minus(known).map { DailyMetric(deviceId = owner, day = it) }
    fun value(key: String, day: String, own: Double?): Double? = byKey[key].let { if (it == null) own else it[day] }
    return VitalNights(
        rows = (rows + added).sortedBy { it.day }.map { r ->
            r.copy(avgHrv = value("hrv", r.day, r.avgHrv),
                   restingHr = value("rhr", r.day, r.restingHr?.toDouble())?.let { Math.round(it).toInt() },
                   respRateBpm = value("resp_rate", r.day, r.respRateBpm), spo2Pct = value("spo2", r.day, r.spo2Pct))
        },
        strapOxygenDays = read["spo2"]?.let { h -> h.days.zip(h.origins).filter { it.second == "strapOxygen" }.map { it.first }.toSet() }.orEmpty(),
    )
}

/** The wearer's vitals as every screen draws them: the units, the skin-temperature choice and the nights in one place. */
@Composable
internal fun rememberLatestVitals(vm: AppViewModel): List<Vital> {
    val context = LocalContext.current
    val nights by vm.vitalNights.collectAsStateWithLifecycle()
    val hrvOverCountByDay by vm.hrvOverCountByDay.collectAsStateWithLifecycle()   // #1118
    // Read on every draw, so a unit or choice changed in Settings shows without a restart.
    val unit = UnitPrefs.temperature(context)
    val skinTempPreferred = UnitPrefs.skinTempPreferred(context)   // #1846
    return remember(nights, hrvOverCountByDay, unit, skinTempPreferred) {
        latestVitals(nights.rows, unit, nights.strapOxygenDays, hrvOverCountByDay, skinTempPreferred)
    }
}
