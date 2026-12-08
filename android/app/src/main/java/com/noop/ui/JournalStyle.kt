package com.noop.ui

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Bedtime
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Coffee
import androidx.compose.material.icons.rounded.DirectionsWalk
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.GridView
import androidx.compose.material.icons.rounded.LocalHospital
import androidx.compose.material.icons.rounded.Medication
import androidx.compose.material.icons.rounded.People
import androidx.compose.material.icons.rounded.Psychology
import androidx.compose.material.icons.rounded.Restaurant
import androidx.compose.material.icons.rounded.WaterDrop
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate as rotateDraw
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.noop.ui.forge.ForgeTokens

// The journal's look on Android (journal plan 2026-12-07), as the iPhone's JournalStyle and the parts of
// JournalDayCard: the card with its optional wash, the section label, the ring of what is answered, the no and yes
// switch, the drawn faces of the feeling scales and the journal's colours. Analysis migration required: no.

/** The radii of the journal's cards and tiles (`JournalStyle`). */
internal object JournalShape {
    val cardRadius = 22.dp
    val tileRadius = 16.dp
}

/** One section of the journal in its host's card, with an optional wash of the section's colour from the top. */
@Composable
internal fun JournalCard(modifier: Modifier = Modifier, wash: Color? = null, content: @Composable () -> Unit) {
    val shape = RoundedCornerShape(JournalShape.cardRadius)
    Box(modifier.fillMaxWidth().clip(shape).background(Palette.surfaceRaised)
        .then(if (wash != null) Modifier.background(Brush.verticalGradient(
            0f to wash.copy(alpha = 0.22f), 0.7f to wash.copy(alpha = 0f))) else Modifier)
        .padding(16.dp)) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) { content() }
    }
}

/** A quiet section label with its symbol in the section's colour. */
@Composable
internal fun JournalOverline(text: String, symbol: ImageVector? = null, tint: Color = Palette.textSecondary,
                             modifier: Modifier = Modifier) {
    Row(modifier.semantics(mergeDescendants = true) { heading() }, horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically) {
        if (symbol != null) Icon(symbol, contentDescription = null, tint = tint, modifier = Modifier.size(14.dp))
        Text(text.uppercase(), style = NoopType.footnote, fontWeight = FontWeight.SemiBold, letterSpacing = 1.4.sp,
            color = Palette.textSecondary)
    }
}

/** How much of the day is answered, as a glowing ring in the journal's colour. */
@Composable
internal fun JournalProgressRing(answered: Int, asked: Int, description: String) {
    val fraction by animateFloatAsState(if (asked > 0) (answered.toFloat() / asked).coerceAtMost(1f) else 0f,
        tween(500))
    val done = asked > 0 && answered >= asked
    val track = Palette.surfaceInset
    val amber = Palette.metricAmber
    val effort = Palette.effortColor
    Box(Modifier.size(52.dp).semantics(mergeDescendants = true) { contentDescription = description },
        contentAlignment = Alignment.Center) {
        Canvas(Modifier.size(52.dp)) {
            val stroke = 5.dp.toPx()
            val inset = stroke / 2
            val arc = Size(size.width - stroke, size.height - stroke)
            drawArc(track, 0f, 360f, false, Offset(inset, inset), arc, style = Stroke(stroke))
            if (fraction > 0f) {
                rotateDraw(-90f) {
                    // The arc in its sweep of amber and Effort, on the track and within it.
                    drawArc(Brush.sweepGradient(listOf(amber, effort, amber)), 0f, 360f * fraction, false,
                        Offset(inset, inset), arc, style = Stroke(stroke, cap = StrokeCap.Round))
                }
            }
        }
        if (done) {
            Icon(Icons.Rounded.Check, contentDescription = null, tint = effort, modifier = Modifier.size(22.dp))
        } else {
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Text(answered.toString(), style = NoopType.headline, color = Palette.textPrimary)
                Text(buildString { append('/'); append(asked) }, style = NoopType.footnote, color = Palette.textTertiary)
            }
        }
    }
}

/** The three answers a row's switch can hold. */
internal enum class JournalChoice { No, Open, Yes }

/**
 * No and yes side by side, the chosen one raised: what a tap does is always in view. Tapping the chosen side again
 * takes the answer back (the host decides). A suggestion shows its proposed answer with a dashed edge until it is
 * confirmed.
 */
