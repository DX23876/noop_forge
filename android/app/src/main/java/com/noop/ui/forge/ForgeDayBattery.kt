package com.noop.ui.forge

import android.content.Context
import android.os.SystemClock
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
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
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.core.CoreEnergyBattery
import com.noop.core.CoreStudio.int
import com.noop.core.CoreStudio.str
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import java.time.Instant
import java.time.ZoneId
import java.util.Locale
import kotlin.math.roundToInt
import kotlinx.coroutines.delay
import org.json.JSONObject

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
 * Forgecore: the wearer's energy for today as a battery, out of 100, and what has used it (iOS `ForgeDayBatteryPage`). It stands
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
                FigureBesideEmpty { ForgeStateLine(ForgeShown.Empty(a.str("text").orEmpty())) }
            }
            else -> {
                // The page's blocks stand in the core for both phones (`DayBatteryPageBlock`): no else here, so that none is left out.
                DayBatteryPageBlock.entries.forEach { block ->
                    when (block) {
                        DayBatteryPageBlock.Now -> {
                            ForgecoreNow(a, reading)
                        }
                        DayBatteryPageBlock.Uses -> {
                            ForgecoreUses(a)
                        }
                        DayBatteryPageBlock.Notes -> {
                            val notes = listOfNotNull(a.str("chargeText"), a.str("maximumText"), a.str("stressText"))
                            if (notes.isNotEmpty()) ForgecoreCard { notes.forEach { Text(it, style = Forge.type.body, color = Forge.colors.text) } }
                        }
                    }
                }
            }
        }
        Text(StudioText.t(ESTIMATE), style = Forge.type.footnote, color = Forge.colors.textSecondary)
    }
}

/** The core's own sentences (`EnergyBatteryText.what`, `.estimate`), which stand there before anything is read. */
private const val WHAT = "Your energy for today"
private const val ESTIMATE = "An estimate from your sleep, Charge, pulse and stress. It does not measure how you feel."

@Composable
private fun ForgecoreCard(content: @Composable ColumnScope.() -> Unit) = ForgeCard(Modifier.fillMaxWidth()) {
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3), content = content)
}

