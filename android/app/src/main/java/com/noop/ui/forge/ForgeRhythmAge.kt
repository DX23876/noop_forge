package com.noop.ui.forge

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.HourglassBottom
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.KeyboardArrowUp
import androidx.compose.material.icons.rounded.NorthEast
import androidx.compose.material.icons.rounded.WbTwilight
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.PathMeasure
import androidx.compose.ui.graphics.PathOperation
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.ChartFigure
import com.noop.core.CoreRead
import com.noop.core.CoreRhythmAge
import com.noop.core.StudioText
import com.noop.ui.ProfileStore
import com.noop.ui.forge.studio.SessionSheet
import com.noop.ui.legibleText
import com.noop.ui.rememberPoseStill
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.text.NumberFormat
import java.time.LocalDate
import java.time.LocalTime
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale
import kotlin.math.PI
import kotlin.math.ceil
import kotlin.math.cos
import kotlin.math.floor

/**
 * Fork (DX23876): the daily-rhythm screen, block for block as iOS's `RhythmAgeDetailView` (`RhythmAgePageBlock`): the
 * rhythm age, the day hour by hour against the study, two plain comparisons with the busiest window, the one step that
 * helps most, the history and what it all rests on. The shared core resolves every number and sentence.
 */
@Composable
internal fun ForgeRhythmAgePage(onBack: () -> Unit) {
    val context = LocalContext.current
    var output by remember { mutableStateOf<CoreRhythmAge.Output?>(null) }
    var loaded by remember { mutableStateOf(false) }
    var showsAbout by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        output = withContext(Dispatchers.IO) { CoreRead.open(context); CoreRhythmAge.snapshot() }
        loaded = true
    }
    val actualAge = remember { ProfileStore.from(context).age }
    if (showsAbout) RhythmAgeAboutSheet { showsAbout = false }
    SettingsColumn {
        PageTitle(stringResource(R.string.forge_rhythm_title), onBack)
        if (!loaded) {
            ForgePageLoading(3)
            return@SettingsColumn
        }
        val reading = output?.takeIf { it.state == "reading" }
        // The page's blocks stand in the core for both phones (`RhythmAgePageBlock`): no else here, so that none is left out.
        RhythmAgePageBlock.entries.forEach { block ->
            when (block) {
                RhythmAgePageBlock.Age -> if (reading != null) RhythmAgeFigure(reading, actualAge) else RhythmMissing(output)
                RhythmAgePageBlock.Day -> reading?.let { RhythmDay(it) }
                RhythmAgePageBlock.Facts -> reading?.let { RhythmFacts(it) }
                RhythmAgePageBlock.Lever -> reading?.lever?.let { RhythmLever(it) }
                RhythmAgePageBlock.Trend -> reading?.takeIf { it.history.size >= 2 }?.let { RhythmTrend(it.history) }
                RhythmAgePageBlock.About -> AgelessCard {
                    Text(StudioText.t("Beta, not a medical value"), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
                    Text(StudioText.t("About the rhythm age"), style = Forge.type.subhead, color = Forge.colors.accent,
                         modifier = Modifier.fillMaxWidth().clickable(role = Role.Button) { showsAbout = true }.heightIn(min = 44.dp).wrapContentHeight())
                }
            }
        }
    }
}

/** What the first rhythm age still waits for: the hours so far, or that no strap has written any. */
@Composable
private fun RhythmMissing(o: CoreRhythmAge.Output?) = AgelessCard {
    val hours = o?.takeIf { it.state == "collecting" }?.collectedHours
    if (hours != null) {
        Text(stringResource(R.string.forge_rhythm_collected, hours.toInt()), style = Forge.type.headline, color = Forge.colors.text)
        LinearProgressIndicator(progress = { (hours / 72).toFloat().coerceIn(0f, 1f) }, color = ThemeAge.young.resolve(),
                                trackColor = Forge.colors.inset, modifier = Modifier.fillMaxWidth())
        Text(stringResource(R.string.forge_rhythm_wear), style = Forge.type.subhead, color = Forge.colors.textSecondary)
    } else {
        RhythmIllustration(140.dp)
        Text(stringResource(R.string.forge_rhythm_empty), style = Forge.type.subhead, color = Forge.colors.textSecondary)
    }
}

