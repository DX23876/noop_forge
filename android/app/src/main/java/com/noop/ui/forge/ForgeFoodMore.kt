package com.noop.ui.forge

import android.content.Context
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Cancel
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.ChartFigure
import com.noop.core.CoreFood
import com.noop.core.CoreFoodBlock
import com.noop.core.CoreFoodMore
import com.noop.core.CoreRead
import com.noop.core.StudioText
import com.noop.ui.NoopPrefs
import com.noop.ui.logicalDayNow
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.text.NumberFormat
import java.util.Locale
import kotlin.math.roundToInt

/*
 * The food additions of 2026-12-26, as iOS `FoodRichestView`, `FoodTargetSheet`, `FoodRatiosCard`,
 * `FoodCompanionSection`, `FoodRecipeTextSheet`, `FoodChartsView` and `FoodReportView`. Every rule is the core's.
 */

private const val TARGETS_KEY = "food.goal.nutrients"
private const val CHARTS_KEY = "food.charts"

/** The wearer's own nutrient targets as stored, the same key and format as iOS (`FoodTargets.Keys.nutrients`). */
internal fun foodNutrientTargets(context: Context): String? = NoopPrefs.of(context).getString(TARGETS_KEY, null)

/** A typed amount, with a comma or a point; null for anything that is no positive number. */
internal fun foodAmount(text: String): Double? = text.trim().replace(',', '.').toDoubleOrNull()?.takeIf { it.isFinite() && it > 0 }

/** A number as a text field holds it: no grouping, so it reads back as what it is. */
internal fun foodFieldText(value: Double): String =
    NumberFormat.getNumberInstance(Locale.getDefault()).apply { maximumFractionDigits = 2; isGroupingUsed = false }.format(value)

internal sealed interface FoodMorePage {
    data class Richest(val nutrient: String) : FoodMorePage
    data object Charts : FoodMorePage
    data object Report : FoodMorePage
}

/** The ways on from the nutrients page. */
@Composable
internal fun FoodMoreLinks(onOpen: (FoodMorePage) -> Unit) {
    ForgeCard(Modifier.fillMaxWidth()) {
        listOf(StudioText.t("Foods by nutrient") to FoodMorePage.Richest("fiber_g"), StudioText.t("My food charts") to FoodMorePage.Charts,
               StudioText.t("Food report as PDF") to FoodMorePage.Report).forEachIndexed { index, (title, page) ->
            if (index > 0) HorizontalDivider(color = Forge.colors.divider)
            Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Button) { onOpen(page) }, verticalAlignment = Alignment.CenterVertically) {
                Text(title, style = Forge.type.body, color = Forge.colors.text, modifier = Modifier.weight(1f))
                Text("›", style = Forge.type.headline, color = Forge.colors.textTertiary)
            }
        }
    }
}

@Composable
private fun ValueRow(label: String, value: String, note: String? = null, faint: Boolean = false) {
    Row(Modifier.fillMaxWidth().padding(vertical = ForgeMetrics.space1), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(label, style = Forge.type.body, color = Forge.colors.text)
            if (note != null) Text(note, style = Forge.type.caption, color = Forge.colors.textSecondary)
        }
        Text(value, style = Forge.type.bodyNumber, color = if (faint) Forge.colors.textTertiary else Forge.colors.text)
    }
}

internal fun ratioName(kind: String): String? = when (kind) {
    "omega6ToOmega3" -> StudioText.t("Omega-6 to omega-3")
    "potassiumToSodium" -> StudioText.t("Potassium to sodium")
    "calciumToMagnesium" -> StudioText.t("Calcium to magnesium")
    "zincToCopper" -> StudioText.t("Zinc to copper")
    else -> null
}

internal fun ratioText(value: Double): String =
    NumberFormat.getNumberInstance(Locale.getDefault()).apply { maximumFractionDigits = 1 }.format(value) + " : 1"

