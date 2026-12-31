package com.noop.ui.forge

import androidx.compose.ui.res.pluralStringResource
import androidx.compose.material.icons.rounded.ArrowCircleRight
import androidx.compose.material.icons.rounded.ChatBubble
import androidx.compose.material.icons.rounded.Forum
import androidx.compose.material.icons.rounded.Lightbulb
import androidx.activity.compose.BackHandler
import androidx.annotation.DrawableRes
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.HelpOutline
import androidx.compose.material.icons.automirrored.rounded.TrendingUp
import androidx.compose.material.icons.rounded.FitnessCenter
import androidx.compose.material.icons.rounded.Flag
import androidx.compose.material.icons.rounded.Landscape
import androidx.compose.material.icons.rounded.PauseCircle
import androidx.compose.material.icons.rounded.WaterDrop
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Info
import androidx.compose.material.icons.rounded.RadioButtonUnchecked
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.foundation.layout.IntrinsicSize
import com.noop.core.StudioText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.CoreDietPlan
import com.noop.core.CoreEnergyPlan
import com.noop.ui.legibleOnWash
import com.noop.ui.legibleText
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.text.NumberFormat
import com.noop.ui.logicalDayNow
import java.time.LocalDate
import java.util.Locale
import kotlin.math.abs
import kotlin.math.roundToInt

/*
 * Fork (DX23876), decision 2026-11-09: the diet planner, the plan page and the plan line, as iOS `DietPlannerView`,
 * `DietPlanView` and `DietPlanLine`. Every figure comes from the shared core (`food.plan*`).
 */

private val FORMS = listOf("balanced", "mediterranean", "dash", "highProtein", "flexitarian", "lowFat", "lowCarb", "keto",
                           "fasting168", "fasting52", "alternateDay", "alternateDayFull")
private val ADVANCED_FORMS = setOf("keto", "fasting52", "alternateDay", "alternateDayFull")
private val FORM_EFFORT = mapOf("balanced" to 1, "mediterranean" to 2, "dash" to 2, "highProtein" to 2, "flexitarian" to 2,
                                "lowFat" to 3, "lowCarb" to 3, "fasting168" to 3, "fasting52" to 4, "alternateDay" to 4,
                                "keto" to 5, "alternateDayFull" to 5)
private val KEEPS = listOf("breadAndPasta", "meat", "sweets", "lateEating", "regularMeals")

internal fun dietPerson(context: android.content.Context): CoreDietPlan.Person {
    val p = com.noop.ui.ProfileStore.from(context)
    return CoreDietPlan.Person(p.weightKg, p.heightCm.takeIf { it > 0 }, p.age.takeIf { it > 0 }, p.sex)
}

/** The planner's picture for a name: its own series when it exists, else a meal still life. */
@DrawableRes
private fun dietArt(context: android.content.Context, name: String, @DrawableRes fallback: Int): Int {
    val id = context.resources.getIdentifier(name, "drawable", context.packageName)
    return if (id != 0) id else fallback
}

@DrawableRes
internal fun dietFormArt(context: android.content.Context, form: String): Int {
    val fallback = when (form) {
        "balanced", "flexitarian" -> R.drawable.food_motif_dishes
        "mediterranean" -> R.drawable.food_motif_fats
        "dash" -> R.drawable.food_motif_vegetables
        "highProtein" -> R.drawable.food_motif_eggs
        "lowFat" -> R.drawable.food_motif_fruit
        "lowCarb", "keto" -> R.drawable.food_motif_meat
        else -> R.drawable.food_motif_drinks
    }
    val key = if (form.startsWith("fasting") || form.startsWith("alternate")) "diet_form_fasting" else "diet_form_" + form.lowercase()
    return dietArt(context, key, fallback)
}

@Composable
internal fun formName(form: String): String = stringResource(when (form) {
    "mediterranean" -> R.string.diet_form_mediterranean
    "dash" -> R.string.diet_form_dash
    "highProtein" -> R.string.diet_form_high_protein
    "flexitarian" -> R.string.diet_form_flexitarian
    "lowFat" -> R.string.diet_form_low_fat
    "lowCarb" -> R.string.diet_form_low_carb
    "keto" -> R.string.diet_form_keto
    "fasting168" -> R.string.diet_form_fasting168
    "fasting52" -> R.string.diet_form_fasting52
    "alternateDay" -> R.string.diet_form_alternate_day
    "alternateDayFull" -> R.string.diet_form_alternate_day_full
    else -> R.string.diet_form_balanced
})

@Composable
private fun formWhy(form: String): String = stringResource(when (form) {
    "mediterranean" -> R.string.diet_why_mediterranean
    "dash" -> R.string.diet_why_dash
    "highProtein" -> R.string.diet_why_high_protein
    "flexitarian" -> R.string.diet_why_flexitarian
    "lowFat" -> R.string.diet_why_low_fat
    "lowCarb" -> R.string.diet_why_low_carb
    "keto" -> R.string.diet_why_keto
    "fasting168" -> R.string.diet_why_fasting168
    "fasting52" -> R.string.diet_why_fasting52
    "alternateDay" -> R.string.diet_why_alternate_day
    "alternateDayFull" -> R.string.diet_why_alternate_day_full
    else -> R.string.diet_why_balanced
})

@Composable
private fun goalName(goal: String): String = stringResource(when (goal) {
    "recomp" -> R.string.diet_goal_recomp
    "maintain" -> R.string.diet_goal_maintain
    "gain" -> R.string.diet_goal_gain
    else -> R.string.diet_goal_lose
})

@Composable
private fun effortName(effort: String): String = stringResource(when (effort) {
    "doable" -> R.string.diet_effort_doable
    "demanding" -> R.string.diet_effort_demanding
    "veryHard" -> R.string.diet_effort_very_hard
    else -> R.string.diet_effort_easy
})

@Composable
private fun effortTint(score: Double): Color = nutrientTint(when {
    score < 2 -> "fiber_g"; score < 3 -> "calcium_mg"; score < 4.5 -> "potassium_mg"; else -> "iron_mg"
}, Forge.colors.dark)

@Composable
private fun addonName(addon: String?): String = stringResource(when (addon) {
    "pescatarian" -> R.string.diet_addon_pescatarian
    "vegetarian" -> R.string.diet_addon_vegetarian
    "vegan" -> R.string.diet_addon_vegan
    else -> R.string.diet_addon_none
})

@Composable
private fun foodNoteText(note: String): String? = when (note) {
    "paceCapped" -> stringResource(R.string.diet_note_pace_capped)
    "paceAboveRecommended" -> stringResource(R.string.diet_note_pace_above)
    "floorApplied" -> stringResource(R.string.diet_note_floor)
    "proteinLow" -> stringResource(R.string.diet_note_protein_low)
    "youngNoDeficit" -> stringResource(R.string.diet_note_young)
    "pregnancyNoDeficit" -> stringResource(R.string.diet_note_pregnancy)
    "underweightNoDeficit" -> stringResource(R.string.diet_note_underweight)
    "goalWeightRaised" -> stringResource(R.string.diet_note_goal_raised)
    else -> null
}

@Composable
private fun holdText(hold: String): String = stringResource(when (hold) {
    "manualSteering" -> R.string.diet_hold_manual
    "tooEarly" -> R.string.diet_hold_too_early
    "notAWeekYet" -> R.string.diet_hold_week
    "fewLoggedDays" -> R.string.diet_hold_logs
    "fewWeighIns" -> R.string.diet_hold_weighins
    "dietBreak" -> R.string.diet_hold_break
    "burnModelChanged" -> R.string.diet_hold_burn_model
    "scaleCorrection" -> R.string.diet_hold_scale
    else -> R.string.diet_hold_on_plan
})

private fun pct(v: Double): String = NumberFormat.getNumberInstance(Locale.getDefault()).apply { maximumFractionDigits = 2 }.format(v) + " %"
/**
 * A body weight stored in kilograms, in the wearer's unit from Settings › Units, as iOS `DietText.weight`. The diet
 * pages printed kilograms whatever the unit setting said, so an Imperial wearer was asked for a goal in kg.
 */
internal fun dietWeight(kg: Double, system: com.noop.ui.UnitSystem): String {
    val shown = if (system == com.noop.ui.UnitSystem.IMPERIAL) com.noop.ui.UnitFormatter.kgToPounds(kg) else kg
    // Rounded first, so a trend of -0.04 reads "0 kg" rather than "-0 kg".
    val rounded = (shown * 10).roundToInt() / 10.0
    return NumberFormat.getNumberInstance(Locale.getDefault()).apply { maximumFractionDigits = 1 }
        .format(if (rounded == 0.0) 0.0 else rounded) + " " + com.noop.ui.UnitFormatter.massUnit(system)
}

/** A goal weight as the planner picks it, kept in kilograms: whole pounds under Imperial, half kilograms otherwise. */
internal fun dietSnappedGoalKg(kg: Double, system: com.noop.ui.UnitSystem): Double =
    if (system == com.noop.ui.UnitSystem.IMPERIAL) {
        com.noop.ui.UnitFormatter.kgToPounds(kg).roundToInt() / com.noop.ui.UnitFormatter.POUNDS_PER_KILOGRAM
    } else {
        (kg * 2).roundToInt() / 2.0
    }

@Composable
private fun kg(v: Double): String = dietWeight(v, com.noop.ui.UnitPrefs.system(LocalContext.current))