@Composable
private fun RhythmAgeFigure(o: CoreRhythmAge.Output, actualAge: Int) {
    val actual = maxOf(actualAge, 1)
    Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.Bottom) {
        Text(one(actual + (o.advance ?: 0.0)), style = Forge.type.heroNumber, color = Forge.sceneInk.text, modifier = Modifier.weight(1f))
        Column(Modifier.padding(bottom = 6.dp), horizontalAlignment = Alignment.End) {
            Text(StudioText.t("Rhythm age · last 7 days"), style = Forge.type.footnote, color = Forge.sceneInk.secondary)
            Text(StudioText.t("Calendar age %lld", actual), style = Forge.type.footnote, color = Forge.sceneInk.secondary)
        }
    }
}

/** The week's average movement per hour as 24 bars, the study's typical day as a dashed line. No figures on the axis:
 *  movement has no everyday unit, so a touched hour reads against that typical day. */
@Composable
private fun RhythmDay(o: CoreRhythmAge.Output) = AgelessCard {
    val colors = Forge.colors
    val young = ThemeAge.young.resolve()
    val line = colors.textSecondary
    val title = StudioText.t("Movement per hour, average of the week")
    Text(StudioText.t("Your day"), style = Forge.type.title2, color = colors.text)
    Text(title, style = Forge.type.footnote, color = colors.textSecondary)
    val top = maxOf(1.0, (o.hourly.filterNotNull() + o.typical).maxOrNull() ?: 1.0) * 1.05
    val percent = remember { NumberFormat.getPercentInstance(Locale.getDefault()) }
    ReadableChart(24, { h -> o.hourly.getOrNull(h)?.let { ChartReading(percent.format(it / maxOf(o.typical.getOrElse(h) { 0.0 }, 0.01)), hour(h)) } },
                  young, o, rest = null, y = { h -> o.hourly.getOrNull(h)?.let { (size.height * (1 - it / top)).toFloat() } }) { reads ->
        Canvas(Modifier.fillMaxWidth().height(150.dp).then(reads).spokenChart(title, o.hourly.filterNotNull())) {
            val slot = size.width / 24
            o.hourly.forEachIndexed { h, v ->
                if (v != null) drawRoundRect(young, Offset(slot * (h + 0.12f), (size.height * (1 - v / top)).toFloat()),
                                             Size(slot * 0.76f, (size.height * v / top).toFloat()), CornerRadius(2.dp.toPx()))
            }
            drawPath(monotonePath(o.typical.mapIndexed { h, v -> Offset(slot * (h + 0.5f), (size.height * (1 - v / top)).toFloat()) }), line,
                     style = Stroke(1.5.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 4.dp.toPx()))))
        }
    }
    Row(Modifier.fillMaxWidth().clearAndSetSemantics { }, horizontalArrangement = Arrangement.SpaceBetween) {
        listOf(0, 6, 12, 18, 24).forEach { Text(hour(it), style = Forge.type.caption, color = colors.textSecondary) }
    }
    Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space4), verticalAlignment = Alignment.CenterVertically) {
        Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(10.dp).clip(RoundedCornerShape(2.dp)).background(young))
            Text(StudioText.t("You"), style = Forge.type.caption, color = colors.textSecondary)
        }
        Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
            Canvas(Modifier.size(16.dp, 2.dp)) {
                drawLine(line, Offset(0f, size.height / 2), Offset(size.width, size.height / 2), 1.5.dp.toPx(),
                         pathEffect = PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 3.dp.toPx())))
            }
            Text(StudioText.t("Typical day in the study"), style = Forge.type.caption, color = colors.textSecondary)
        }
    }
    o.daySentence?.let { Text(it, style = Forge.type.body, color = colors.text) }
}