/** Carbohydrate with and without fibre, and nutrients set against each other: numbers only, none is judged. */
@Composable
internal fun FoodRatiosCards(report: CoreFood.NutrientReport) {
    report.netCarbs?.let { carbs ->
        ForgeCard(Modifier.fillMaxWidth()) {
            Text(stringResource(R.string.food_carbs), style = Forge.type.headline, color = Forge.colors.text)
            ValueRow(StudioText.t("Net carbs, without fibre"), nutrientAmount(carbs.net, "carbs_g"))
            if (carbs.fiberKnown) ValueRow(StudioText.t("With fibre"), nutrientAmount(carbs.withFiber, "carbs_g"))
            Text(StudioText.t("European labels and the German Nutrient Database already leave fibre out, so nothing is subtracted. American labels count it in."), style = Forge.type.caption, color = Forge.colors.textSecondary)
        }
    }
    if (report.ratios.isNotEmpty()) ForgeCard(Modifier.fillMaxWidth()) {
        Text(StudioText.t("Ratios"), style = Forge.type.headline, color = Forge.colors.text)
        report.ratios.forEach { row ->
            val name = ratioName(row.kind) ?: return@forEach
            ValueRow(name, ratioText(row.value), note = if (row.enough) null else stringResource(R.string.food_nutrient_too_few),
                     faint = !row.enough)
        }
        Text(StudioText.t("Omega-6 is what remains of the polyunsaturated fat without omega-3; labels do not state it. No agreed target exists for these ratios."), style = Forge.type.caption, color = Forge.colors.textSecondary)
    }
}

/** The wearer's own target for one nutrient, or the way back to the recommendation. */
@Composable
internal fun FoodTargetDialog(row: CoreFood.NutrientRow, onDismiss: () -> Unit, onSaved: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    // Omega-3 from fish is kept in grams and typed in milligrams, as it is shown (core `FoodNutrientTargets.inputUnit`).
    var text by remember { mutableStateOf(row.reference?.let { foodFieldText(if (row.nutrient == "epa_g") it * 1000 else it) } ?: "") }
    var atMost by remember { mutableStateOf(row.atMost) }
    var wrong by remember { mutableStateOf(false) }
    fun store(typed: String) {
        scope.launch {
            val next = withContext(Dispatchers.IO) { CoreFoodMore.target(foodNutrientTargets(context), row.nutrient, atMost, typed) }
            if (next == null) { wrong = true; return@launch }
            NoopPrefs.of(context).edit().putString(TARGETS_KEY, next).apply()
            onSaved()
        }
    }
    AlertDialog(onDismissRequest = onDismiss, title = { Text(nutrientName(row.nutrient)) }, text = {
        Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            Segmented(listOf(false, true), atMost, { (if (it) StudioText.t("At most") else StudioText.t("At least")) }) { atMost = it }
            OutlinedTextField(text, { text = it; wrong = false }, singleLine = true, isError = wrong,
                              label = { Text(StudioText.t("Amount per day")) },
                              suffix = { Text(nutrientAmount(1.0, row.nutrient).substringAfterLast(' ')) },
                              keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal))
            Text(StudioText.t("Your target replaces the recommendation on every page. Set one when you and your doctor or dietitian agreed on it."), style = Forge.type.footnote, color = Forge.colors.textSecondary)
            if (row.source == "own") TextButton(onClick = { store("") }) {
                Text(StudioText.t("Back to the recommendation"), color = Forge.colors.effort)
            }
        }
    }, confirmButton = { TextButton(onClick = { store(text) }, enabled = foodAmount(text) != null) { Text(stringResource(R.string.food_save)) } },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.food_cancel)) } })
}

