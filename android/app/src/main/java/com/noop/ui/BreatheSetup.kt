package com.noop.ui

import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Air
import androidx.compose.material.icons.filled.Info
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.StudioText
import com.noop.ui.forge.ForgeArea

/**
 * The breath before anything is chosen (iOS `BreathOrb`): an orb that swells and settles at a calm pace, so the page
 * invites instead of opening on settings. Still with reduced motion and in battery saver.
 */
@Composable
internal fun BreathOrb() {
    // The calm area's colour under a theme that sets one; teal otherwise.
    val tint = ForgeArea.STRESS.accent(or = com.noop.ui.forge.MenuHue.teal.color())
    val deep = com.noop.ui.forge.MenuHue.blue.color()
    val inhale = if (rememberPoseStill()) 0f else {
        val breath = rememberInfiniteTransition()
        val value by breath.animateFloat(0f, 1f, infiniteRepeatable(tween(5_500, easing = Motion.easeInOut), RepeatMode.Reverse))
        value
    }
    Box(Modifier.fillMaxWidth().height(190.dp).clearAndSetSemantics {}, contentAlignment = Alignment.Center) {
        Canvas(Modifier.size(190.dp)) {
            for (i in 0..2) {
                val base = (96 + i * 34).dp.toPx() / 2
                val scale = 0.86f + (1.08f + i * 0.04f - 0.86f) * inhale
                drawCircle(tint.copy(alpha = 0.10f + (2 - i) * 0.06f), radius = base * scale)
            }
            val core = 48.dp.toPx() * (0.94f + 0.12f * inhale)
            drawCircle(Brush.linearGradient(listOf(tint.copy(alpha = 0.7f), tint, deep.copy(alpha = 0.7f)),
                                            start = Offset(center.x - core, center.y - core),
                                            end = Offset(center.x + core, center.y + core)), radius = core)
        }
        Icon(Icons.Filled.Air, contentDescription = null, tint = Color.White, modifier = Modifier.size(38.dp))
    }
}

/**
 * The rhythms as buttons two by two (iOS `forgeSetup`): the first few and the one chosen, all of them on request, with a
 * line on the chosen one. Every name is readable whole, which a row that scrolls sideways could not promise.
 */
@Composable
internal fun <T> RhythmPicker(paces: List<T>, selected: T, label: (T) -> String, tagline: String, onInfo: () -> Unit,
                              onSelect: (T) -> Unit) {
    var all by rememberSaveable { mutableStateOf(false) }
    val visible = if (all) paces else paces.take(4).let { if (selected in it) it else it + selected }
    NoopCard {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text(StudioText.t("Pick a rhythm"), style = NoopType.headline, color = Palette.textPrimary, modifier = Modifier.weight(1f))
                IconButton(onClick = onInfo) {
                    Icon(Icons.Filled.Info, contentDescription = uiString(R.string.l10n_breathe_screen_protocol_info_c1d2e3f4),
                         tint = Palette.textSecondary, modifier = Modifier.size(18.dp))
                }
            }
            Column(Modifier.selectableGroup(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                visible.chunked(2).forEach { pair ->
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        pair.forEach { item ->
                            val on = item == selected
                            Box(
                                Modifier.weight(1f).heightIn(min = 48.dp).clip(CircleShape)
                                    .background(if (on) Palette.accent.copy(alpha = 0.18f) else Palette.surfaceInset)
                                    .border(1.5.dp, if (on) Palette.accent.copy(alpha = 0.5f) else Color.Transparent, CircleShape)
                                    .selectable(selected = on, role = Role.RadioButton, onClick = { onSelect(item) })
                                    .padding(horizontal = 10.dp, vertical = 6.dp),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(label(item), style = NoopType.subhead.copy(fontWeight = FontWeight.SemiBold),
                                     color = if (on) Palette.accent.legibleText() else Palette.textPrimary, textAlign = TextAlign.Center,
                                     maxLines = 2, overflow = TextOverflow.Ellipsis)
                            }
                        }
                        if (pair.size == 1) Spacer(Modifier.weight(1f))
                    }
                }
            }
            if (all || paces.size > visible.size) {
                val more = StudioText.t(if (all) "Show less" else "Show all")
                Box(Modifier.heightIn(min = 48.dp).clickable(role = Role.Button) { all = !all }, contentAlignment = Alignment.CenterStart) {
                    Text(more, style = NoopType.subhead.copy(fontWeight = FontWeight.SemiBold), color = Palette.accent)
                }
            }
            Text(tagline, style = NoopType.footnote, color = Palette.textSecondary)
        }
    }
}
