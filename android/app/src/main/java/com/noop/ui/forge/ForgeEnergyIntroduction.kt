package com.noop.ui.forge

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Functions
import androidx.compose.material.icons.rounded.MonitorWeight
import androidx.compose.material.icons.rounded.RadioButtonChecked
import androidx.compose.material.icons.rounded.RadioButtonUnchecked
import androidx.compose.material.icons.rounded.Watch
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.core.CoreEnergyPlan
import com.noop.core.StudioText

private const val STEPS = 5

/**
 * iOS `EnergyOnboardingFlow`: five steps into the energy plan. What the three routes are, what the formula needs, how
 * active an ordinary day is, what the wearer aims for, and where that leaves them. Not one figure at the end: the
 * routes disagree, and the distance between them is the point. Shown once by itself, afterwards from the page's head.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun EnergyIntroductionSheet(p: CoreEnergyPlan.Plan, dietPace: Double?, onActivity: (String) -> Unit,
                                     onRate: (Double) -> Unit, onDone: () -> Unit, onDismiss: () -> Unit) {
    var step by remember { mutableIntStateOf(0) }
    val scroll = rememberScrollState()
    LaunchedEffect(step) { scroll.scrollTo(0) }
    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
                     containerColor = Forge.colors.canvas) {
        Column(Modifier.fillMaxWidth().forgeSheetGlow().verticalScroll(scroll).navigationBarsPadding()
                   .padding(horizontal = ForgeMetrics.screenPadding).padding(bottom = ForgeMetrics.space4),
               verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space4)) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                TextButton(onClick = onDismiss) { Text(StudioText.t("Close"), color = Forge.colors.accent) }
                Text(StudioText.t("Energy"), style = Forge.type.headline, color = Forge.colors.text, modifier = Modifier.weight(1f),
                     textAlign = androidx.compose.ui.text.style.TextAlign.Center)
                TextButton(onClick = { if (step >= STEPS - 1) onDone() else step += 1 }) {
                    Text(if (step >= STEPS - 1) StudioText.t("Done") else StudioText.t("Next"),
                         style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.accent)
                }
            }
            StepBar(step)
            when (step) {
                0 -> Why()
                1 -> Body(p)
                2 -> Activity(p, onActivity)
                3 -> Aim(p, dietPace, onRate)
                else -> Corridor(p)
            }
        }
    }
}

@Composable
private fun StepBar(step: Int) {
    val spoken = StudioText.t("Step %lld of %lld", step + 1, STEPS)
    Row(Modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = spoken }, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
        repeat(STEPS) { i ->
            Box(Modifier.weight(1f).height(3.dp).clip(CircleShape).background(if (i <= step) Forge.colors.accent else Forge.colors.divider))
        }
    }
}

@Composable
private fun StepText(title: String, body: String) {
    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        Text(title, style = Forge.type.title2, color = Forge.colors.text)
        Text(body, style = Forge.type.subhead, color = Forge.colors.textSecondary)
    }
}

@Composable
private fun Why() {
    StepText(StudioText.t("Three routes to one number"),
             StudioText.t("How much you burn in a day cannot be measured directly outside a laboratory. Everything else is an estimate by another route.\n\nForge takes three. A published formula predicts what a body like yours costs. Your strap records what your days actually looked like. And your intake against your weight change says what you must have burned, whatever any device thought.\n\nThey will not agree. The distance between them is the useful part — it tells you how much confidence the plan deserves."))
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = ForgeMetrics.space4) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            RouteSign(Icons.Rounded.Functions, ForgeTokens.StrandPalette.metricAmber.resolve(), StudioText.t("Formula predicts"))
            RouteSign(Icons.Rounded.Watch, ForgeTokens.StrandPalette.metricCyan.resolve(), StudioText.t("Your wearable recorded"))
            RouteSign(Icons.Rounded.MonitorWeight, ForgeTokens.StrandPalette.metricPurple.resolve(), StudioText.t("Intake and weight imply"))
        }
    }
}

@Composable
private fun RouteSign(icon: ImageVector, tint: Color, title: String) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
        Icon(icon, null, tint = tint, modifier = Modifier.size(24.dp))
        Text(title, style = Forge.type.subhead, color = Forge.colors.text)
    }
}

@Composable
private fun Body(p: CoreEnergyPlan.Plan) {
    StepText(StudioText.t("What the formula needs"),
             StudioText.t("Height, weight, age and sex. These four are all a basal formula uses — it is a population regression, not a measurement of your metabolism, and it cannot see anything else about you.\n\nIf you also have a body-fat figure, a better formula becomes available: Katch-McArdle works from lean mass, so it can tell two people of the same height and weight apart. It is only better when that figure is good, which is why Forge offers it rather than switching for you."))
    if (!p.hasBody) {
        Text(StudioText.t("Your height is not recorded yet. The Body page is where it goes, along with everything else that has a date."),
             style = Forge.type.subhead, color = ForgeTokens.StrandPalette.statusWarningForeground.resolve())
    }
}

@Composable
private fun Activity(p: CoreEnergyPlan.Plan, onActivity: (String) -> Unit) {
    StepText(StudioText.t("How active is an ordinary day?"),
             StudioText.t("The formula multiplies your basal rate by an activity step. These steps are conventions — the ones the literature and every calorie calculator use — and nobody's real life has a multiplier of exactly 1.55.\n\nThis is the input that moves the formula's answer most. One step up or down is worth a few hundred kilocalories a day, which is more than most people's deficit. That sensitivity is exactly why the formula's answer is worth comparing against what your strap recorded rather than trusted alone."))
    Column {
        p.words?.levels.orEmpty().forEach { level ->
            val on = p.activity == level.level
            Row(Modifier.fillMaxWidth().clickable(role = Role.RadioButton) { onActivity(level.level) }
                    .semantics { selected = on }.padding(vertical = 7.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                Icon(if (on) Icons.Rounded.RadioButtonChecked else Icons.Rounded.RadioButtonUnchecked, null,
                     tint = if (on) Forge.colors.accent else Forge.colors.textTertiary)
                Column(Modifier.weight(1f)) {
                    Text(energyActivityName(level.level), style = Forge.type.subhead, color = Forge.colors.text)
                    Text(level.detail, style = Forge.type.caption, color = Forge.colors.textSecondary)
                }
                Text(level.factor, style = Forge.type.subhead, color = Forge.colors.textTertiary)
            }
        }
    }
}

@Composable
private fun Aim(p: CoreEnergyPlan.Plan, dietPace: Double?, onRate: (Double) -> Unit) {
    val w = p.words
    StepText(StudioText.t("What are you aiming for?"), listOfNotNull(w?.aim, w?.perKilogram).joinToString("\n\n"))
    // While a diet plan runs it sets the pace, so there is nothing to choose here.
    if (dietPace != null) {
        Text(energyRateLabel(dietPace), style = Forge.type.title2, color = Forge.colors.text)
        Text(StudioText.t("Your diet plan sets this pace. Change it on the plan page at the top of Nutrition."),
             style = Forge.type.caption, color = Forge.colors.textSecondary)
    } else {
        EnergyRateSlider(p.targetKgPerWeek, large = true, onRate = onRate)
    }
}

@Composable
private fun Corridor(p: CoreEnergyPlan.Plan) {
    Text(StudioText.t("Where that leaves you"), style = Forge.type.title2, color = Forge.colors.text)
    CorridorLine(StudioText.t("Formula predicts"), p.formulaTdeeKcal)
    CorridorLine(StudioText.t("Your wearable recorded"), p.measuredMeanKcal ?: p.allDaysMeanKcal)
    CorridorLine(StudioText.t("Intake and weight imply"), p.balanceKcal)
    p.words?.let { Text(it.corridorEnd, style = Forge.type.subhead, color = Forge.colors.textSecondary) }
    Text(StudioText.t("Nothing here is a measurement of your metabolism. Each number names where it came from, so you can tell which one to doubt when they disagree."),
         style = Forge.type.caption, color = Forge.colors.textTertiary)
    Spacer(Modifier.height(ForgeMetrics.space2))
}

@Composable
private fun CorridorLine(label: String, kcal: Double?) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(label, style = Forge.type.subhead, color = Forge.colors.textSecondary, modifier = Modifier.weight(1f))
        Text(kcal?.let(::energyKcal) ?: StudioText.t("not yet"), style = Forge.type.headline,
             color = if (kcal == null) Forge.colors.textTertiary else Forge.colors.text)
    }
}
