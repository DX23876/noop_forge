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
        listOf(R.string.food_more_by_nutrient to FoodMorePage.Richest("fiber_g"), R.string.food_more_charts to FoodMorePage.Charts,
               R.string.food_more_report_open to FoodMorePage.Report).forEachIndexed { index, (title, page) ->
            if (index > 0) HorizontalDivider(color = Forge.colors.divider)
            Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Button) { onOpen(page) }, verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(title), style = Forge.type.body, color = Forge.colors.text, modifier = Modifier.weight(1f))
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

internal fun ratioNameRes(kind: String): Int? = when (kind) {
    "omega6ToOmega3" -> R.string.food_more_ratio_omega
    "potassiumToSodium" -> R.string.food_more_ratio_potassium
    "calciumToMagnesium" -> R.string.food_more_ratio_calcium
    "zincToCopper" -> R.string.food_more_ratio_zinc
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
            ValueRow(stringResource(R.string.food_more_net_carbs), nutrientAmount(carbs.net, "carbs_g"))
            if (carbs.fiberKnown) ValueRow(stringResource(R.string.food_more_with_fibre), nutrientAmount(carbs.withFiber, "carbs_g"))
            Text(stringResource(R.string.food_more_net_carbs_note), style = Forge.type.caption, color = Forge.colors.textSecondary)
        }
    }
    if (report.ratios.isNotEmpty()) ForgeCard(Modifier.fillMaxWidth()) {
        Text(stringResource(R.string.food_more_ratios), style = Forge.type.headline, color = Forge.colors.text)
        report.ratios.forEach { row ->
            val name = ratioNameRes(row.kind) ?: return@forEach
            ValueRow(stringResource(name), ratioText(row.value), note = if (row.enough) null else stringResource(R.string.food_nutrient_too_few),
                     faint = !row.enough)
        }
        Text(stringResource(R.string.food_more_ratios_note), style = Forge.type.caption, color = Forge.colors.textSecondary)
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
            Segmented(listOf(false, true), atMost, { stringResource(if (it) R.string.food_more_at_most else R.string.food_more_at_least) }) { atMost = it }
            OutlinedTextField(text, { text = it; wrong = false }, singleLine = true, isError = wrong,
                              label = { Text(stringResource(R.string.food_more_amount_per_day)) },
                              suffix = { Text(nutrientAmount(1.0, row.nutrient).substringAfterLast(' ')) },
                              keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal))
            Text(stringResource(R.string.food_more_target_note), style = Forge.type.footnote, color = Forge.colors.textSecondary)
            if (row.source == "own") TextButton(onClick = { store("") }) {
                Text(stringResource(R.string.food_more_target_clear), color = Forge.colors.effort)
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
        PageTitle(stringResource(R.string.food_more_by_nutrient), onBack)
        ForgeCard(Modifier.fillMaxWidth()) {
            ChoiceRow(stringResource(R.string.food_more_nutrient), foodNutrientGroups.flatMap { it.second }, nutrient, { nutrientName(it) }) { nutrient = it }
            Segmented(listOf("portion", "per100g", "per100kcal"), per, { stringResource(when (it) {
                "portion" -> R.string.food_more_per_portion
                "per100g" -> R.string.food_more_per_100g
                else -> R.string.food_more_per_100kcal
            }) }) { per = it }
            OutlinedTextField(text, { text = it }, modifier = Modifier.fillMaxWidth(), singleLine = true,
                              placeholder = { Text(stringResource(R.string.food_search_hint)) })
            Text(stringResource(if (per == "portion") R.string.food_more_richest_note_portion else R.string.food_more_richest_note),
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
        Text(stringResource(R.string.food_more_companions), style = Forge.type.overline, color = Forge.colors.textSecondary)
        offers.forEach { offer ->
            Row(Modifier.fillMaxWidth().padding(vertical = ForgeMetrics.space1), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(offer.item.name, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text, maxLines = 2)
                    Text(stringResource(R.string.food_more_companions_count, offer.together, offer.meals), style = Forge.type.footnote,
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
        TextButton(onClick = onOpen) { Text(stringResource(R.string.food_more_recipe_open), color = Forge.colors.food, style = Forge.type.body) }
    }
}

/** What the finished dish weighs, asked wherever a pot is made or changed. */
@Composable
internal fun FoodCookedWeightCard(cooked: String, onChange: (String) -> Unit) {
    ForgeCard(Modifier.fillMaxWidth()) {
        Text(stringResource(R.string.food_more_cooked), style = Forge.type.overline, color = Forge.colors.textSecondary)
        OutlinedTextField(cooked, onChange, singleLine = true, modifier = Modifier.fillMaxWidth(),
                          placeholder = { Text(stringResource(R.string.food_more_cooked_none)) }, suffix = { Text(stringResource(R.string.food_grams_unit)) },
                          keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal))
        Text(stringResource(R.string.food_more_cooked_note), style = Forge.type.footnote, color = Forge.colors.textSecondary)
    }
}

/** Asks what the plate weighs; the core turns it into a share of the pot. */
@Composable
internal fun FoodPotWeightDialog(pot: CoreFoodBlock.Pot, onDismiss: () -> Unit, onLog: (Double) -> Unit) {
    var text by remember { mutableStateOf("") }
    AlertDialog(onDismissRequest = onDismiss, title = { Text(stringResource(R.string.food_more_by_weight)) }, text = {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            Text(stringResource(if (pot.cookedGrams == null) R.string.food_more_pot_raw else R.string.food_more_pot_weighs, gramsText(pot.weight)),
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
        PageTitle(stringResource(R.string.food_more_recipe), if (read == null) onBack else ({ editing = true })) {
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
                Text(stringResource(if (read == null) R.string.food_more_recipe_read else R.string.food_save), style = Forge.type.headline,
                     color = if (ready) Forge.colors.food else Forge.colors.textTertiary)
            }
        }
        if (read == null) {
            ForgeCard(Modifier.fillMaxWidth()) {
                OutlinedTextField(text, { text = it }, modifier = Modifier.fillMaxWidth(), minLines = 10,
                                  label = { Text(stringResource(R.string.food_block_ingredients)) })
                Text(stringResource(R.string.food_more_recipe_hint), style = Forge.type.footnote, color = Forge.colors.textSecondary)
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
            if (lines.isEmpty()) Text(stringResource(R.string.food_more_recipe_none), style = Forge.type.footnote, color = Forge.colors.textSecondary)
            lines.forEachIndexed { index, line ->
                var menu by remember { mutableStateOf(false) }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.weight(1f)) {
                        Column(Modifier.fillMaxWidth().clickable(enabled = line.alternatives.isNotEmpty(), role = Role.Button,
                                                                 onClickLabel = stringResource(R.string.food_more_other_food)) { menu = true }) {
                            Text(line.item.name, style = Forge.type.body, color = Forge.colors.text, maxLines = 2)
                            Text(listOfNotNull(line.text, if (line.assumed) stringResource(R.string.food_phrase_assumed) else null).joinToString(" · "),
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
            if (read.withoutAmount.isNotEmpty()) Text(stringResource(R.string.food_more_recipe_left_out) + ": " + read.withoutAmount.joinToString(", "),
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
        PageTitle(stringResource(R.string.food_more_charts), onBack) {
            IconButton(onClick = { adding = true }) { Icon(Icons.Rounded.Add, stringResource(R.string.food_more_chart_new), tint = Forge.sceneInk.text) }
        }
        val charts = saved ?: return@SettingsColumn
        if (charts.charts.isEmpty()) ForgeCard(Modifier.fillMaxWidth()) {
            Text(stringResource(R.string.food_more_charts_none), style = Forge.type.headline, color = Forge.colors.text)
            Text(stringResource(R.string.food_more_charts_hint), style = Forge.type.body, color = Forge.colors.textSecondary)
        }
        charts.charts.forEach { chart -> androidx.compose.runtime.key(chart.id) { FoodChartCard(chart) { change(remove = chart.id) } } }
        if (charts.charts.isNotEmpty()) Text(stringResource(R.string.food_more_charts_note), style = Forge.type.caption, color = Forge.sceneInk.text)
    }
    saved?.takeIf { adding }?.let { options ->
        var nutrient by remember { mutableStateOf("energy_kcal") }
        var beside by remember { mutableStateOf("weight") }
        var days by remember { mutableIntStateOf(90) }
        AlertDialog(onDismissRequest = { adding = false }, title = { Text(stringResource(R.string.food_more_chart_new)) }, text = {
            Column {
                ChoiceRow(stringResource(R.string.food_more_nutrient), options.nutrients, nutrient, { nutrientName(it) }) { nutrient = it }
                ChoiceRow(stringResource(R.string.food_more_chart_beside), listOf("") + options.measures + options.nutrients.filter { it != nutrient }, beside,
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
            IconButton(onClick = onDelete) { Icon(Icons.Rounded.Delete, stringResource(R.string.food_more_chart_delete), tint = Forge.colors.textSecondary) }
        }
        val shown = content
        if (shown == null) { Spacer(Modifier.height(110.dp)); return@ForgeCard }
        FoodChartPlot(nutrientName(chart.nutrient), shown.first, chart.days, shown.firstMean?.let { nutrientAmount(it, chart.nutrient) }, Forge.colors.food)
        chart.beside?.let { key -> FoodChartPlot(besideName(key), shown.second, chart.days, shown.secondMean?.let { besideValue(it, key) }, Forge.colors.accent) }
        if (shown.weekly) Text(stringResource(R.string.food_more_chart_weekly), style = Forge.type.caption, color = Forge.colors.textSecondary)
        if (shown.incompleteDays > 0) Text(stringResource(R.string.food_more_chart_incomplete, shown.incompleteDays), style = Forge.type.caption,
                                           color = Forge.colors.textSecondary)
    }
}

@Composable
private fun FoodChartPlot(name: String, points: List<CoreRead.Point>, days: Int, mean: String?, tint: Color) {
    Row(Modifier.fillMaxWidth().padding(top = ForgeMetrics.space2)) {
        Text(name, style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = tint, modifier = Modifier.weight(1f))
        if (mean != null) Text(stringResource(R.string.food_more_average, mean), style = Forge.type.footnote, color = Forge.colors.textSecondary)
    }
    if (points.size < 2) {
        Text(stringResource(R.string.food_more_chart_empty), style = Forge.type.footnote, color = Forge.colors.textSecondary)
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
        PageTitle(stringResource(R.string.food_more_report), onBack)
        ForgeCard(Modifier.fillMaxWidth()) {
            ChoiceRow(stringResource(R.string.forge_goals_period), listOf(7, 14, 30, 90), days, { pluralStringResource(R.plurals.trends_n_days, it, it) }) { days = it }
            report?.let { shown ->
                ValueRow(stringResource(R.string.food_more_logged_days), "${shown.loggedDays} / ${shown.days}")
                shown.energy?.let { ValueRow(stringResource(R.string.food_more_average_energy), nutrientAmount(it.kcal, "energy_kcal")) }
            }
            Text(stringResource(R.string.food_more_report_hint), style = Forge.type.footnote, color = Forge.colors.textSecondary)
            TextButton(enabled = (report?.loggedDays ?: 0) > 0, onClick = {
                val shown = report ?: return@TextButton
                scope.launch {
                    val file = withContext(Dispatchers.IO) { FoodReportPdf.write(context, shown) }
                    failed = file == null
                    if (file != null) EcgReport.share(context, file)
                }
            }) { Text(stringResource(R.string.food_more_report_create), style = Forge.type.headline) }
            if (failed) Text(stringResource(R.string.food_more_report_failed), style = Forge.type.footnote, color = Forge.colors.effort)
        }
    }
}
