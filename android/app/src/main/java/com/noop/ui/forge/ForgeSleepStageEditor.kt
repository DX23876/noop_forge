package com.noop.ui.forge

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.ExpandLess
import androidx.compose.material.icons.rounded.ExpandMore
import androidx.compose.material.icons.rounded.Remove
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.noop.core.CoreRead
import com.noop.core.CoreSleepEdit
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.time.Instant
import java.time.ZoneId
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToLong

/*
 * Correcting a night's stages (iOS `ForgeSleepStageEditor`): choose a stretch on the night's picture (drag over it, or
 * tap one) and say what it was. What was measured stays stored, so every step can be taken back, the whole correction
 * too. Drawing and touches only: laying a stretch over the night, its minutes and the write are the core's
 * (`SleepStageEdit`).
 *
 * Analysis migration required: no.
 */

private const val STEP_SECONDS = 300L
private val editorStages = listOf("wake", "rem", "light", "deep")

@Composable
internal fun ForgeSleepStageEditor(night: CoreRead.Night, zone: ZoneId, viewModel: AppViewModel, onDismiss: () -> Unit) {
    val colors = Forge.colors
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val clock = rememberClockFormatter()
    fun at(ts: Long): String = Instant.ofEpochSecond(ts).atZone(zone).format(clock)

    var picture by remember { mutableStateOf<CoreSleepEdit.StagePicture?>(null) }
    var painted by remember { mutableStateOf<CoreSleepEdit.Painted?>(null) }
    var read by remember { mutableStateOf(false) }
    // What was set before each step, for Undo.
    var steps by remember { mutableStateOf<List<List<CoreRead.Night.Stage>>>(emptyList()) }
    var chosen by remember { mutableStateOf<Pair<Long, Long>?>(null) }
    var working by remember { mutableStateOf(false) }
    var problem by remember { mutableStateOf<String?>(null) }
    var listed by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        val found = withContext(Dispatchers.IO) { CoreSleepEdit.stagePicture(night.blocks) }
        picture = found
        painted = found?.painted
        read = true
    }
    val shown = picture
    val now = painted
    val changed = shown != null && now != null && shown.painted.strokes != now.strokes

    /** Draw the night with [strokes]; [undoable] keeps what was set before for Undo. */
    fun paint(strokes: List<CoreRead.Night.Stage>, undoable: Boolean) {
        val base = picture ?: return
        val before = painted ?: return
        if (working) return
        working = true
        scope.launch {
            val next = withContext(Dispatchers.IO) { CoreSleepEdit.paintStages(base.measured, strokes) }
            if (next != null && next.strokes != before.strokes) {
                steps = if (undoable) steps + listOf(before.strokes) else steps.dropLast(1)
                painted = next
            }
            working = false
        }
    }

    fun save() {
        val strokes = painted?.strokes ?: return
        if (working) return
        working = true
        scope.launch {
            problem = applySleepStages(viewModel, context, night, strokes).message
            working = false
            if (problem == null) onDismiss()
        }
    }

    // A tap beside the picture or a stray back gesture must not throw a correction away: Cancel does that.
    Dialog(onDismissRequest = { if (!changed && !working) onDismiss() },
           properties = DialogProperties(usePlatformDefaultWidth = false, dismissOnClickOutside = false)) {
        Column(Modifier.fillMaxSize().background(colors.canvas).statusBarsPadding().navigationBarsPadding()) {
            Row(Modifier.fillMaxWidth().padding(horizontal = ForgeMetrics.space2), verticalAlignment = Alignment.CenterVertically) {
                WordButton(StudioText.t("Cancel"), enabled = !working, strong = false, onClick = onDismiss)
                Text(StudioText.t("Correct sleep stages"), style = Forge.type.headline, color = colors.text,
                     textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                     modifier = Modifier.weight(1f).semantics { heading() })
                WordButton(StudioText.t("Save"), enabled = changed && !working, strong = true, onClick = { save() })
            }
            Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())
                       .padding(horizontal = ForgeMetrics.gutterDetail, vertical = ForgeMetrics.space3),
                   verticalArrangement = Arrangement.spacedBy(ForgeMetrics.cardGapDetail(ForgeMetrics.gap))) {
                if (shown == null || now == null) {
                    if (read) Text(noStagesText(), style = Forge.type.body, color = colors.textSecondary)
                    else ForgeCard(Modifier.fillMaxWidth()) { ForgeLinesLoading(3) }
                    return@Column
                }
                // The page's blocks stand in the core for both phones (`SleepStageEditorPageBlock`): no else here, so that none is left out.
                SleepStageEditorPageBlock.entries.forEach { block ->
                    when (block) {
                        SleepStageEditorPageBlock.Night -> {
                            ForgeCard(Modifier.fillMaxWidth()) {
                                Text(StudioText.t("Drag over the night to choose a stretch, or tap one."), style = Forge.type.body,
                                     color = colors.textSecondary)
                                Spacer(Modifier.height(ForgeMetrics.space2))
                                NightCanvas(shown, now, chosen) { chosen = it }
                                Row(Modifier.fillMaxWidth().padding(top = ForgeMetrics.space1).clearAndSetSemantics {},
                                    horizontalArrangement = Arrangement.SpaceBetween) {
                                    listOf(shown.start, (shown.start + shown.end) / 2, shown.end).forEach {
                                        Text(at(it), style = Forge.type.caption, color = colors.textSecondary)
                                    }
                                }
                                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                                    WordButton(StudioText.t("Undo"), enabled = steps.isNotEmpty() && !working, strong = false) {
                                        steps.lastOrNull()?.let { paint(it, undoable = false) }
                                    }
                                    WordButton(StudioText.t("Back to measured"), enabled = now.strokes.isNotEmpty() && !working, strong = false) {
                                        paint(emptyList(), undoable = true)
                                    }
                                }
                            }
                        }
                        SleepStageEditorPageBlock.Choice -> {
                            ForgeCard(Modifier.fillMaxWidth()) {
                                val range = chosen
                                if (range == null) {
                                    Text(StudioText.t("Minutes per stage"), style = Forge.type.headline, color = colors.text)
                                } else {
                                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                                        Text(StudioText.t("%@ to %@", at(range.first), at(range.second)), style = Forge.type.headline,
                                             color = colors.text, modifier = Modifier.weight(1f))
                                        Text(durationWords((range.second - range.first) / 60.0), style = Forge.type.body, color = colors.textSecondary)
                                    }
                                    TimeStep(StudioText.t("From"), at(range.first)) { by ->
                                        val next = min(max(range.first + by, shown.start), range.second - 60)
                                        if (next >= shown.start) chosen = next to range.second
                                    }
                                    TimeStep(StudioText.t("To"), at(range.second)) { by ->
                                        val next = max(min(range.second + by, shown.end), range.first + 60)
                                        if (next <= shown.end) chosen = range.first to next
                                    }
                                    Text(StudioText.t("Set this stretch to"), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold),
                                         color = colors.text)
                                }
                                Spacer(Modifier.height(ForgeMetrics.space2))
                                editorStages.chunked(2).forEach { pair ->
                                    Row(Modifier.fillMaxWidth().padding(bottom = ForgeMetrics.space2),
                                        horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                                        pair.forEach { stage ->
                                            StageButton(stage, now.minutes[stage] ?: 0.0, enabled = range != null && !working,
                                                        Modifier.weight(1f)) {
                                                if (range != null) paint(now.strokes + CoreRead.Night.Stage(stage, range.first, range.second),
                                                                         undoable = true)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        SleepStageEditorPageBlock.List -> {
                            ForgeCard(Modifier.fillMaxWidth()) {
                                Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Button) { listed = !listed },
                                    verticalAlignment = Alignment.CenterVertically) {
                                    Text(StudioText.t("All stretches"), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold),
                                         color = colors.text, modifier = Modifier.weight(1f))
                                    Icon(if (listed) Icons.Rounded.ExpandLess else Icons.Rounded.ExpandMore, contentDescription = null,
                                         tint = colors.textSecondary)
                                }
                                if (listed) now.stages.forEach { one ->
                                    val on = chosen == one.start to one.end
                                    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp)
                                            .clickable(role = Role.Button) { chosen = one.start to one.end }.semantics { selected = on },
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                                        Box(Modifier.size(12.dp).background(editorColor(one.stage, colors), CircleShape))
                                        Text(stageLabel(one.stage), style = Forge.type.body, color = colors.text, modifier = Modifier.weight(1f))
                                        Text(StudioText.t("%@ to %@", at(one.start), at(one.end)), style = Forge.type.body, color = colors.textSecondary)
                                        Icon(Icons.Rounded.Check, contentDescription = null, modifier = Modifier.size(20.dp),
                                             tint = if (on) colors.rest else Color.Transparent)
                                    }
                                }
                            }
                        }
                        SleepStageEditorPageBlock.Note -> {
                            Text(StudioText.t("Your stages stay when the strap syncs again, and your scores follow them. The measured ones are kept."),
                                 style = Forge.type.caption, color = colors.textSecondary)
                        }
                    }
                }
            }
        }
    }
    problem?.let { text ->
        androidx.compose.material3.AlertDialog(
            onDismissRequest = { problem = null }, containerColor = colors.surface, tonalElevation = 0.dp,
            text = { Text(text, style = Forge.type.body, color = colors.text) },
            confirmButton = {
                androidx.compose.material3.TextButton(onClick = { problem = null }) {
                    Text(StudioText.t("OK"), color = colors.rest)
                }
            })
    }
}

