package com.noop.ui

import com.noop.core.StudioText
import com.noop.R
import com.noop.analytics.Baselines
import com.noop.analytics.SkinTempDisplay
import com.noop.analytics.VitalBands
import com.noop.data.DailyMetric
import kotlin.math.roundToInt

/** One nightly vital as every Forge screen shows it, the Android side of iOS's `BodyVitalReading`. */
internal data class Vital(
    val key: String,
    val label: String,
    val unit: String,
    val value: Double?,
    val format: (Double) -> String,
    val readingDay: String? = null,
    /** Personal-baseline banding (population fallback until 14 trusted nights). */
    val banding: VitalBands.Result,
    /** Trailing values (oldest → newest) for the tile's trail. */
    val sparkline: List<Double> = emptyList(),
    /** #2945: the value is a WHOOP 4.0's blood oxygen figure, shown behind its Lab switch and not confirmed. */
    val unconfirmed: Boolean = false,
    /** The vital's own calendar series before the shown night, as [banding] read it: the core places the value on
     *  its usual band from this (`CoreForgeDisplay.usualBand`, the heart page's "Against your usual" rows).
     *  For skin temperature the series of the kind shown, absolute or deviation. */
    val bandHistory: List<Double?> = emptyList(),
    /** The newest stored figure with its unit and its day while [value] is null because that night lies past the
     *  carry window. Never a headline: a tile names it beside its date ("Last 55 ms · 28 Nov"), as iOS's
     *  `lastKnownText`. */
    val lastKnownText: String? = null,
    val lastKnownDay: String? = null,
) {
    /** Which yardstick judged the value and how: the wearer's own nights or the typical adult range (iOS `stateText`). */
    val stateText: String
        get() {
            val personal = banding.basis == VitalBands.Basis.PERSONAL
            return when (banding.band) {
                VitalBands.Band.NO_DATA -> StudioText.t("No data")
                VitalBands.Band.IN_RANGE -> if (personal) StudioText.t("In your range") else StudioText.t("In the typical range")
                VitalBands.Band.OUT_OF_RANGE -> if (personal) StudioText.t("Outside your range") else StudioText.t("Outside the typical range")
            }
        }
}

/**
 * Whether the skin-temp screen must explain a SHORTENED series (#1847).
 *
 * Leading with the absolute means the chart and table must read the absolute column, because an absolute
 * plotted against a history of deviations is arithmetic on two scales. Nights that only ever recorded a
 * deviation therefore drop out — and after a sync refills the 21-night `analyzeRecent` window on an install
 * with older history, the reading count visibly falls with nothing on screen saying why.
 *
 * ONLY when leading with the absolute. The deviation-led branch also drops rows — calibrating nights that
 * have only an absolute, and the #622 bimodal partition — but they are the OPPOSITE kind, so this note's
 * sentence would be precisely backwards there. Gated inside the rule rather than at the call site, because
 * the function name promises the whole rule.
 *
 * True only when rows were actually dropped, so a complete series stays silent.
 */
internal fun shouldExplainShortenedSkinTempSeries(
    leadsAbsolute: Boolean,
    shownReadings: Int,
    rowsWithEitherNumber: Int,
): Boolean = leadsAbsolute && shownReadings < rowsWithEitherNumber

/**
 * Whether the skin-temp screen must EXPLAIN itself (#1847).
 *
 * `leadReading` deliberately falls back: asking for a temperature on a night that only ever recorded a
 * deviation shows the deviation rather than blanking. That is right, but silent — the setting then looks
 * broken, because both choices render the same Δ°C.
 *
 * Requires that NO night in the window carries a temperature. #1850 removed the other case entirely:
 * the preference now applies across the window, so a single stored temperature anywhere means the screen
 * leads with temperatures rather than falling back and needing to explain itself.
 *
 * Pure so the decision is testable without Compose.
 */
internal fun shouldExplainSkinTempFallback(
    prefer: SkinTempDisplay.Kind,
    leadsAbsolute: Boolean,
    anyAbsoluteInWindow: Boolean,
): Boolean = prefer == SkinTempDisplay.Kind.ABSOLUTE && !leadsAbsolute && !anyAbsoluteInWindow

