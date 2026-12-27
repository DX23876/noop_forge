package com.noop.ui.forge

import androidx.compose.foundation.background
import androidx.compose.foundation.border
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
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Bedtime
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/**
 * A choice shown as pictures (iOS `SettingsPreviewTiles`): one large tile per option with a drawing of what it changes
 * and its name, the chosen one filled and outlined in the accent. For every setting whose effect can be seen.
 */
@Composable
internal fun <T> SettingsPreviewTiles(
    title: String?, options: List<T>, selected: T, label: @Composable (T) -> String, info: String? = null,
    previewHeight: Dp = 68.dp, onSelect: (T) -> Unit, preview: @Composable (T) -> Unit,
) {
    val colors = Forge.colors
    Column(Modifier.fillMaxWidth().padding(vertical = ForgeMetrics.space1),
           verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        if (title != null) {
            Row(Modifier.fillMaxWidth().heightIn(min = ForgeMetrics.minHitTarget), verticalAlignment = Alignment.CenterVertically) {
                Text(title, style = Forge.type.body, color = colors.text, modifier = Modifier.weight(1f))
                if (info != null) ExplainerInfoButton(title, info) {}
            }
        }
        val columns = maxOf(2, options.size)
        Row(Modifier.fillMaxWidth().selectableGroup(), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            for (option in options) {
                val chosen = option == selected
                val shape = RoundedCornerShape(18.dp)  // theme-ok: a picture of a tile, not a card
                Column(
                    Modifier.weight(1f).clip(shape)
                        .background(if (chosen) colors.accent.copy(alpha = 0.18f) else colors.text.copy(alpha = 0.06f))
                        .border(1.5.dp, if (chosen) colors.accent else Color.Transparent, shape)
                        .selectable(selected = chosen, role = Role.RadioButton, onClick = { onSelect(option) })
                        .padding(ForgeMetrics.space2),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2),
                ) {
                    // Only the name is read out; the drawing says the same.
                    Box(Modifier.fillMaxWidth().height(previewHeight).clip(RoundedCornerShape(10.dp)).clearAndSetSemantics {},  // theme-ok: a picture of a tile, not a card
                        contentAlignment = Alignment.Center) { preview(option) }
                    Text(label(option),
                         style = Forge.type.subhead.copy(fontWeight = if (chosen) FontWeight.SemiBold else FontWeight.Normal),
                         color = if (chosen) colors.text else colors.textSecondary, textAlign = TextAlign.Center, maxLines = 2,
                         overflow = TextOverflow.Ellipsis)
                }
            }
            repeat(columns - options.size) { Spacer(Modifier.weight(1f)) }
        }
    }
}

/** Blocks standing for a layout (iOS `LayoutPreview`): how a workout screen or a list of exercises is arranged. */
@Composable
internal fun LayoutPreview(blocks: List<Int>) {
    val colors = Forge.colors
    Column(Modifier.fillMaxWidth().padding(horizontal = 14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        blocks.forEachIndexed { index, height ->
            Box(Modifier.fillMaxWidth().height(height.dp)
                    .background(if (index == 0) colors.charge.copy(alpha = 0.8f) else colors.text.copy(alpha = 0.18f),
                                RoundedCornerShape(4.dp)))  // theme-ok: a picture of a tile, not a card
        }
    }
}

/** A night as one bar with the part the value is measured over lit (iOS `NightWindowPreview`). */
@Composable
internal fun NightWindowPreview(deepOnly: Boolean) {
    val colors = Forge.colors
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        Icon(Icons.Rounded.Bedtime, contentDescription = null, tint = colors.rest, modifier = Modifier.size(20.dp))
        Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
            repeat(7) { index ->
                val lit = !deepOnly || index == 1 || index == 3
                Box(Modifier.weight(1f).height(10.dp)
                        .background(if (lit) colors.rest else colors.text.copy(alpha = 0.15f), CircleShape))
            }
        }
    }
}

/** A large symbol for a choice that has a picture of its own (iOS `SymbolPreview`). */
@Composable
internal fun SymbolPreview(symbol: ImageVector, tint: Color) {
    Icon(symbol, contentDescription = null, tint = tint, modifier = Modifier.size(34.dp))
}
