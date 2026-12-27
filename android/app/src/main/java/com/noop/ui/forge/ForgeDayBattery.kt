package com.noop.ui.forge

import android.content.Context
import android.os.SystemClock
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.noop.core.CoreEnergyBattery
import com.noop.core.CoreStudio.int
import com.noop.core.CoreStudio.str
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import kotlinx.coroutines.delay
import org.json.JSONObject
import java.time.Instant
import java.time.ZoneId
import java.util.Locale
import kotlin.math.roundToInt

/**
 * The one reading of Forgecore, for its page and its card on Today: both show this, so they can never say two things (iOS
 * `ForgecoreModel`). Worked out by the core when it is read, stored nowhere.
 *
 * Analysis migration required: no.
 */
internal object ForgecoreReading {
    /** The core's answer: a reading, or `missing` with its reason. What was read stays when a later read fails. */
    var answer by mutableStateOf<JSONObject?>(null)
        private set
    var failed by mutableStateOf(false)
        private set
    private var key: Any? = null
    private var readAt = 0L

    /** Every five minutes while nothing new came in: the time awake alone moves it. */
    private const val EVERY_MS = 300_000L

    suspend fun read(context: Context, wanted: Any, force: Boolean = false) {
        val now = SystemClock.elapsedRealtime()
        if (!force && wanted == key && now - readAt < EVERY_MS) return
        val read = CoreEnergyBattery.read(context)
        failed = read.json == null && answer == null
        val json = read.json ?: return
        answer = json
        key = wanted
        readAt = now
    }
}

/** Keeps the reading fresh while the caller stands on the screen. [turn] asks again at once. */
@Composable
private fun ReadsForgecore(turn: Int = 0) {
    val context = LocalContext.current
    val wanted = Triple(rememberDataKey("sleep", "daily"), com.noop.ui.logicalDayKeyNow(), Locale.getDefault())
    LaunchedEffect(wanted, turn) {
        if (turn > 0) ForgecoreReading.read(context, wanted, force = true)
        while (true) {
            ForgecoreReading.read(context, wanted)
            delay(60_000)
        }
    }
}

/**
 * Forgecore: what is left for today, out of 100, and what has used it (iOS `ForgeDayBatteryPage`). An experiment, so it stands
 * on its own: it feeds no score and no message. Never a percentage and never a ring, which belong to the three scores. Training
 * is a good use of it, so nothing here warns or turns red.
 *
 * Analysis migration required: no. Presentation only.
 */
@Suppress("UNUSED_PARAMETER")
@Composable
internal fun ForgeDayBatteryPage(viewModel: AppViewModel, onBack: () -> Unit, onOpen: (MoreDest) -> Unit) {
    var turn by remember { mutableIntStateOf(0) }
    ReadsForgecore(turn)
    ForgePlainPage(MoreDest.Forgecore.pageTitle(), onBack) {
        val a = ForgecoreReading.answer
        Text(StudioText.t(WHAT), style = Forge.type.body, color = Forge.colors.textSecondary)
        val reading = a?.optJSONObject("reading")
        when {
            a == null && ForgecoreReading.failed -> ForgecoreCard { ForgeStateLine(ForgeShown.Failed { turn++ }) }
            a == null -> ForgecoreCard { ForgeStateLine(ForgeShown.Loading(5)) }
            reading == null -> ForgecoreCard {
                Text(a.str("title").orEmpty(), Modifier.semantics { heading() }, style = Forge.type.headline, color = Forge.colors.text)
                ForgeStateLine(ForgeShown.Empty(a.str("text").orEmpty()))
            }
            else -> {
                ForgecoreNow(a, reading)
                ForgecoreUses(a)
                val notes = listOfNotNull(a.str("chargeText"), a.str("maximumText"), a.str("stressText"))
                if (notes.isNotEmpty()) ForgecoreCard { notes.forEach { Text(it, style = Forge.type.body, color = Forge.colors.text) } }
            }
        }
        Text(StudioText.t(ESTIMATE), style = Forge.type.footnote, color = Forge.colors.textSecondary)
    }
}

/** The core's own sentences (`EnergyBatteryText.what`, `.estimate`), which stand there before anything is read. */
private const val WHAT = "What you have left for today"
private const val ESTIMATE = "An estimate from your sleep, Charge, pulse and stress. It does not measure how you feel."

@Composable
private fun ForgecoreCard(content: @Composable ColumnScope.() -> Unit) = ForgeCard(Modifier.fillMaxWidth()) {
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3), content = content)
}

/** The value, where the day began, and the way between. */
@Composable
private fun ForgecoreNow(a: JSONObject, reading: JSONObject) = ForgecoreCard {
    Column(Modifier.semantics(mergeDescendants = true) {}) {
        ForgeFigureText(a.str("valueText").orEmpty(), forgeFigureStyle(38f), Forge.colors.text)
        Text(a.str("morningText").orEmpty(), style = Forge.type.body, color = Forge.colors.textSecondary)
    }
    ForgecoreCurve(reading)
    a.str("bedtimeText")?.let { Text(it, style = Forge.type.body, color = Forge.colors.textSecondary) }
    a.str("gapsText")?.let { Text(it, style = Forge.type.footnote, color = Forge.colors.textSecondary) }
}