/**
 * Whether the skin-temp tile leads with the night's ABSOLUTE (#1636).
 *
 * True whenever the displayed night measured one. A deviation with no anchor cannot be read — "+0.9" is
 * a fever or a warm bedroom and nothing on the tile says which — so the absolute leads and the deviation
 * becomes the context beneath it.
 *
 * Two cases make this more than a preference:
 *  - a night scored before `skinTempC` shipped has only a deviation, so the tile keeps exactly the
 *    display that shipped before until a scoring pass refills it;
 *  - a CALIBRATING night has the reverse — `recomputeSkinTempDev` returns null until the baseline is
 *    usable (~4 nights), while the absolute is already measured. Those wearers currently read "needs ~4
 *    worn nights" with a real temperature sitting unshown behind it.
 *
 * Twin of the Swift tile's `skinAbsRow != nil` branch.
 */
internal fun skinTempLeadsWithAbsolute(
    absC: Double?,
    devC: Double? = null,
    prefer: SkinTempDisplay.Kind = SkinTempDisplay.Kind.ABSOLUTE,
): Boolean = SkinTempDisplay.leadReading(absC, devC, prefer)?.kind == SkinTempDisplay.Kind.ABSOLUTE

/** Build the vitals, banded against the user's OWN trailing baseline once 14 trusted
 *  nights exist (population ranges before that — VitalBands does the deciding).
 *
 * #103/queue-11a: [spo2CandidateByDay] carries the nightly SpO₂ candidate mean per day — WHOOP's
 * `spo2_candidate_82` (70–100), or an Oura owner's ceiling@100 `0x6F` mean (device-conditional), loaded from the
 * "spo2_candidate" metricSeries key. When the selected day has no imported `spo2Pct` but does have this one, the
 * Blood O₂ tile shows it. Mirrors the iOS `BodyVitalSigns.readings` fallback. */
