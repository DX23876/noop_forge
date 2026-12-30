package com.noop.ui.forge

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.rounded.Battery2Bar
import androidx.compose.material.icons.rounded.Battery4Bar
import androidx.compose.material.icons.rounded.BatteryFull
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.CoreTrainingGuidance.LoadLane
import com.noop.core.CoreTrainingGuidance.LoadScale
import com.noop.core.StudioText

/**
 * The top of Training Load (`TrainingLoadScaleSection` on the iPhone): one sentence on how it adds up and whether the
 * wearer copes with it, then a card per lane with the word, the amount and its line over eight weeks. Every word, figure
 * and edge comes from the core (`training.guidance`, `scale`).
 */
@Composable
internal fun ForgeLoadScaleSection(scale: LoadScale, onStrength: (() -> Unit)?, onCardio: (() -> Unit)?, onFeeling: (String) -> Unit) {
    val colors = Forge.colors
    val photo = loadPhoto(scale.photo)
    // The verdict on a photo that fits the week; the text decides the height, so large type makes the picture taller.
    Box(Modifier.fillMaxWidth().height(IntrinsicSize.Min).clip(RoundedCornerShape(ForgeMetrics.cardRadius)).background(Color.Black)) {  // theme-ok: on a photo
        Image(painterResource(photo), contentDescription = null, contentScale = ContentScale.Crop, alignment = Alignment.TopEnd,
              modifier = Modifier.matchParentSize())
        Box(Modifier.matchParentSize().background(Brush.verticalGradient(0.2f to Color.Transparent, 0.6f to Color.Black.copy(alpha = 0.62f),  // theme-ok: on a photo
                                                                         1f to Color.Black.copy(alpha = 0.8f))))  // theme-ok: on a photo
        Column(Modifier.fillMaxWidth().padding(ForgeMetrics.cardPadding), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            Spacer(Modifier.height(84.dp))
            Text(scale.headline, style = Forge.type.title2, color = Color.White, modifier = Modifier.semantics { heading() })  // theme-ok: on a photo
            scale.reasons.forEach { reason ->
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.size(5.dp).background(Color.White.copy(alpha = 0.7f), CircleShape))  // theme-ok: on a photo
                    Spacer(Modifier.width(ForgeMetrics.space2))
                    Text(reason, style = Forge.type.subhead, color = Color.White.copy(alpha = 0.88f))  // theme-ok: on a photo
                }
            }
            scale.doctor?.let { Text(it, style = Forge.type.caption, color = Color.White.copy(alpha = 0.88f)) }  // theme-ok: on a photo
        }
    }
    if (scale.asksFeeling) {
        ForgeCard(Modifier.fillMaxWidth()) {
            Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(scale.question, style = Forge.type.headline, color = colors.text, modifier = Modifier.weight(1f))
                    TextButton(onClick = { onFeeling("skip") }) { Text(scale.skip, style = Forge.type.subhead, color = colors.textSecondary) }
                }
                Row(Modifier.height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                    scale.feelings.forEach { (value, text) ->
                        Column(Modifier.weight(1f).fillMaxHeight().heightIn(min = 64.dp).clip(RoundedCornerShape(ForgeMetrics.innerRadius)).background(colors.inset)
                                   .clickable(role = Role.Button) { onFeeling(value) }.padding(ForgeMetrics.space2),
                               horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
                            Icon(when (value) { "fresh" -> Icons.Rounded.BatteryFull; "normal" -> Icons.Rounded.Battery4Bar; else -> Icons.Rounded.Battery2Bar },
                                 null, tint = colors.text, modifier = Modifier.size(28.dp))
                            Text(text, style = Forge.type.subhead, color = colors.text, textAlign = TextAlign.Center)
                        }
                    }
                }
            }
        }
    }
    scale.lanes.forEach { lane -> ForgeLoadScaleCard(lane, if (lane.kind == "strength") onStrength else onCardio) }
}

/** The photo the core names (`TrainingLoadScaleText.photo`). */
private fun loadPhoto(name: String): Int = when (name) {
    "little_m" -> R.drawable.load_photo_little_m
    "little_f" -> R.drawable.load_photo_little_f
    "alot_m" -> R.drawable.load_photo_alot_m
    "alot_f" -> R.drawable.load_photo_alot_f
    "strained_m" -> R.drawable.load_photo_strained_m
    "strained_f" -> R.drawable.load_photo_strained_f
    "easy_m" -> R.drawable.load_photo_easy_m
    "easy_f" -> R.drawable.load_photo_easy_f
    "good_f" -> R.drawable.load_photo_good_f
    else -> R.drawable.load_photo_good_m
}