/** Every cause with its whole points; they add up to the way from the morning to now. */
@Composable
private fun ForgecoreUses(a: JSONObject) {
    val shown = a.optJSONArray("portions").jsonItems().filter { (it.int("shown") ?: 0) != 0 }
    if (shown.isEmpty()) return
    ForgeSectionLabel(StudioText.t("Since you woke up"), style = Forge.type.title2, color = Forge.sceneInk.text,
                      modifier = Modifier.padding(top = ForgeMetrics.space3).semantics { heading() })
    ForgecoreCard {
        shown.forEach { portion ->
            Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3),
                verticalAlignment = Alignment.CenterVertically) {
                Text(portion.str("text").orEmpty(), Modifier.weight(1f), style = Forge.type.body, color = Forge.colors.text)
                Text(String.format(Locale.getDefault(), "%+d", portion.int("shown") ?: 0), style = Forge.type.bodyNumber, color = Forge.colors.text)
            }
        }
        a.str("trainingText")?.let { Text(it, style = Forge.type.footnote, color = Forge.colors.textSecondary) }
    }
}

private fun JSONObject.points(key: String): List<Pair<Long, Double>> =
    optJSONArray(key).jsonItems().map { it.getLong("ts") to it.getDouble("value") }

/**
 * The day from waking to now as a line, and from now on as a broken one: that part has not happened. The scale is always 0 to
 * 100, so a calm day looks calm. [small] on Today: lower, without its scale and not read by touch, as the whole card opens the page.
 */
@Composable
private fun ForgecoreCurve(reading: JSONObject, small: Boolean = false) {
    val colors = Forge.colors
    val curve = remember(reading) { reading.points("curve") }
    val ahead = remember(reading) { reading.points("forecast") }
    if (curve.isEmpty()) return
    val from = reading.getLong("wakeTs")
    val span = ((ahead.lastOrNull() ?: curve.last()).first - from).coerceAtLeast(3_600)
    fun DrawScope.at(p: Pair<Long, Double>) =
        Offset(((p.first - from).toDouble() / span * size.width).toFloat(), (size.height * (1 - p.second / 100)).toFloat())
    fun DrawScope.path(points: List<Pair<Long, Double>>) = Path().apply {
        points.forEachIndexed { i, p -> at(p).let { if (i == 0) moveTo(it.x, it.y) else lineTo(it.x, it.y) } }
    }
    val draw: DrawScope.() -> Unit = {
        if (!small) listOf(0.0, 50.0, 100.0).forEach { v ->
            val y = at(from to v).y
            drawLine(colors.divider, Offset(0f, y), Offset(size.width, y), strokeWidth = ForgeChart.grid.toPx())
        }
        drawPath(path(ahead), colors.textTertiary, style = with(ForgeChart) { estimated() })
        drawPath(path(curve), colors.accent, style = Stroke(ForgeChart.line.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
        drawCircle(colors.accent, ForgeChart.end.toPx() / 2, at(curve.last()))
    }
    if (small) {
        Canvas(Modifier.fillMaxWidth().height(56.dp).clearAndSetSemantics {}) { draw() }
        return
    }
    val clock = rememberClockFormatter()
    fun time(ts: Long) = Instant.ofEpochSecond(ts).atZone(ZoneId.systemDefault()).format(clock)
    val reader = rememberChartReader(curve)
    val spots = remember(curve) { ForgeChartReadingMath.spots(curve.map { it.first.toDouble() to it.second }) }
    val read = { i: Int -> spots.getOrNull(i)?.let { s -> ChartReading(s.value?.roundToInt()?.toString().orEmpty(), time(s.at.toLong()), s.note) } }
    Column(Modifier.fillMaxWidth()) {
        ForgeChartReadout(reader, null, reading = read)
        Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            Canvas(Modifier.weight(1f).height(150.dp)
                       .forgeChartReading(reader, spots.size) { at, size -> ForgeChartReadingMath.spot(from + span.toDouble() * at.x / size.width.coerceAtLeast(1), spots) }
                       .forgeChartMark(reader) { i -> spots.getOrNull(i)?.let { s ->
                           ChartMark(((s.at - from) / span * size.width).toFloat(), s.value?.let { (size.height * (1 - it / 100)).toFloat() }, colors.accent)
                       } }
                       .forgeChartSteps(reader, spots.size, read)
                       .spokenChart(MoreDest.Forgecore.pageTitle(), curve.map { it.second })) { draw() }
            Column(Modifier.height(150.dp).clearAndSetSemantics {}, verticalArrangement = Arrangement.SpaceBetween) {
                listOf(100, 50, 0).forEach { Text(it.toString(), style = Forge.type.caption, color = colors.textSecondary) }
            }
        }
        Row(Modifier.fillMaxWidth().clearAndSetSemantics {}, horizontalArrangement = Arrangement.SpaceBetween) {
            listOf(from, from + span / 2, from + span).forEach { Text(time(it), style = Forge.type.caption, color = colors.textSecondary) }
        }
    }
}

/** Forgecore's card on Today, on the page's own reading. Drawn only while the experiment is on. */
@Composable
internal fun ForgecoreOnToday(onOpen: () -> Unit) {
    ReadsForgecore()
    val a = ForgecoreReading.answer
    val reading = a?.optJSONObject("reading")
    ForgeCard(Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onOpen)) {
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            ForgeTileHeader(MoreDest.Forgecore.pageTitle(), PageCard.Forgecore.icon, Forge.colors.accent)
            when {
                a == null && ForgecoreReading.failed -> ForgeQuietText(StudioText.t("This could not be read."))
                a == null -> ForgeLinesLoading(lines = 2)
                reading == null -> ForgeQuietText(a.str("text").orEmpty())
                else -> {
                    ForgeFigureText(a.str("valueText").orEmpty(), forgeFigureStyle(26f), Forge.colors.text)
                    ForgecoreCurve(reading, small = true)
                }
            }
        }
    }
}