/** A choice from a longer list: the chosen name, opening a menu. */
@Composable
private fun <T> ChoiceRow(title: String, options: List<T>, selected: T, label: @Composable (T) -> String, onSelect: (T) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Button) { open = true }, verticalAlignment = Alignment.CenterVertically) {
        Text(title, style = Forge.type.body, color = Forge.colors.text, modifier = Modifier.weight(1f))
        Box {
            Text(label(selected), style = Forge.type.body, color = Forge.colors.food)
            DropdownMenu(open, onDismissRequest = { open = false }) {
                options.forEach { option -> DropdownMenuItem(text = { Text(label(option)) }, onClick = { open = false; onSelect(option) }) }
            }
        }
    }
}

/** The foods with the most of one nutrient: a plain sorted list. It is not tied to what the day lacks. */
@Composable
internal fun ForgeFoodRichestPage(start: String, onBack: () -> Unit) {
    var nutrient by remember { mutableStateOf(start) }
    var per by remember { mutableStateOf("portion") }
    var text by remember { mutableStateOf("") }
    var rows by remember { mutableStateOf<List<CoreFoodMore.RichRow>?>(null) }
    var motifs by remember { mutableStateOf<Map<String, String>>(emptyMap()) }
    LaunchedEffect(nutrient, per, text) {
        if (text.isNotEmpty()) delay(200)
        val found = withContext(Dispatchers.IO) { CoreFood.prepare(); CoreFoodMore.richest(nutrient, per, text) }
        motifs = withContext(Dispatchers.IO) { com.noop.core.CoreFoodNotes.motifs(found.map { it.item }) }
        rows = found
    }
    SettingsColumn {
        PageTitle(StudioText.t("Foods by nutrient"), onBack)
        ForgeCard(Modifier.fillMaxWidth()) {
            ChoiceRow(StudioText.t("Nutrient"), foodNutrientGroups.flatMap { it.second }, nutrient, { nutrientName(it) }) { nutrient = it }
            Segmented(listOf("portion", "per100g", "per100kcal"), per, { when (it) {
                "portion" -> StudioText.t("Per portion")
                "per100g" -> StudioText.t("Per 100 g")
                else -> StudioText.t("Per 100 kcal")
            } }) { per = it }
            OutlinedTextField(text, { text = it }, modifier = Modifier.fillMaxWidth(), singleLine = true,
                              placeholder = { Text(stringResource(R.string.food_search_hint)) })
            Text((if (per == "portion") StudioText.t("Everyday foods with a usual portion, from the German Nutrient Database. The list only sorts, it recommends nothing.") else StudioText.t("Foods from the German Nutrient Database. The list only sorts, it recommends nothing.")),
                 style = Forge.type.caption, color = Forge.colors.textSecondary)
        }
        val shown = rows ?: return@SettingsColumn
        ForgeCard(Modifier.fillMaxWidth()) {
            if (shown.isEmpty()) Text(stringResource(R.string.food_nothing_found), style = Forge.type.footnote, color = Forge.colors.textSecondary)
            shown.forEach { row ->
                Row(Modifier.fillMaxWidth().padding(vertical = ForgeMetrics.space1), verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                    FoodThumb(motifs[row.item.id])
                    Column(Modifier.weight(1f)) {
                        Text(row.item.name, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text, maxLines = 2)
                        Text(listOf(row.portionLabel ?: stringResource(R.string.food_grams_value, gramsText(row.grams)),
                                    stringResource(R.string.food_kcal_value, kcalText(row.item.scaled(row.grams)["energy_kcal"]))).joinToString(" · "),
                             style = Forge.type.footnote, color = Forge.colors.textSecondary)
                    }
                    Text(nutrientAmount(row.amount, nutrient), style = Forge.type.bodyNumber, color = Forge.colors.text)
                }
            }
        }
    }
}