internal fun vitalsFor(
    d: DailyMetric?,
    days: List<DailyMetric>,
    tempUnit: TemperatureUnit = TemperatureUnit.CELSIUS,
    spo2CandidateByDay: Map<String, Double> = emptyMap(),
    // #1846: the Settings lead-with choice. Travels like tempUnit so the Health tile agrees with Today
    // and the detail screen — a setting that reaches two of three surfaces is worse than none.
    skinTempPreferred: SkinTempDisplay.Kind = SkinTempDisplay.Kind.ABSOLUTE,
): List<Vital> {
    val todayKey = d?.day
    // History strictly before the displayed day, oldest→newest (recentDays is already
    // oldest→newest); calendar-padded so wear gaps count as missing nights (a stale
    // baseline then falls back to the population range).
    val history = days.filter { row -> todayKey == null || row.day < todayKey }
    fun series(selector: (DailyMetric) -> Double?): List<Double?> =
        VitalBands.calendarSeries(history.map { it.day to selector(it) })
    // Trailing values (oldest → newest) feeding each tile's sparkline trail. Built from the same
    // history already gathered for banding, including the displayed day's value. Presentation-only.
    fun trail(current: Double?, window: Int = 14, selector: (DailyMetric) -> Double?): List<Double> =
        (history.mapNotNull(selector) + listOfNotNull(current)).takeLast(window)

    // Skin temp is bimodal: CSV imports store ABSOLUTE °C, the on-device pipeline a ±°C
    // DEVIATION — partition the history to the displayed value's kind and pick the matching
    // config + population fallback (±0.6 °C mirrors the illness watch's flag threshold).
    // This also fixes the live bug where a strap-computed +0.2 °C deviation read
    // "Out of range" against the 33–36 absolute band.
    // #1636: lead with the night's measured ABSOLUTE when it has one; otherwise the deviation-led
    // display that shipped before, unchanged. `leadsAbsolute` also decides which SERIES backs the
    // banding and the trail below — an absolute scored against a history of deviations would be
    // nonsense, so the two must move together.
    val leadsAbsolute = skinTempLeadsWithAbsolute(d?.skinTempC, d?.skinTempDevC, skinTempPreferred)
    val skin = if (leadsAbsolute) d?.skinTempC else d?.skinTempDevC
    // Track which kind the value is so the temperature converter picks the right rule: an ABSOLUTE
    // reading uses the full C→F formula (×9/5 + 32); a ±DEVIATION must omit the offset.
    val skinIsAbsolute = if (leadsAbsolute) true else skin?.let { VitalBands.isAbsoluteSkinTemp(it) } ?: true
    val skinSelector: (DailyMetric) -> Double? =
        if (leadsAbsolute) { row -> row.skinTempC } else { row -> row.skinTempDevC }
    val skinResult: VitalBands.Result = if (skin == null) {
        VitalBands.Result(VitalBands.Band.NO_DATA, VitalBands.Basis.POPULATION, 0)
    } else {
        VitalBands.band(
            value = skin,
            history = VitalBands.skinTempHistory(skin, series(skinSelector)),
            populationRange = if (skinIsAbsolute) 33.0..36.0 else -0.6..0.6,
            cfg = if (skinIsAbsolute) Baselines.metricCfg.getValue("skin_temp") else VitalBands.skinTempDeviationCfg,
        )
    }
    // Resolve the skin-temp label + unit once (#622). Absolute → "Skin Temp" / "°C";
    // deviation → "Skin Temp Δ" / "Δ°C" so −0.1 is never read as a broken thermometer.
    val skinKind = if (skinIsAbsolute) SkinTempDisplay.Kind.ABSOLUTE else SkinTempDisplay.Kind.DEVIATION
    val fahrenheit = tempUnit == TemperatureUnit.FAHRENHEIT
    val skinUnitLabel = SkinTempDisplay.unitSymbol(skinKind, fahrenheit)
    val skinTitle = if (skinIsAbsolute) {
        uiString(R.string.l10n_health_screen_skin_temp_a4affc5a)
    } else {
        uiString(R.string.skin_temp_delta_title)
    }
    val skinFormat: (Double) -> String = { c ->
        SkinTempDisplay.numberString(c, skinKind, fahrenheit, decimals = 1)
    }
    // "/min" as iOS writes it, in the app's language; "rpm" was the only English unit on the German Health tab
    // (design critique 2026-11-28).
    val perMinute = uiString(R.string.forge_sl_per_min)
    // No imported percentage that night: the strap's own. On a 5.0/MG it is real saturation, on a 4.0 not confirmed.
    val spo2FromStrap = d?.spo2Pct == null && d?.day?.let { spo2CandidateByDay[it] } != null
    // No raw SpO₂ reading: `spo2Red` / `spo2Ir` are the v24 words @68 / @70, the long-term averages of the strap's
    // capacitive wear sensor (docs/BLE_REVERSE_ENGINEERING.md), not red and infrared light.
    return listOf(
        Vital(
            key = "resp", label = uiString(R.string.today_driver_respiratory), unit = perMinute,
            value = d?.respRateBpm, format = { VitalNumber.breathing(it) },
            readingDay = todayKey,
            banding = VitalBands.band(d?.respRateBpm, series { it.respRateBpm }, 12.0..20.0, Baselines.respCfg),
            bandHistory = series { it.respRateBpm },
            sparkline = trail(d?.respRateBpm) { it.respRateBpm },
        ),
        Vital(
            key = "spo2", label = uiString(R.string.today_metric_blood_oxygen), unit = "%",
            value = d?.spo2Pct ?: d?.day?.let { spo2CandidateByDay[it] },
            format = { String.format("%.0f", it) },
            readingDay = todayKey,
            // Population-only on purpose: an absolute <95% floor is meaningful regardless
            // of personal baseline (no "spo2" MetricCfg exists).
            banding = VitalBands.band(d?.spo2Pct ?: d?.day?.let { spo2CandidateByDay[it] }, emptyList(), 95.0..100.0, null),
            sparkline = if (spo2FromStrap) trail(d?.day?.let { spo2CandidateByDay[it] }) { spo2CandidateByDay[it.day] }
                        else trail(d?.spo2Pct) { it.spo2Pct },
            unconfirmed = spo2FromStrap && Spo2CandidateCaption.activeIsWhoop4,
        ),
        Vital(
            key = "rhr", label = uiString(R.string.l10n_health_screen_resting_hr_26677094), unit = "bpm",
            value = d?.restingHr?.toDouble(), format = { it.roundToInt().toString() },
            readingDay = todayKey,
            banding = VitalBands.band(
                d?.restingHr?.toDouble(), series { it.restingHr?.toDouble() }, 40.0..60.0,
                Baselines.restingHRCfg,
            ),
            bandHistory = series { it.restingHr?.toDouble() },
            sparkline = trail(d?.restingHr?.toDouble()) { it.restingHr?.toDouble() },
        ),
        Vital(
            key = "hrv", label = "HRV", unit = "ms",
            value = d?.avgHrv, format = { it.roundToInt().toString() },
            readingDay = todayKey,
            banding = VitalBands.band(d?.avgHrv, series { it.avgHrv }, 40.0..120.0, Baselines.hrvCfg),
            bandHistory = series { it.avgHrv },
            sparkline = trail(d?.avgHrv) { it.avgHrv },
        ),
        Vital(
            key = "skin", label = skinTitle, unit = skinUnitLabel,
            value = skin, format = skinFormat,
            readingDay = todayKey,
            banding = skinResult, bandHistory = series(skinSelector),
            // Keep the trail on the displayed value's kind — absolute °C and ±deviation must not mix.
            sparkline = trail(skin) { row ->
                skinSelector(row)?.takeIf { VitalBands.isAbsoluteSkinTemp(it) == skinIsAbsolute }
            },
        ),
    )
}