@Composable
private fun RhythmFacts(o: CoreRhythmAge.Output) = AgelessCard {
    val less = R.string.forge_rhythm_less; val same = R.string.forge_rhythm_like_most; val more = R.string.forge_rhythm_more
    Fact(R.string.forge_rhythm_contrast, listOf(R.string.forge_rhythm_hardly, same, R.string.forge_rhythm_clear).getOrNull(o.contrastLevel ?: -1)?.let { stringResource(it) })
    Fact(R.string.forge_rhythm_movement, listOf(less, same, more).getOrNull(o.movementLevel ?: -1)?.let { stringResource(it) })
    Fact(R.string.forge_rhythm_most_active, o.busiestStart?.let { stringResource(R.string.forge_rhythm_window, hour(it), hour(it + 3)) })
}

@Composable
private fun Fact(label: Int, value: String?) {
    if (value == null) return
    Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        Text(stringResource(label), style = Forge.type.subhead, color = Forge.colors.textSecondary, modifier = Modifier.weight(1f))
        Text(value, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
    }
}

@Composable
private fun RhythmLever(lever: String) {
    val young = ThemeAge.youngDeep.resolve().legibleText()
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(ForgeMetrics.cardRadius)).background(ThemeAge.young.resolve().copy(alpha = 0.14f))
               .padding(ForgeMetrics.space4).semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(stringResource(R.string.forge_rhythm_helps), style = Forge.type.headline, color = young)
        Text(lever, style = Forge.type.body, color = young)
    }
}

@Composable
private fun RhythmTrend(history: List<Pair<String, Double>>) = AgelessCard {
    val colors = Forge.colors
    val tint = ThemeAge.young.resolve()
    val surface = colors.surface
    val rule = colors.textSecondary
    val values = history.map { it.second }
    val lo = floor(minOf(0.0, values.min())) - 1
    val hi = ceil(maxOf(0.0, values.max())) + 1
    val day = remember { DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(Locale.getDefault()) }
    val said = history.map { signedYears(it.second) }
    fun date(i: Int) = runCatching { LocalDate.parse(history[i].first).format(day) }.getOrDefault(history[i].first)
    Text(stringResource(R.string.forge_ageless_over_time), style = Forge.type.title2, color = colors.text)
    ReadableChart(history.size, { i -> said.getOrNull(i)?.let { ChartReading(it, date(i)) } }, tint, history, edges = true,
                  y = { i -> history.getOrNull(i)?.let { (size.height * (hi - it.second) / (hi - lo)).toFloat() } }) { reads ->
        Canvas(Modifier.fillMaxWidth().height(160.dp).then(reads)
                   .spokenChart(StudioText.t("Rhythm age by day, in years older or younger than you; dashed line is your actual age"), values, ChartFigure.Number(1))) {
            fun y(v: Double) = (size.height * (hi - v) / (hi - lo)).toFloat()
            drawLine(rule, Offset(0f, y(0.0)), Offset(size.width, y(0.0)), 1.5.dp.toPx(),
                     pathEffect = PathEffect.dashPathEffect(floatArrayOf(5.dp.toPx(), 4.dp.toPx())))
            forgeTrendLine(values.mapIndexed { i, v -> Offset(size.width * i / (values.size - 1), y(v)) }, tint, surface, floor = null)
        }
    }
    Row(Modifier.fillMaxWidth().clearAndSetSemantics { }, horizontalArrangement = Arrangement.SpaceBetween) {
        listOf(0, history.lastIndex).forEach { Text(date(it), style = Forge.type.caption, color = colors.textSecondary) }
    }
    Text(stringResource(R.string.forge_rhythm_over_time_note), style = Forge.type.caption, color = colors.textSecondary)
}