@Composable
private fun EffortDots(effort: Int) {
    val tint = effortTint(effort.toDouble())
    val spoken = StudioText.t("Effort %lld of 5", effort)
    Row(Modifier.semantics { contentDescription = spoken }, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
        (1..5).forEach { i -> Box(Modifier.size(6.dp).background(if (i <= effort) tint else Forge.colors.textTertiary.copy(alpha = 0.3f), CircleShape)) }
    }
}

@Composable
private fun ChoiceCard(@DrawableRes image: Int?, title: String, detail: String, selected: Boolean, badge: String? = null,
                       effort: Int? = null, enabled: Boolean = true, onClick: () -> Unit) {
    val colors = Forge.colors
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(ForgeMetrics.cardRadius))
            .background(colors.surface.copy(alpha = if (enabled) 1f else 0.4f))
            .border(BorderStroke(2.dp, if (selected) colors.accent else Color.Transparent), RoundedCornerShape(ForgeMetrics.cardRadius))
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick).padding(12.dp),
           verticalArrangement = Arrangement.spacedBy(6.dp)) {
        if (image != null) {
            Image(painterResource(image), null, contentScale = ContentScale.Crop,
                  modifier = Modifier.fillMaxWidth().height(96.dp).clip(RoundedCornerShape(ForgeMetrics.lRadius)))
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(title, style = Forge.type.headline, color = colors.text, modifier = Modifier.weight(1f))
            effort?.let { EffortDots(it) }
        }
        badge?.let { Text(it, style = Forge.type.caption, color = colors.accent) }
        Text(detail, style = Forge.type.footnote, color = colors.textSecondary)
    }
}

@Composable
private fun CheckRow(title: String, on: Boolean, onToggle: () -> Unit) {
    ForgeCard(Modifier.fillMaxWidth().clickable(role = Role.Checkbox, onClick = onToggle)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(title, style = Forge.type.body, color = Forge.colors.text, modifier = Modifier.weight(1f))
            Icon(if (on) Icons.Rounded.CheckCircle else Icons.Rounded.RadioButtonUnchecked, null,
                 tint = if (on) Forge.colors.accent else Forge.colors.textSecondary)
        }
    }
}

@Composable
private fun ExplainCard(title: String, text: String, art: String?) {
    val context = LocalContext.current
    var sources by remember { mutableStateOf(false) }
    ForgeCard(Modifier.fillMaxWidth()) {
        if (art != null) {
            Image(painterResource(dietArt(context, art, R.drawable.food_score_hero)), null, contentScale = ContentScale.Crop,
                  modifier = Modifier.fillMaxWidth().height(140.dp).clip(RoundedCornerShape(ForgeMetrics.lRadius)))
            Spacer(Modifier.height(ForgeMetrics.space2))
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(title, style = Forge.type.headline, color = Forge.colors.text, modifier = Modifier.weight(1f))
            Icon(Icons.Rounded.Info, stringResource(R.string.diet_sources_title), tint = Forge.colors.textSecondary,
                 modifier = Modifier.clickable(role = Role.Button) { sources = !sources }.padding(8.dp))
        }
        Text(text, style = Forge.type.body, color = Forge.colors.textSecondary)
        if (sources) Text(stringResource(R.string.diet_sources), style = Forge.type.caption, color = Forge.colors.textSecondary)
    }
}

@Composable
private fun ForecastChart(weeks: List<CoreDietPlan.Week>, goalKg: Double?, goalWeek: Int?) {
    val colors = Forge.colors
    // iOS's span: a little past the goal when it is in reach, half a year without one, at most the whole forecast.
    val all = weeks.size - 1
    val span = when { goalKg == null -> minOf(26, all); goalWeek == null -> all; else -> minOf(all, maxOf(12, goalWeek + 6)) }
    val shown = weeks.take(span + 1)
    if (shown.size < 2) return
    val values = shown.flatMap { listOf(it.lowKg, it.highKg) } + listOfNotNull(goalKg)
    val low = values.min() - 1; val high = values.max() + 1
    val imperial = com.noop.ui.UnitPrefs.system(LocalContext.current) == com.noop.ui.UnitSystem.IMPERIAL
    fun mass(kg: Double) = String.format(java.util.Locale.getDefault(), "%.1f", if (imperial) com.noop.ui.UnitFormatter.kgToPounds(kg) else kg)
    // The likely weight of a week and the range it may lie in; a forecast has no newest reading, so it rests on its end.
    if (goalKg != null) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Icon(Icons.Rounded.Flag, null, tint = colors.textSecondary, modifier = Modifier.size(14.dp))
        Text(StudioText.t("Goal %@", kg(goalKg)), style = Forge.type.caption, color = colors.textSecondary)
    }
    ReadableChart(shown.size, { i -> shown.getOrNull(i)?.let { w ->
        ChartReading(mass(w.midKg) + if (imperial) " lb" else " kg", com.noop.core.StudioText.t("Week %lld", w.week),
                     com.noop.core.StudioText.t("%@ to %@", mass(w.lowKg), mass(w.highKg)))
    } }, colors.food, shown, edges = true, y = { i -> (size.height * (1 - (shown[i].midKg - low) / (high - low))).toFloat() }) { reading ->
    Canvas(Modifier.fillMaxWidth().height(180.dp).then(reading)
               .spokenChart(stringResource(R.string.wt_title), shown.map { it.midKg }, massFigure())) {
        fun x(i: Int) = size.width * i / (shown.size - 1)
        fun y(v: Double) = (size.height * (1 - (v - low) / (high - low))).toFloat()
        val band = Path().apply {
            moveTo(x(0), y(shown[0].highKg)); shown.forEachIndexed { i, w -> lineTo(x(i), y(w.highKg)) }
            shown.indices.reversed().forEach { i -> lineTo(x(i), y(shown[i].lowKg)) }; close()
        }
        drawPath(band, colors.food.copy(alpha = 0.24f))
        // A forecast, not readings: no newest dot, and the same weight along its whole length.
        drawPath(monotonePath(shown.mapIndexed { i, w -> Offset(x(i), y(w.midKg)) }), colors.food, style = Stroke(ForgeChart.line.toPx()))
        goalKg?.let { g -> drawLine(colors.textSecondary, Offset(0f, y(g)), Offset(size.width, y(g)), strokeWidth = 1.dp.toPx(),
                                    pathEffect = androidx.compose.ui.graphics.PathEffect.dashPathEffect(floatArrayOf(10f, 10f))) }
    }
    }
    // Three weeks named under the line: where it starts, its middle and its end.
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
        listOf(0, span / 2, span).distinct().forEach { i ->
            Text(StudioText.t("Wk %lld", shown[i].week), style = Forge.type.caption, color = colors.textSecondary)
        }
    }
}

@Composable
private fun NumbersCard(r: CoreDietPlan.Resolved, hide: Boolean, day: CoreDietPlan.PlanDay? = null, onBurn: (() -> Unit)? = null) {
    val colors = Forge.colors
    ForgeCard(Modifier.fillMaxWidth()) {
        if (!hide) {
            Row(verticalAlignment = Alignment.Bottom) {
                Text(kcalText(r.averageKcal), style = Forge.type.heroNumber, color = colors.text)
                Spacer(Modifier.width(6.dp))
                Text(stringResource(R.string.diet_kcal_a_day), style = Forge.type.body, color = colors.textSecondary, modifier = Modifier.weight(1f))
                Column(horizontalAlignment = Alignment.End) {
                    EffortDots(r.effortScore.roundToInt())
                    Text(effortName(r.effort), style = Forge.type.caption, color = effortTint(r.effortScore))
                }
            }
            r.fastingDayKcal?.let { f ->
                Text(stringResource(R.string.diet_fasting_days_line, kcalText(r.eatingDayKcal), kcalText(f)), style = Forge.type.footnote, color = colors.textSecondary)
            }
            if (day?.trainingKcal != null && day.restKcal != null) {
                Text(StudioText.t("Training days %@ kcal · rest days %@ kcal", kcalText(day.trainingKcal), kcalText(day.restKcal)),
                     style = Forge.type.footnote, color = colors.textSecondary)
            }
            if (day != null && r.adjustmentKcal != 0.0) {
                Text(if (r.adjustmentKcal < 0) StudioText.t("Forge has lowered it by %@ kcal so far, from your trend.", kcalText(-r.adjustmentKcal))
                     else StudioText.t("Forge has raised it by %@ kcal so far, from your trend.", kcalText(r.adjustmentKcal)),
                     style = Forge.type.footnote, color = colors.textSecondary)
            }
        }
        Spacer(Modifier.height(ForgeMetrics.space2))
        Row(Modifier.fillMaxWidth()) {
            listOf(Triple(R.string.food_protein, r.proteinG, colors.protein), Triple(R.string.food_carbs, r.carbsG, colors.carbs),
                   Triple(R.string.food_fat, r.fatG, colors.fat)).forEach { (name, g, tint) ->
                Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Box(Modifier.size(8.dp).background(tint, CircleShape)); Spacer(Modifier.width(4.dp))
                        Text(stringResource(name), style = Forge.type.footnote, color = colors.textSecondary)
                    }
                    Text(stringResource(R.string.food_grams_value, gramsText(g)), style = Forge.type.title2, color = colors.text)
                }
            }
        }
        if (!hide) {
            Spacer(Modifier.height(ForgeMetrics.space2))
            Text(when {
                r.dailyDeltaKcal < 0 -> stringResource(R.string.diet_burn_less, kcalText(r.burnKcal), kcalText(-r.dailyDeltaKcal))
                r.dailyDeltaKcal > 0 -> stringResource(R.string.diet_burn_more, kcalText(r.burnKcal), kcalText(r.dailyDeltaKcal))
                else -> stringResource(R.string.diet_burn_same, kcalText(r.burnKcal))
            }, style = Forge.type.footnote, color = colors.textSecondary)
        }
        onBurn?.let {
            Row(Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = it).heightIn(min = 44.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(StudioText.t("How your burn is worked out"), style = Forge.type.subhead, color = colors.accent, modifier = Modifier.weight(1f))
                Icon(Icons.Rounded.ChevronRight, null, tint = colors.accent)
            }
        }
    }
}

