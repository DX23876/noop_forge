package com.noop.analytics

import android.content.Context
import com.noop.data.MetricSeriesRow
import com.noop.data.WhoopRepository
import com.noop.ui.NoopPrefs
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import org.json.JSONObject
import java.time.Instant
import java.time.ZoneId
import kotlin.math.roundToInt

/**
 * HydrationStore — the logging + read seam for the Hydration tracker (MVP, opt-in, local-only).
 *
 * Kotlin twin of the Swift hydration store calls. The day total is banked in the generic metric-series
 * store under the [KEY] series, keyed by the device's LOCAL calendar day — the SAME `metricSeries`
 * table + `WhoopRepository.upsertMetricSeries` path every other generic daily series uses (no schema
 * change). That table holds one row per (deviceId, day, key); the core adds a tap to it in one statement and
 * keeps the day's single drinks beside it (`HydrationEntries`), so one can be corrected or taken back.
 * Everything stays on-device; nothing is synced.
 *
 * `ts` (a wall-clock unix second) selects which local day a log lands on; the goal itself comes from the
 * pure [HydrationGoal] engine, never from here.
 */
object HydrationStore {

    /**
     * #989 (Kotlin twin of Repository.hydrationSeq): bumped on every mutation ([change], [setImported]). Hydration writes never touch the flows Today already collects (`days` only
     * changes on a data refresh), so the dashboard card sat stale until an unrelated sync. Today keys its
     * hydration re-read on this too.
     */
    val mutationSeq = kotlinx.coroutines.flow.MutableStateFlow(0)

    /** The generic metric-series key the day total is banked under (shared id; keep == the Swift key). */
    const val KEY: String = "hydration"

    /** The source/device id the hydration total is written under — its own local-only source so it is
     *  never confused with strap-imported or computed metrics. Matches the Swift source id. */
    const val SOURCE_ID: String = "hydration"

    /**
     * The series key for water IMPORTED from the platform health store — Health Connect here, Apple
     * Health on iOS (#949). Keep == the Swift `HydrationStore.importedKey`.
     *
     * Its own row rather than folded into [KEY], because the two behave differently on write: [KEY]
     * ACCUMULATES (each tap adds to it), while this one is REPLACED with the health store's recomputed
     * day sum on every import. That replacement is what makes re-importing idempotent without tracking
     * individual sample ids — Health Connect hands back every record in the window, so summing them and
     * storing the result wholesale means a second import of the same day stores the same number, and a
     * drink deleted in the source app makes the figure go DOWN next time rather than being stranded.
     *
     * Hand-logged water is never touched by an import, and imported water is not editable here — it is
     * owned by the app that logged it.
     */
    const val KEY_IMPORTED: String = "hydrationImported"

    /**
     * The yyyy-MM-dd day a drink logged at unix-seconds [ts] counts to (defaults to now): its LOGICAL day, rolling at
     * 04:00 like Today (iOS `HydrationRead.day`, the core's `LogicalDay.key`). A drink at 01:30 is written to, and
     * shown on, the evening before. Rows already stored keep the day they were written under and are never re-keyed,
     * so a drink logged after midnight before this rule stays on its calendar day: counted once, never lost.
     */
    fun dayKey(ts: Long = System.currentTimeMillis() / 1000L): String =
        com.noop.ui.logicalDay(Instant.ofEpochSecond(ts).atZone(ZoneId.systemDefault())).toString()

    /** One logged drink: its id, its amount in millilitres and when it was logged (unix seconds). */
    data class Drink(val id: String, val ml: Int, val at: Long)

    /** iOS `HydrationStore.entriesKeyPrefix`: the single drinks of a day, one JSON list per day. */
    private const val ENTRIES_PREFIX = "noop.hydrationEntries."

    /** iOS `HydrationStore.customSizeKey`: the wearer's own amount in millilitres; a cup until one is set. */
    private const val CUSTOM_SIZE = "noop.hydrationCustomSizeML"

    /** The widget's shortcut and the page may log at once; the list is read, changed and written as one step. */
    private val lists = Mutex()

    fun customSizeMl(context: Context, cupMl: Int): Int =
        NoopPrefs.of(context).getInt(CUSTOM_SIZE, 0).takeIf { it > 0 } ?: cupMl

    fun setCustomSizeMl(context: Context, ml: Int) = NoopPrefs.of(context).edit().putInt(CUSTOM_SIZE, ml).apply()

    /** The single drinks of the local day containing [ts], oldest first. Empty for a day that only has its total. */
    suspend fun drinks(context: Context, repo: WhoopRepository, ts: Long = now()): List<Drink> =
        change(context, repo, dayKey(ts), null)