/** "Had this too?": what the wearer usually eats with the foods in the cart, one tap away with its last amount. */
@Composable
internal fun FoodCompanionsCard(offers: List<CoreFoodMore.Companion>, onAdd: (CoreFoodMore.Companion) -> Unit) {
    if (offers.isEmpty()) return
    ForgeCard(Modifier.fillMaxWidth()) {
        Text(StudioText.t("Had this too?"), style = Forge.type.overline, color = Forge.colors.textSecondary)
        offers.forEach { offer ->
            Row(Modifier.fillMaxWidth().padding(vertical = ForgeMetrics.space1), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(offer.item.name, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text, maxLines = 2)
                    Text(StudioText.t("In %lld of %lld meals with it", offer.together, offer.meals), style = Forge.type.footnote,
                         color = Forge.colors.textSecondary)
                }
                val unit = if (offer.item.liquid) "ml" else "g"
                val amount = "${gramsText(offer.grams)} $unit"
                AddPill(amount, stringResource(R.string.food_add_amount, amount) + ", " + offer.item.name) { onAdd(offer) }
            }
        }
    }
}

@Composable
internal fun FoodRecipeTextCard(onOpen: () -> Unit) {
    ForgeCard(Modifier.fillMaxWidth()) {
        TextButton(onClick = onOpen) { Text(StudioText.t("Recipe from a pasted ingredient list"), color = Forge.colors.food, style = Forge.type.body) }
    }
}

/** What the finished dish weighs, asked wherever a pot is made or changed. */
@Composable
internal fun FoodCookedWeightCard(cooked: String, onChange: (String) -> Unit) {
    ForgeCard(Modifier.fillMaxWidth()) {
        Text(StudioText.t("Weight after cooking"), style = Forge.type.overline, color = Forge.colors.textSecondary)
        OutlinedTextField(cooked, onChange, singleLine = true, modifier = Modifier.fillMaxWidth(),
                          placeholder = { Text(StudioText.t("Not weighed")) }, suffix = { Text(stringResource(R.string.food_grams_unit)) },
                          keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal))
        Text(StudioText.t("Weigh the finished dish without the pot. Then you can log a plate by its weight. The nutrients stay those of the ingredients."), style = Forge.type.footnote, color = Forge.colors.textSecondary)
    }
}

/** Asks what the plate weighs; the core turns it into a share of the pot. */
@Composable
internal fun FoodPotWeightDialog(pot: CoreFoodBlock.Pot, onDismiss: () -> Unit, onLog: (Double) -> Unit) {
    var text by remember { mutableStateOf("") }
    AlertDialog(onDismissRequest = onDismiss, title = { Text(StudioText.t("Log by weight")) }, text = {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            Text((if (pot.cookedGrams == null) StudioText.t("The whole pot counts as %@ g, the weight of its raw ingredients. Enter the weight after cooking under Change pot for an exact portion.", gramsText(pot.weight)) else StudioText.t("The whole pot weighs %@ g.", gramsText(pot.weight))),
                 style = Forge.type.footnote, color = Forge.colors.textSecondary)
            OutlinedTextField(text, { text = it }, singleLine = true, label = { Text(stringResource(R.string.food_grams)) },
                              keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal))
        }
    }, confirmButton = { TextButton(onClick = { foodAmount(text)?.let(onLog) }, enabled = foodAmount(text) != null) { Text(stringResource(R.string.food_block_log_it)) } },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.food_cancel)) } })
}

