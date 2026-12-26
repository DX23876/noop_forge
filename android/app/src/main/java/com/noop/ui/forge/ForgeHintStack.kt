package com.noop.ui.forge

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.KeyboardArrowUp
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.core.StudioText

/**
 * Fork (DX23876), usability round 2026-12-26, as iOS's `ForgeHintStack`: the hints above Today's rings. Every warning and
 * the first other hint that has something to say stand in full, the rest waits behind "2 more hints" ([ForgeHintFold]), so
 * a new wearer's first day does not open on four cards. Every hint decides for itself whether it is there; this only
 * measures which ones are.
 */
@Composable
internal fun ForgeHintStack(hints: List<Pair<String, @Composable () -> Unit>>, warnings: Set<String>) {
    val there = remember { mutableStateMapOf<String, Boolean>() }
    var expanded by rememberSaveable { mutableStateOf(false) }
    val present = hints.map { it.first }.filter { there[it] == true }
    val shown = ForgeHintFold.shown(present, warnings)
    val waiting = present.size - shown.size
    // Each hint brings the page's gap itself, so with nothing to say the stack leaves no hole.
    Column(Modifier.fillMaxWidth()) {
        hints.forEach { (id, hint) ->
            key(id) {
                val shows = expanded || id in shown
                Column(Modifier.fillMaxWidth()
                           // Measured before it is folded away, so a waiting hint still says that it is there. What is not
                           // placed is neither drawn, touched nor read out.
                           .layout { measurable, constraints ->
                               val p = measurable.measure(constraints)
                               layout(p.width, if (shows) p.height else 0) { if (shows) p.place(0, 0) }
                           }
                           .padding(top = if (there[id] == true) ForgeMetrics.cardGap else 0.dp)) {
                    Box(Modifier.fillMaxWidth().onSizeChanged { there[id] = it.height > 1 }) { Column { hint() } }
                }
            }
        }
        if (waiting > 0) Row(
            Modifier.clickable(role = Role.Button) { expanded = !expanded }.heightIn(min = 44.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space1),
        ) {
            Text(if (expanded) StudioText.t("Show less") else if (waiting == 1) StudioText.t("1 more hint") else StudioText.t("%lld more hints", waiting),
                 style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = Forge.sceneInk.secondary)
            Icon(if (expanded) Icons.Rounded.KeyboardArrowUp else Icons.Rounded.KeyboardArrowDown, contentDescription = null,
                 tint = Forge.sceneInk.secondary, modifier = Modifier.size(18.dp))
        }
    }
}

/** Which hints stand in full: a warning never waits, and of the others the first one stands (`HintFold` in the core). */
internal object ForgeHintFold {
    fun shown(present: List<String>, warnings: Set<String>): Set<String> =
        present.filterTo(mutableSetOf()) { it in warnings }.also { shown -> present.firstOrNull { it !in warnings }?.let(shown::add) }
}
