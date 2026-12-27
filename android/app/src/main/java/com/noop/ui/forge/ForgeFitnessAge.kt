package com.noop.ui.forge

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Info
import androidx.compose.material.icons.rounded.Air
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.KeyboardArrowUp
import androidx.compose.material.icons.rounded.RadioButtonUnchecked
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.Warning
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.core.CoreAgeLess
import com.noop.core.CoreRead
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import com.noop.ui.LiquidVessel
import com.noop.ui.ProfileStore
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * Fork (DX23876): the weekly fitness age as iOS's `FitnessAgeSection` shows it at the foot of the AgeLess page: the value
 * against the wearer's age with the measured VO₂max beside it, or how many nights it still needs, and what stands
 * behind it row by row. Everything resolved by the shared core (`ageless.fitness`). Analysis migration required: no.
 */
@Composable
internal fun ForgeFitnessAge(viewModel: AppViewModel) {
    val context = LocalContext.current
    val colors = Forge.colors
    var fitness by remember { mutableStateOf<CoreAgeLess.Fitness?>(null) }
    var age by remember { mutableStateOf(0) }
    var changed by remember { mutableIntStateOf(0) }
    var refreshing by remember { mutableStateOf(false) }
    var explained by remember { mutableStateOf(false) }
    var trend by remember { mutableStateOf(false) }
    var settings by remember { mutableStateOf(false) }
    val revision = rememberDataKey("series", "daily", "body", "profile")
    LaunchedEffect(revision, changed) {
        val read = withContext(Dispatchers.IO) {
            CoreRead.open(context)
            runCatching { CoreAgeLess.fitness(context) }.getOrNull() to ProfileStore.from(context).age
        }
        read.first?.let { fitness = it }
        age = read.second
    }
    val f = fitness
    Column(Modifier.fillMaxWidth().padding(top = ForgeMetrics.space2, start = ForgeMetrics.space1)) {
        Text(StudioText.t("Weekly"), style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = Forge.sceneInk.secondary)
        Row(verticalAlignment = Alignment.Bottom) {
            Text(StudioText.t("Fitness Age"), style = Forge.type.title2.copy(fontWeight = FontWeight.Bold), color = Forge.sceneInk.text,
                 modifier = Modifier.weight(1f))
            if (f?.value != null) Text(StudioText.t("vs age %lld", age), style = Forge.type.subhead, color = Forge.sceneInk.secondary)
        }
    }
    when {
        f == null -> AgelessCard { ForgeLinesLoading(lines = 3) }
        f.value != null -> {
            ValueCard(f, f.value, explained, onTrend = { trend = true }, onExplain = { explained = !explained })
            if (f.needsWaist) ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
                Row(Modifier.fillMaxWidth().heightIn(min = 48.dp)
                        .clickable(role = Role.Button, onClickLabel = StudioText.t("Opens Settings to add your waist measurement")) { settings = true }
                        .padding(horizontal = 14.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Icon(Icons.Rounded.Air, null, tint = ForgeTokens.StrandPalette.metricCyan.resolve(), modifier = Modifier.size(18.dp))
                    Text(StudioText.t("Add your waist for a more accurate VO₂max"), style = Forge.type.footnote, color = colors.textSecondary,
                         modifier = Modifier.weight(1f))
                    Icon(Icons.Rounded.ChevronRight, null, tint = colors.textTertiary, modifier = Modifier.size(18.dp))
                }
            }
            if (explained) ReadinessCard(f, lead = null, refreshing = false, onRefresh = null, onFix = { settings = true })
        }
        else -> ReadinessCard(f, lead = f.lead, refreshing = refreshing, onFix = { settings = true }, onRefresh = {
            if (!refreshing) {
                refreshing = true
                viewModel.refreshFitnessAgeNow { refreshing = false; changed++ }
            }
        })
    }
    if (trend) ForgeOverlayPage(onDismiss = { trend = false }) {
        ForgeSceneBackdrop(ForgeBackdrop.Sky) {
            Hosted(null, onBack = { trend = false }) { com.noop.ui.VitalDetailScreen(viewModel, "fitness_age") }
        }
    }
    if (settings) ForgeOverlayPage(onDismiss = { settings = false; changed++ }) {
        ForgeSettings(viewModel, onClose = { settings = false; changed++ }, initialPage = ForgeSettingsPage.Profile)
    }
}