private fun editorColor(stage: String, colors: ForgeColors): Color = when (stage) {
    "wake" -> colors.sleepAwake
    "light" -> colors.sleepLight
    "deep" -> colors.sleepDeep
    else -> colors.sleepRem
}

/** The night in four rows, awake on top, every stretch exactly as it is, with the chosen stretch framed. */
@Composable
private fun NightCanvas(picture: CoreSleepEdit.StagePicture, painted: CoreSleepEdit.Painted, chosen: Pair<Long, Long>?,
                        onChoose: (Pair<Long, Long>) -> Unit) {
    val colors = Forge.colors
    val span = max(1L, picture.end - picture.start)
    val stages by rememberUpdatedState(painted.stages)
    val choose by rememberUpdatedState(onChoose)
    /** The moment under a finger, on a whole minute. */
    fun time(x: Float, width: Int): Long {
        val share = (x / max(1, width)).coerceIn(0f, 1f).toDouble()
        return (((picture.start + share * span) / 60).roundToLong() * 60).coerceIn(picture.start, picture.end)
    }
    var from by remember { mutableFloatStateOf(0f) }
    // The list below is the same night for TalkBack.
    Canvas(Modifier.fillMaxWidth().height(160.dp).clearAndSetSemantics {}
        .pointerInput(picture) {
            detectTapGestures { tap ->
                val moment = time(tap.x, size.width)
                stages.firstOrNull { it.start <= moment && moment < it.end }?.let { choose(it.start to it.end) }
            }
        }
        .pointerInput(picture) {
            detectHorizontalDragGestures(onDragStart = { from = it.x }) { change, _ ->
                change.consume()
                val one = time(from, size.width)
                val other = time(change.position.x, size.width)
                if (one != other) choose(min(one, other) to max(one, other))
            }
        }) {
        val lane = size.height / editorStages.size
        for (i in 1 until editorStages.size) {
            drawLine(colors.divider, Offset(0f, lane * i), Offset(size.width, lane * i), 1f)
        }
        fun x(ts: Long): Float = (ts - picture.start).toFloat() / span * size.width
        painted.stages.forEach { one ->
            val row = editorStages.indexOf(one.stage)
            if (row >= 0) themeStageBlock(themeStage(one.stage), editorColor(one.stage, colors),
                                          Offset(x(one.start), lane * row + 2.dp.toPx()),
                                          Size(max(2.dp.toPx(), x(one.end) - x(one.start)), lane - 4.dp.toPx()), 3.dp, colors.surface)
        }
        chosen?.let { (start, end) ->
            val at = Offset(x(start), 0f)
            val box = Size(max(4.dp.toPx(), x(end) - x(start)), size.height)
            val corner = CornerRadius(4.dp.toPx())
            drawRoundRect(colors.text.copy(alpha = 0.12f), at, box, corner)
            drawRoundRect(colors.text, at, box, corner, style = Stroke(2.dp.toPx()))
        }
    }
}