/** What the plan has often and what now and then (iOS `DietPlanView.fits`), named by the core. */
@Composable
private fun SuitsCard(often: List<String>, seldom: List<String>, leavesSomethingOut: Boolean) {
    val colors = Forge.colors
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(StudioText.t("Often"), style = Forge.type.headline, color = colors.text)
            MotifRow(often)
            Text(if (leavesSomethingOut) StudioText.t("Now and then, or not at all") else StudioText.t("Now and then"), style = Forge.type.headline, color = colors.text)
            MotifRow(seldom)
            Text(StudioText.t("Foods that suit your plan carry a small leaf when you add them. Nothing is forbidden."),
                 style = Forge.type.footnote, color = colors.textSecondary)
        }
    }
}

@Composable
private fun MotifRow(motifs: List<String>) {
    Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        motifs.forEach { m ->
            val picture = foodMotifDrawable(m) ?: return@forEach
            Column(Modifier.width(76.dp).semantics(mergeDescendants = true) {}, horizontalAlignment = Alignment.CenterHorizontally,
                   verticalArrangement = Arrangement.spacedBy(4.dp)) {
                FoodMotifPicture(picture, Modifier.size(72.dp, 54.dp))
                Text(motifName(m), style = Forge.type.caption, color = Forge.colors.textSecondary, maxLines = 2,
                     textAlign = androidx.compose.ui.text.style.TextAlign.Center)
            }
        }
    }
}

internal fun motifName(motif: String): String = StudioText.t(when (motif) {
    "bread" -> "Bread"; "grains" -> "Grains"; "fruit" -> "Fruit"; "vegetables" -> "Vegetables"
    "legumes" -> "Pulses and nuts"; "dairy" -> "Dairy"; "eggs" -> "Eggs"; "fish" -> "Fish"; "meat" -> "Red meat"
    "poultry" -> "Poultry"; "sweets" -> "Sweets"; "drinks" -> "Sweet drinks"; "fats" -> "Oils and fats"
    else -> "Ready meals"
})