/** The value, where the day began, and the way between. */
@Composable
private fun ForgecoreNow(a: JSONObject, reading: JSONObject) = ForgecoreCard {
    Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, horizontalArrangement = Arrangement.spacedBy(24.dp),
        verticalAlignment = Alignment.CenterVertically) {
        ForgecoreBattery(a, upright = true, modifier = Modifier.width(84.dp).height(184.dp))
        Column(Modifier.weight(1f)) {
            ForgeFigureText(a.str("valueText").orEmpty(), forgeFigureStyle(38f), Forge.colors.text)
            Text(a.str("morningText").orEmpty(), style = Forge.type.body, color = Forge.colors.textSecondary)
            FigureCompanion("battery", Modifier.align(Alignment.End).padding(top = ForgeMetrics.space2))
        }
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
                // The colour its slice has in the battery; what gave something back has none there.
                val dot = if (portion.optDouble("points") < 0) forgecoreColor(portion.str("cause")) else Forge.colors.accent
                Canvas(Modifier.size(10.dp)) { drawCircle(dot) }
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
 * 100, so a calm day looks calm.
 */
@Composable
private fun ForgecoreCurve(reading: JSONObject) {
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
        listOf(0.0, 50.0, 100.0).forEach { v ->
            val y = at(from to v).y
            drawLine(colors.divider, Offset(0f, y), Offset(size.width, y), strokeWidth = ForgeChart.grid.toPx())
        }
        drawPath(path(ahead), colors.textTertiary, style = with(ForgeChart) { estimated() })
        drawPath(path(curve), colors.accent, style = Stroke(ForgeChart.line.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
        drawCircle(colors.accent, ForgeChart.end.toPx() / 2, at(curve.last()))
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

@Composable
private fun forgecoreColor(cause: String?): Color = when (cause) {
    "load" -> Forge.colors.trainingAccent
    "stress" -> Forge.colors.trendRose
    else -> Forge.colors.textTertiary
}

/**
 * The battery itself: filled to now, above it what the day took since this morning, and a mark where a calm rest of the day
 * would end (iOS `ForgecoreBattery`): a thin case with the charge lying inside it. Slim on Today, standing on its page. Its shares come from the core (`picture`).
 */
@Composable
private fun ForgecoreBattery(a: JSONObject, modifier: Modifier, upright: Boolean = false) {
    val picture = a.optJSONObject("picture") ?: return
    val colors = Forge.colors
    val fill = forgeAccentFill(colors.accent)
    val filled = picture.getDouble("filled").toFloat()
    val evening = if (picture.isNull("bedtime")) null else picture.getDouble("bedtime").toFloat()
    val taken = (picture.getDouble("morning").toFloat() - filled).coerceAtLeast(0f)
    val slices = if (upright) picture.optJSONArray("used").jsonItems().map { forgecoreColor(it.str("cause")) to it.getDouble("share").toFloat() }
                 else listOf(fill.copy(alpha = 0.25f) to taken)
    Canvas(modifier.clearAndSetSemantics {}) {
        val long = if (upright) size.height else size.width
        val short = if (upright) size.width else size.height
        val line = (if (upright) 2.dp else 1.5.dp).toPx(); val wall = line + (if (upright) 4.dp else 2.5.dp).toPx()
        val gap = 2.dp.toPx(); val cap = (if (upright) 6.dp else 3.dp).toPx(); val radius = short * (if (upright) 0.24f else 0.36f)
        val shell = colors.textSecondary.copy(alpha = 0.45f)
        val inner = long - cap - gap - 2 * wall
        /** A box from [from] to [to] along the battery, counted from its empty end, and from [inset] across it. */
        fun box(from: Float, to: Float, inset: Float) =
            if (upright) Rect(inset, long - to, short - inset, long - from) else Rect(from, inset, to, short - inset)
        fun round(r: Rect, corner: Float, color: Color) = drawRoundRect(color, r.topLeft, r.size, CornerRadius(corner))
        box(0f, long - cap - gap, 0f).deflate(line / 2).let {
            drawRoundRect(shell, it.topLeft, it.size, CornerRadius(radius - line / 2), style = Stroke(line))
        }
        round(box(long - cap, long, short * 0.32f), cap / 2, shell)
        val cells = Path().apply { addRoundRect(RoundRect(box(wall, wall + inner, wall), CornerRadius(radius - wall))) }
        clipPath(cells) {
            var at = wall
            (listOf(fill to filled) + slices).forEach { (color, share) ->
                val end = at + inner * share
                if (end - gap > at) box(at, end - gap, wall).let { drawRect(color, it.topLeft, it.size) }
                at = end
            }
        }
        if (evening != null && filled - evening > 0.02f) {
            val at = wall + inner * evening
            round(box(at, at + 2.dp.toPx(), wall + (if (upright) 12.dp else 3.dp).toPx()), 1.dp.toPx(), colors.onAccent.copy(alpha = 0.75f))
        }
    }
}

/** Forgecore under the rings on Today, on the page's own reading, while it is switched on. Without any night it says nothing. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun ForgecoreOnToday(onOpen: () -> Unit) {
    if (!pageReady("forgecore") || !ForgeExtras.isOn(LocalContext.current, ForgeExtras.FORGECORE)) return
    ReadsForgecore()
    val a = ForgecoreReading.answer
    if (a?.str("missing") == "night") return
    val reading = a?.optJSONObject("reading")
    // One line: the battery, its name and where it stands. Everything else is on its page (owner 2026-12-31).
    ForgeCard(Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onOpen)) {
        Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) { }, verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            if (reading != null && a != null) ForgecoreBattery(a, Modifier.size(52.dp, 22.dp))
            Column(Modifier.weight(1f)) {
                Text(MoreDest.Forgecore.pageTitle(), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
                val why = when {
                    a == null && ForgecoreReading.failed -> StudioText.t("This could not be read.")
                    a != null && reading == null -> a.str("text")
                    else -> null
                }
                why?.let { Text(it, style = Forge.type.caption, color = Forge.colors.textSecondary) }
            }
            if (reading != null) ForgeFigureText(a?.str("valueText").orEmpty(), forgeFigureStyle(22f), Forge.colors.text)
            else if (a == null && !ForgecoreReading.failed) CircularProgressIndicator(Modifier.size(18.dp), color = Forge.colors.textTertiary, strokeWidth = 2.dp)
            Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, contentDescription = null, tint = Forge.colors.textTertiary)
        }
    }
}