private const val RHYTHM_PAPER = "https://doi.org/10.1038/s41746-024-01111-x"
/** Cited as published, never translated. */
private const val RHYTHM_CITATION = "Shim, Fleisch & Barata, npj Digital Medicine 2024"

/** iOS's `RhythmAgeAboutSheet`: the short story, how it differs from AgeLess, the study and the calculation folded away. */
@Composable
private fun RhythmAgeAboutSheet(onDismiss: () -> Unit) {
    val colors = Forge.colors
    val uri = LocalUriHandler.current
    var method by remember { mutableStateOf(false) }
    SessionSheet(stringResource(R.string.forge_rhythm_title), onDismiss, trailing = StudioText.t("Done") to onDismiss) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space5)) {
            RhythmIllustration(180.dp)
            Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                Text(stringResource(R.string.forge_rhythm_title), style = Forge.type.title1, color = colors.text)
                Text(StudioText.t("How young does your daily rhythm keep you?"), style = Forge.type.headline, color = colors.chargeInk)
            }
            Text(StudioText.t("Your strap feels every move you make. Over a week that shows how much you move, how clearly your days stand out from your nights and when you are most active. A large study turned exactly this rhythm into an age."),
                 style = Forge.type.body, color = colors.textSecondary)
            AboutSection("Small changes count", "Getting up for a few minutes every hour already shows in your rhythm.")
            AgelessCard {
                Text(StudioText.t("Two views of your age"), style = Forge.type.headline, color = colors.text)
                RhythmView(Icons.Rounded.HourglassBottom, StudioText.t("AgeLess"), StudioText.t("Adds up nine habits, from sleep to fitness, each measured against its own large study. Shows which habit helps you most."))
                RhythmView(Icons.Rounded.WbTwilight, StudioText.t("Rhythm age"), StudioText.t("One model, built from the movement of 53,218 people and tested as a whole. Looks only at how your day moves and needs nothing but your strap."))
            }
            AboutSection("Why the two can differ", "AgeLess counts your steps. The rhythm age also sees the hours between your walks. If you walk a lot but sit for long stretches in between, AgeLess rates you well and the rhythm age less so.")
            AgelessCard {
                AboutSection("Built on science", "Built from a week of wrist movement of 53,218 people aged 40 to 69 in the UK Biobank, then tested on further people in the UK and the US. Tap to read the study.")
                Row(Modifier.fillMaxWidth().clickable(role = Role.Button) { runCatching { uri.openUri(RHYTHM_PAPER) } }.heightIn(min = 44.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(StudioText.t("Rhythm age"), style = Forge.type.subhead.copy(fontWeight = FontWeight.Medium), color = colors.text)
                        Text(RHYTHM_CITATION, style = Forge.type.caption, color = colors.textSecondary)
                    }
                    Icon(Icons.Rounded.NorthEast, null, tint = colors.chargeInk, modifier = Modifier.size(16.dp))
                }
            }
            AgelessCard {
                Row(Modifier.fillMaxWidth().clickable(role = Role.Button) { method = !method }, verticalAlignment = Alignment.CenterVertically) {
                    Text(StudioText.t("How it's calculated"), style = Forge.type.headline, color = colors.text, modifier = Modifier.weight(1f))
                    Icon(if (method) Icons.Rounded.KeyboardArrowUp else Icons.Rounded.KeyboardArrowDown, null, tint = colors.textTertiary)
                }
                if (method) {
                    val quiet = Forge.type.subhead
                    Text(StudioText.t("Forge draws a smooth 24-hour curve through every minute of the last seven days. Its average height is your movement over the day and its swing the difference between day and night. The study's model turns these, the time the curve peaks and your age into years."), style = quiet, color = colors.textSecondary)
                    Text(StudioText.t("Your strap measures movement its own way. Forge translates it into the study's measure with a table built from one person's week of raw strap data, so for very active people the result may come out too low."), style = quiet, color = colors.textSecondary)
                    Text(StudioText.t("It needs three days of wear, day and night, without the same hours missing every day. Forge calculates it once a day on your device. Below age 40 it is a rough guide."), style = quiet, color = colors.textSecondary)
                }
            }
            Text(StudioText.t("Beta. Not a medical value."), style = Forge.type.caption, color = colors.textTertiary)
        }
    }
}