/** The guided planner: one question a step, pictures, a live readout of calories and effort, a forecast at the end. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun ForgeDietPlanner(start: CoreDietPlan.Plan?, burnKcal: Double?, kcalPerKg: Double?, onClose: () -> Unit,
                              onSaved: (CoreDietPlan.Plan) -> Unit) {
    val context = LocalContext.current
    val colors = Forge.colors
    val person = remember { dietPerson(context) }
    var draft by remember { mutableStateOf(start ?: CoreDietPlan.Plan(startDay = logicalDayNow().toString(), startWeightKg = person.weightKg)) }
    var step by remember { mutableIntStateOf(0) }
    var likesRules by remember { mutableStateOf(false) }
    var resolved by remember { mutableStateOf<CoreDietPlan.Resolved?>(null) }
    var suggestions by remember { mutableStateOf<List<CoreDietPlan.Suggestion>>(emptyList()) }
    LaunchedEffect(draft) { resolved = withContext(Dispatchers.IO) { CoreDietPlan.resolve(draft, person, burnKcal, kcalPerKg, logicalDayNow().toString()) } }
    LaunchedEffect(draft.keep, draft.strength, draft.mode, likesRules) {
        suggestions = withContext(Dispatchers.IO) { CoreDietPlan.suggest(draft.keep, likesRules, draft.strength, draft.mode) }
    }
    // The training-day step and recomposition need the planner's sessions and the usual weekdays (core `food.planTraining`)
    // and the latest body fat, as iOS's planner reads them.
    val training by androidx.compose.runtime.produceState(CoreDietPlan.Training(emptyList(), emptyList())) {
        value = withContext(Dispatchers.IO) { CoreDietPlan.training(dismissedTrainingWorkouts(context)) }
    }
    val bodyFat by androidx.compose.runtime.produceState<Double?>(null) {
        value = withContext(Dispatchers.IO) { com.noop.core.CoreBody.snapshot(context)?.bodyFat?.lastOrNull()?.value }
    }
    // iOS skips the training-day step when holding in the simple mode; recomposition needs two training days to go on.
    fun skipped(s: Int) = s == 7 && draft.goal == "maintain" && draft.mode == "simple"
    fun back() { if (step > 0) { step--; if (skipped(step)) step-- } else onClose() }
    val blocked = step == 7 && draft.goal == "recomp" && (draft.trainingWeekdays.orEmpty().size < 2) && training.plannedThisWeek.size < 2
    BackHandler { back() }
    val steps = 11
    val unitSystem = com.noop.ui.UnitPrefs.system(context)
    val r = resolved
    Column(Modifier.fillMaxWidth()) {
        SettingsColumn {
            PageTitle(stringResource(R.string.diet_plan_your_diet), { back() })
            androidx.compose.material3.LinearProgressIndicator(progress = { (step + 1f) / steps }, color = colors.accent,
                modifier = Modifier.fillMaxWidth())
            fun title(@androidx.annotation.StringRes id: Int): @Composable () -> Unit = { Text(stringResource(id), style = Forge.type.title1, color = Forge.sceneInk.text) }
            when (step) {
                0 -> {
                    ExplainCard(stringResource(R.string.diet_explain_start_title), StudioText.t("A plan works when you can keep it. Forge starts from what you eat and burn today, asks a few questions and then checks every week how your body answers. Whether you lose, hold or build muscle, slow and steady beats short and hard, because the body pushes back against quick changes. After losing weight, for example, you get noticeably hungrier and burn a little less, and in large reviews more than half of the weight lost comes back within two years. So Forge plans with you slowly and honestly, with habits you will still live in a year."),
                                if (start == null) wearerPhoto("diet_photo_start_m", "diet_photo_start", "diet_photo_start") else "diet_photo_change")
                    title(R.string.diet_q_mode)()
                    ChoiceCard(null, stringResource(R.string.diet_mode_simple), stringResource(R.string.diet_mode_simple_detail),
                               draft.mode == "simple") { draft = draft.copy(mode = "simple", steering = "coached",
                                   form = if (draft.form in ADVANCED_FORMS) "balanced" else draft.form, pacePercent = minOf(draft.pacePercent, 1.0)) }
                    ChoiceCard(null, stringResource(R.string.diet_mode_advanced), stringResource(R.string.diet_mode_advanced_detail),
                               draft.mode == "advanced") { draft = draft.copy(mode = "advanced") }
                }
                1 -> {
                    title(R.string.diet_q_goal)()
                    listOf("lose" to R.drawable.food_motif_vegetables, "maintain" to R.drawable.food_score_hero, "gain" to R.drawable.food_motif_poultry,
                           "recomp" to R.drawable.food_motif_eggs).forEach { (g, img) ->
                        ChoiceCard(dietArt(context, "diet_goal_$g", img), goalName(g), stringResource(when (g) {
                            "maintain" -> R.string.diet_goal_maintain_detail; "gain" -> R.string.diet_goal_gain_detail
                            "recomp" -> R.string.diet_goal_recomp_detail; else -> R.string.diet_goal_lose_detail
                        }), draft.goal == g) {
                            // As iOS: a goal weight from the other direction is dropped; gaining and recomposition need
                            // strength training and take the usual weekdays; recomposition has no goal weight or pace.
                            var next = draft.copy(goal = g)
                            val gw = next.goalWeightKg
                            if (gw != null && ((g == "gain" && gw <= person.weightKg) || (g == "lose" && gw >= person.weightKg))) next = next.copy(goalWeightKg = null)
                            if (g == "recomp" || g == "gain") {
                                next = next.copy(strength = true)
                                if (next.trainingWeekdays == null && training.usualWeekdays.isNotEmpty()) next = next.copy(trainingWeekdays = training.usualWeekdays)
                            }
                            next = if (g == "recomp") next.copy(goalWeightKg = null)
                                   else if (g == "gain") next.copy(pacePercent = 0.25)
                                   else if (next.pacePercent == 0.0) next.copy(pacePercent = 0.5) else next.copy(pacePercent = minOf(next.pacePercent, 1.0))
                            draft = next
                        }
                    }
                    if (person.sex.lowercase() != "male") CheckRow(stringResource(R.string.diet_pregnant), draft.pregnantOrNursing) {
                        draft = draft.copy(pregnantOrNursing = !draft.pregnantOrNursing)
                    }
                }
                2 -> {
                    ForgePagePhoto(R.drawable.diet_photo_baseline, height = 96.dp)
                    StepReason("Your weight and your burn set every number that follows.")
                    title(R.string.diet_q_start)()
                    ForgeCard(Modifier.fillMaxWidth()) {
                        Row { Text(stringResource(R.string.diet_today), Modifier.weight(1f), color = colors.text); Text(kg(person.weightKg), color = colors.textSecondary) }
                        Row { Text(stringResource(R.string.diet_usual_burn), Modifier.weight(1f), color = colors.text); Text(stringResource(R.string.forge_ed_kcal, kcalText(r?.burnKcal)), color = colors.textSecondary) }
                        Text(stringResource(R.string.diet_start_note), style = Forge.type.footnote, color = colors.textSecondary)
                    }
                    if (draft.goal != "maintain" && draft.goal != "recomp") {
                        title(R.string.diet_q_goal_weight)()
                        ForgeCard(Modifier.fillMaxWidth()) {
                            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                Pill(stringResource(R.string.diet_no_goal_weight), draft.goalWeightKg == null, Modifier.weight(1f)) { draft = draft.copy(goalWeightKg = null) }
                                Pill(stringResource(R.string.diet_set_goal_weight), draft.goalWeightKg != null, Modifier.weight(1f)) {
                                    if (draft.goalWeightKg == null) draft = draft.copy(goalWeightKg = dietSnappedGoalKg(person.weightKg * (if (draft.goal == "lose") 0.9 else 1.05), unitSystem))
                                }
                            }
                            draft.goalWeightKg?.let { g ->
                                val range = if (draft.goal == "gain") person.weightKg.toFloat()..(person.weightKg * 1.25).toFloat()
                                            else (person.weightKg * 0.6).toFloat()..person.weightKg.toFloat()
                                Text(kg(g), style = Forge.type.heroNumber, color = colors.text)
                                Slider(g.toFloat().coerceIn(range), { draft = draft.copy(goalWeightKg = dietSnappedGoalKg(it.toDouble(), unitSystem)) }, valueRange = range,
                                       colors = SliderDefaults.colors(thumbColor = colors.food, activeTrackColor = colors.food))
                            }
                        }
                        // Never a goal below a healthy weight; the plan already runs to this one, so the page says it.
                        r?.goalWeightKg?.takeIf { "goalWeightRaised" in r.notes }?.let {
                            Text(StudioText.t("The lowest healthy weight for your height is about %@. Forge plans to that.", kg(it)),
                                 style = Forge.type.footnote, color = colors.textSecondary)
                        }
                    }
                }
                3 -> if (draft.goal == "recomp") {
                    DietRecompStep(draft, bodyFat, person.sex) { draft = it }
                } else {
                    if (draft.goal == "maintain") Text(StudioText.t("No pace needed"), style = Forge.type.title1, color = Forge.sceneInk.text)
                    else {
                        StepReason("A slower pace is easier to keep and keeps more muscle.")
                        title(R.string.diet_q_pace)()
                    }
                    if (draft.goal == "maintain") Text(stringResource(R.string.diet_no_pace), color = colors.textSecondary)
                    else if (draft.mode == "simple") {
                        val paces = if (draft.goal == "gain") listOf(R.string.diet_pace_gentle to 0.25, R.string.diet_pace_normal to 0.5)
                                    else listOf(R.string.diet_pace_gentle to 0.5, R.string.diet_pace_normal to 0.75, R.string.diet_pace_ambitious to 1.0)
                        paces.forEach { (name, p) ->
                            ChoiceCard(null, stringResource(name), stringResource(R.string.diet_pace_detail, pct(p), kg(person.weightKg * p / 100)),
                                       abs(draft.pacePercent - p) < 0.01) { draft = draft.copy(pacePercent = p) }
                        }
                    } else {
                        ForgeCard(Modifier.fillMaxWidth()) {
                            Row { Text(stringResource(R.string.diet_pace_a_week, pct(draft.pacePercent)), Modifier.weight(1f), style = Forge.type.headline, color = colors.text)
                                  Text(kg(person.weightKg * draft.pacePercent / 100), color = colors.textSecondary) }
                            Slider(draft.pacePercent.toFloat(), { draft = draft.copy(pacePercent = (it * 20).roundToInt() / 20.0) },
                                   valueRange = 0.1f..(if (draft.goal == "gain") 1f else 1.5f),
                                   colors = SliderDefaults.colors(thumbColor = colors.food, activeTrackColor = colors.food))
                        }
                    }
                    r?.notes?.filter { it == "paceAboveRecommended" }?.forEach { n -> foodNoteText(n)?.let { Text(it, style = Forge.type.footnote, color = colors.textSecondary) } }
                    if (draft.goal == "lose") ExplainCard(stringResource(R.string.diet_explain_pace_title), stringResource(R.string.diet_explain_pace), "diet_explain_pace")
                }
                4 -> {
                    ForgePagePhoto(R.drawable.diet_photo_preferences, height = 96.dp)
                    StepReason("The plan you keep up beats the strictest one. Forge suggests ways of eating around your life.")
                    title(R.string.diet_q_keep)()
                    Text(stringResource(R.string.diet_keep_note), style = Forge.type.footnote, color = colors.textSecondary)
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        KEEPS.forEach { k ->
                            Pill(stringResource(when (k) { "breadAndPasta" -> R.string.diet_keep_bread; "meat" -> R.string.diet_keep_meat
                                "sweets" -> R.string.diet_keep_sweets; "lateEating" -> R.string.diet_keep_late; else -> R.string.diet_keep_meals }),
                                 k in draft.keep) { draft = draft.copy(keep = if (k in draft.keep) draft.keep - k else draft.keep + k) }
                        }
                    }
                    CheckRow(stringResource(R.string.diet_likes_rules), likesRules) { likesRules = !likesRules }
                    CheckRow(stringResource(R.string.diet_strength), draft.strength) { draft = draft.copy(strength = !draft.strength) }
                }
                5 -> {
                    title(R.string.diet_q_form)()
                    if (suggestions.isNotEmpty()) Text(stringResource(R.string.diet_suggested), style = Forge.type.subhead, color = colors.textSecondary)
                    suggestions.forEach { s -> FormCard(s.form, draft, stringResource(when (s.reason) {
                        "closestToYourLog" -> R.string.diet_reason_log; "keepsWhatYouLove" -> R.string.diet_reason_keeps
                        "likesRules" -> R.string.diet_reason_rules; "strength" -> R.string.diet_reason_strength; else -> R.string.diet_reason_easy
                    })) { draft = it } }
                    ExplainCard(stringResource(R.string.diet_explain_forms_title), stringResource(R.string.diet_explain_forms), null)
                    Text(stringResource(R.string.diet_all_forms), style = Forge.type.subhead, color = colors.textSecondary)
                    FORMS.filter { (draft.mode == "advanced" || it !in ADVANCED_FORMS) && suggestions.none { s -> s.form == it } }
                        .forEach { f -> FormCard(f, draft, null) { draft = it } }
                }
                6 -> {
                    title(R.string.diet_q_addon)()
                    listOf(null, "pescatarian", "vegetarian", "vegan").forEach { a ->
                        val blocked = a == "vegan" && draft.form == "keto"
                        ChoiceCard(dietArt(context, "diet_form_" + (a ?: "balanced"), if (a == null) R.drawable.food_motif_dishes else if (a == "pescatarian") R.drawable.food_motif_fish else R.drawable.food_motif_legumes),
                                   addonName(a), if (blocked) stringResource(R.string.diet_addon_blocked) else stringResource(when (a) {
                                       "pescatarian" -> R.string.diet_addon_pescatarian_detail; "vegetarian" -> R.string.diet_addon_vegetarian_detail
                                       "vegan" -> R.string.diet_addon_vegan_detail; else -> R.string.diet_addon_none_detail }),
                                   draft.addon == a, enabled = !blocked) { draft = draft.copy(addon = a) }
                    }
                }
                7 -> DietTrainingStep(draft, training) { draft = it }
                8 -> {
                    StepReason("Forge works these out from your burn, your goal and your way of eating.")
                    title(R.string.diet_q_numbers)()
                    r?.let { NumbersCard(it, false) }
                    if (draft.mode == "advanced") ForgeCard(Modifier.fillMaxWidth()) {
                        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            listOf("coached" to R.string.diet_steer_coached, "caloriesOnly" to R.string.diet_steer_calories, "manual" to R.string.diet_steer_manual).forEach { (s, n) ->
                                Pill(stringResource(n), draft.steering == s, Modifier.weight(1f)) { draft = draft.copy(steering = s) }
                            }
                        }
                        if (draft.steering == "manual") Dial(stringResource(R.string.diet_dial_kcal), (draft.fixedKcal ?: r?.averageKcal ?: 2000.0), 1200f..6000f,
                            { "${kcalText(it)} kcal" }) { draft = draft.copy(fixedKcal = (it / 25).roundToInt() * 25.0) }
                        // Stored per kilogram; under Imperial it reads per pound (1.6 g per kg is about 0.73 g per lb), as on iOS.
                        val perLb = unitSystem == com.noop.ui.UnitSystem.IMPERIAL
                        Dial(stringResource(if (perLb) R.string.diet_dial_protein_lb else R.string.diet_dial_protein),
                             draft.proteinPerKg ?: ((r?.proteinG ?: 0.0) / maxOf(1.0, person.weightKg)).coerceIn(1.2, 2.4), 1.2f..2.4f,
                             { if (perLb) String.format(Locale.getDefault(), "%.2f g", it / com.noop.ui.UnitFormatter.POUNDS_PER_KILOGRAM)
                               else String.format(Locale.getDefault(), "%.1f g", it) }) { draft = draft.copy(proteinPerKg = (it * 10).roundToInt() / 10.0) }
                        if (draft.form != "lowCarb" && draft.form != "keto") Dial(stringResource(R.string.diet_dial_carbs), draft.carbShareOfRest ?: 0.55, 0.2f..0.8f,
                            { pct(it * 100) }) { draft = draft.copy(carbShareOfRest = (it * 20).roundToInt() / 20.0) }
                    }
                    r?.notes?.filter { it != "goalWeightRaised" && it != "paceAboveRecommended" }?.forEach { n ->
                        foodNoteText(n)?.let { Text(it, style = Forge.type.footnote, color = colors.textSecondary) }
                    }
                }
                9 -> {
                    ForgePagePhoto(R.drawable.diet_photo_timeline, height = 96.dp)
                    StepReason("So you know what to expect, and when.")
                    Text(StudioText.t("How your plan runs"), style = Forge.type.title1, color = Forge.sceneInk.text)
                    r?.let { PlanJourney(it.journey) }
                }
                else -> {
                    title(R.string.diet_q_summary)()
                    ForgePagePhoto(R.drawable.diet_photo_summary, height = 76.dp)
                    r?.let { res ->
                        Text(listOfNotNull(goalName(res.goal), formName(draft.form), draft.addon?.let { addonName(it) }).joinToString(" · "), style = Forge.type.headline, color = Forge.sceneInk.text)
                        if (res.goal != "maintain" && res.goal != "recomp") ForgeCard(Modifier.fillMaxWidth()) {
                            ForecastChart(res.weeks, res.goalWeightKg, res.goalWeeks?.second)
                            Text(forecastLine(res), style = Forge.type.body, color = colors.text)
                            Text(stringResource(R.string.diet_band_note), style = Forge.type.footnote, color = colors.textSecondary)
                        }
                        NumbersCard(res, draft.hideNumbers)
                        res.notes.forEach { n -> foodNoteText(n)?.let { Text(it, style = Forge.type.footnote, color = colors.textSecondary) } }
                    }
                    CheckRow(stringResource(R.string.diet_hide_numbers), draft.hideNumbers) { draft = draft.copy(hideNumbers = !draft.hideNumbers) }
                    if (draft.goal == "recomp") ExplainCard(stringResource(R.string.diet_explain_recomp_title),
                        stringResource(R.string.diet_explain_recomp) + "\n\n" + stringResource(R.string.diet_recomp_sources), null)
                    else ExplainCard(stringResource(R.string.diet_explain_hold_title), stringResource(R.string.diet_explain_hold), "diet_photo_timeline")
                }
            }
            Row(Modifier.fillMaxWidth().padding(vertical = ForgeMetrics.space3), verticalAlignment = Alignment.CenterVertically) {
                if (step in 3..8 && r != null) Column(Modifier.weight(1f)) {
                    Text(stringResource(R.string.forge_ed_kcal, kcalText(r.averageKcal)), style = Forge.type.headline, color = colors.text)
                    Text(effortName(r.effort), style = Forge.type.caption, color = effortTint(r.effortScore))
                } else Spacer(Modifier.weight(1f))
                Box(Modifier.clip(CircleShape).background(if (blocked) colors.accent.copy(alpha = 0.4f) else colors.accentFill)
                        .clickable(role = Role.Button, enabled = !blocked) {
                        if (step < steps - 1) { step++; if (skipped(step)) step++ } else {
                            val saved = draft.copy(startWeightKg = person.weightKg,
                                startDay = if (start == null || start.goal != draft.goal || start.form != draft.form) logicalDayNow().toString() else draft.startDay)
                            CoreDietPlan.save(context, saved); onSaved(saved)
                        }
                    }.padding(horizontal = 28.dp, vertical = 14.dp)) {
                    Text(stringResource(if (step < steps - 1) R.string.diet_next else R.string.diet_start_plan), style = Forge.type.headline, color = colors.onAccent)
                }
            }
        }
    }
}

/** Why the planner asks this step (iOS `DietPlannerView.header`). */
@Composable
private fun StepReason(why: String) {
    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Icon(Icons.AutoMirrored.Rounded.HelpOutline, null, tint = Forge.sceneInk.secondary, modifier = Modifier.size(18.dp))
        Text(StudioText.t(why), style = Forge.type.footnote, color = Forge.sceneInk.secondary)
    }
}

