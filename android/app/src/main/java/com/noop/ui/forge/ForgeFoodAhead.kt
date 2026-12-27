package com.noop.ui.forge

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.ExpandLess
import androidx.compose.material.icons.rounded.ExpandMore
import androidx.compose.material.icons.rounded.RadioButtonUnchecked
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.CoreFoodAhead
import com.noop.core.StudioText
import com.noop.ui.logicalDayNow
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale

/*
 * Supplements, food planned ahead and the usual foods of a meal (2026-12-27), as iOS `FoodSupplementsCard`,
 * `FoodSupplementSheet`, `FoodPlannedCard`, `FoodPlanSheet` and `FoodUsualSection`. Every rule is the core's.
 */

// Supplements

/** "1 capsule · Vitamin D 25 µg, Zinc 10 mg", the first three amounts of a long label. */
@Composable
private fun supplementDetail(row: CoreFoodAhead.Supplement, order: List<String>): String {
    val known = (order.ifEmpty { row.perDose.keys.toList() }).filter { row.perDose[it] != null }
    val amounts = known.take(3).map { "${nutrientName(it)} ${nutrientAmount(row.perDose.getValue(it), it)}" }
    val shown = amounts.joinToString(", ") + if (known.size > 3) " …" else ""
    return listOfNotNull(row.doseLabel, shown).joinToString(" · ")
}

/** The wearer's supplements for the shown day: one tap marks a dose as taken, another takes it back. */
@Composable
internal fun FoodSupplementsCard(rows: List<CoreFoodAhead.Supplement>, offersAll: Boolean, onTakeAll: () -> Unit,
                                 onToggle: (CoreFoodAhead.Supplement) -> Unit,
                                 onAnother: (CoreFoodAhead.Supplement) -> Unit, onEdit: (CoreFoodAhead.Supplement) -> Unit,
                                 onDelete: (CoreFoodAhead.Supplement) -> Unit, onAdd: () -> Unit) {
    val colors = Forge.colors
    var deleting by remember { mutableStateOf<CoreFoodAhead.Supplement?>(null) }
    var order by remember { mutableStateOf<List<String>>(emptyList()) }
    LaunchedEffect(Unit) { order = withContext(Dispatchers.IO) { CoreFoodAhead.form()?.fields?.map { it.nutrient } }.orEmpty() }
    deleting?.let { row ->
        AlertDialog(onDismissRequest = { deleting = null }, title = { Text(StudioText.t("Delete %@?", row.name)) },
            text = { Text(StudioText.t("What you already took stays in your nutrients.")) },
            confirmButton = { TextButton(onClick = { deleting = null; onDelete(row) }) {
                Text(stringResource(R.string.food_delete), color = ForgeTokens.Color.systemRed.resolve())
            } },
            dismissButton = { TextButton(onClick = { deleting = null }) { Text(stringResource(R.string.food_cancel)) } })
    }
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        if (offersAll) {
            Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Button, onClick = onTakeAll)
                    .padding(horizontal = ForgeMetrics.cardPadding), verticalAlignment = Alignment.CenterVertically) {
                Text(StudioText.t("All taken"), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold),
                     color = colors.nutritionInk, modifier = Modifier.weight(1f))
                Icon(Icons.Rounded.CheckCircle, null, tint = colors.nutritionInk)
            }
            HorizontalDivider(color = colors.inset, modifier = Modifier.padding(horizontal = ForgeMetrics.cardPadding))
        }
        rows.forEach { row ->
            val taken = row.doses > 0
            var menu by remember(row.id) { mutableStateOf(false) }
            Row(Modifier.fillMaxWidth().padding(start = ForgeMetrics.cardPadding, end = ForgeMetrics.space1), verticalAlignment = Alignment.CenterVertically) {
                Row(Modifier.weight(1f).heightIn(min = 56.dp)
                        // One place asks: what the medication list holds is ticked there.
                        .then(if (row.onMedicationList) Modifier else Modifier.toggleable(value = taken, role = Role.Checkbox) { onToggle(row) }).padding(vertical = ForgeMetrics.space1),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                    Icon(if (taken) Icons.Rounded.CheckCircle else Icons.Rounded.RadioButtonUnchecked, null,
                         tint = if (taken) colors.nutritionInk else colors.textTertiary)
                    Column(Modifier.weight(1f)) {
                        Text(row.name, style = Forge.type.body, color = colors.text, maxLines = 2)
                        Text(supplementDetail(row, order), style = Forge.type.footnote, color = colors.textSecondary, maxLines = 2)
                        if (row.onMedicationList) Text(StudioText.t("You tick it in your medication list."), style = Forge.type.footnote, color = colors.textSecondary)
                    }
                    val times = gramsText(row.doses) + "×"
                    if (row.doses > 1) Text(times, style = Forge.type.bodyNumber, color = colors.text)
                }
                if (row.listed) Box {
                    val more = stringResource(R.string.nav_more) + ", " + row.name
                    TextButton(onClick = { menu = true }, modifier = Modifier.semantics { contentDescription = more }) { Text("···", color = colors.textSecondary) }
                    DropdownMenu(menu, onDismissRequest = { menu = false }) {
                        if (!row.onMedicationList) DropdownMenuItem(text = { Text(StudioText.t("One more dose")) }, onClick = { menu = false; onAnother(row) })
                        DropdownMenuItem(text = { Text(StudioText.t("Edit")) }, onClick = { menu = false; onEdit(row) })
                        DropdownMenuItem(text = { Text(stringResource(R.string.food_delete)) }, onClick = { menu = false; deleting = row })
                    }
                }
            }
            HorizontalDivider(color = colors.inset, modifier = Modifier.padding(horizontal = ForgeMetrics.cardPadding))
        }
        Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Button, onClick = onAdd).padding(horizontal = ForgeMetrics.cardPadding),
            verticalAlignment = Alignment.CenterVertically) {
            Text(StudioText.t("Add a supplement"), style = Forge.type.body, color = colors.text, modifier = Modifier.weight(1f))
            Icon(Icons.Rounded.Add, null, tint = colors.nutritionInk)
        }
    }
}

