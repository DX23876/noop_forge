package com.noop.ui.forge

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Timer
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.core.CoreAfterWorkout
import com.noop.core.CoreWorkoutNews
import kotlinx.coroutines.delay

/**
 * A best time or a medal the workout just saved brought, as one line on its closing page (iOS `MedalLine`). Nothing at all without
 * news, while the app asks whether the stop was forgotten, while celebrations are off, and with the badges switched off. Package W7.
 *
 * Analysis migration required: no.
 */
@Composable
internal fun MedalLine(startTs: Long) {
    if (!pageReady("medals")) return
    val context = LocalContext.current
    val open = LocalForgeOpenDest.current
    var news by remember(startTs) { mutableStateOf<CoreWorkoutNews?>(null) }
    LaunchedEffect(startTs) {
        // The way of a run is worked through right after it is saved, and its best times stand on that: once more a little later.
        for (wait in listOf(0L, 4_000L)) {
            delay(wait)
            news = CoreAfterWorkout.news(context, startTs) ?: continue
            return@LaunchedEffect
        }
    }
    val shown = news ?: return
    ForgeCard(Modifier.fillMaxWidth().clickable(role = Role.Button) { open?.invoke(MoreDest.Achievements) }) {
        Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            val medal = shown.medal
            val step = medal?.steps?.firstOrNull()
            if (medal != null && step != null) MedalFace(medal, step, earned = true, Modifier.size(72.dp))
            else Icon(Icons.Rounded.Timer, contentDescription = null, tint = Forge.colors.trainingAccent, modifier = Modifier.size(28.dp))
            Column(Modifier.weight(1f)) {
                Text(shown.title, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
                Text(shown.detail, style = Forge.type.footnote, color = Forge.colors.textSecondary)
            }
            Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = Forge.colors.textTertiary, modifier = Modifier.size(18.dp))
        }
    }
}