/** The weeks of the plan as a line of stops, from the core's `DietJourney` (iOS `journeyStep`). */
@Composable
private fun PlanJourney(stops: List<CoreDietPlan.Stop>) {
    val colors = Forge.colors
    ForgeCard(Modifier.fillMaxWidth()) {
        stops.forEachIndexed { i, stop ->
            val (icon, at, what) = journeyWords(stop) ?: return@forEachIndexed
            Row(Modifier.height(IntrinsicSize.Min).semantics(mergeDescendants = true) {}, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Box(Modifier.size(32.dp).background(colors.inset, CircleShape), contentAlignment = Alignment.Center) {
                        Icon(icon, null, tint = colors.accent, modifier = Modifier.size(18.dp))
                    }
                    if (i < stops.lastIndex) Box(Modifier.width(2.dp).weight(1f).background(colors.textTertiary.copy(alpha = 0.3f)))
                }
                Column(Modifier.weight(1f).padding(bottom = 14.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(at, style = Forge.type.headline, color = colors.text)
                    Text(what, style = Forge.type.subhead, color = colors.textSecondary)
                }
            }
        }
    }
}

private fun journeyWords(s: CoreDietPlan.Stop): Triple<androidx.compose.ui.graphics.vector.ImageVector, String, String>? = when (s.kind) {
    "start" -> Triple(Icons.Rounded.Flag, StudioText.t("Today"), StudioText.t("You start with your numbers and log what you eat."))
    "water" -> Triple(Icons.Rounded.WaterDrop, StudioText.t("Weeks 1 and 2"),
        StudioText.t("Water moves your weight up and down. Forge does not judge these weeks yet."))
    "band" -> Triple(Icons.Rounded.CheckCircle, StudioText.t("From week 3, every week"),
        StudioText.t("Forge checks that your weight stays in its band and moves your calories a little when it does not."))
    "trend" -> Triple(Icons.Rounded.CheckCircle, StudioText.t("From week 3, every week"),
        StudioText.t("Forge compares your trend with the plan and moves your calories by at most 150 kcal."))
    "trainingDays" -> Triple(Icons.Rounded.FitnessCenter, StudioText.t("Every training day"),
        StudioText.t("More carbohydrate on training days, a little less on rest days."))
    "dietBreak" -> Triple(Icons.Rounded.PauseCircle, StudioText.t("Every %lld weeks", s.toWeeks ?: 0),
        StudioText.t("A week at maintenance: you eat what you burn, your body and head get a rest."))
    "months" -> Triple(Icons.AutoMirrored.Rounded.TrendingUp, StudioText.t("Over months"),
        StudioText.t("Body fat or your waist goes down, your lifts go up, the scale barely moves."))
    "goal" -> {
        val from = s.fromWeeks ?: 0; val to = s.toWeeks ?: 0
        Triple(Icons.Rounded.Landscape, if (to <= 1) StudioText.t("Within a week")
               else if (from == to) StudioText.t("In about %lld weeks", to)
               else StudioText.t("In about %lld to %lld weeks", from, to),
               StudioText.t("You reach your goal. Forge steps down to holding over a week instead of simply lifting your calories."))
    }
    else -> null
}

@Composable
private fun forecastLine(r: CoreDietPlan.Resolved): String = when {
    r.goalWeightKg == null -> stringResource(R.string.diet_band_note)
    r.goalWeeks == null -> stringResource(R.string.diet_goal_beyond)
    // One week has its own sentence, as on iOS: "about 1 weeks" read wrong in every language.
    r.goalWeeks.first == r.goalWeeks.second && r.goalWeeks.first == 1 -> stringResource(R.string.diet_goal_in_one)
    r.goalWeeks.first == r.goalWeeks.second -> stringResource(R.string.diet_goal_in, r.goalWeeks.first)
    else -> stringResource(R.string.diet_goal_in_range, r.goalWeeks.first, r.goalWeeks.second)
}

@Composable
private fun FormCard(form: String, draft: CoreDietPlan.Plan, badge: String?, onPick: (CoreDietPlan.Plan) -> Unit) {
    val context = LocalContext.current
    // What to know before choosing it; the other forms carry theirs in the same sentence.
    val watch = when (form) {
        "lowCarb" -> StudioText.t("Bread, pasta and rice become rare.")
        "fasting52", "alternateDay" -> StudioText.t("Fasting days are hard at first. Plan them on quiet days.")
        else -> null
    }
    ChoiceCard(dietFormArt(context, form), formName(form), listOfNotNull(formWhy(form), watch).joinToString(" "), draft.form == form, badge, FORM_EFFORT[form]) {
        onPick(draft.copy(form = form, addon = if (form == "keto" && draft.addon == "vegan") null else draft.addon))
    }
}

@Composable
private fun Pill(text: String, on: Boolean, modifier: Modifier = Modifier, onClick: () -> Unit) {
    Box(modifier.clip(CircleShape).background(if (on) Forge.colors.accentFill else Forge.colors.surface)
            .clickable(role = Role.Button, onClick = onClick).heightIn(min = 44.dp).padding(horizontal = 14.dp, vertical = 10.dp),
        contentAlignment = Alignment.Center) {
        Text(text, style = Forge.type.subhead, color = if (on) Forge.colors.onAccent else Forge.colors.text)
    }
}

@Composable
private fun Dial(label: String, value: Double, range: ClosedFloatingPointRange<Float>, text: (Double) -> String, onChange: (Double) -> Unit) {
    Column {
        Row { Text(label, Modifier.weight(1f), color = Forge.colors.text); Text(text(value), color = Forge.colors.textSecondary) }
        Slider(value.toFloat().coerceIn(range), { onChange(it.toDouble()) }, valueRange = range,
               colors = SliderDefaults.colors(thumbColor = Forge.colors.accent, activeTrackColor = Forge.colors.accent))
    }
}