/** Whether "More" at the end of the Day view stands open, kept as the wearer left it (iOS `food.dayMore.open`). */
internal const val FOOD_DAY_MORE = "food.dayMore.open"

/** The row that opens what is not needed every day: ideas, the idle fasting timer, a first supplement. */
@Composable
internal fun FoodMoreRow(open: Boolean, onToggle: () -> Unit) {
    val state = (if (open) StudioText.t("Expanded") else StudioText.t("Collapsed"))
    Row(Modifier.fillMaxWidth().padding(top = ForgeMetrics.space4).heightIn(min = 48.dp).clickable(role = Role.Button, onClick = onToggle)
            .semantics { heading(); stateDescription = state }, verticalAlignment = Alignment.CenterVertically) {
        Text(stringResource(R.string.nav_more), style = Forge.type.title2, color = Forge.sceneInk.text)
        Spacer(Modifier.width(ForgeMetrics.space2))
        Icon(if (open) Icons.Rounded.ExpandLess else Icons.Rounded.ExpandMore, null, tint = Forge.sceneInk.secondary)
    }
}

/** The core names international units "IU"; labels print the reader's own abbreviation. */
@Composable
private fun unitName(unit: CoreFoodAhead.AmountUnit): String = if (unit.name == "IU") StudioText.t("IU") else unit.name