internal fun latestVitals(
    days: List<DailyMetric>,
    tempUnit: TemperatureUnit,
    spo2CandidateByDay: Map<String, Double> = emptyMap(),
    // #1846: the Settings lead-with choice. Travels like tempUnit so the Health tile agrees with Today
    // and the detail screen — a setting that reaches two of three surfaces is worse than none.
    skinTempPreferred: SkinTempDisplay.Kind = SkinTempDisplay.Kind.ABSOLUTE,
): List<Vital> {
    val emptyByKey = vitalsFor(null, days, tempUnit, spo2CandidateByDay, skinTempPreferred).associateBy { it.key }
    return listOf(
        latestVital("resp", days, tempUnit, emptyByKey, spo2CandidateByDay) { it.respRateBpm != null },
        latestVital("spo2", days, tempUnit, emptyByKey, spo2CandidateByDay) {
            it.spo2Pct != null || spo2CandidateByDay[it.day] != null
        },
        latestVital("rhr", days, tempUnit, emptyByKey, spo2CandidateByDay) { it.restingHr != null },
        latestVital("hrv", days, tempUnit, emptyByKey) { it.avgHrv != null },
        // #1846: pass the preference (the other keys' rows don't read it). The predicate takes EITHER
        // number for the same reason `lastSkinTempReadingRow` does — a calibrating night has a measured
        // absolute and no deviation yet, and a deviation-only test walks straight past it.
        latestVital("skin", days, tempUnit, emptyByKey, skinTempPreferred = skinTempPreferred) {
            it.skinTempC != null || it.skinTempDevC != null
        },
    )
}

/**
 * The newest row carrying this vital, STALENESS-BOUNDED by [Baselines.vitalCarryDays]: the carry
 * exists so a missed night doesn't blank a tile, not so a months-old reading sits under a section
 * headed "Latest". Unbounded, this reached back arbitrarily far — a WHOOP CSV import that ended
 * 30 Jul kept the Resp Rate tile reading "15.6 rpm" a fortnight later. A date beside it
 * was not enough on its own: the eye takes the headline number for today's. Byte-twin of
 * the Swift `BodyVitalSigns.latest`.
 */
private fun latestVital(
    key: String,
    days: List<DailyMetric>,
    tempUnit: TemperatureUnit,
    emptyByKey: Map<String, Vital>,
    spo2CandidateByDay: Map<String, Double> = emptyMap(),
    todayKey: String = logicalDayKeyNow(),
    skinTempPreferred: SkinTempDisplay.Kind = SkinTempDisplay.Kind.ABSOLUTE,   // #1846
    hasValue: (DailyMetric) -> Boolean,
): Vital {
    val readings = days.filter(hasValue)
    // The logical day's own value first, as iOS's `BodyVitalSigns.latest`: between midnight and 04:00 a night that
    // already ended carries the next date, and the tile then named another figure than Today for the same vital.
    val row = readings.lastOrNull { it.day == todayKey }
        ?: Baselines.freshestCarried(readings.map { it.day to it }, todayKey)?.second
    return row
        ?.let { latestRow ->
            vitalsFor(latestRow, days, tempUnit, spo2CandidateByDay, skinTempPreferred).firstOrNull { it.key == key }
        }
        ?: emptyByKey.getValue(key).let { empty ->
            // The newest stored night of any age, named beside its date on the blank tile (iOS `lastKnownText`).
            val last = readings.lastOrNull() ?: return@let empty
            val known = vitalsFor(last, days, tempUnit, spo2CandidateByDay, skinTempPreferred).firstOrNull { it.key == key }
            val figure = known?.value ?: return@let empty
            empty.copy(lastKnownText = "${known.format(figure)} ${known.unit}", lastKnownDay = last.day)
        }
}