    /**
     * Log [amountMl] of fluid for the local day containing [ts] (defaults to now): the core adds it to the day's
     * hand-logged water and to its list of drinks. A non-positive amount is a no-op. Returns the new day total (ml).
     * Each tap is an additive log, matching the WHOOP-style quick-add buttons. [id] names the drink for an undo.
     */
    suspend fun log(context: Context, repo: WhoopRepository, amountMl: Int, ts: Long = now(), id: String? = null): Double {
        if (amountMl > 0) change(context, repo, dayKey(ts), "add") { put("ml", amountMl).put("at", ts).putOpt("id", id) }
        return total(repo, ts)
    }

    /** Correct one of today's drinks; the day's water moves by the difference. */
    suspend fun update(context: Context, repo: WhoopRepository, id: String, ml: Int) {
        change(context, repo, dayKey(), "update") { put("id", id).put("ml", ml) }
    }

    /** Take one drink of [day] back, today's unless another is named. */
    suspend fun delete(context: Context, repo: WhoopRepository, id: String, day: String = dayKey()) {
        change(context, repo, day, "remove") { put("id", id) }
    }

    /** Take back everything logged by hand today. Imported water stays: it belongs to the app that logged it (#949). */
    suspend fun clear(context: Context, repo: WhoopRepository) { change(context, repo, dayKey(), "clear") }

    /**
     * Demo builds only: the drinks of the demo account's today, once with the account (`CoreRead.open`). The account
     * writes the day's total; without the list the page said the total "came without its single drinks" where the
     * iPhone's demo lists five. Blocking.
     */
    fun seedDemo(context: Context) {
        val key = ENTRIES_PREFIX + dayKey()
        val prefs = NoopPrefs.of(context)
        val args = JSONObject().put("day", dayKey()).put("entries", prefs.getString(key, "") ?: "").put("action", "demo")
        val list = JSONObject(com.noop.core.SwiftCore.call("input.drinks", args.toString()) ?: return).optString("entries")
        if (list.isNotEmpty()) prefs.edit().putString(key, list).apply()
    }

    /**
     * A drink a tap outside the app has counted into [day] already (`CoreQuickLog.log`): it joins the day's list of single
     * drinks, so the water page and the day page show it (iOS `Repository.storeHydration`). Blocking.
     */
    fun listed(context: Context, id: String, ml: Double, at: Long, day: String) {
        kotlinx.coroutines.runBlocking {
            lists.withLock {
                val prefs = NoopPrefs.of(context)
                val key = ENTRIES_PREFIX + day
                val args = JSONObject().put("day", day).put("entries", prefs.getString(key, "") ?: "").put("action", "list")
                    .put("id", id).put("ml", ml.roundToInt()).put("at", at)
                val out = runCatching { JSONObject(com.noop.core.SwiftCore.call("input.drinks", args.toString())!!).optString("entries") }.getOrNull()
                if (!out.isNullOrEmpty()) prefs.edit().putString(key, out).apply()
            }
        }
        mutationSeq.value += 1
    }

    /** The single drinks of [day] as they are stored; empty for a day that only has its total. */
    suspend fun drinksOn(context: Context, repo: WhoopRepository, day: String): List<Drink> = change(context, repo, day, null)

    /** When the last drink of each of the last [days] days was logged (unix seconds), for the timeline. Blocking. */
    fun lastDrinks(context: Context, days: Int): Map<String, Long> {
        val prefs = NoopPrefs.of(context)
        return (0 until days).mapNotNull { back ->
            val day = dayKey(now() - back * 86_400L)
            val stored = prefs.getString(ENTRIES_PREFIX + day, null) ?: return@mapNotNull null
            val args = JSONObject().put("day", day).put("entries", stored)
            val rows = runCatching { JSONObject(com.noop.core.SwiftCore.call("input.drinks", args.toString())!!).getJSONArray("drinks") }
                .getOrNull() ?: return@mapNotNull null
            (0 until rows.length()).maxOfOrNull { rows.getJSONObject(it).getLong("at") }?.let { day to it }
        }.toMap()
    }

    private fun now(): Long = System.currentTimeMillis() / 1000L

    private suspend fun change(context: Context, repo: WhoopRepository, day: String, action: String?,
                               args: JSONObject.() -> Unit = {}): List<Drink> = lists.withLock {
        val prefs = NoopPrefs.of(context)
        val key = ENTRIES_PREFIX + day
        val stored = prefs.getString(key, "") ?: ""
        val out = repo.drinks(JSONObject().put("day", day).put("entries", stored).put("action", action).apply(args))
            ?: if (action == null) return@withLock emptyList() else throw java.io.IOException("Shared core unavailable")
        if (action != null) {
            val list = out.optString("entries")
            prefs.edit().apply { if (list.isEmpty()) remove(key) else putString(key, list) }.apply()
            mutationSeq.value += 1   // #989: tell Today's card directly (see mutationSeq)
        }
        val rows = out.getJSONArray("drinks")
        (0 until rows.length()).map { i -> rows.getJSONObject(i).let { Drink(it.getString("id"), it.getInt("ml"), it.getLong("at")) } }
    }