/** iOS `DietBurnModelNote`: once, after the strap's energy model changed under the plan, what it did to the goal. */
@Composable
internal fun DietBurnModelNote(plan: CoreDietPlan.Plan, onDismiss: () -> Unit) {
    val note = plan.burnModelNoteKcal ?: return
    if (plan.hideNumbers) return
    val colors = Forge.colors
    val amount = NumberFormat.getIntegerInstance(Locale.getDefault()).format(kotlin.math.abs(note).roundToInt())
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = ForgeMetrics.space4) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            Text(stringResource(R.string.diet_burn_note_title), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold),
                 color = colors.textSecondary)
            Text(stringResource(if (note > 0) R.string.diet_burn_note_up else R.string.diet_burn_note_down, amount),
                 style = Forge.type.body, color = colors.text)
            // In the page's sand, as iOS's tinted "Got it" (design critique 2026-11-28).
            OutlinedButton(onClick = onDismiss) { Text(stringResource(R.string.diet_burn_note_ok), color = colors.nutritionInk) }
        }
    }
}

/** The plan in one line at the top of Nutrition. */
@Composable
internal fun DietPlanLine(plan: CoreDietPlan.Plan?, resolved: CoreDietPlan.Resolved?, week: CoreDietPlan.Outcome? = null, onClick: () -> Unit) {
    val context = LocalContext.current
    val colors = Forge.colors
    Row(Modifier.fillMaxWidth().clip(CircleShape).background(colors.surface).clickable(role = Role.Button, onClick = onClick).padding(10.dp),
        verticalAlignment = Alignment.CenterVertically) {
        Image(painterResource(plan?.let { dietFormArt(context, it.form) } ?: R.drawable.diet_photo_entry), null, contentScale = ContentScale.Crop,
              modifier = Modifier.size(40.dp).clip(CircleShape))
        Spacer(Modifier.width(ForgeMetrics.space3))
        Column(Modifier.weight(1f)) {
            Text(if (plan == null || resolved == null) stringResource(R.string.diet_plan_your_diet)
                 else if (resolved.goal == "maintain" || plan.hideNumbers) goalName(resolved.goal)
                 else listOf(goalName(resolved.goal), stringResource(R.string.diet_pace_a_week, pct(resolved.pacePercent))).joinToString(" · "),
                 style = Forge.type.subhead, color = colors.text)
            // The way of eating and how this week's look came out (iOS `DietPlanLine.detail`).
            val state = week?.let { StudioText.t(when (it.hold) { "onPlan" -> "on plan"; null -> "new goal this week"; else -> "watching" }) }
            Text(plan?.let { listOfNotNull(formName(it.form), state).joinToString(" · ") } ?: stringResource(R.string.diet_plan_line_empty), style = Forge.type.footnote, color = colors.textSecondary, maxLines = 2)
        }
        Icon(Icons.Rounded.ChevronRight, null, tint = colors.textSecondary)
    }
}

/** The plan page: where the plan heads, this week's look, every day's numbers and the foods that suit it. */
@Composable
internal fun ForgeDietPlanPage(plan: CoreDietPlan.Plan, resolved: CoreDietPlan.Resolved?, week: CoreDietPlan.Outcome?, weekApplied: Boolean,
                               planDay: CoreDietPlan.PlanDay? = null, advice: CoreDietPlan.AdviceReport? = null,
                               onAdvice: (CoreDietPlan.Advice) -> Unit = {}, onAdviceDismiss: (CoreDietPlan.Advice) -> Unit = {},
                               onBack: () -> Unit, onEdit: () -> Unit, onEnd: (keepGoal: Boolean) -> Unit,
                               onPlanChange: (CoreDietPlan.Plan) -> Unit,
                               onWeekAccept: () -> Unit, onWeekDecline: () -> Unit,
                               change: CoreDietPlan.Change? = null, onChangeApply: (CoreDietPlan.Plan) -> Unit = {},
                               onChangeDismiss: () -> Unit = {}, onAskCoach: (() -> Unit)? = null) {
    val context = LocalContext.current
    val colors = Forge.colors
    var showsBurn by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(false) }
    if (showsBurn) { ForgeEnergyDetailPage(onBack = { showsBurn = false }); return }
    BackHandler(onBack = onBack)
    SettingsColumn {
        PageTitle(stringResource(R.string.diet_plan), onBack)
        // The page's blocks stand in the core for both phones (`DietPlanPageBlock`): no else here, so that none is left out.
        DietPlanPageBlock.entries.forEach { block ->
            when (block) {
                DietPlanPageBlock.Header -> {
                    // As iOS's header: the goal's picture without a veil and the words under it, so a daylight picture keeps
                    // them as readable as the night one (white words on the light plate were barely legible).
                    val goal = resolved?.goal ?: plan.goal
                    val sex = com.noop.ui.ProfileStore.from(context).sex.lowercase()
                    val goalArt = dietArt(context, "diet_goal_$goal" + when (sex) { "male" -> "_m"; "female" -> "_f"; else -> "" },
                                          dietArt(context, "diet_goal_$goal", dietFormArt(context, plan.form)))
                    Image(painterResource(goalArt), null, contentScale = ContentScale.Crop,
                          modifier = Modifier.fillMaxWidth().height(190.dp).clip(RoundedCornerShape(ForgeMetrics.cardRadius)))
                    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(goalName(goal), style = Forge.type.title1, color = colors.text)
                        Text(listOfNotNull(formName(plan.form), plan.addon?.let { addonName(it) },
                                           resolved?.takeIf { goal != "maintain" && goal != "recomp" && !plan.hideNumbers }
                                               ?.let { stringResource(R.string.diet_pace_a_week, pct(it.pacePercent)) },
                                           stringResource(if (plan.mode == "simple") R.string.diet_mode_simple else R.string.diet_mode_advanced))
                                 .joinToString(" · "), style = Forge.type.subhead, color = colors.textSecondary)
                    }
                }
                DietPlanPageBlock.Progress -> {
                    // iOS's `DietProgressCard` under the header: the way to the goal from the same core reading Today's card uses.
                    val progress by androidx.compose.runtime.produceState<CoreDietPlan.Progress?>(null, plan) {
                        value = if (plan.hideNumbers) null else withContext(Dispatchers.IO) {
                            com.noop.core.CoreRead.open(context)
                            runCatching { CoreDietPlan.progress(plan, dietPerson(context), body = true) }.getOrNull()
                        }
                    }
                    progress?.let { p ->
                        val sex = com.noop.ui.ProfileStore.from(context).sex.lowercase()
                        ForgeDietProgressCard(p, compact = false, male = if (sex == "male") true else if (sex == "female") false else null,
                                              forecastLine = resolved?.takeIf { it.goal != "maintain" && it.goal != "recomp" }?.let { forecastLine(it) })
                    }
                }
                DietPlanPageBlock.Week -> {
                    week?.let { w ->
                        ForgeCard(Modifier.fillMaxWidth()) {
                            Text(stringResource(R.string.diet_this_week), style = Forge.type.subhead, color = colors.textSecondary)
                            if (w.hold != null) Text(holdText(w.hold), style = Forge.type.body, color = colors.text)
                            else {
                                ForgePagePhoto(R.drawable.diet_photo_weekly, height = 72.dp)
                                val amount = kcalText(abs(w.changeKcal))
                                Text(stringResource(if (weekApplied) (if (w.changeKcal < 0) R.string.diet_week_lowered else R.string.diet_week_raised)
                                                    else (if (w.changeKcal < 0) R.string.diet_week_lower_q else R.string.diet_week_raise_q), amount),
                                     style = Forge.type.body, color = colors.text)
                                Row {
                                    if (weekApplied) TextButton(onClick = onWeekDecline) { Text(stringResource(R.string.diet_undo)) }
                                    else { TextButton(onClick = onWeekAccept) { Text(stringResource(R.string.diet_change_it)) }
                                           TextButton(onClick = onWeekDecline) { Text(stringResource(R.string.diet_keep_goal)) } }
                                }
                            }
                            w.trendKgPerWeek?.takeIf { !plan.hideNumbers }?.let {
                                Text(StudioText.t("Trend %@ a week, planned %@.", kg(it), kg(w.plannedKgPerWeek)), style = Forge.type.footnote, color = colors.textSecondary)
                            }
                        }
                    }
                }
                DietPlanPageBlock.Change -> {
                    change?.let { DietChangeCard(it, onApply = { it.next?.let(onChangeApply) ?: onChangeDismiss() }, onDismiss = onChangeDismiss) }
                }
                DietPlanPageBlock.Advice -> {
                    advice?.takeIf { it.suggestions.isNotEmpty() }?.let { DietAdviceCard(it.suggestions, onAdvice, onAdviceDismiss) }
                }
                DietPlanPageBlock.Coach -> {
                    // While the coach is on, the plan can be talked through with it, as on iOS.
                    onAskCoach?.let { ask ->
                        Row(Modifier.fillMaxWidth().heightIn(min = 44.dp).clip(CircleShape).background(colors.accent.copy(alpha = 0.14f))
                            .clickable(role = Role.Button, onClick = ask).padding(horizontal = 14.dp),
                            horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Rounded.Forum, null, tint = colors.accent.legibleOnWash(0.14f), modifier = Modifier.size(18.dp))
                            Text(stringResource(R.string.diet_talk_coach), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold),
                                 color = colors.accent.legibleOnWash(0.14f), modifier = Modifier.padding(start = 8.dp))
                        }
                    }
                }
                DietPlanPageBlock.Forecast -> {
                    resolved?.let { r ->
                        if (!plan.hideNumbers && r.goal != "maintain" && r.goal != "recomp") {
                            FoodSectionHeader(stringResource(R.string.diet_heading))
                            ForgeCard(Modifier.fillMaxWidth()) {
                                ForecastChart(r.weeks, r.goalWeightKg, r.goalWeeks?.second)
                                Text(forecastLine(r), style = Forge.type.body, color = colors.text)
                                Text(stringResource(R.string.diet_band_note), style = Forge.type.footnote, color = colors.textSecondary)
                            }
                        }
                    }
                }
                DietPlanPageBlock.Burn -> {
                    resolved?.let { r ->
                        // The real burn beside the strap's, and the choice to base the plan on it, as iOS's `DietBurnCard`.
                        if (!plan.hideNumbers && plan.steering != "manual") planDay?.let { d ->
                            ForgeDietBurnCard(d, onScale = plan.burnSource == "scale") { scale ->
                                onPlanChange(plan.copy(burnSource = if (scale) "scale" else "strap", adjustmentKcal = 0.0))
                            }
                        }
                    }
                }
                DietPlanPageBlock.Numbers -> {
                    resolved?.let { r ->
                        FoodSectionHeader(stringResource(R.string.diet_every_day))
                        NumbersCard(planDay?.inForce ?: r, plan.hideNumbers, planDay) { showsBurn = true }
                    }
                }
                DietPlanPageBlock.Foods -> {
                    resolved?.let { r ->
                        planDay?.takeIf { it.often.isNotEmpty() }?.let {
                            FoodSectionHeader(StudioText.t("Foods that suit it"))
                            SuitsCard(it.often, it.seldom, plan.addon != null)
                        }
                    }
                }
                DietPlanPageBlock.Notes -> {
                    resolved?.let { r ->
                        r.notes.forEach { n -> foodNoteText(n)?.let { Text(it, style = Forge.type.footnote, color = colors.textSecondary) } }
                    }
                }
                DietPlanPageBlock.Actions -> {
                    if (plan.steering != "manual") {
                        CheckRow(stringResource(R.string.diet_active_days), plan.activeDays == true) {
                            onPlanChange(plan.copy(activeDays = plan.activeDays != true))
                        }
                        Text(stringResource(R.string.diet_active_days_note), style = Forge.type.footnote, color = colors.textSecondary)
                    }
                    CheckRow(stringResource(R.string.diet_hide_numbers), plan.hideNumbers) { onPlanChange(plan.copy(hideNumbers = !plan.hideNumbers)) }
                    Box(Modifier.fillMaxWidth().clip(CircleShape).background(colors.accentFill).clickable(role = Role.Button, onClick = onEdit).padding(14.dp),
                        contentAlignment = Alignment.Center) { Text(stringResource(R.string.diet_change_plan), style = Forge.type.headline, color = colors.onAccent) }
                    var ending by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(false) }
                    TextButton(onClick = { ending = true }, modifier = Modifier.fillMaxWidth()) {
                        Text(stringResource(R.string.diet_end_plan), color = colors.effort.legibleText())
                    }
                    // As iOS's end dialog: the plan's average day can stay as the wearer's own goal, or the goals from before act again.
                    if (ending) androidx.compose.material3.AlertDialog(onDismissRequest = { ending = false },
                        title = { Text(stringResource(R.string.diet_end_question)) },
                        text = { Text(stringResource(R.string.diet_end_message)) },
                        confirmButton = {
                            Column(horizontalAlignment = Alignment.End) {
                                TextButton(onClick = { ending = false; onEnd(true) }) { Text(stringResource(R.string.diet_end_keep)) }
                                TextButton(onClick = { ending = false; onEnd(false) }) {
                                    Text(stringResource(R.string.diet_end_back), color = colors.effort.legibleText())
                                }
                                TextButton(onClick = { ending = false }) { Text(stringResource(R.string.forge_cancel)) }
                            }
                        })
                }
            }
        }
    }
}