@Composable
internal fun JournalAnswerSwitch(state: JournalChoice, suggested: Boolean, tint: Color, enabled: Boolean,
                                 noLabel: String, yesLabel: String, pick: (JournalChoice) -> Unit) {
    // Dark cards take a dark well, as on iOS; a light card takes a faint ink well instead of a grey slab.
    val well = if (Palette.surfaceRaised.luminance() < 0.5f) Color.Black.copy(alpha = 0.22f)
               else Palette.textPrimary.copy(alpha = 0.06f)
    Row(Modifier.clip(RoundedCornerShape(12.dp)).background(well).padding(2.dp)) {
        listOf(JournalChoice.No to noLabel, JournalChoice.Yes to yesLabel).forEach { (choice, label) ->
            val on = state == choice
            val shape = RoundedCornerShape(10.dp)
            val fill = when {
                !on -> Color.Transparent
                choice == JournalChoice.Yes -> tint.copy(alpha = 0.22f)
                else -> Palette.surfaceInset
            }
            Box(Modifier.size(width = 44.dp, height = 36.dp).clip(shape).background(fill)
                    .then(if (on && suggested) Modifier.dashedBorder(tint.copy(alpha = 0.8f), 10.dp) else Modifier)
                    .clickable(enabled = enabled) { pick(choice) }
                    .semantics { contentDescription = label; selected = on },
                contentAlignment = Alignment.Center) {
                Icon(if (choice == JournalChoice.Yes) Icons.Rounded.Check else Icons.Rounded.Close, contentDescription = null,
                    tint = when {
                        !on -> Palette.textSecondary
                        choice == JournalChoice.Yes -> tint
                        else -> Palette.textPrimary
                    },
                    modifier = Modifier.size(if (on) 18.dp else 16.dp))
            }
        }
    }
}

/** A dashed rounded edge, for a proposed answer or a detail still to fill in. */
internal fun Modifier.dashedBorder(color: Color, radius: Dp, width: Dp = 1.2.dp, dash: Float = 4f, gap: Float = 3f): Modifier =
    this.drawBehind {
        val w = width.toPx()
        drawRoundRect(color, topLeft = Offset(w / 2, w / 2), size = Size(size.width - w, size.height - w),
            cornerRadius = CornerRadius(radius.toPx()),
            style = Stroke(w, pathEffect = PathEffect.dashPathEffect(floatArrayOf(dash.dp.toPx(), gap.dp.toPx()))))
    }

/** The glyph for one step of a feeling scale: a drawn face for mood and the felt scales, the battery for energy. */
@Composable
internal fun JournalScaleGlyph(scale: String, step: Int, color: Color) {
    val i = (step - 1).coerceIn(0, 4)
    if (scale == "energy") {
        JournalBattery(level = i / 4f, color = color)
        return
    }
    val curves = if (scale in JournalTint.lowIsGood) listOf(0.9f, 0.45f, 0f, -0.45f, -0.9f) else listOf(-0.9f, -0.45f, 0f, 0.45f, 0.9f)
    JournalFace(curves[i], wavy = scale == "tension" && i == 4, color = color)
}

/** A battery on its side, as on the iPhone: an outlined body, its cap and a fill from empty (0) to full (1). */
@Composable
private fun JournalBattery(level: Float, color: Color) {
    Canvas(Modifier.size(width = 26.dp, height = 22.dp)) {
        val line = 1.6.dp.toPx()
        val capWidth = 2.dp.toPx()
        val bodyHeight = 11.dp.toPx()
        val top = (size.height - bodyHeight) / 2
        val bodyWidth = size.width - capWidth - 1.dp.toPx()
        val radius = CornerRadius(3.dp.toPx())
        drawRoundRect(color, Offset(line / 2, top + line / 2), Size(bodyWidth - line, bodyHeight - line), radius,
            style = Stroke(line))
        drawRoundRect(color, Offset(bodyWidth + 1.dp.toPx() - line / 2, top + bodyHeight * 0.32f),
            Size(capWidth, bodyHeight * 0.36f), CornerRadius(1.dp.toPx()))
        if (level > 0f) {
            val pad = line + 1.2.dp.toPx()
            drawRoundRect(color, Offset(pad, top + pad), Size((bodyWidth - 2 * pad) * level, bodyHeight - 2 * pad),
                CornerRadius(1.5.dp.toPx()))
        }
    }
}