/** One end of the chosen stretch, moved in steps of five minutes. */
@Composable
private fun TimeStep(label: String, time: String, move: (Long) -> Unit) {
    val colors = Forge.colors
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        Text(label, style = Forge.type.body, color = colors.textSecondary)
        Text(time, style = Forge.type.bodyNumber, color = colors.text, modifier = Modifier.weight(1f))
        IconButton(onClick = { move(-STEP_SECONDS) }) {
            Icon(Icons.Rounded.Remove, contentDescription = listOf(label, StudioText.t("Earlier")).joinToString(), tint = colors.rest)
        }
        IconButton(onClick = { move(STEP_SECONDS) }) {
            Icon(Icons.Rounded.Add, contentDescription = listOf(label, StudioText.t("Later")).joinToString(), tint = colors.rest)
        }
    }
}

/** A stage with its minutes in the night as it stands; with a stretch chosen, the button that sets it. */
@Composable
private fun StageButton(stage: String, minutes: Double, enabled: Boolean, modifier: Modifier, onClick: () -> Unit) {
    val colors = Forge.colors
    Row(modifier.heightIn(min = 52.dp).clip(RoundedCornerShape(ForgeMetrics.controlRadius))
            .background(if (enabled) colors.inset else Color.Transparent)
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .padding(horizontal = ForgeMetrics.space3, vertical = ForgeMetrics.space1),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        Box(Modifier.size(12.dp).background(editorColor(stage, colors), CircleShape))
        Column {
            Text(stageLabel(stage), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.text)
            Text(durationWords(minutes), style = Forge.type.caption, color = colors.textSecondary)
        }
    }
}

@Composable
private fun WordButton(label: String, enabled: Boolean, strong: Boolean, onClick: () -> Unit) {
    Box(Modifier.heightIn(min = 48.dp).clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .padding(horizontal = ForgeMetrics.space2), contentAlignment = Alignment.Center) {
        Text(label, style = Forge.type.subhead.copy(fontWeight = if (strong) FontWeight.SemiBold else FontWeight.Medium),
             color = if (enabled) Forge.colors.rest else Forge.colors.textTertiary)
    }
}