/** One lane, compact so that both stand on the first screen (`TrainingLoadScaleCard`). */
@Composable
private fun ForgeLoadScaleCard(lane: LoadLane, onOpen: (() -> Unit)?) {
    val colors = Forge.colors
    val tint = if (lane.kind == "strength") forgeStrengthLane(or = colors.trainingAccent) else forgeCardioLane(or = com.noop.ui.Palette.metricCyan)
    ForgeCard(Modifier.fillMaxWidth().then(if (onOpen == null) Modifier else Modifier.clickable(role = Role.Button, onClick = onOpen))) {
        Column(Modifier.clearAndSetSemantics { contentDescription = listOfNotNull(lane.summary, lane.sentence, lane.gap).joinToString(". ") },
               verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            val facts: @Composable (Modifier) -> Unit = { modifier ->
                Column(modifier, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(lane.title, style = Forge.type.subhead, color = colors.textSecondary)
                        if (onOpen != null) Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, null, tint = colors.textTertiary,
                                                 modifier = Modifier.size(ForgeMetrics.space4))
                    }
                    lane.wordText?.let { Text(it, style = Forge.type.title2, color = colors.text) }
                    Text(lane.amount, style = if (lane.wordText == null) Forge.type.title2 else Forge.type.subhead, color = colors.text)
                    (lane.markText ?: lane.usualText)?.let { Text(it, style = Forge.type.caption, color = colors.textSecondary) }
                }
            }
            val line: @Composable (Modifier) -> Unit = { modifier ->
                if (lane.points.any { it != null }) Column(modifier, verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
                    ForgeLoadScaleLine(lane, tint)
                    Text(StudioText.t("Last eight weeks"), style = Forge.type.caption, color = colors.textSecondary)
                }
            }
            if (LocalDensity.current.fontScale > 1.5f) {
                facts(Modifier.fillMaxWidth()); line(Modifier.fillMaxWidth())
            } else Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space4)) {
                facts(Modifier.weight(1f)); line(Modifier.weight(1f))
            }
            lane.sentence?.let { Text(it, style = Forge.type.subhead, color = colors.text) }
            lane.gap?.let { Text(it, style = Forge.type.caption, color = colors.textSecondary) }
        }
    }
}

/** The seven days through each day of eight weeks on the good band; days nobody measured break the line. */
@Composable
private fun ForgeLoadScaleLine(lane: LoadLane, tint: Color) {
    val colors = Forge.colors
    val measurer = rememberTextMeasurer()
    val label = Forge.type.caption.copy(color = colors.textTertiary)
    val aLot = StudioText.t("load.scale.aLot")
    // The mark of strength counts days and has no place on a line of sets.
    val mark = lane.mark?.takeIf { lane.kind == "cardio" }
    val top = maxOf(lane.points.filterNotNull().maxOrNull() ?: 0, mark ?: 0, lane.aLot ?: 0, 1) * 1.15f
    Canvas(Modifier.fillMaxWidth().height(84.dp)) {
        val inset = 5.dp.toPx()
        val width = size.width - inset
        val height = size.height - inset
        fun y(value: Int) = height - value / top * height
        fun x(index: Int) = width * index / (lane.points.size - 1).coerceAtLeast(1)
        val upper = lane.aLot
        val lower = lane.good
        if (upper != null && lower != null) drawRect(tint.copy(alpha = 0.10f), Offset(0f, y(upper)), Size(size.width, y(lower) - y(upper)))
        fun edge(value: Int, name: String?) {
            drawLine(colors.divider, Offset(0f, y(value)), Offset(size.width, y(value)), 1.dp.toPx())
            if (name == null) return
            val text = measurer.measure("$name $value", label)
            drawText(text, topLeft = Offset(0f, (y(value) - text.size.height).coerceAtLeast(0f)))
        }
        upper?.let { edge(it, aLot) }
        lower?.let { edge(it, null) }
        if (mark != null && mark != lower) {
            drawLine(colors.textSecondary, Offset(0f, y(mark)), Offset(size.width, y(mark)), 1.5.dp.toPx(),
                     pathEffect = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 4.dp.toPx())))
        }
        // The filled ground under the line, one piece per run of measured days.
        var from = -1
        for (i in 0..lane.points.size) {
            val value = lane.points.getOrNull(i)
            if (value != null && from < 0) from = i
            if (value == null && from >= 0) {
                val area = Path().apply {
                    moveTo(x(from), height)
                    for (k in from until i) lineTo(x(k), y(lane.points[k] ?: 0))
                    lineTo(x(i - 1), height); close()
                }
                drawPath(area, Brush.verticalGradient(listOf(tint.copy(alpha = 0.24f), tint.copy(alpha = 0.02f)), endY = height))
                from = -1
            }
        }
        val path = Path()
        var open = false
        lane.points.forEachIndexed { i, value ->
            if (value == null) { open = false; return@forEachIndexed }
            if (open) path.lineTo(x(i), y(value)) else path.moveTo(x(i), y(value))
            open = true
        }
        drawPath(path, tint, style = Stroke(2.5.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
        val last = lane.points.indexOfLast { it != null }
        if (last >= 0) drawCircle(tint, 4.5.dp.toPx(), Offset(x(last), y(lane.points[last] ?: 0)))
        if (lane.kind == "strength") lane.strengthDays.forEachIndexed { i, trained ->
            if (trained) drawCircle(tint.copy(alpha = 0.7f), 1.5.dp.toPx(), Offset(x(i), height))
        }
    }
}
