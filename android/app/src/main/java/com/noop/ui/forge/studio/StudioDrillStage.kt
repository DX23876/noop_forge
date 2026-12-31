package com.noop.ui.forge.studio

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.noop.core.CoreStudio.dbl
import com.noop.core.CoreStudio.str
import com.noop.core.StudioText
import com.noop.ui.forge.Exercise3DCatalog
import com.noop.ui.forge.Exercise3DFigure
import com.noop.ui.forge.Forge
import com.noop.ui.forge.ForgeMetrics
import com.noop.ui.rememberPoseStill
import com.noop.ui.rememberReduceMotion
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject

/*
 * Fork (DX23876): one drill of a guided programme (iOS `StudioDrillStage.swift`): the turnable figure large, its name and side,
 * the seconds left in a ring and what comes next. The core's player decides everything; this only draws the running step.
 * Analysis migration required: no.
 */

@Composable
internal fun StudioDrillStage(p: JSONObject, drill: JSONObject, tint: Color, speaks: Boolean, onEnd: () -> Unit,
                              onToggleSpeaks: () -> Unit, onPause: () -> Unit, onSkip: () -> Unit) {
    val white = Forge.colors.onDark
    val name = p.optString("stepTitle")
    val paused = p.optBoolean("paused")
    Column(Modifier.fillMaxSize().statusBarsPadding().padding(horizontal = 20.dp).padding(top = 8.dp, bottom = 16.dp),
           verticalArrangement = Arrangement.spacedBy(16.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            GuidedCircleButton("xmark", StudioText.t("End"), onEnd)
            Column(Modifier.weight(1f).semantics(mergeDescendants = true) {}, horizontalAlignment = Alignment.CenterHorizontally,
                   verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(p.optString("title"), style = Forge.type.headline.copy(fontWeight = FontWeight.Bold), color = white, maxLines = 1,
                     overflow = TextOverflow.Ellipsis)
                drill.str("number")?.let { Text(it, style = Forge.type.footnote, color = white.copy(alpha = 0.7f)) }
            }
            GuidedCircleButton(if (speaks) "speaker.wave.2.fill" else "speaker.slash.fill",
                               if (speaks) StudioText.t("Mute cues") else StudioText.t("Speak cues"), onToggleSpeaks)
        }
        DrillPicture(drill, name, paused, Modifier.weight(1f))
        Column(Modifier.semantics(mergeDescendants = true) {}, horizontalAlignment = Alignment.CenterHorizontally,
               verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(name, style = Forge.type.title2.copy(fontWeight = FontWeight.Bold), color = white, maxLines = 2,
                 overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center)
            // A blank keeps the line's height, so the figure does not jump between two sides.
            Text(p.str("aim") ?: " ", style = Forge.type.headline.copy(fontWeight = FontWeight.SemiBold),
                 color = if (drill.optBoolean("ready")) tint else white.copy(alpha = 0.8f))
        }
        key(p.optInt("current")) { DrillClock(p.dbl("progress") ?: 0.0, p.optString("big"), tint, white) }
        p.str("nextTitle")?.let {
            Text(StudioText.t("Next: %@", it), style = Forge.type.footnote, color = white.copy(alpha = 0.7f), maxLines = 1,
                 overflow = TextOverflow.Ellipsis)
        }
        GuidedControls(paused, onPause, onSkip)
    }
}

/** The figure takes the room the rest leaves. The steps lie over it on request, so nothing moves. */
@Composable
private fun DrillPicture(drill: JSONObject, name: String, paused: Boolean, modifier: Modifier) {
    val context = LocalContext.current
    val id = drill.optString("exerciseId")
    val still = rememberPoseStill()
    var animation by remember { mutableStateOf<String?>(null) }
    var looked by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    var showsSteps by remember(id) { mutableStateOf(false) }
    LaunchedEffect(id) {
        animation = withContext(Dispatchers.IO) { Exercise3DCatalog.animation(context, id) }
        looked = true
    }
    val lines = drill.optJSONArray("steps")?.let { a -> List(a.length()) { a.optString(it) } }.orEmpty()
    val figure = animation?.takeIf { !failed }
    val overlay = showsSteps || (looked && figure == null)
    Box(modifier.fillMaxWidth().heightIn(min = 140.dp).clip(RoundedCornerShape(ForgeMetrics.cardRadius))) {
        figure?.let {
            Exercise3DFigure(it, name, free = false, playing = !still && !paused, asleep = overlay, resets = 0, onFailed = { failed = true })
        }
        if (overlay) {
            Column(Modifier.fillMaxSize().background(Forge.colors.surface).verticalScroll(rememberScrollState()).padding(16.dp),
                   verticalArrangement = Arrangement.spacedBy(12.dp)) {
                lines.forEach { Text(it, style = Forge.type.body, color = Forge.colors.text) }
            }
        }
        if (figure != null && lines.isNotEmpty()) {
            Box(Modifier.align(Alignment.BottomEnd).padding(12.dp)) {
                GuidedCircleButton(if (showsSteps) "figure.flexibility" else "info.circle",
                                   if (showsSteps) StudioText.t("Exercise demonstration for %@", name) else StudioText.t("How to do it")) {
                    showsSteps = !showsSteps
                }
            }
        }
    }
}

@Composable
private fun DrillClock(share: Double, big: String, tint: Color, white: Color) {
    val reduceMotion = rememberReduceMotion()
    val shown by animateFloatAsState(share.toFloat(), tween(if (reduceMotion) 0 else 1000, easing = LinearEasing), label = "ring")
    Box(Modifier.size(124.dp).clearAndSetSemantics { contentDescription = big }, contentAlignment = Alignment.Center) {
        Canvas(Modifier.fillMaxSize().padding(4.dp)) {
            val w = 8.dp.toPx()
            drawCircle(white.copy(alpha = 0.12f), radius = (size.minDimension - w) / 2, style = Stroke(w))
            drawArc(tint, -90f, 360f * shown, false, topLeft = Offset(w / 2, w / 2), size = Size(size.width - w, size.height - w),
                    style = Stroke(w, cap = StrokeCap.Round))
        }
        val scale = if (big.length <= 4) 1f else 0.7f
        Text(big, style = Forge.type.heroNumber.copy(fontSize = (36 * scale * com.noop.ui.forge.forgeFigureScale).sp, fontWeight = FontWeight.Bold),
             color = white, maxLines = 1, textAlign = TextAlign.Center)
    }
}