/** A recipe from a pasted list of ingredients: read on the phone, checked line by line, kept as a pot. */
@Composable
internal fun ForgeFoodRecipeTextPage(onBack: () -> Unit) {
    data class Line(val text: String, val item: CoreFood.Item, val grams: String, val assumed: Boolean, val word: String,
                    val alternatives: List<CoreFood.Item>)
    val scope = rememberCoroutineScope()
    var text by remember { mutableStateOf("") }
    var reading by remember { mutableStateOf<CoreFoodMore.Recipe?>(null) }
    val lines = remember { mutableStateListOf<Line>() }
    var name by remember { mutableStateOf("") }
    var servings by remember { mutableStateOf(1.0) }
    var cooked by remember { mutableStateOf("") }
    var working by remember { mutableStateOf(false) }
    // Going back shows the text again and keeps what was read and corrected; an unchanged text leads back to it.
    var editing by remember { mutableStateOf(true) }
    var readText by remember { mutableStateOf("") }
    val read = if (editing) null else reading
    androidx.activity.compose.BackHandler(enabled = read != null) { editing = true }
    val ready = !working && if (read == null) text.isNotBlank() else name.isNotBlank() && lines.isNotEmpty() &&
        lines.all { foodAmount(it.grams) != null } && (cooked.isBlank() || foodAmount(cooked) != null)
    SettingsColumn {
        PageTitle(StudioText.t("Recipe from text"), if (read == null) onBack else ({ editing = true })) {
            TextButton(enabled = ready, onClick = {
                if (read == null && reading != null && text == readText) { editing = false; return@TextButton }
                working = true
                scope.launch {
                    if (read == null) {
                        val asked = text
                        withContext(Dispatchers.IO) { CoreFood.prepare(); CoreFoodMore.recipe(asked) }?.let { found ->
                            name = found.name ?: name
                            servings = found.servings?.let { (it * 2).roundToInt() / 2.0 }?.coerceIn(0.5, 40.0) ?: servings
                            lines.clear()
                            lines.addAll(found.lines.map { Line(it.text, it.item, foodFieldText(it.grams), it.assumed, it.word, it.alternatives) })
                            reading = found; readText = asked; editing = false
                        }
                    } else {
                        val kept = lines.mapNotNull { line -> foodAmount(line.grams)?.let { line.item to it } }
                        if (withContext(Dispatchers.IO) { CoreFoodMore.saveRecipe(name.trim(), servings, kept, foodAmount(cooked)) }) onBack()
                    }
                    working = false
                }
            }) {
                Text((if (read == null) StudioText.t("Read list") else stringResource(R.string.food_save)), style = Forge.type.headline,
                     color = if (ready) Forge.colors.food else Forge.colors.textTertiary)
            }
        }
        if (read == null) {
            ForgeCard(Modifier.fillMaxWidth()) {
                OutlinedTextField(text, { text = it }, modifier = Modifier.fillMaxWidth(), minLines = 10,
                                  label = { Text(stringResource(R.string.food_block_ingredients)) })
                Text(StudioText.t("Paste the ingredient list of a recipe, one ingredient per line. It is read on your phone, without the internet and without the coach."), style = Forge.type.footnote, color = Forge.colors.textSecondary)
            }
            return@SettingsColumn
        }
        ForgeCard(Modifier.fillMaxWidth()) {
            OutlinedTextField(name, { name = it }, singleLine = true, modifier = Modifier.fillMaxWidth(), label = { Text(stringResource(R.string.food_name)) })
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.food_pot_servings), style = Forge.type.body, color = Forge.colors.text, modifier = Modifier.weight(1f))
                TextButton(onClick = { servings = maxOf(0.5, servings - 0.5) }) { Text("−", style = Forge.type.headline) }
                Text(portionsText(servings), style = Forge.type.bodyNumber, color = Forge.colors.text)
                TextButton(onClick = { servings = minOf(40.0, servings + 0.5) }) { Text("+", style = Forge.type.headline) }
            }
        }
        ForgeCard(Modifier.fillMaxWidth()) {
            Text(stringResource(R.string.food_block_ingredients), style = Forge.type.overline, color = Forge.colors.textSecondary)
            if (lines.isEmpty()) Text(StudioText.t("No ingredient was found."), style = Forge.type.footnote, color = Forge.colors.textSecondary)
            lines.forEachIndexed { index, line ->
                var menu by remember { mutableStateOf(false) }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.weight(1f)) {
                        Column(Modifier.fillMaxWidth().clickable(enabled = line.alternatives.isNotEmpty(), role = Role.Button,
                                                                 onClickLabel = StudioText.t("Choose another food")) { menu = true }) {
                            Text(line.item.name, style = Forge.type.body, color = Forge.colors.text, maxLines = 2)
                            Text(listOfNotNull(line.text, if (line.assumed) StudioText.t("amount assumed") else null).joinToString(" · "),
                                 style = Forge.type.footnote, color = Forge.colors.textSecondary)
                        }
                        DropdownMenu(menu, onDismissRequest = { menu = false }) {
                            line.alternatives.forEach { other ->
                                DropdownMenuItem(text = { Text(other.name) }, onClick = {
                                    menu = false
                                    lines[index] = line.copy(item = other, alternatives = listOf(line.item) + line.alternatives.filter { it.id != other.id })
                                    scope.launch(Dispatchers.IO) { CoreFood.choose(line.word, other.id, "recipe") }
                                })
                            }
                        }
                    }
                    OutlinedTextField(line.grams, { lines[index] = line.copy(grams = it) }, singleLine = true, modifier = Modifier.width(96.dp),
                                      label = { Text(stringResource(R.string.food_grams)) },
                                      keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal))
                    IconButton(onClick = { lines.removeAt(index) }) {
                        Icon(Icons.Rounded.Cancel, stringResource(R.string.food_remove), tint = Forge.colors.textSecondary)
                    }
                }
            }
            if (read.unmatched.isNotEmpty()) Text(stringResource(R.string.food_not_found_list, read.unmatched.joinToString(", ")),
                                                  style = Forge.type.footnote, color = Forge.colors.textSecondary)
            if (read.withoutAmount.isNotEmpty()) Text(StudioText.t("Left out, no amount given") + ": " + read.withoutAmount.joinToString(", "),
                                                      style = Forge.type.footnote, color = Forge.colors.textSecondary)
        }
        FoodCookedWeightCard(cooked) { cooked = it }
    }
}