@Composable
private fun RhythmView(icon: ImageVector, title: String, text: String) {
    Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        Icon(icon, null, tint = Forge.colors.chargeInk, modifier = Modifier.size(22.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(title, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
            Text(text, style = Forge.type.subhead, color = Forge.colors.textSecondary)
        }
    }
}

/** iOS's `RhythmIllustration`: a day as a wave over the horizon, moons in its troughs and the sun at its top. It draws
 *  itself in once; Reduce motion shows it whole. */
@Composable
private fun RhythmIllustration(height: Dp) {
    val still = rememberPoseStill()
    val drawn = remember { Animatable(if (still) 1f else 0f) }
    LaunchedEffect(still) { if (still) drawn.snapTo(1f) else drawn.animateTo(1f, tween(1_600, easing = FastOutSlowInEasing)) }
    val young = ThemeAge.young.resolve()
    val deep = ThemeAge.youngDeep.resolve()
    val warm = ThemeAge.old.resolve()
    val horizon = Forge.colors.textTertiary.copy(alpha = 0.35f)
    Canvas(Modifier.fillMaxWidth().height(height).clip(RoundedCornerShape(ForgeMetrics.cardRadius)).background(Forge.colors.surface)
               .clearAndSetSemantics { }) {
        val w = size.width
        val h = size.height
        val shown = drawn.value
        drawRect(Brush.radialGradient(listOf(warm.copy(alpha = 0.22f), warm.copy(alpha = 0f)), Offset(w * 0.5f, h * 0.3f), w * 0.35f))
        drawRect(Brush.radialGradient(listOf(deep.copy(alpha = 0.22f), deep.copy(alpha = 0f)), Offset(w * 0.12f, h * 0.75f), w * 0.3f))
        drawLine(horizon, Offset(w * 0.06f, h * 0.62f), Offset(w * 0.94f, h * 0.62f), 1.dp.toPx(),
                 pathEffect = PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 4.dp.toPx())))
        val wave = Path().apply {
            for (i in 0..120) {
                val t = i / 120f
                val y = 0.5f + 0.32f * cos(2 * PI * (t - 0.5)).toFloat()
                val at = Offset(w * (0.06f + 0.88f * t), h * (1 - y) - h * 0.06f)
                if (i == 0) moveTo(at.x, at.y) else lineTo(at.x, at.y)
            }
        }
        val measure = PathMeasure().apply { setPath(wave, false) }
        val part = Path().also { measure.getSegment(0f, measure.length * shown, it, true) }
        drawPath(part, Brush.horizontalGradient(listOf(deep, young, deep)), style = Stroke(4.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
        if (shown > 0.5f) drawCircle(warm, h * 0.065f, Offset(w * 0.5f, h * 0.12f))
        val r = h * 0.05f
        fun disc(c: Offset, radius: Float) = Path().apply { addOval(Rect(c, radius)) }
        for (x in listOf(0.12f, 0.88f)) {
            val c = Offset(w * x, h * 0.9f)
            drawPath(Path.combine(PathOperation.Difference, disc(c, r), disc(Offset(c.x + r * 0.6f, c.y - r * 0.35f), r * 0.9f)), deep.copy(alpha = 0.85f * shown))
        }
    }
}

private fun one(v: Double): String =
    NumberFormat.getNumberInstance(Locale.getDefault()).apply { minimumFractionDigits = 1; maximumFractionDigits = 1 }.format(v)

/** An hour in the reader's own clock style. */
private fun hour(h: Int): String =
    LocalTime.of(h % 24, 0).format(DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT).withLocale(Locale.getDefault()))
