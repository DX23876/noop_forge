package com.noop.ui.forge

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import com.noop.core.CoreAgeLess
import com.noop.core.StudioText
import com.noop.ui.rememberPoseStill
import kotlinx.coroutines.delay
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.floor
import kotlin.math.pow
import kotlin.math.sin

/*
 * Fork (DX23876): the pictures of the AgeLess pages, drawn as the iPhone draws them: the open ring with the gap
 * (`ForgeAgeEmber`), the aging speed on its ticks (`ForgeAgingSpeed`) and a measure on its curve (`ForgeDriverScale`).
 * Every figure comes resolved from the shared core. Analysis migration required: no.
 */

/** The wash of a tinted capsule or disc (iOS `ForgeOpacity.wash`). */
internal const val AGELESS_WASH = 0.16f

/** Years off in the Charge ink, years on in the Effort ink. */
@Composable
internal fun ageColor(years: Double): Color = if (years <= 0) Forge.colors.chargeInk else Forge.colors.effortInk

@Composable
internal fun ageTint(years: Double): Color = if (years <= 0) Forge.colors.charge else Forge.colors.effort

/** How far the ring runs from the top to either open end. */
private const val HALF_SPAN = 140.0 * PI / 180
private const val STRANDS = 14
private const val STRAND_STEPS = 100

/** The verdict as one sentence, said in place of the picture (iOS `headlineText`). */
internal fun ageLessHeadline(week: CoreAgeLess.Week): String {
    val gap = week.age - week.actualAge
    return when {
        abs(gap) < 0.5 -> StudioText.t("Your body is keeping pace with your birthday.")
        gap < 0 -> StudioText.t("Your body is running about %@ years younger than your birthday.", ageLessYears(abs(gap)))
        else -> StudioText.t("Your body is running about %@ years older than your birthday.", ageLessYears(abs(gap)))
    }
}

/**
 * iOS's `ForgeAgeEmber`: the gap between the AgeLess age and the birthday age as one figure inside an open ring. Zero is
 * at the top; the ring runs left for years younger and right for years older. Fine strands flow from the top to the
 * point the gap reaches; a hollow dashed marker shows where six more months at the current pace lead. [compact] and
 * under Reduce motion it is one resting arc. [held] rests the strands while the page moves.
 */