/** A chart's second series: a measure's or a nutrient's name. */
@Composable
private fun besideName(key: String): String = when (key) {
    "weight" -> stringResource(R.string.forge_body_weight)
    "recovery" -> stringResource(R.string.trends_charge)
    "hrv" -> stringResource(R.string.forge_hrv_long)
    "rhr" -> stringResource(R.string.forge_rhr_long)
    "sleep", "sleep_total_min" -> stringResource(R.string.forge_sleep)
    "strain" -> stringResource(R.string.trends_effort)
    "steps" -> stringResource(R.string.fsp2_steps_title)
    else -> nutrientName(key)
}

@Composable
private fun besideValue(value: Double, key: String): String {
    fun number(digits: Int) = NumberFormat.getNumberInstance(Locale.getDefault()).apply { maximumFractionDigits = digits }.format(value)
    return when (key) {
        "weight" -> dietWeight(value, com.noop.ui.UnitPrefs.system(LocalContext.current))
        "recovery" -> number(0) + " %"
        "hrv" -> number(0) + " ms"
        "rhr" -> number(0) + " bpm"
        "sleep", "sleep_total_min" -> "${value.toInt() / 60} h ${value.toInt() % 60} min"
        "strain" -> number(1)
        "steps" -> number(0)
        else -> nutrientAmount(value, key)
    }
}