/** One supplement as its label states it: a name, what one dose is and the amounts in it. */
@Composable
internal fun ForgeFoodSupplementPage(row: CoreFoodAhead.Supplement?, onBack: () -> Unit, onSaved: () -> Unit) {
    BackHandler(onBack = onBack)
    val colors = Forge.colors
    val scope = rememberCoroutineScope()
    var form by remember { mutableStateOf<CoreFoodAhead.Form?>(null) }
    var name by remember { mutableStateOf(row?.name ?: "") }
    var dose by remember { mutableStateOf(row?.doseLabel ?: "") }
    val texts = remember { mutableStateMapOf<String, String>() }
    val units = remember { mutableStateMapOf<String, Int>() }
    var saving by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    // An amount is shown in the unit its label uses, the first of the nutrient.
    fun typed(field: CoreFoodAhead.Field, amount: Double) = foodFieldText(amount * (field.units.firstOrNull()?.perStored ?: 1.0))
    LaunchedEffect(Unit) {
        val read = withContext(Dispatchers.IO) { CoreFoodAhead.form() }
        read?.fields?.forEach { field -> row?.perDose?.get(field.nutrient)?.let { texts[field.nutrient] = typed(field, it) } }
        form = read
    }
    val filled = texts.filterValues { it.isNotBlank() }
    val valid = name.isNotBlank() && filled.isNotEmpty() && filled.values.all { foodAmount(it) != null }
    SettingsColumn {
        PageTitle((if (row == null) StudioText.t("Add a supplement") else StudioText.t("Edit supplement")), onBack)
        ForgeCard(Modifier.fillMaxWidth()) {
            OutlinedTextField(name, { name = it }, modifier = Modifier.fillMaxWidth(), singleLine = true, label = { Text(stringResource(R.string.food_name)) })
            OutlinedTextField(dose, { dose = it }, modifier = Modifier.fillMaxWidth(), singleLine = true,
                              label = { Text(StudioText.t("One dose, for example 1 capsule")) })
        }
        val shown = form ?: return@SettingsColumn
        if (row == null) ForgeCard(Modifier.fillMaxWidth()) {
            Text(StudioText.t("Usual sizes"), style = Forge.type.overline, color = colors.textSecondary)
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                shown.presets.forEach { preset ->
                    val field = shown.fields.firstOrNull { it.nutrient == preset.nutrient } ?: return@forEach
                    val unit = field.units.firstOrNull() ?: return@forEach
                    val text = typed(field, preset.amount)
                    val chosen = texts[preset.nutrient] == text && (units[preset.nutrient] ?: 0) == 0
                    val title = nutrientName(preset.nutrient)
                    val label = "$title $text ${unitName(unit)}"
                    // A chip fills in its amount, and the name while the wearer has typed none.
                    Text(label, style = Forge.type.footnote, color = colors.text,
                         modifier = Modifier.background(if (chosen) colors.food.copy(alpha = 0.24f) else colors.inset, RoundedCornerShape(50))
                             .clickable(role = Role.Button) {
                                 texts[preset.nutrient] = text; units[preset.nutrient] = 0
                                 if (name.isBlank()) name = title
                             }.padding(horizontal = 12.dp, vertical = 8.dp))
                }
            }
        }
        ForgeCard(Modifier.fillMaxWidth()) {
            Text(StudioText.t("In one dose"), style = Forge.type.overline, color = colors.textSecondary)
            shown.fields.forEach { field ->
                val key = field.nutrient
                val text = texts[key] ?: ""
                var menu by remember(key) { mutableStateOf(false) }
                Row(Modifier.fillMaxWidth().padding(vertical = ForgeMetrics.space1), verticalAlignment = Alignment.CenterVertically) {
                    NutrientBadge(key)
                    Spacer(Modifier.width(ForgeMetrics.space3))
                    Text(nutrientName(key), style = Forge.type.body, color = colors.text, modifier = Modifier.weight(1f))
                    val unit = field.units.getOrNull(units[key] ?: 0) ?: return@Row
                    val label = nutrientName(key)
                    OutlinedTextField(text, { texts[key] = it; failed = false }, singleLine = true, isError = text.isNotBlank() && foodAmount(text) == null,
                                      modifier = Modifier.width(112.dp).semantics { contentDescription = label },
                                      keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal))
                    Box(Modifier.width(72.dp)) {
                        if (field.units.size > 1) {
                            TextButton(onClick = { menu = true }) { Text(unitName(unit), color = colors.food) }
                            DropdownMenu(menu, onDismissRequest = { menu = false }) {
                                field.units.forEachIndexed { index, choice ->
                                    DropdownMenuItem(text = { Text(unitName(choice)) }, onClick = { menu = false; units[key] = index })
                                }
                            }
                        } else {
                            Text(unit.name, style = Forge.type.footnote, color = colors.textSecondary, modifier = Modifier.padding(start = ForgeMetrics.space2))
                        }
                    }
                }
            }
            Text(StudioText.t("Copy the amounts from the label. They count in your nutrients beside what you eat."), style = Forge.type.caption, color = colors.textSecondary)
        }
        if (failed) Text(StudioText.t("Not saved. Check the name and the amounts."), style = Forge.type.footnote, color = colors.effort)
        TextButton(enabled = valid && !saving, onClick = {
            saving = true
            scope.launch {
                val amounts = filled.map { (key, text) -> CoreFoodAhead.Typed(key, text, units[key] ?: 0) }
                val done = withContext(Dispatchers.IO) { CoreFoodAhead.saveSupplement(row?.id, name, dose, amounts) }
                saving = false
                if (done) onSaved() else failed = true
            }
        }, modifier = Modifier.fillMaxWidth().background(if (valid) colors.accentFill else colors.inset, RoundedCornerShape(50))) {
            Text(stringResource(R.string.food_save), style = Forge.type.headline, color = if (valid) colors.onAccent else colors.textTertiary)
        }
    }
}

/** What came from supplements, and the upper level it goes over (core `FoodSupplements.uppers`); null when nothing did. */
@Composable
internal fun supplementNote(row: com.noop.core.CoreFood.NutrientRow): String? {
    if (row.fromSupplements <= 0) return null
    return StudioText.t("%@ from food, %@ from supplements", nutrientAmount(maxOf(0.0, row.average - row.fromSupplements), row.nutrient),
                          nutrientAmount(row.fromSupplements, row.nutrient))
}