@Composable
internal fun ForgeAgeEmber(week: CoreAgeLess.Week, modifier: Modifier = Modifier, compact: Boolean = false,
                           held: () -> Boolean = { false }) {
    val gap = week.age - week.actualAge
    val projectedGap = week.projectedAge?.let { it - week.actualAge }
    val still = compact || rememberPoseStill()
    val seconds = remember { mutableDoubleStateOf(0.0) }
    val resting by rememberUpdatedState(held)
    if (!still) LaunchedEffect(Unit) {
        var last = withFrameNanos { it }
        while (true) {
            // About thirty pictures a second: slow waves need no more.
            delay(24)
            withFrameNanos { now ->
                if (!resting()) seconds.doubleValue += minOf(now - last, 100_000_000L) / 1e9
                last = now
            }
        }
    }
    val colors = Forge.colors
    val tint = ageTint(gap)
    val ink = ageColor(gap)
    val measurer = rememberTextMeasurer()
    val small = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold, color = Forge.sceneInk.secondary)
    val onCard = small.copy(color = colors.textSecondary)
    val zero = remember(small, onCard, compact) { measurer.measure("0", if (compact) onCard else small) }
    val youngerWord = StudioText.t("younger")
    val olderWord = StudioText.t("older")
    val left = remember(youngerWord, small) { measurer.measure(youngerWord, small) }
    val right = remember(olderWord, small) { measurer.measure(olderWord, small) }
    val spoken = ageLessHeadline(week)
    val track = colors.divider
    val lit = colors.onDark
    Box(modifier.fillMaxWidth().height(if (compact) 126.dp else 330.dp)
            .clearAndSetSemantics { contentDescription = spoken }, contentAlignment = Alignment.Center) {
        Canvas(Modifier.fillMaxSize()) {
            val k = if (compact) 0.62f else 1f
            val radius = minOf(size.width / 2 - (if (compact) 22 else 34).dp.toPx(), 118.dp.toPx() * k)
            val c = Offset(size.width / 2, radius + (if (compact) 24 else 52).dp.toPx())
            val sign = if (gap <= 0) -1.0 else 1.0
            val end = ringAngle(gap)
            drawCircle(Brush.radialGradient(listOf(tint.copy(alpha = 0.16f), tint.copy(alpha = 0f)), c, radius), radius, c)
            drawRingArc(track, c, radius, -HALF_SPAN, HALF_SPAN, 2.5.dp.toPx())
            if (still) drawGauge(tint, lit, c, radius, sign * end, (if (compact) 9 else 14).dp.toPx())
            else drawRibbon(tint, lit, c, radius, sign, end, seconds.doubleValue)
            projectedGap?.let {
                val m = ringPoint(c, radius, (if (it <= 0) -1 else 1) * ringAngle(it))
                drawCircle(ink, 6.5.dp.toPx(), m, style = Stroke(1.6.dp.toPx(),
                    pathEffect = PathEffect.dashPathEffect(floatArrayOf(2.5.dp.toPx(), 2.5.dp.toPx()))))
            }
            centred(zero, ringPoint(c, radius + 20.dp.toPx(), 0.0))
            if (!compact) {
                val l = ringPoint(c, radius, -HALF_SPAN)
                val r = ringPoint(c, radius, HALF_SPAN)
                centred(left, Offset(l.x + 8.dp.toPx(), l.y + 22.dp.toPx()))
                centred(right, Offset(r.x - 8.dp.toPx(), r.y + 22.dp.toPx()))
            }
        }
        Column(Modifier.widthIn(max = if (compact) 92.dp else 190.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Text(ageLessYears(abs(gap)), maxLines = 1, color = if (compact) colors.text else Forge.sceneInk.text,
                 style = Forge.type.title1.copy(fontSize = if (compact) ForgeDisplaySize.display else ForgeDisplaySize.ring,
                                                lineHeight = if (compact) ForgeDisplaySize.display else ForgeDisplaySize.ring,
                                                fontWeight = FontWeight.Light, fontFeatureSettings = "tnum"))
            Text(when {
                     abs(gap) < 0.5 -> StudioText.t("years from your birthday")
                     gap <= 0 -> StudioText.t("years younger")
                     else -> StudioText.t("years older")
                 },
                 style = (if (compact) Forge.type.caption else Forge.type.body.copy(fontSize = ForgeDisplaySize.stat))
                     .copy(fontWeight = FontWeight.SemiBold), color = ink, textAlign = androidx.compose.ui.text.style.TextAlign.Center)
        }
    }
}

/** Years of gap as an angle from the top. It saturates, so a large gap still fits the ring and a small one stays visible. */
private fun ringAngle(years: Double): Double = maxOf(0.14, (1 - exp(-abs(years) / 3.5)) * HALF_SPAN)

/** A point on the ring [a] radians from the top (positive to the right), [r] out from the centre. */
private fun ringPoint(c: Offset, r: Float, a: Double) = Offset(c.x + (sin(a) * r).toFloat(), c.y - (cos(a) * r).toFloat())

private fun DrawScope.centred(text: TextLayoutResult, at: Offset) =
    drawText(text, topLeft = Offset(at.x - text.size.width / 2f, at.y - text.size.height / 2f))

private fun DrawScope.drawRingArc(color: Color, c: Offset, radius: Float, from: Double, to: Double, width: Float, brush: Brush? = null) {
    val start = Math.toDegrees(minOf(from, to)).toFloat() - 90f
    val sweep = Math.toDegrees(abs(to - from)).toFloat()
    val corner = Offset(c.x - radius, c.y - radius)
    val box = Size(radius * 2, radius * 2)
    val stroke = Stroke(width, cap = StrokeCap.Round)
    if (brush != null) drawArc(brush, start, sweep, false, corner, box, style = stroke)
    else drawArc(color, start, sweep, false, corner, box, style = stroke)
}