/** A drawn face: a ring, two eyes and a mouth whose curve runs from a frown (-1) to a smile (1), in one line weight. */
@Composable
internal fun JournalFace(curve: Float, wavy: Boolean, color: Color) {
    Canvas(Modifier.size(22.dp)) {
        val stroke = Stroke(1.6.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round)
        val r = size.minDimension / 2 - stroke.width / 2
        val c = Offset(size.width / 2, size.height / 2)
        drawCircle(color, r, c, style = stroke)
        val eyeY = c.y - r * 0.22f
        for (dx in listOf(-r * 0.34f, r * 0.34f)) drawCircle(color, r * 0.07f, Offset(c.x + dx, eyeY), style = stroke)
        val mouthY = c.y + r * 0.32f
        val half = r * 0.40f
        val mouth = Path().apply {
            moveTo(c.x - half, mouthY)
            if (wavy) {
                cubicTo(c.x - half * 0.3f, mouthY - r * 0.22f, c.x + half * 0.3f, mouthY + r * 0.22f, c.x + half, mouthY)
            } else {
                quadraticBezierTo(c.x, mouthY + curve * r * 0.34f, c.x + half, mouthY)
            }
        }
        drawPath(mouth, color, style = stroke)
    }
}

/** The journal's colours: one per feeling step and one per category, so each section has its own. */
internal object JournalTint {
    /** Scales whose low end is the good one: their steps run reversed, so the good end sits on the right. */
    val lowIsGood = setOf("tension", "muscle_soreness", "tiredness")

    /** The colour of one step, from a hard day (rose) over the middle to a good one (green); reversed for [lowIsGood]. */
    fun step(scale: String, value: Int): Color {
        val ramp = listOf(Palette.metricRose, Palette.metricAmber, Palette.restColor, Palette.metricCyan, Palette.chargeColor)
        val i = (value - 1).coerceIn(0, 4)
        return if (scale in lowIsGood) ramp[4 - i] else ramp[i]
    }

    /** The heart colour of the body category (iOS `cardioColor` in the new design). */
    private val heart: Color
        get() = ForgeTokens.StrandPalette.liquidHeart.let { Color(if (Palette.isLight) it.light else it.dark) }

    fun category(category: String): Color = when (category) {
        "drinks" -> Palette.metricAmber
        "food" -> Palette.effortColor
        "supplements" -> Palette.metricCyan
        "medication", "cycle" -> Palette.metricRose
        "sleepEvening" -> Palette.restColor
        "movement" -> Palette.chargeColor
        "body" -> heart
        "mind" -> Palette.metricPurple
        "life" -> Palette.stressColor
        else -> Palette.accent
    }

    fun symbol(category: String): ImageVector = when (category) {
        "drinks" -> Icons.Rounded.Coffee
        "food" -> Icons.Rounded.Restaurant
        "supplements" -> Icons.Rounded.Medication
        "medication" -> Icons.Rounded.LocalHospital
        "sleepEvening" -> Icons.Rounded.Bedtime
        "movement" -> Icons.Rounded.DirectionsWalk
        "body" -> Icons.Rounded.Favorite
        "mind" -> Icons.Rounded.Psychology
        "life" -> Icons.Rounded.People
        "cycle" -> Icons.Rounded.WaterDrop
        else -> Icons.Rounded.GridView
    }
}

/** A capsule button: the hint's actions, the footer's links, the batch actions. */
@Composable
internal fun JournalCapsule(label: String, fill: Color, modifier: Modifier = Modifier, icon: ImageVector? = null,
                            textColor: Color = Palette.textPrimary, minHeight: Dp = 36.dp, onClick: () -> Unit) {
    Row(modifier.clip(RoundedCornerShape(50)).background(fill).clickable(onClick = onClick)
            .padding(horizontal = 14.dp).heightIn(min = minHeight),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        if (icon != null) Icon(icon, contentDescription = null, tint = textColor, modifier = Modifier.size(16.dp))
        Text(label, style = NoopType.subhead, fontWeight = FontWeight.SemiBold, color = textColor)
    }
}


/** A rounded edge in one colour, for a chosen step. */
internal fun Modifier.journalEdge(color: Color, radius: Dp): Modifier =
    this.then(Modifier.border(1.dp, color, RoundedCornerShape(radius)))
