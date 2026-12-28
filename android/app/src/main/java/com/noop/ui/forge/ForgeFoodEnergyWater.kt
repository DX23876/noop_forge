package com.noop.ui.forge

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.LocalFireDepartment
import androidx.compose.material.icons.rounded.WaterDrop
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.remember
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.CoreEnergyDetail
import com.noop.core.CoreRead
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.text.NumberFormat
import java.util.Locale

/**
 * iOS's `FoodEnergyWaterCard` (unslop round, 2026-12-19): the day's burn and drinking on the Nutrition page as two
 * rows of one card, each leading to its page. The burn row names its resting, everyday and active parts as iOS does.
 */
@Composable
internal fun FoodEnergyWaterCard(viewModel: com.noop.ui.AppViewModel, onEnergy: () -> Unit, onHydration: (() -> Unit)?) {
    val context = LocalContext.current
    val coreRevision by com.noop.core.CoreShadow.dataRevision.collectAsState()
    val waterKey = rememberDataKey("series")
    val dayKey = com.noop.ui.logicalDayNow().toString()
    val energy by produceCachedState<CoreEnergyDetail.Summary?>("food.energy.$dayKey", null, coreRevision) {
        withContext(Dispatchers.IO) {
            CoreRead.open(context)
            runCatching { CoreEnergyDetail.read(context, null, "sevenDay", dismissedTrainingWorkouts(context))?.selected }
                .getOrNull()
        }
    }
    val water by produceCachedState<Double?>("food.water.$dayKey", null, waterKey) {
        withContext(Dispatchers.IO) { runCatching { com.noop.analytics.HydrationStore.total(viewModel.repo) }.getOrNull() }
    }
    val number = { v: Double -> NumberFormat.getIntegerInstance(Locale.getDefault()).format(Math.round(v)) }
    val units = com.noop.ui.UnitPrefs.system(context)
    val amount = { ml: Double -> com.noop.core.CoreWater.total(ml, units) }
    val parts = energy?.let { s ->
        if (s.basal == null || s.active == null) null
        else listOfNotNull(
            stringResource(R.string.forge_en_resting) + " " + number(s.basal),
            s.everyday?.takeIf { it > 0 }?.let { stringResource(R.string.forge_en_everyday) + " " + number(it) },
            stringResource(R.string.forge_en_active) + " " + number(s.active),
        ).joinToString(" · ")
    }
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        FoodFigureRow(Icons.Rounded.LocalFireDepartment, ForgeTokens.StrandPalette.forgeEnergyActive.resolve(),
                      stringResource(R.string.food_energy), parts, energy?.total?.let(number), "kcal", onEnergy)
        if (onHydration != null) {
            HorizontalDivider(Modifier.padding(start = 56.dp), color = Forge.colors.divider, thickness = 0.5.dp)
            val goalMl = rememberWaterGoal(viewModel)?.toDouble()
            val drunk = water?.let { com.noop.core.CoreWater.total(it, units, goalMl) }
            val goalLine = if (goalMl == null) null else drunk?.percent?.let {
                com.noop.core.StudioText.t("of %@", amount(goalMl).text) + " · " +
                    NumberFormat.getPercentInstance(Locale.getDefault()).format(it / 100.0)
            }
            FoodFigureRow(Icons.Rounded.WaterDrop, ForgeTokens.StrandPalette.metricCyan.resolve(),
                          stringResource(R.string.nav_hydration), goalLine, drunk?.value, amount(0.0).unit, onHydration)
        }
    }
}

/**
 * Today's water goal in millilitres, from the wearer's sex and today's Strain, for every page, tile and row that shows
 * it; null until the day was read. The goal of a day not read yet is a lower one that nobody has: a page opened cold
 * said "of 3.7 L" while Nutrition said 4.2 L (photo round 2026-12-27).
 */
@Composable
internal fun rememberWaterGoal(viewModel: com.noop.ui.AppViewModel): Int? {
    val context = LocalContext.current
    val read by viewModel.recentDaysRead.collectAsState()
    val today by viewModel.today.collectAsState()
    val sex = remember { com.noop.ui.ProfileStore.from(context).sex }
    return if (read) com.noop.analytics.HydrationGoal.dailyGoalMl(sex, today?.strain) else null
}

/** One row as iOS `ForgeRow` with a plain mark: symbol, title over a quiet line, the figure and its unit, a chevron. */
@Composable
private fun FoodFigureRow(icon: ImageVector, tint: Color, title: String, detail: String?, value: String?, unit: String,
                          onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth().clickable(onClick = onClick).padding(horizontal = 16.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Icon(icon, null, tint = tint, modifier = Modifier.size(24.dp))
        Column(Modifier.weight(1f)) {
            Text(title, style = Forge.type.headline, color = Forge.colors.text, maxLines = 1)
            detail?.let { Text(it, style = Forge.type.footnote, color = Forge.colors.textSecondary, maxLines = 2) }
        }
        // One line, "1.7 L", as every other figure with a unit.
        Row(horizontalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(value ?: "–", style = Forge.type.bodyNumber, color = Forge.colors.text, modifier = Modifier.alignByBaseline())
            Text(unit, style = Forge.type.caption, color = Forge.colors.textSecondary, modifier = Modifier.alignByBaseline())
        }
        Spacer(Modifier.width(2.dp))
        Icon(Icons.Rounded.ChevronRight, null, tint = Forge.colors.textTertiary, modifier = Modifier.size(18.dp))
    }
}