@Composable
internal fun upperNote(row: com.noop.core.CoreFood.NutrientRow): String? = row.over?.let { level ->
    (if (row.overSupplementsOnly) StudioText.t("Above the upper level of %@ a day from supplements (EFSA).", nutrientAmount(level, row.nutrient)) else StudioText.t("Above the upper level of %@ a day (EFSA).", nutrientAmount(level, row.nutrient)))
}

// Food planned ahead

@Composable
private fun laterTitle(day: String): String {
    val date = LocalDate.parse(day)
    return if (date == logicalDayNow().plusDays(1)) stringResource(R.string.forge_nx_tomorrow)
    else date.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.FULL).withLocale(Locale.getDefault()))
}

/** What is planned for the shown day, meal by meal, and on today the days ahead with a plan. None of it is counted until the
 *  wearer says it was eaten. */
@Composable
internal fun FoodPlannedCard(plan: CoreFoodAhead.Plan, eatenKcal: Double, showsAhead: Boolean, busy: Boolean,
                             onEat: (List<CoreFoodAhead.Item>) -> Unit, onChange: (CoreFoodAhead.Item) -> Unit,
                             onRemove: (CoreFoodAhead.Item) -> Unit, onOpen: (LocalDate) -> Unit) {
    val colors = Forge.colors
    ForgeCard(Modifier.fillMaxWidth()) {
        plan.meals.forEachIndexed { index, meal ->
            if (index > 0) HorizontalDivider(color = colors.divider, modifier = Modifier.padding(vertical = ForgeMetrics.space2))
            Row(Modifier.fillMaxWidth().heightIn(min = 44.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(mealName(meal.kind), style = Forge.type.headline, color = colors.text)
                Spacer(Modifier.width(ForgeMetrics.space2))
                Text(stringResource(R.string.food_kcal_value, kcalText(meal.kcal)), style = Forge.type.footnote, color = colors.textSecondary,
                     modifier = Modifier.weight(1f))
                if (plan.canEat) {
                    val label = StudioText.t("Ate it") + ", " + mealName(meal.kind)
                    TextButton(enabled = !busy, onClick = { onEat(meal.items) }, modifier = Modifier.semantics { contentDescription = label }) {
                        Text(StudioText.t("Ate it"), style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = colors.nutritionInk)
                    }
                }
            }
            meal.items.forEach { item ->
                var menu by remember(item.id) { mutableStateOf(false) }
                Box {
                    Row(Modifier.fillMaxWidth().heightIn(min = 44.dp).clickable(enabled = !busy, role = Role.Button) { menu = true },
                        verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text(item.name, style = Forge.type.body, color = colors.text, maxLines = 2)
                            Text(listOfNotNull(item.portionLabel ?: stringResource(R.string.food_grams_value, gramsText(item.grams)), item.brand).joinToString(" · "),
                                 style = Forge.type.footnote, color = colors.textSecondary, maxLines = 1)
                        }
                        Text(kcalText(item.kcal), style = Forge.type.bodyNumber, color = colors.textSecondary)
                    }
                    DropdownMenu(menu, onDismissRequest = { menu = false }) {
                        if (plan.canEat) DropdownMenuItem(text = { Text(StudioText.t("Ate it")) }, onClick = { menu = false; onEat(listOf(item)) })
                        DropdownMenuItem(text = { Text(StudioText.t("Change the amount")) }, onClick = { menu = false; onChange(item) })
                        DropdownMenuItem(text = { Text(stringResource(R.string.food_remove)) }, onClick = { menu = false; onRemove(item) })
                    }
                }
            }
        }
        if (plan.meals.isNotEmpty()) {
            Text(StudioText.t("With the plan, the day comes to %@ kcal.", kcalText(eatenKcal + plan.kcal)), style = Forge.type.footnote, color = colors.textSecondary,
                 modifier = Modifier.padding(top = ForgeMetrics.space2))
        }
        if (showsAhead) plan.ahead.forEachIndexed { index, later ->
            if (index > 0 || plan.meals.isNotEmpty()) HorizontalDivider(color = colors.divider, modifier = Modifier.padding(vertical = ForgeMetrics.space1))
            Row(Modifier.fillMaxWidth().heightIn(min = 44.dp).clickable(role = Role.Button) { onOpen(LocalDate.parse(later.day)) },
                verticalAlignment = Alignment.CenterVertically) {
                Text(laterTitle(later.day), style = Forge.type.body, color = colors.text, modifier = Modifier.weight(1f))
                Text(stringResource(R.string.food_kcal_value, kcalText(later.kcal)), style = Forge.type.footnote, color = colors.textSecondary)
                Icon(Icons.Rounded.ChevronRight, null, tint = colors.textTertiary)
            }
        }
    }
}

