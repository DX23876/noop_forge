package com.noop.ui.forge

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Map
import androidx.compose.material.icons.rounded.Replay
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import com.noop.core.CoreWayPlan
import com.noop.core.CoreWorkoutKey
import com.noop.core.StudioText
import com.noop.data.WorkoutRow

/**
 * From a workout's map to the map of all ways, and only for a workout that has a way. The iPhone's `WorkoutWaysLink`.
 *
 * Over it how the way went section by section, and the way to take it again.
 *
 * Analysis migration required: no.
 */
@Composable
internal fun WorkoutWaysLink(row: WorkoutRow) {
    if (row.routePolyline.isNullOrEmpty()) return
    var open by remember { mutableStateOf(false) }
    var next by remember { mutableStateOf<MoreDest?>(null) }
    var again by remember { mutableStateOf(false) }
    val context = LocalContext.current
    val key = remember(row.deviceId, row.startTs, row.sport) { CoreWorkoutKey(row.deviceId, row.startTs, row.sport) }
    var after by remember(key) { mutableStateOf<WayReview?>(null) }
    LaunchedEffect(key) { after = CoreWayPlan.after(context, key)?.let { WayReview(it) } }
    val name = rememberSessionName(row)
    val vm = activityViewModel()
    after?.let { WayAfterCard(it) }
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        val way = after
        if (vm != null && way != null) {
            HubRow(Icons.Rounded.Replay, Forge.colors.trainingAccent, way.again, "") { again = true }
            HubDivider(MenuRowLabelInset)
        }
        HubRow(Icons.Rounded.Map, Forge.colors.trainingAccent, StudioText.t("All your ways"), "") { open = true }
    }
    if (open) ForgeOverlayPage({ open = false }) { ForgeSceneBackdrop(ForgeBackdrop.Canvas) { Ways({ open = false }) { next = it } } }
    val way = after
    if (again && vm != null && way != null) WaysWindow({ again = false }) { FollowPage(vm, way.follow, way.title.ifEmpty { name }, way.family) { again = false } }
    next?.let { dest ->
        ForgeOverlayPage({ next = null }) { ForgeSceneBackdrop(ForgeBackdrop.Canvas) { activityViewModel()?.let { vm -> ForgeNewPage(dest, vm, { next = null }) { next = it } } } }
    }
}