    /** A day total can never be negative. Used by the import, whose days are replaced as a whole. */
    fun clampedTotal(totalMl: Double): Double = totalMl.coerceAtLeast(0.0)

    /**
     * The total fluid (ml) for the local day containing [ts] as the user should SEE it: hand-logged plus
     * whatever was imported from the health store (#949). 0.0 when neither exists.
     *
     * Everything that DISPLAYS a day figure wants this; what is written goes through [change].
     */
    suspend fun total(repo: WhoopRepository, ts: Long = System.currentTimeMillis() / 1000L): Double =
        manualTotal(repo, ts) + importedTotal(repo, ts)

    /** Only what the user logged by hand. */
    suspend fun manualTotal(repo: WhoopRepository, ts: Long = System.currentTimeMillis() / 1000L): Double =
        dayValue(repo, KEY, dayKey(ts))

    /** Only what came from the health store (#949). Replaced wholesale by each import. */
    suspend fun importedTotal(repo: WhoopRepository, ts: Long = System.currentTimeMillis() / 1000L): Double =
        dayValue(repo, KEY_IMPORTED, dayKey(ts))

    private suspend fun dayValue(repo: WhoopRepository, key: String, day: String): Double =
        repo.metricSeries(SOURCE_ID, key, day, day).firstOrNull()?.value ?: 0.0

    /**
     * Pure: sum metric rows into ml-per-day (#949). Rows for the same day ADD, which is the whole point —
     * the hand-logged and imported series are two rows on the same day, and a plain `associate { }` would
     * keep only the last one and silently drop the other from every bar in the history chart.
     */
    fun sumByDay(rows: List<MetricSeriesRow>): Map<String, Double> {
        val out = HashMap<String, Double>()
        for (r in rows) out[r.day] = (out[r.day] ?: 0.0) + r.value
        return out
    }

    /**
     * Pure: what an import should WRITE for a window (#949), given the days it covers and the ml it
     * actually found. Every day in [windowDays] gets a value — days with no water resolve to 0.0 rather
     * than being omitted, which is what makes a drink deleted in the source app disappear here instead of
     * leaving the old figure stranded forever.
     *
     * Days found outside the window are dropped: writing them would be a partial update of a day this
     * import never fully examined, so the figure could not be trusted as a replacement.
     */
    fun importWindow(windowDays: List<String>, found: Map<String, Double>): Map<String, Double> =
        windowDays.associateWith { clampedTotal(found[it] ?: 0.0) }

    /**
     * Replace the imported-water total for each (dayKey → ml) pair with the health store's recomputed day
     * sum (#949). Called by the Health Connect import; the iOS twin is `Repository.setImportedHydration`.
     *
     * REPLACES rather than adds — that is what makes re-importing idempotent (see [KEY_IMPORTED]). The
     * caller is expected to pass 0.0 for days it found no water on, so a drink deleted in the source app
     * disappears here too instead of lingering as a stale row.
     */
    suspend fun setImported(repo: WhoopRepository, mlByDay: Map<String, Double>) {
        if (mlByDay.isEmpty()) return
        repo.upsertMetricSeries(
            mlByDay.map { (day, ml) -> MetricSeriesRow(SOURCE_ID, day, KEY_IMPORTED, clampedTotal(ml)) },
        )
        mutationSeq.value += 1   // #989: Today's card reads hydration off this
    }

    /**
     * The last [days] day totals up to and including today (the logical day, see [dayKey]), OLDEST first, as
     * (dayKey, ml) pairs — one entry per day with 0.0 for days that have no log. Backs the detail screen's 7-day
     * mini bar history. [days] is clamped ≥ 1.
     */
    suspend fun history(
        repo: WhoopRepository,
        days: Int = 7,
        nowSec: Long = System.currentTimeMillis() / 1000L,
    ): List<Pair<String, Double>> {
        val n = days.coerceAtLeast(1)
        val now = Instant.ofEpochSecond(nowSec).atZone(ZoneId.systemDefault())
        val dayKeys = com.noop.ui.logicalDayKeysEndingAt(now, n)   // calendar steps: no repeated/missing day at DST
        val fromKey = dayKeys.first()
        val toKey = dayKeys.last()
        // Both rows, summed per day via [sumByDay] (#949) — the bars have to agree with the Today card
        // and the ring, and those read the combined [total]. Reading only [KEY] renders an imported day
        // short. Projected onto the full day grid below so empty days read as 0 rather than vanishing.
        val byDay = sumByDay(
            repo.metricSeries(SOURCE_ID, KEY, fromKey, toKey) +
                repo.metricSeries(SOURCE_ID, KEY_IMPORTED, fromKey, toKey),
        )
        return dayKeys.map { key -> key to (byDay[key] ?: 0.0) }
    }
}