/** The resting picture: one clean arc from zero to the gap with a lit tip. */
private fun DrawScope.drawGauge(tint: Color, lit: Color, c: Offset, radius: Float, end: Double, line: Float) {
    for ((w, a) in listOf(3.2f to 0.05f, 2.3f to 0.08f, 1.6f to 0.12f))
        drawRingArc(tint.copy(alpha = a), c, radius, 0.0, end, line * w)
    val tip = ringPoint(c, radius, end)
    drawRingArc(tint, c, radius, 0.0, end, line,
                Brush.linearGradient(listOf(tint.copy(alpha = 0.55f), tint), ringPoint(c, radius, 0.0), tip))
    drawCircle(lit.copy(alpha = 0.9f), line * 0.28f, tip)
}

/** A stable pseudo-random value in 0..<1 per strand and channel. */
private fun unit(k: Int, channel: Double): Double = (sin((k + 1) * channel) * 43758.5453).let { it - floor(it) }

/** The moving picture: fine strands that leave the top together, fan out on slow wide waves and gather at the tip. */
private fun DrawScope.drawRibbon(tint: Color, lit: Color, c: Offset, radius: Float, sign: Double, end: Double, t: Double) {
    val breath = sin(t * 0.3) * 0.5 + 0.5
    val strands = List(STRANDS) { k ->
        val f = 0.55 + 0.9 * unit(k, 12.9898)
        val phase = unit(k, 37.719) * 2 * PI
        val drift = 0.16 + 0.22 * unit(k, 53.17)
        val f2 = 1.4 + 1.2 * unit(k, 78.233)
        val phase2 = unit(k, 93.989) * 2 * PI
        val drift2 = 0.12 + 0.16 * unit(k, 29.43)
        val amp = radius * (0.07 + 0.10 * unit(k, 61.7))
        val amp2 = radius * 0.02
        Path().apply {
            for (i in 0..STRAND_STEPS) {
                val s = i.toDouble() / STRAND_STEPS
                val envelope = sin(PI * s.pow(0.8)).coerceAtLeast(0.0).pow(1.1) * (0.75 + 0.25 * breath)
                val wave = amp * sin(2 * PI * f * s + phase + t * drift) + amp2 * sin(2 * PI * f2 * s + phase2 - t * drift2)
                val p = ringPoint(c, (radius + wave * envelope).toFloat(), sign * s * end)
                if (i == 0) moveTo(p.x, p.y) else lineTo(p.x, p.y)
            }
        }
    }
    fun line(width: Float) = Stroke(width, cap = StrokeCap.Round, join = StrokeJoin.Round)
    val tip = ringPoint(c, radius, sign * end)
    val top = ringPoint(c, radius, 0.0)
    val along = Brush.linearGradient(listOf(tint.copy(alpha = 0.5f), tint.copy(alpha = 0.95f)), top, tip)
    val pale = Brush.linearGradient(listOf(lit.copy(alpha = 0.25f), lit.copy(alpha = 0.7f)), top, tip)
    listOf(34, 24, 15).forEachIndexed { i, w ->
        for (k in 0 until STRANDS step 4) drawPath(strands[k], tint.copy(alpha = 0.035f + 0.01f * i), style = line(w.dp.toPx()))
    }
    for ((w, a) in listOf(78 to 0.02f, 66 to 0.02f, 54 to 0.025f, 44 to 0.03f, 34 to 0.035f))
        drawRingArc(tint.copy(alpha = a), c, radius, 0.0, sign * end, w.dp.toPx())
    for (i in 0 until 46) {
        val speed = 0.012 + 0.02 * unit(i, 3.7)
        val s = (unit(i, 11.3) + t * speed) % 1.0
        val spread = (unit(i, 23.9) - 0.5) * radius * 0.34
        val sway = sin(t * (0.2 + 0.3 * unit(i, 5.1)) + unit(i, 8.8) * 6.28) * radius * 0.03
        val fade = sin(PI * s).coerceAtLeast(0.0).pow(0.8)
        val twinkle = 0.65 + 0.35 * sin(t * (0.6 + unit(i, 9.1)) + i)
        drawCircle((if (i % 3 == 0) lit else tint).copy(alpha = (0.75 * fade * twinkle).toFloat().coerceIn(0f, 1f)),
                   (1.3 + 2.4 * unit(i, 41.3)).dp.toPx(), ringPoint(c, (radius + spread + sway).toFloat(), sign * s * end))
    }
    strands.forEachIndexed { k, path ->
        val width = (0.8 + 0.9 * unit(k, 7.7)).toFloat()
        drawPath(path, tint.copy(alpha = 0.14f), style = line((width + 3).dp.toPx()))
        drawPath(path, if (k % 3 == 0) pale else along, style = line(width.dp.toPx()))
    }
    drawCircle(Brush.radialGradient(listOf(tint.copy(alpha = 0.6f), tint.copy(alpha = 0f)), tip, 16.dp.toPx()), 16.dp.toPx(), tip)
    drawCircle(tint, 3.5.dp.toPx(), tip)
}

