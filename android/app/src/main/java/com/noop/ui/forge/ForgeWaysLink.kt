package com.noop.ui.forge

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Map
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.noop.core.StudioText
import com.noop.data.WorkoutRow

/**
 * From a workout's map to the map of all ways, and only for a workout that has a way. The iPhone's `WorkoutWaysLink`.
 *
 * Analysis migration required: no. Navigation only.
 */
@Composable
internal fun WorkoutWaysLink(row: WorkoutRow) {
    if (row.routePolyline.isNullOrEmpty()) return
    var open by remember { mutableStateOf(false) }
    var next by remember { mutableStateOf<MoreDest?>(null) }
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        HubRow(Icons.Rounded.Map, Forge.colors.trainingAccent, StudioText.t("All your ways"), "") { open = true }
    }
    if (open) ForgeOverlayPage({ open = false }) { ForgeSceneBackdrop(ForgeBackdrop.Canvas) { Ways({ open = false }) { next = it } } }
    next?.let { dest ->
        ForgeOverlayPage({ next = null }) { ForgeSceneBackdrop(ForgeBackdrop.Canvas) { activityViewModel()?.let { vm -> ForgeNewPage(dest, vm, { next = null }) { next = it } } } }
    }
}