/**
 * iOS's `DietChangeCard`: the coach's proposed change, what it changes, its reason, today's calories before and after,
 * and the choice. Applying saves the plan the core worked out (`DietPlanChange.apply`) with every safety line.
 */
@Composable
private fun DietChangeCard(change: CoreDietPlan.Change, onApply: () -> Unit, onDismiss: () -> Unit) {
    val colors = Forge.colors
    val lines = buildList {
        change.goal?.let { add(stringResource(R.string.diet_change_goal, goalName(it))) }
        change.pacePercent?.let { add(stringResource(R.string.diet_change_pace, pct(it))) }
        change.form?.let { add(stringResource(R.string.diet_change_form, formName(it))) }
        change.dietBreakEveryWeeks?.let { b ->
            add(if (b == 0) stringResource(R.string.diet_change_no_breaks)
                else pluralStringResource(R.plurals.diet_change_breaks, b, b))
        }
        change.dayShift?.let { add(stringResource(R.string.diet_change_shift, pct(it * 100))) }
        if (change.breakWeekNow) add(stringResource(R.string.diet_change_break_now))
    }
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 14.dp) {
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Icon(Icons.Rounded.ChatBubble, null, tint = colors.textSecondary, modifier = Modifier.size(16.dp))
                Text(stringResource(R.string.diet_change_suggests), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold),
                     color = colors.textSecondary)
            }
            lines.forEach { line ->
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Icon(Icons.Rounded.ArrowCircleRight, null, tint = colors.text, modifier = Modifier.size(18.dp))
                    Text(line, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.text)
                }
            }
            if (change.rationale.isNotEmpty()) Text(change.rationale, style = Forge.type.subhead, color = colors.textSecondary)
            if (change.next != null) Text(stringResource(R.string.diet_change_today, kcalText(change.beforeKcal), kcalText(change.afterKcal)),
                                          style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.text)
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(stringResource(R.string.diet_change_apply), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold),
                     color = colors.onAccent,
                     modifier = Modifier.clip(CircleShape).background(colors.accentFill).clickable(role = Role.Button, onClick = onApply)
                         .padding(horizontal = 16.dp, vertical = 9.dp))
                Text(stringResource(R.string.diet_change_not_now), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold),
                     color = colors.textSecondary,
                     modifier = Modifier.clip(CircleShape).clickable(role = Role.Button, onClick = onDismiss)
                         .padding(horizontal = 8.dp, vertical = 9.dp))
            }
        }
    }
}

/** iOS's `DietAdviceCard`: this week's suggestions, each with its one action and "Not this week". */
@Composable
private fun DietAdviceCard(items: List<CoreDietPlan.Advice>, onTake: (CoreDietPlan.Advice) -> Unit,
                           onDismiss: (CoreDietPlan.Advice) -> Unit) {
    val colors = Forge.colors
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                androidx.compose.material3.Icon(androidx.compose.material.icons.Icons.Rounded.Lightbulb, null,
                                                tint = colors.textSecondary, modifier = Modifier.size(16.dp))
                Text(stringResource(R.string.diet_adv_heading), style = Forge.type.subhead, color = colors.textSecondary)
            }
            items.forEachIndexed { i, s ->
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(stringResource(adviceTitle(s.kind)), style = Forge.type.headline, color = colors.text)
                    Text(stringResource(adviceReason(s.kind)), style = Forge.type.subhead, color = colors.textSecondary)
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        Box(Modifier.clip(CircleShape).background(colors.accent.copy(alpha = 0.16f)).clickable(role = Role.Button) { onTake(s) }
                                .padding(horizontal = 14.dp, vertical = 8.dp)) {
                            Text(stringResource(adviceAction(s.action)), style = Forge.type.subhead, color = colors.accent.legibleOnWash(0.16f))
                        }
                        TextButton(onClick = { onDismiss(s) }) {
                            Text(stringResource(R.string.diet_adv_not_now), style = Forge.type.subhead, color = colors.textSecondary)
                        }
                    }
                }
                if (i < items.lastIndex) androidx.compose.material3.HorizontalDivider(color = colors.divider)
            }
        }
    }
}

private fun adviceTitle(kind: String) = when (kind) {
    "proteinLow" -> R.string.diet_adv_t_protein
    "weighMore" -> R.string.diet_adv_t_weigh
    "logMore" -> R.string.diet_adv_t_log
    "strengthStalled" -> R.string.diet_adv_t_strength
    else -> R.string.diet_adv_t_loss
}

private fun adviceReason(kind: String) = when (kind) {
    "proteinLow" -> R.string.diet_adv_r_protein
    "weighMore" -> R.string.diet_adv_r_weigh
    "logMore" -> R.string.diet_adv_r_log
    "strengthStalled" -> R.string.diet_adv_r_strength
    else -> R.string.diet_adv_r_loss
}

private fun adviceAction(action: String) = when (action) {
    "showProteinFoods" -> R.string.diet_adv_a_protein
    "openWeight" -> R.string.diet_adv_a_weigh
    "openLog" -> R.string.diet_adv_a_log
    "addKcal" -> R.string.diet_adv_a_kcal
    else -> R.string.diet_adv_a_break
}

/**
 * iOS's `DietProteinSheet`, opened by the protein suggestion: the plan's goal beside last week's mean and the food
 * groups richest in protein with an everyday portion, from the shared `DietProteinSources`.
 */