/** "0.8×", with a real minus. */
internal fun paceText(pace: Double): String = ageLessNumber(pace, 1).replace('-', '−') + "×"

/** "Slowing": the pace class as a word (iOS `HealthspanSection.paceState`, capitalised). */
internal fun paceState(paceClass: String?): String = StudioText.t(when (paceClass) {
    "reversing" -> "REVERSING"
    "slowing" -> "SLOWING"
    "accelerating" -> "ACCELERATING"
    else -> "STEADY"
}).lowercase(java.util.Locale.getDefault()).replaceFirstChar { it.titlecase(java.util.Locale.getDefault()) }

/** The pace in words: how many years of ageing one calendar year brings at the current habits. */
internal fun paceSentence(week: CoreAgeLess.Week, pace: Double): String = StudioText.t(when (week.paceClass) {
    "reversing" -> "Your age is running backwards: %@ years per calendar year"
    "slowing" -> "You are ageing more slowly: %@ years per calendar year"
    "accelerating" -> "You are ageing faster: %@ years per calendar year"
    else -> "You are ageing with the calendar: %@ years per year"
}, ageLessNumber(abs(pace), 1))

/** iOS's `ForgeAgingSpeed`: one figure on a tick scale from −1.0× to 3.0× with the calendar's 1.0× in the middle. */
@Composable
internal fun ForgeAgingSpeed(week: CoreAgeLess.Week, pace: Double) {
    val colors = Forge.colors
    val good = pace < 1
    val ink = if (good) colors.chargeInk else colors.effortInk
    val slow = colors.charge
    val fast = colors.effort
    val middle = colors.textTertiary
    val marker = colors.text
    AgelessCard {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AgelessLabel(StudioText.t("Aging speed"), Modifier.weight(1f))
            AgelessChip(paceState(week.paceClass), ink, if (good) slow else fast)
        }
        Text(paceText(pace), color = ink, style = Forge.type.title1.copy(fontSize = ForgeDisplaySize.hero,
                                                                        fontWeight = FontWeight.Light, fontFeatureSettings = "tnum"))
        Canvas(Modifier.fillMaxWidth().height(30.dp)) {
            for (i in 0..40) {
                val major = i % 10 == 0
                val h = (if (major) 22 else 14).dp.toPx()
                val tone = if (i < 20) slow else if (i == 20) middle else fast
                drawRoundRect(tone.copy(alpha = if (major) 0.95f else 0.55f),
                              Offset(i / 40f * size.width - 1.dp.toPx(), size.height - h), Size(2.dp.toPx(), h), CornerRadius(1.dp.toPx()))
            }
            val x = ((pace.coerceIn(-1.0, 3.0) + 1) / 4).toFloat() * size.width
            drawRoundRect(marker, Offset(x - 2.dp.toPx(), 0f), Size(4.dp.toPx(), size.height), CornerRadius(2.dp.toPx()))
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            listOf(-1.0, 1.0, 3.0).forEach { Text(paceText(it), style = Forge.type.captionNumber, color = colors.textTertiary) }
        }
        Text(StudioText.t("1.0× is ageing in real time."), style = Forge.type.caption, color = colors.textTertiary)
        Text(paceSentence(week, pace), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = colors.text)
        week.projectedAge?.let {
            Text(StudioText.t("In 6 months: %@ if the last 30 days continue", ageLessYears(it)), style = Forge.type.body,
                 color = colors.textSecondary)
        }
    }
}

/** A tick of a measure's curve: deeper the more years it takes off or adds. */
private fun tickColor(years: Double, most: Double, least: Double, off: Color, on: Color, none: Color): Color = when {
    abs(years) < 0.02 -> none
    years > 0 -> on.copy(alpha = (0.3 + 0.7 * minOf(1.0, years / most)).toFloat())
    else -> off.copy(alpha = (0.3 + 0.7 * minOf(1.0, -years / least)).toFloat())
}

