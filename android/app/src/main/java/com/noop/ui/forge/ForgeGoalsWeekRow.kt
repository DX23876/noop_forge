package com.noop.ui.forge

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.TrackChanges
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.noop.core.CoreGoals
import com.noop.core.CoreRead
import com.noop.core.StudioText
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/*
 * The optional row with the week's goals above the tab bar (iOS `GoalsWeekAccessory`): up to three weekly goals with their amount and
 * a thin line, a tap opens the goals. Off until it is switched on under Settings, Goals.
 *
 * Analysis migration required: no.
 */

/** The switch for it, on the goals' settings page. */
@Composable
internal fun GoalsWeekRowSetting() {
    val context = LocalContext.current
    ToggleRow(StudioText.t("Week bar above the tab bar"), null, TabBarHabits.goalsWeek) { TabBarHabits.setGoalsWeek(context, it) }
}

/** Reads the week's active goals for the row and keeps them in step with the data. Composed only while the row is switched on. */
@Composable
internal fun GoalsWeekReader(onRead: (List<CoreGoals.Period>) -> Unit) {
    val context = LocalContext.current
    val key = rememberDataKey("daily", "sleep", "workouts", "strength", "body", "food", "energy", "series", "journal")
    LaunchedEffect(key) {
        val output = withContext(Dispatchers.IO) {
            CoreRead.open(context)
            CoreGoals.snapshot(context, dismissedTrainingWorkouts(context))
        } ?: return@LaunchedEffect
        onRead(output.period.filter { it.status == "active" && it.period == "week" }.take(3))
    }
}

@Composable
internal fun GoalsWeekRow(goals: List<CoreGoals.Period>, fill: Color, modifier: Modifier = Modifier, onOpen: () -> Unit) {
    val colors = Forge.colors
    val shape = RoundedCornerShape(percent = 50)
    val lines = ArrayList<String>()
    goals.forEach { lines += listOf(goalShortName(it), stateWord(it.state), goalProgressText(it), goalRemainingLine(it)).joinToString(". ") }
    val spoken = lines.joinToString(". ")
    Row(modifier.widthIn(max = 480.dp).fillMaxWidth().heightIn(min = ForgeMetrics.minHitTarget).clip(shape).background(fill)
            .border(BorderStroke(ForgeMetrics.hairline, colors.tabBarBorder.let { it.copy(alpha = it.alpha * (ForgeMetrics.tabBar.strokeOpacity ?: 0.10f)) }), shape)
            .clickable(role = Role.Button, onClick = onOpen)
            .clearAndSetSemantics { contentDescription = spoken; role = Role.Button; onClick { onOpen(); true } }
            .padding(horizontal = ForgeMetrics.space4, vertical = ForgeMetrics.space2),
        horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3), verticalAlignment = Alignment.CenterVertically) {
        Icon(Icons.Rounded.TrackChanges, contentDescription = null, tint = colors.textSecondary, modifier = Modifier.size(16.dp))
        goals.forEach { goal ->
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
                    Text(goalShortName(goal), Modifier.weight(1f), style = Forge.type.caption, color = colors.textSecondary, maxLines = 1,
                         overflow = TextOverflow.Ellipsis)
                    Text(goalProgressText(goal), style = Forge.type.caption, color = colors.text, maxLines = 1)
                }
                GoalProgressBar(goal.fraction, goalMetricColor(goal.metric))
            }
        }
    }
}