/** The wearer's own charts: a nutrient per day and, on its own axis under it, another nutrient or a measure. */
@Composable
internal fun ForgeFoodChartsPage(onBack: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var saved by remember { mutableStateOf<CoreFoodMore.Charts?>(null) }
    var adding by remember { mutableStateOf(false) }
    fun change(add: String? = null, remove: String? = null) {
        scope.launch {
            val next = withContext(Dispatchers.IO) { CoreFoodMore.charts(NoopPrefs.of(context).getString(CHARTS_KEY, null), add, remove) } ?: return@launch
            if (add != null || remove != null) NoopPrefs.of(context).edit().putString(CHARTS_KEY, next.stored).apply()
            saved = next
        }
    }
    LaunchedEffect(Unit) { change() }
    SettingsColumn {
        PageTitle(StudioText.t("My food charts"), onBack) {
            IconButton(onClick = { adding = true }) { Icon(Icons.Rounded.Add, StudioText.t("New chart"), tint = Forge.sceneInk.text) }
        }
        val charts = saved ?: return@SettingsColumn
        if (charts.charts.isEmpty()) ForgeCard(Modifier.fillMaxWidth()) {
            Text(StudioText.t("No charts yet"), style = Forge.type.headline, color = Forge.colors.text)
            Text(StudioText.t("Put a nutrient next to your weight, your sleep or another nutrient."), style = Forge.type.body, color = Forge.colors.textSecondary)
        }
        charts.charts.forEach { chart -> androidx.compose.runtime.key(chart.id) { FoodChartCard(chart) { change(remove = chart.id) } } }
        if (charts.charts.isNotEmpty()) Text(StudioText.t("Two lines moving together do not show that one causes the other."), style = Forge.type.caption, color = Forge.sceneInk.text)
    }
    saved?.takeIf { adding }?.let { options ->
        var nutrient by remember { mutableStateOf("energy_kcal") }
        var beside by remember { mutableStateOf("weight") }
        var days by remember { mutableIntStateOf(90) }
        AlertDialog(onDismissRequest = { adding = false }, title = { Text(StudioText.t("New chart")) }, text = {
            Column {
                ChoiceRow(StudioText.t("Nutrient"), options.nutrients, nutrient, { nutrientName(it) }) { nutrient = it }
                ChoiceRow(StudioText.t("Next to it"), listOf("") + options.measures + options.nutrients.filter { it != nutrient }, beside,
                          { if (it.isEmpty()) stringResource(R.string.fsp3_dt_none) else besideName(it) }) { beside = it }
                ChoiceRow(stringResource(R.string.forge_goals_period), options.spans, days, { pluralStringResource(R.plurals.trends_n_days, it, it) }) { days = it }
            }
        }, confirmButton = { TextButton(onClick = {
            adding = false
            change(add = "$nutrient|${if (beside == nutrient) "" else beside}|$days")
        }) { Text(stringResource(R.string.food_save)) } },
            dismissButton = { TextButton(onClick = { adding = false }) { Text(stringResource(R.string.food_cancel)) } })
    }
}

@Composable
private fun FoodChartCard(chart: CoreFoodMore.Chart, onDelete: () -> Unit) {
    val context = LocalContext.current
    var content by remember { mutableStateOf<CoreFoodMore.ChartContent?>(null) }
    LaunchedEffect(chart.id) {
        content = withContext(Dispatchers.IO) { CoreRead.open(context); CoreFoodMore.chart(chart.id, logicalDayNow().toString()) }
    }
    ForgeCard(Modifier.fillMaxWidth()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(listOfNotNull(nutrientName(chart.nutrient), chart.beside?.let { besideName(it) }).joinToString(" · "), style = Forge.type.headline,
                 color = Forge.colors.text, modifier = Modifier.weight(1f))
            Text(pluralStringResource(R.plurals.trends_n_days, chart.days, chart.days), style = Forge.type.footnote, color = Forge.colors.textSecondary)
            IconButton(onClick = onDelete) { Icon(Icons.Rounded.Delete, StudioText.t("Delete chart"), tint = Forge.colors.textSecondary) }
        }
        val shown = content
        if (shown == null) { Spacer(Modifier.height(110.dp)); return@ForgeCard }
        FoodChartPlot(nutrientName(chart.nutrient), shown.first, chart.days, shown.firstMean?.let { nutrientAmount(it, chart.nutrient) }, Forge.colors.food)
        chart.beside?.let { key -> FoodChartPlot(besideName(key), shown.second, chart.days, shown.secondMean?.let { besideValue(it, key) }, Forge.colors.accent) }
        if (shown.weekly) Text(StudioText.t("Each point is the mean of a week."), style = Forge.type.caption, color = Forge.colors.textSecondary)
        if (shown.incompleteDays > 0) Text(StudioText.t("Days left out because too few of their foods state it: %lld", shown.incompleteDays), style = Forge.type.caption,
                                           color = Forge.colors.textSecondary)
    }
}