@Composable
private fun ValueCard(f: CoreAgeLess.Fitness, value: String, explained: Boolean, onTrend: () -> Unit, onExplain: () -> Unit) {
    val colors = Forge.colors
    val delta = f.delta.orEmpty()
    // The bound stands in the spoken line too, so a floored reading is not said as an exact one.
    val number = value.filter { it.isDigit() }.toIntOrNull() ?: 0
    val spoken = StudioText.t("Fitness Age %@%lld, %@. Tap to see the trend.", value.filterNot { it.isDigit() }, number, delta)
    AgelessCard(wash = colors.charge) {
        Row(Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onTrend)
                .semantics(mergeDescendants = true) { contentDescription = spoken },
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space4)) {
            Box(Modifier.size(96.dp), contentAlignment = Alignment.Center) {
                LiquidVessel(value = f.fill, tint = colors.charge, modifier = Modifier.size(96.dp), onTap = onTrend)
                Text(value, color = colors.onDark, style = Forge.type.title1.copy(fontSize = ForgeDisplaySize.figureLarge,
                     shadow = androidx.compose.ui.graphics.Shadow(Color.Black.copy(alpha = 0.5f), blurRadius = 12f)))  // theme-ok: the figure stands on the coloured vessel under every theme
            }
            Text(delta, style = Forge.type.subhead, color = if (f.younger == true) colors.chargeInk else colors.effortInk, modifier = Modifier.weight(1f))
            f.vo2max?.let {
                Column(horizontalAlignment = Alignment.End) {
                    Text(StudioText.t("VO₂max"), style = Forge.type.caption, color = colors.textSecondary)
                    Text(ageLessNumber(it, 0), style = Forge.type.title1.copy(fontSize = ForgeDisplaySize.figureLarge),
                         color = ForgeTokens.StrandPalette.metricCyan.resolve())
                    Text(StudioText.t("ml/kg/min"), style = Forge.type.footnote, color = colors.textTertiary)
                }
            }
            Icon(Icons.Rounded.ChevronRight, null, tint = colors.textTertiary, modifier = Modifier.size(18.dp))
        }
        // At the end of the scale the age stops moving while someone still improves; the VO₂max beside it does not.
        if (f.stops) Text(StudioText.t("Fitness Age stops here. VO₂max keeps moving."), style = Forge.type.footnote, color = colors.textTertiary)
        Text(StudioText.t("± %lld yr · a fitness comparison, not a biological age", f.band), style = Forge.type.footnote, color = colors.textTertiary)
        Box(Modifier.fillMaxWidth().height(ForgeMetrics.hairline).background(colors.divider))
        val says = if (explained) StudioText.t("How accurate is this? Hide the data behind your Fitness Age")
                   else StudioText.t("How accurate is this? Show the data behind your Fitness Age")
        Row(Modifier.fillMaxWidth().heightIn(min = 40.dp).clickable(role = Role.Button, onClick = onExplain)
                .semantics(mergeDescendants = true) { contentDescription = says },
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Icon(Icons.Outlined.Info, null, tint = colors.accent, modifier = Modifier.size(20.dp))
            Text(StudioText.t("How accurate is this?"), style = Forge.type.subhead, color = colors.text, modifier = Modifier.weight(1f))
            Icon(if (explained) Icons.Rounded.KeyboardArrowUp else Icons.Rounded.KeyboardArrowDown, null, tint = colors.textTertiary)
        }
    }
}

/** iOS's `ReadinessChecklistCard`: what stands behind the fitness age, grouped by what it does, with a way to fill it in. */
@Composable
private fun ReadinessCard(f: CoreAgeLess.Fitness, lead: String?, refreshing: Boolean, onRefresh: (() -> Unit)?, onFix: () -> Unit) {
    val colors = Forge.colors
    AgelessCard {
        Row(Modifier.fillMaxWidth().heightIn(min = 40.dp), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween) {
            if (f.confidence == "ready") AgelessChip(f.confidenceWord, colors.chargeInk, colors.charge)
            else AgelessChip(f.confidenceWord, colors.effortInk, colors.effort)
            if (refreshing) CircularProgressIndicator(Modifier.size(20.dp), color = colors.accent, strokeWidth = 2.dp)
            else if (onRefresh != null) IconButton(onClick = onRefresh, modifier = Modifier.size(40.dp)) {
                Icon(Icons.Rounded.Refresh, contentDescription = StudioText.t("Refresh Fitness Age now"), tint = colors.accent)
            }
        }
        if (lead != null) Text(lead, style = Forge.type.subhead, color = colors.textSecondary)
        ReadinessRows(StudioText.t("Drives your Fitness Age"), f.rows.filter { it.drivesAge }, onFix)
        ReadinessRows(StudioText.t("Sharpens your VO₂max"), f.rows.filterNot { it.drivesAge }, onFix)
        Text(StudioText.t("Built from published methods (Nes/HUNT) on %@. It's a fitness comparison against an average peer your age, not a biological or medical age.",
                          StudioText.t("this %@", StudioText.t("phone"))),
             style = Forge.type.footnote, color = colors.textTertiary)
    }
}

@Composable
private fun ReadinessRows(title: String, rows: List<CoreAgeLess.Row>, onFix: () -> Unit) {
    if (rows.isEmpty()) return
    val colors = Forge.colors
    AgelessLabel(title)
    rows.forEach { row ->
        Row(Modifier.fillMaxWidth().semantics(mergeDescendants = !row.fixable) { stateDescription = row.word },
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            val (icon, tint) = when (row.status) {
                "satisfied" -> Icons.Rounded.CheckCircle to colors.charge
                "partial" -> Icons.Rounded.Warning to colors.effort
                else -> Icons.Rounded.RadioButtonUnchecked to colors.textTertiary
            }
            Icon(icon, null, tint = tint, modifier = Modifier.size(18.dp))
            Column(Modifier.weight(1f)) {
                Text(row.label, style = Forge.type.body, color = colors.text)
                Text(row.detail, style = Forge.type.footnote, color = colors.textTertiary)
            }
            if (row.fixable) Text(StudioText.t("Fix in Settings"), color = colors.accent,
                 style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold),
                 modifier = Modifier.clickable(role = Role.Button, onClick = onFix).padding(vertical = 10.dp))
        }
    }
}