@Composable
internal fun ForgeDietProteinPage(a: CoreDietPlan.AdviceReport, onBack: () -> Unit) {
    val colors = Forge.colors
    BackHandler(onBack = onBack)
    SettingsColumn {
        PageTitle(stringResource(R.string.diet_adv_t_protein), onBack)
        ForgeCard(Modifier.fillMaxWidth()) {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(stringResource(R.string.diet_prot_goal, kotlin.math.round(a.proteinGoalG).toInt()), style = Forge.type.title2,
                     color = colors.text)
                a.proteinMeanG?.let { mean ->
                    Text(stringResource(R.string.diet_prot_mean, kotlin.math.round(mean).toInt(),
                                        kotlin.math.round(maxOf(0.0, a.proteinGoalG - mean)).toInt()),
                         style = Forge.type.subhead, color = colors.textSecondary)
                    if (a.proteinPortions > 0) Text(if (a.proteinPortions == 1) stringResource(R.string.diet_prot_one)
                                                    else stringResource(R.string.diet_prot_many, a.proteinPortions),
                                                    style = Forge.type.subhead, color = colors.textSecondary)
                }
            }
        }
        ForgeCard(Modifier.fillMaxWidth()) {
            Column {
                a.proteinFoods.forEachIndexed { i, f ->
                    Row(Modifier.fillMaxWidth().padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        foodMotifDrawable(f.group)?.let { FoodMotifPicture(it, Modifier.size(width = 56.dp, height = 44.dp)) }
                        Column(Modifier.weight(1f)) {
                            Text(stringResource(proteinGroupName(f.group)), style = Forge.type.headline, color = colors.text)
                            Text(stringResource(proteinPortion(f.group)), style = Forge.type.footnote, color = colors.textSecondary)
                        }
                        Text(stringResource(R.string.food_grams_value, f.grams.toString()), style = Forge.type.headline, color = colors.text)
                    }
                    if (i < a.proteinFoods.lastIndex) androidx.compose.material3.HorizontalDivider(color = colors.divider)
                }
            }
        }
        Text(stringResource(R.string.diet_prot_note), style = Forge.type.footnote, color = colors.textSecondary)
    }
}

private fun proteinGroupName(group: String) = when (group) {
    "poultry" -> R.string.diet_prot_poultry
    "meat" -> R.string.diet_prot_meat
    "fish" -> R.string.diet_prot_fish
    "dairy" -> R.string.diet_prot_dairy
    "legumes" -> R.string.diet_prot_legumes
    else -> R.string.diet_prot_eggs
}

private fun proteinPortion(group: String) = when (group) {
    "poultry" -> R.string.diet_prot_p_poultry
    "meat" -> R.string.diet_prot_p_meat
    "fish" -> R.string.diet_prot_p_fish
    "dairy" -> R.string.diet_prot_p_dairy
    "legumes" -> R.string.diet_prot_p_legumes
    else -> R.string.diet_prot_p_eggs
}

/** The energy plan's figures the planner needs: usual burn and the wearer's own cost per kilogram. */
internal fun planInputs(plan: CoreEnergyPlan.Plan?): Pair<Double?, Double?> =
    (plan?.measuredMeanKcal ?: plan?.allDaysMeanKcal ?: plan?.formulaTdeeKcal) to plan?.observedKcalPerKg

/** Recomposition in place of the pace, as iOS's `recompStep`: training experience, body fat, how well it fits. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun DietRecompStep(draft: CoreDietPlan.Plan, bodyFat: Double?, sex: String, onChange: (CoreDietPlan.Plan) -> Unit) {
    val colors = Forge.colors
    Text(stringResource(R.string.diet_q_trained), style = Forge.type.title1, color = Forge.sceneInk.text)
    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        listOf("new" to R.string.diet_exp_new, "returning" to R.string.diet_exp_returning, "someYears" to R.string.diet_exp_some,
               "manyYears" to R.string.diet_exp_many).forEach { (e, name) ->
            Pill(stringResource(name), draft.experience == e) { onChange(draft.copy(experience = e)) }
        }
    }
    ForgeCard(Modifier.fillMaxWidth()) {
        if (bodyFat != null) {
            Row { Text(stringResource(R.string.diet_body_fat), Modifier.weight(1f), color = colors.text)
                  Text(stringResource(R.string.forge_percent_value, String.format(Locale.getDefault(), "%.1f", bodyFat)), color = colors.textSecondary) }
            Text(stringResource(R.string.diet_bf_known), style = Forge.type.footnote, color = colors.textSecondary)
        } else Text(stringResource(R.string.diet_bf_unknown), style = Forge.type.footnote, color = colors.textSecondary)
    }
    // How well recomposition fits (iOS `DietText.recompFit`): the lean threshold is 24 % for women, 15 % otherwise.
    val lean = bodyFat?.let { it < (if (sex.lowercase() == "female") 24.0 else 15.0) } ?: false
    val fit = when (draft.experience) {
        "new", "returning" -> R.string.diet_fit_good
        "someYears" -> if (lean) R.string.diet_fit_slow else R.string.diet_fit_fat
        "manyYears" -> if (lean) R.string.diet_fit_lean else R.string.diet_fit_slow
        else -> R.string.diet_fit_unknown
    }
    Text(stringResource(fit), style = Forge.type.subhead, color = colors.text)
    if (draft.mode == "advanced") ForgeCard(Modifier.fillMaxWidth()) {
        Dial(stringResource(R.string.diet_under_burn), draft.recompDeficitPercent ?: 5.0, 0f..15f, { "${it.roundToInt()} %" }) {
            onChange(draft.copy(recompDeficitPercent = it.roundToInt().toDouble()))
        }
    }
    ExplainCard(stringResource(R.string.diet_explain_recomp_title),
                stringResource(R.string.diet_explain_recomp) + "\n\n" + stringResource(R.string.diet_recomp_sources), "diet_goal_recomp")
}

/** The planned training days, proposed from the log, and (advanced) how much moves to them, as iOS's `trainingStep`. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun DietTrainingStep(draft: CoreDietPlan.Plan, training: CoreDietPlan.Training, onChange: (CoreDietPlan.Plan) -> Unit) {
    val colors = Forge.colors
    val locale = Locale.getDefault()
    // iOS counts weekdays 1 Sunday … 7 Saturday; java.time counts Monday as 1.
    fun dayOf(w: Int) = java.time.DayOfWeek.of(((w + 5) % 7) + 1)
    fun name(w: Int) = dayOf(w).getDisplayName(java.time.format.TextStyle.SHORT, locale)
    val first = java.time.temporal.WeekFields.of(locale).firstDayOfWeek.value % 7 + 1
    val order = (0 until 7).map { (first - 1 + it) % 7 + 1 }
    Text(stringResource(R.string.diet_train_why), style = Forge.type.subhead, color = colors.textSecondary)
    Text(stringResource(R.string.diet_q_train), style = Forge.type.title1, color = Forge.sceneInk.text)
    Text(stringResource(if (draft.goal == "recomp") R.string.diet_train_note_recomp else R.string.diet_train_note),
         style = Forge.type.footnote, color = colors.textSecondary)
    if (training.plannedThisWeek.isNotEmpty()) {
        ForgeCard(Modifier.fillMaxWidth()) {
            Text(stringResource(R.string.diet_train_from_plan), style = Forge.type.subhead, color = colors.text)
            Text(training.plannedThisWeek.mapNotNull { runCatching { LocalDate.parse(it).dayOfWeek.getDisplayName(java.time.format.TextStyle.SHORT, locale) }.getOrNull() }
                     .joinToString(", "), style = Forge.type.title2, color = colors.text)
            Text(stringResource(R.string.diet_train_follows), style = Forge.type.footnote, color = colors.textSecondary)
        }
        Text(stringResource(R.string.diet_train_without), style = Forge.type.subhead, color = colors.textSecondary)
    }
    val chosen = draft.trainingWeekdays.orEmpty()
    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        order.forEach { w ->
            Pill(name(w), w in chosen) { onChange(draft.copy(trainingWeekdays = (if (w in chosen) chosen - w else chosen + w).sorted())) }
        }
    }
    val usual = training.usualWeekdays
    if (usual.isNotEmpty() && usual != chosen) {
        Text(stringResource(R.string.diet_train_use_log, usual.joinToString(", ") { name(it) }), style = Forge.type.subhead, color = colors.accent,
             modifier = Modifier.clickable(role = Role.Button) { onChange(draft.copy(trainingWeekdays = usual)) })
    }
    Text(stringResource(R.string.diet_train_logged), style = Forge.type.footnote, color = colors.textSecondary)
    if (chosen.size == 7) Text(stringResource(R.string.diet_train_all), style = Forge.type.subhead, color = colors.text)
    // iOS's `DietForm.fasting`: the forms with fasting days keep their own days.
    val fasting = draft.form == "fasting52" || draft.form == "alternateDay" || draft.form == "alternateDayFull"
    if (draft.mode == "advanced" && !fasting) ForgeCard(Modifier.fillMaxWidth()) {
        Dial(stringResource(R.string.diet_train_moved), draft.dayShift ?: (if (draft.goal == "recomp") 0.10 else 0.0), 0f..0.25f, { pct(it * 100) }) {
            onChange(draft.copy(dayShift = (it * 100).roundToInt() / 100.0))
        }
    } else if (fasting) Text(stringResource(R.string.diet_train_fasting), style = Forge.type.subhead, color = colors.text)
}