/** Another amount for one planned food. */
@Composable
internal fun FoodPlannedAmountDialog(item: CoreFoodAhead.Item, onDismiss: () -> Unit, onSave: (Double) -> Unit) {
    var text by remember { mutableStateOf(foodFieldText(item.grams)) }
    AlertDialog(onDismissRequest = onDismiss, title = { Text(StudioText.t("Change the amount")) }, text = {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            Text(item.name, style = Forge.type.body, color = Forge.colors.text)
            OutlinedTextField(text, { text = it }, singleLine = true, label = { Text(stringResource(R.string.food_grams)) },
                              isError = foodAmount(text) == null, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal))
        }
    }, confirmButton = { TextButton(onClick = { foodAmount(text)?.let(onSave) }, enabled = foodAmount(text) != null) { Text(stringResource(R.string.food_save)) } },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.food_cancel)) } })
}

/** Which day and meal some food is planned for: today to two weeks ahead, tomorrow to start with. */
@Composable
internal fun FoodPlanDialog(kind: String, onDismiss: () -> Unit, onPlan: (LocalDate, String) -> Unit) {
    val today = remember { logicalDayNow() }
    var day by remember { mutableStateOf(today.plusDays(1)) }
    var meal by remember { mutableStateOf(kind) }
    val format = remember { DateTimeFormatter.ofPattern(android.text.format.DateFormat.getBestDateTimePattern(Locale.getDefault(), "EEEdMMM"), Locale.getDefault()) }
    AlertDialog(onDismissRequest = onDismiss, title = { Text(StudioText.t("Plan ahead")) }, text = {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            ChipRow((0..CoreFoodAhead.DAYS_AHEAD).map { today.plusDays(it.toLong()) }, day, { date -> when (date) {
                today -> stringResource(R.string.food_today)
                today.plusDays(1) -> stringResource(R.string.forge_nx_tomorrow)
                else -> date.format(format)
            } }) { day = it }
            ChipRow(listOf("breakfast", "lunch", "dinner", "snack"), meal, { mealName(it) }) { meal = it }
            Text(StudioText.t("Planned food is not counted. On the day, one tap marks it as eaten."), style = Forge.type.footnote, color = Forge.colors.textSecondary)
        }
    }, confirmButton = { TextButton(onClick = { onPlan(day, meal) }) { Text(StudioText.t("Plan ahead")) } },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.food_cancel)) } })
}

@Composable
private fun <T> ChipRow(options: List<T>, selected: T, label: @Composable (T) -> String, onSelect: (T) -> Unit) {
    Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        options.forEach { option ->
            Text(label(option), style = Forge.type.footnote, color = Forge.colors.text,
                 modifier = Modifier.background(if (option == selected) Forge.colors.food.copy(alpha = 0.24f) else Forge.colors.inset, RoundedCornerShape(50))
                     .clickable(role = Role.RadioButton) { onSelect(option) }.padding(horizontal = 12.dp, vertical = 8.dp))
        }
    }
}

// Usual foods

/** What the wearer eats at this meal again and again, one tap away with its usual amount. */
@Composable
internal fun FoodUsualCard(kind: String, foods: List<CoreFoodAhead.Usual>, onPick: (CoreFoodAhead.Usual) -> Unit, onAddAll: () -> Unit,
                           onAdd: (CoreFoodAhead.Usual) -> Unit) {
    if (foods.isEmpty()) return
    ForgeCard(Modifier.fillMaxWidth()) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(StudioText.t("Usually at this meal: %@", mealName(kind)), style = Forge.type.overline, color = Forge.colors.textSecondary,
                 modifier = Modifier.weight(1f))
            if (foods.size > 1) TextButton(onClick = onAddAll) {
                Text(StudioText.t("Add all"), style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.food)
            }
        }
        foods.forEach { food ->
            Row(Modifier.fillMaxWidth().padding(vertical = ForgeMetrics.space1), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f).clickable(role = Role.Button) { onPick(food) }) {
                    Text(food.item.name, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text, maxLines = 2)
                    Text(StudioText.t("On %lld of the last %lld days", food.days, CoreFoodAhead.USUAL_WINDOW), style = Forge.type.footnote,
                         color = Forge.colors.textSecondary)
                }
                val amount = "${gramsText(food.grams)} ${if (food.item.liquid) "ml" else "g"}"
                AddPill(amount, stringResource(R.string.food_add_amount, amount) + ", " + food.item.name) { onAdd(food) }
            }
        }
    }
}
