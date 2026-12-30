package com.noop.ui.forge

import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.CoreLongTermGoals
import com.noop.core.StudioText
import com.noop.ui.solidButtonColors
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * The start packs above the areas of the long-term setup (iOS `LongTermStartPacksRow`): a goal sized from the last weeks
 * with the weekly goals that carry it, added in one step. The packs and the adding are the core's (`LongTermStartPack`).
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun LongTermPacks(onAdded: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var packs by remember { mutableStateOf<List<CoreLongTermGoals.Pack>>(emptyList()) }
    var open by remember { mutableStateOf<CoreLongTermGoals.Pack?>(null) }
    LaunchedEffect(Unit) {
        packs = withContext(Dispatchers.IO) { CoreLongTermGoals.packs(context, dismissedTrainingWorkouts(context)) }
    }
    if (packs.isEmpty()) return
    val colors = Forge.colors
    GoalSectionHeader(StudioText.t("Start packs"))
    Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).height(IntrinsicSize.Min),
        horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        packs.forEach { pack ->
            ForgeCard(Modifier.width(220.dp.withText()).fillMaxHeight().clickable(role = Role.Button) { open = pack },
                      radius = ForgeMetrics.groupedRadius) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                    Icon(goalMetricIcon(packMetric(pack.id)), contentDescription = null, tint = colors.accent, modifier = Modifier.size(18.dp))
                    Text(pack.title, style = Forge.type.subhead, color = colors.text)
                }
                Spacer(Modifier.height(ForgeMetrics.space1))
                Text(pack.line, style = Forge.type.caption, color = colors.textSecondary)
                pack.extras.forEach { Text(it.title, style = Forge.type.caption, color = colors.textSecondary) }
                Spacer(Modifier.height(ForgeMetrics.space3))
                Text(StudioText.t("Look"), style = Forge.type.caption, color = colors.accent)
            }
        }
    }
    val pack = open ?: return
    var chosen by remember(pack) { mutableStateOf(pack.extras.indices.filterNot { pack.extras[it].exists }.toSet()) }
    var message by remember(pack) { mutableStateOf<String?>(null) }
    var busy by remember(pack) { mutableStateOf(false) }
    val limitText = stringResource(R.string.forge_lt_limit)
    val failedText = stringResource(R.string.forge_goals_failed)
    ForgeBottomSheet(onDismissRequest = { open = null }, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
                     containerColor = colors.canvas) {
        Column(Modifier.fillMaxWidth().forgeSheetGlow().verticalScroll(rememberScrollState()).navigationBarsPadding()
                   .padding(horizontal = ForgeMetrics.screenPadding).padding(bottom = ForgeMetrics.space4),
               verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            Text(pack.title, style = Forge.type.title2, color = colors.text)
            ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius) {
                SettingRow(pack.goalTitle, pack.sameAs?.let { StudioText.t("“%@” already measures this.", it) }) {
                    Text(pack.line, style = Forge.type.footnote, color = colors.textSecondary)
                }
            }
            GoalSectionHeader(StudioText.t("Every week"))
            ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius) {
                pack.measuring?.let {
                    SettingRow(it, StudioText.t("Measures the goal")) {}
                    if (pack.extras.isNotEmpty()) RowDivider()
                }
                pack.extras.forEachIndexed { i, extra ->
                    if (extra.exists) SettingRow(extra.title, StudioText.t("Already a goal")) {}
                    else ForgeToggleRow(extra.title, detail = null, checked = i in chosen) { on -> chosen = if (on) chosen + i else chosen - i }
                    if (i < pack.extras.lastIndex) RowDivider()
                }
            }
            Text(StudioText.t("Values are read from your last weeks. You can change each goal later."), style = Forge.type.caption,
                 color = colors.textSecondary)
            message?.let { Text(it, style = Forge.type.caption, color = ForgeTokens.Color.systemRed.resolve()) }
            Button(colors = solidButtonColors(), enabled = pack.sameAs == null && !busy, modifier = Modifier.fillMaxWidth(), onClick = {
                busy = true
                scope.launch {
                    val result = withContext(Dispatchers.IO) {
                        CoreLongTermGoals.addPack(context, dismissedTrainingWorkouts(context), pack.id, chosen.sorted())
                    }
                    busy = false
                    if (result.ok) { open = null; onAdded() }
                    else message = if (result.error == "limitReached") limitText else failedText
                }
            }) { Text(StudioText.t("Add")) }
        }
    }
}

private fun packMetric(id: String): String = when (id) {
    "run" -> "distance"
    "strength" -> "workingSets"
    else -> "restDays"
}