@Composable
private fun FoodChartPlot(name: String, points: List<CoreRead.Point>, days: Int, mean: String?, tint: Color) {
    Row(Modifier.fillMaxWidth().padding(top = ForgeMetrics.space2)) {
        Text(name, style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = tint, modifier = Modifier.weight(1f))
        if (mean != null) Text(StudioText.t("Average %@", mean), style = Forge.type.footnote, color = Forge.colors.textSecondary)
    }
    if (points.size < 2) {
        Text(StudioText.t("Not enough data"), style = Forge.type.footnote, color = Forge.colors.textSecondary)
        return
    }
    val low = points.minOf { it.value }
    val high = points.maxOf { it.value }
    // Room above and below, and a line of equal values stays in the middle.
    val pad = ((high - low) * 0.1).takeIf { it > 0 } ?: maxOf(kotlin.math.abs(high) * 0.1, 1.0)
    // The points end yesterday and the chart's axis ends today, hence one day more.
    LineChart(points, days + 1, low - pad, high + pad, null, tint, Modifier.fillMaxWidth().height(110.dp), title = name, figure = ChartFigure.Number(1))
}

/**
 * The food log as a printable report: how far back, what it holds, and the button that makes the PDF. [goalKcal] is the
 * day's goal the nutrients page judges with, so both name the same targets.
 */
@Composable
internal fun ForgeFoodReportPage(goalKcal: Double?, onBack: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var days by remember { mutableIntStateOf(30) }
    var report by remember { mutableStateOf<CoreFoodMore.Report?>(null) }
    var failed by remember { mutableStateOf(false) }
    LaunchedEffect(days, goalKcal) {
        report = withContext(Dispatchers.IO) {
            CoreRead.open(context)
            val profile = com.noop.ui.ProfileStore.from(context)
            CoreFoodMore.report(days, logicalDayNow().toString(), profile.sex, profile.age, profile.weightKg, profile.heightCm, goalKcal,
                                foodNutrientTargets(context))
        }
    }
    SettingsColumn {
        PageTitle(StudioText.t("Food report"), onBack)
        ForgeCard(Modifier.fillMaxWidth()) {
            ChoiceRow(stringResource(R.string.forge_goals_period), listOf(7, 14, 30, 90), days, { pluralStringResource(R.plurals.trends_n_days, it, it) }) { days = it }
            report?.let { shown ->
                ValueRow(StudioText.t("Logged days"), "${shown.loggedDays} / ${shown.days}")
                shown.energy?.let { ValueRow(StudioText.t("Average energy"), nutrientAmount(it.kcal, "energy_kcal")) }
            }
            Text(StudioText.t("Averages, nutrients against their targets, ratios, your most logged foods and your weight, on two pages for your doctor or dietitian. The file is made on your phone; it leaves it only when you share it."), style = Forge.type.footnote, color = Forge.colors.textSecondary)
            TextButton(enabled = (report?.loggedDays ?: 0) > 0, onClick = {
                val shown = report ?: return@TextButton
                scope.launch {
                    val file = withContext(Dispatchers.IO) { FoodReportPdf.write(context, shown) }
                    failed = file == null
                    if (file != null) EcgReport.share(context, file)
                }
            }) { Text(StudioText.t("Create PDF"), style = Forge.type.headline) }
            if (failed) Text(StudioText.t("The PDF could not be created."), style = Forge.type.footnote, color = Forge.colors.effort)
        }
    }
}