private fun DrawScope.drawTicks(ticks: List<Double>, top: Float, height: Float, off: Color, on: Color, none: Color) {
    if (ticks.isEmpty()) return
    val most = maxOf(0.3, ticks.max())
    val least = maxOf(0.3, -ticks.min())
    val gap = 2.dp.toPx()
    val w = ((size.width - gap * (ticks.size - 1)) / ticks.size).coerceAtLeast(1f)
    ticks.forEachIndexed { i, years ->
        drawRoundRect(tickColor(years, most, least, off, on, none), Offset(i * (w + gap), top), Size(w, height),
                      CornerRadius(minOf(2.dp.toPx(), w / 2)))
    }
}

/** iOS's `ForgeDriverScale(compact: true)`: a list row's slim curve with one knob where the six-month average stands. */
@Composable
internal fun ForgeDriverScaleSlim(measure: CoreAgeLess.Measure, position: Double) {
    val colors = Forge.colors
    val off = colors.charge
    val on = colors.effort
    val none = colors.divider
    val card = colors.surface
    val knob = colors.text
    Canvas(Modifier.fillMaxWidth().height(16.dp).clearAndSetSemantics { }) {
        drawTicks(measure.ticks, 3.dp.toPx(), 10.dp.toPx(), off, on, none)
        val at = Offset((size.width * position.toFloat()).coerceIn(8.dp.toPx(), maxOf(8.dp.toPx(), size.width - 8.dp.toPx())), size.height / 2)
        drawCircle(card, 8.dp.toPx(), at)
        drawCircle(knob, 5.dp.toPx(), at)
    }
}

/** iOS's full `ForgeDriverScale`: the last 30 days above the curve, the six-month average the age uses below it. */
@Composable
internal fun ForgeDriverScale(measure: CoreAgeLess.Measure, detail: CoreAgeLess.Detail) {
    val value = detail.valueText ?: return
    val position = detail.position ?: return
    val colors = Forge.colors
    val measurer = rememberTextMeasurer()
    val strong = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold, color = colors.text)
    val quiet = Forge.type.caption.copy(color = colors.textSecondary)
    val nowWord = StudioText.t("now")
    val sixWord = StudioText.t("six-month average")
    val spoken = (listOf(value, sixWord) + detail.recentText?.let { listOf(it, nowWord) }.orEmpty()).joinToString(", ")
    val off = colors.charge
    val on = colors.effort
    val none = colors.divider
    val mark = colors.text
    Column(Modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = spoken }, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Canvas(Modifier.fillMaxWidth().height(78.dp)) {
            drawTicks(measure.ticks, 30.dp.toPx(), 12.dp.toPx(), off, on, none)
            fun marker(text: String, word: String, at: Double, above: Boolean) {
                val x = (size.width * at.toFloat()).coerceIn(0f, size.width)
                val tip = (if (above) 27 else 45).dp.toPx()
                val base = (if (above) 18 else 54).dp.toPx()
                drawPath(Path().apply {
                    moveTo(x, tip); lineTo(x - 5.dp.toPx(), base); lineTo(x + 5.dp.toPx(), base); close()
                }, mark)
                val v = measurer.measure(text, strong)
                val w = measurer.measure(word, quiet)
                val gap = 4.dp.toPx()
                val width = v.size.width + gap + w.size.width
                val left = (x - width / 2).coerceIn(0f, maxOf(0f, size.width - width))
                val y = (if (above) 6 else 68).dp.toPx()
                drawText(v, topLeft = Offset(left, y - v.size.height / 2f))
                drawText(w, topLeft = Offset(left + v.size.width + gap, y - w.size.height / 2f))
            }
            val recent = detail.recentText
            if (recent != null && detail.recentPosition != null) marker(recent, nowWord, detail.recentPosition, above = true)
            marker(value, sixWord, position, above = false)
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Text(measure.lowText, style = Forge.type.caption, color = colors.textTertiary)
            Text(measure.highText, style = Forge.type.caption, color = colors.textTertiary)
        }
    }
}
