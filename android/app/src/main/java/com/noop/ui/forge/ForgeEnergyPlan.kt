package com.noop.ui.forge

import com.noop.ui.Palette
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.HelpOutline
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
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
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.CoreDietPlan
import com.noop.core.CoreEnergyPlan
import com.noop.core.CoreRead
import com.noop.core.StudioText
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlin.math.abs
import kotlin.math.roundToInt

/**
 * Fork (DX23876), Android parity plan 2.3: the Energy Plan after `EnergyPlanView`: the band the three routes give
 * (formula, recorded burn, food and scale), today's intake against the day's forecast, what stands behind the route
 * that was tapped, and the weekly target with what it means per day. The shared core computes every figure and writes
 * the sentences (`EnergyPlanWords`).
 */
@Composable
internal fun ForgeEnergyPlanPage(onBack: () -> Unit, onDetail: () -> Unit = {}) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var plan by remember { mutableStateOf<CoreEnergyPlan.Plan?>(null) }
    var revision by remember { mutableIntStateOf(0) }
    var loaded by remember { mutableStateOf(false) }
    // The diet plan's pace while one runs: it sets the pace then, and the rate below is locked (`FoodGoalAuthority`).
    var dietPace by remember { mutableStateOf<Double?>(null) }
    var introducing by remember { mutableStateOf(false) }
    var offered by remember { mutableStateOf(false) }
    // Which route's workings are shown, chosen by tapping its row, as on the iPhone.
    var calculated by remember { mutableStateOf(false) }
    var switching by remember { mutableStateOf<CoreEnergyPlan.Formula?>(null) }
    var enteringMeasured by remember { mutableStateOf(false) }
    var enteringDay by remember { mutableStateOf(false) }
    LaunchedEffect(revision) {
        plan = withContext(Dispatchers.IO) { CoreRead.open(context); CoreEnergyPlan.plan(context, dismissedTrainingWorkouts(context)) }
        dietPace = withContext(Dispatchers.IO) { CoreDietPlan.load(context)?.let { CoreDietPlan.paceKgPerWeek(it, dietPerson(context)) } }
        loaded = true
        // Shown once by itself; after that the page's head opens it.
        if (plan?.available == true && !offered) {
            offered = true
            introducing = !CoreEnergyPlan.introduced(context)
        }
    }
    fun change(block: () -> Unit) { scope.launch { withContext(Dispatchers.IO) { block() }; revision++ } }
    val setRate: (Double) -> Unit = { rate -> change { CoreEnergyPlan.setTargetKgPerWeek(context, rate) } }
    val setActivity: (String) -> Unit = { level -> change { CoreEnergyPlan.setActivity(context, level) } }
    SettingsColumn {
        PageTitle(stringResource(R.string.f_energy_plan), onBack) {
            if (plan?.available == true) IconButton(onClick = { introducing = true }) {
                Icon(Icons.Rounded.HelpOutline, contentDescription = StudioText.t("How this works"), tint = Forge.sceneInk.secondary)
            }
        }
        val p = plan
        if (p == null || !p.available) {
            if (!loaded) ForgePageLoading(3)
            else Text(if (p == null) stringResource(R.string.forge_goals_no_data_yet)
                      else StudioText.t("Add your height and weight to calculate a basal rate."),
                      style = Forge.type.body, color = Forge.sceneInk.secondary)
            return@SettingsColumn
        }
        BandCard(p, calculated) { calculated = it }
        TodayCard(p, ownTarget = dietPace == null, onWrite = { write, done ->
            scope.launch {
                val ok = withContext(Dispatchers.IO) { write() }
                done(ok); if (ok) revision++
            }
        })
        if (calculated) CalculatedCard(p, setActivity, onMeasured = { enteringMeasured = true }) { switching = it }
        else MeasuredCard(p) { enteringDay = true }
        TargetCard(p, dietPace, setRate)
        ForgeTitledCard(title = null, blurb = null) {
            ForgeLinkRow(stringResource(R.string.forge_ed_title), stringResource(R.string.forge_ed_so_far)) { onDetail() }
        }
        if (enteringMeasured) {
            MeasuredBasalDialog(p, onDismiss = { enteringMeasured = false }) { json ->
                enteringMeasured = false
                change {
                    CoreEnergyPlan.setMeasuredBasal(context, json)
                    if (p.currentFormula != "measured") CoreEnergyPlan.switchFormula(context, "measured")
                }
            }
        }
        switching?.let { f ->
            FormulaSwitchDialog(p, f, onDismiss = { switching = null }) {
                switching = null
                change { CoreEnergyPlan.switchFormula(context, f.formula) }
            }
        }
        if (enteringDay) DayEntryDialog(onDismiss = { enteringDay = false }) { enteringDay = false; revision++ }
        if (introducing) {
            EnergyIntroductionSheet(p, dietPace, setActivity, setRate, onDone = {
                CoreEnergyPlan.setIntroduced(context); introducing = false
            }, onDismiss = { introducing = false })
        }
    }
}

/** iOS `FormulaSwitchSheet`: how far the basal rate moves, that every day moves with it, and what the formula rests on. */
@Composable
private fun FormulaSwitchDialog(p: CoreEnergyPlan.Plan, f: CoreEnergyPlan.Formula, onDismiss: () -> Unit, onChange: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(StudioText.t("Change formula")) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                f.switchStep?.let {
                    Text(it, style = Forge.type.headline, color = Forge.colors.text)
                    Text(StudioText.t("Applied to your whole history, past days included, so every day is compared on the same formula."),
                         style = Forge.type.subhead, color = Forge.colors.textSecondary)
                }
                if (f.formula == "katchMcArdle") {
                    Text(StudioText.t("What this rests on"), style = Forge.type.subhead, color = Forge.colors.text)
                    p.words?.let { Text(it.restsOn, style = Forge.type.subhead, color = Forge.colors.textSecondary) }
                    KatchNote()
                }
            }
        },
        confirmButton = { TextButton(onClick = onChange) { Text(StudioText.t("Change")) } },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.forge_energy_rmr_cancel)) } },
    )
}

@Composable
private fun KatchNote() {
    Text(StudioText.t("Katch–McArdle uses the body-fat reading in force on each day. Days before your first reading use Mifflin–St Jeor, so the curve steps where your first reading begins."),
         style = Forge.type.caption, color = Forge.colors.textTertiary)
}

/** iOS `IntakeEntrySheet`: the calories of one day, with the macros when they are known, or a day without food. */
@Composable
private fun DayEntryDialog(onDismiss: () -> Unit, onSaved: () -> Unit) {
    val scope = rememberCoroutineScope()
    var day by remember { mutableStateOf(java.time.LocalDate.now()) }
    var kcal by remember { mutableStateOf("") }
    var protein by remember { mutableStateOf("") }
    var carbs by remember { mutableStateOf("") }
    var fat by remember { mutableStateOf("") }
    var macros by remember { mutableStateOf(false) }
    var picking by remember { mutableStateOf(false) }
    var saving by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    fun number(text: String): Double? = text.trim().replace(',', '.').toDoubleOrNull()
    fun save(value: Double) {
        saving = true; failed = false
        scope.launch {
            val ok = withContext(Dispatchers.IO) { CoreEnergyPlan.recordDay(day.toString(), value, number(protein), number(carbs), number(fat)) }
            saving = false
            if (ok) onSaved() else failed = true
        }
    }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(StudioText.t("Intake")) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                TextButton(onClick = { picking = true }) {
                    Text(day.format(java.time.format.DateTimeFormatter.ofLocalizedDate(java.time.format.FormatStyle.MEDIUM)))
                }
                AmountField(StudioText.t("Calories in"), kcal, "kcal") { kcal = it }
                ForgeLinkRow(StudioText.t("Macronutrients (optional)"), null) { macros = !macros }
                if (macros) {
                    AmountField(StudioText.t("Protein"), protein, "g") { protein = it }
                    AmountField(StudioText.t("Carbohydrates"), carbs, "g") { carbs = it }
                    AmountField(StudioText.t("Fat"), fat, "g") { fat = it }
                }
                TextButton(enabled = !saving, onClick = { save(0.0) }) { Text(StudioText.t("No intake this day")) }
                if (failed) Text(stringResource(R.string.forge_energy_not_saved), style = Forge.type.caption,
                                 color = ForgeTokens.Color.systemRed.resolve())
            }
        },
        confirmButton = {
            TextButton(enabled = !saving && (number(kcal) ?: 0.0) > 0, onClick = { number(kcal)?.let(::save) }) {
                Text(if (saving) StudioText.t("Saving…") else stringResource(R.string.forge_energy_save))
            }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.forge_energy_rmr_cancel)) } },
    )
    if (picking) PastDayPicker(day, onDismiss = { picking = false }) { day = it; picking = false }
}

@Composable
private fun AmountField(label: String, text: String, unit: String, onText: (String) -> Unit) {
    OutlinedTextField(text, { typed -> onText(typed.filter { it.isDigit() || it == ',' || it == '.' }.take(7)) }, singleLine = true,
                      label = { Text(label) }, suffix = { Text(unit) }, modifier = Modifier.fillMaxWidth(),
                      keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal), colors = forgeFieldColors())
}

/** A day up to today. */
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
private fun PastDayPicker(day: java.time.LocalDate, onDismiss: () -> Unit, onDay: (java.time.LocalDate) -> Unit) {
    val today = java.time.LocalDate.now()
    val state = androidx.compose.material3.rememberDatePickerState(
        initialSelectedDateMillis = day.atStartOfDay(java.time.ZoneOffset.UTC).toInstant().toEpochMilli(),
        selectableDates = object : androidx.compose.material3.SelectableDates {
            override fun isSelectableDate(utcTimeMillis: Long) =
                utcTimeMillis <= today.atStartOfDay(java.time.ZoneOffset.UTC).toInstant().toEpochMilli()
        })
    androidx.compose.material3.DatePickerDialog(onDismissRequest = onDismiss, confirmButton = {
        TextButton(onClick = {
            val picked = state.selectedDateMillis
            if (picked == null) onDismiss()
            else onDay(java.time.Instant.ofEpochMilli(picked).atZone(java.time.ZoneOffset.UTC).toLocalDate())
        }) { Text(stringResource(R.string.forge_energy_rmr_save)) }
    }) { androidx.compose.material3.DatePicker(state) }
}

/**
 * iOS `FormulaSwitchSheet.measuredEntry`: a measured resting rate and its day, kept as its ratio to Mifflin–St Jeor
 * (core `energy.measuredBasal`) and applied to the whole history; a value more than 40 % from the equation is asked
 * about once.
 */
@Composable
private fun MeasuredBasalDialog(p: CoreEnergyPlan.Plan, onDismiss: () -> Unit, onSave: (String) -> Unit) {
    val context = LocalContext.current
    var text by remember { mutableStateOf(p.measuredBasalKcal?.roundToInt()?.toString() ?: "") }
    var day by remember { mutableStateOf(p.measuredBasalDay?.let { runCatching { java.time.LocalDate.parse(it) }.getOrNull() } ?: java.time.LocalDate.now()) }
    var pickingDay by remember { mutableStateOf(false) }
    var farRate by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    val kcal = text.trim().replace(',', '.').toDoubleOrNull()
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.forge_energy_rmr_title)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                OutlinedTextField(text, { text = it.filter { c -> c.isDigit() } }, singleLine = true,
                                  label = { Text(stringResource(R.string.forge_energy_rmr_kcal)) },
                                  keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number))
                TextButton(onClick = { pickingDay = true }) {
                    Text(stringResource(R.string.forge_energy_rmr_day, day.format(java.time.format.DateTimeFormatter.ofLocalizedDate(java.time.format.FormatStyle.MEDIUM))))
                }
                Text(stringResource(R.string.forge_energy_rmr_explain), style = Forge.type.caption, color = Forge.colors.textSecondary)
            }
        },
        confirmButton = {
            TextButton(enabled = kcal != null, onClick = {
                val value = kcal ?: return@TextButton
                val measuredOn = day.toString()
                scope.launch {
                    val rate = withContext(Dispatchers.IO) { CoreEnergyPlan.measuredRate(context, value, measuredOn) } ?: return@launch
                    if (rate.second) onSave(rate.first) else farRate = rate.first
                }
            }) { Text(stringResource(R.string.forge_energy_rmr_save)) }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.forge_energy_rmr_cancel)) } },
    )
    if (pickingDay) PastDayPicker(day, onDismiss = { pickingDay = false }) { day = it; pickingDay = false }
    farRate?.let { json ->
        AlertDialog(
            onDismissRequest = { farRate = null },
            title = { Text(stringResource(R.string.forge_energy_rmr_far_title)) },
            text = { Text(stringResource(R.string.forge_energy_rmr_far_text)) },
            confirmButton = { TextButton(onClick = { farRate = null; onSave(json) }) { Text(stringResource(R.string.forge_energy_rmr_use)) } },
            dismissButton = { TextButton(onClick = { farRate = null }) { Text(stringResource(R.string.forge_energy_rmr_check)) } },
        )
    }
}

/** What stands behind a route, in the core's words. */
@Composable
private fun TopicInfo(p: CoreEnergyPlan.Plan, topic: String) {
    p.words?.topics?.get(topic)?.let { (title, text) -> ExplainerInfoButton(title, text) {} }
}

/** A card's title with what stands behind it one tap away. */
@Composable
private fun TitleWithInfo(p: CoreEnergyPlan.Plan, title: String, overline: String?, topic: String?) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            if (overline != null) Text(overline, style = Forge.type.overline, color = Forge.colors.textSecondary)
            Text(title, style = Forge.type.title2, color = Forge.colors.text)
        }
        if (topic != null) TopicInfo(p, topic)
    }
}

@Composable
private fun BandCard(p: CoreEnergyPlan.Plan, calculated: Boolean, onRoute: (Boolean) -> Unit) {
    val amber = Palette.metricAmber
    val cyan = Palette.metricCyan
    val purple = Palette.metricPurple
    val band = p.measuredMeanKcal ?: p.allDaysMeanKcal
    ForgeTitledCard(title = null, blurb = null) {
        TitleWithInfo(p, stringResource(R.string.forge_energy_burn_title), stringResource(R.string.forge_energy_three_routes), "corridor")
        CorridorBar(listOfNotNull(p.formulaTdeeKcal?.let { it to amber }, band?.let { it to cyan }, p.balanceKcal?.let { it to purple }))
        Route(stringResource(R.string.forge_energy_formula), stringResource(R.string.forge_energy_formula_sub), p.formulaTdeeKcal, amber,
              shown = calculated) { onRoute(true) }
        RowDivider()
        Route(stringResource(R.string.forge_energy_band), burnNote(p), band, cyan, shown = !calculated) { onRoute(false) }
        RowDivider()
        val balanceNote = if (p.balanceKcal == null || p.balanceIntakeDays == null || p.balanceWindowDays == null)
            stringResource(R.string.forge_energy_needs_logs)
        else stringResource(R.string.forge_energy_logged_of, p.balanceIntakeDays, p.balanceWindowDays)
        Route(stringResource(R.string.forge_energy_food_scale), balanceNote, p.balanceKcal, purple, shown = !calculated) { onRoute(false) }
        Spacer(Modifier.padding(top = ForgeMetrics.space2))
        Text(p.corridorSpreadKcal?.let { stringResource(R.string.forge_energy_apart, it.roundToInt()) }
                 ?: stringResource(R.string.forge_energy_one_route),
             style = Forge.type.footnote, color = Forge.colors.textSecondary)
    }
}

@Composable
private fun burnNote(p: CoreEnergyPlan.Plan): String = when (p.burnQuality) {
    "measured" -> stringResource(R.string.forge_energy_measured_on, p.measuredDays, p.totalDays)
    "mixed" -> stringResource(R.string.forge_energy_part_measured, p.measuredDays, p.totalDays)
    else -> stringResource(R.string.forge_energy_mostly_modelled, p.measuredDays, p.totalDays)
}

/** iOS `CorridorBar`: the routes as dots on one line, the distance between them filled. The rows below say the numbers. */
@Composable
private fun CorridorBar(entries: List<Pair<Double, Color>>) {
    val line = Forge.colors.divider
    val spread = Forge.colors.textTertiary.copy(alpha = 0.45f)
    val ground = Forge.colors.surface
    Canvas(Modifier.fillMaxWidth().height(35.dp).clearAndSetSemantics { }) {
        val y = 17.5.dp.toPx()
        val stroke = 3.dp.toPx()
        val low = entries.minOfOrNull { it.first }
        val high = entries.maxOfOrNull { it.first }
        drawLine(line, Offset(0f, y), Offset(size.width, y), stroke, StrokeCap.Round)
        if (low == null || high == null || high <= low) return@Canvas
        val pad = maxOf((high - low) * 0.25, 40.0)
        fun x(v: Double) = ((v - low + pad) / (high - low + 2 * pad) * size.width).toFloat()
        drawLine(spread, Offset(x(low), y), Offset(x(high), y), stroke, StrokeCap.Round)
        entries.forEach { (v, c) ->
            drawCircle(ground, 7.5.dp.toPx(), Offset(x(v), y))
            drawCircle(c, 5.5.dp.toPx(), Offset(x(v), y))
        }
    }
}

@Composable
private fun Route(title: String, note: String, kcal: Double?, tint: Color, shown: Boolean, onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onClick).semantics { selected = shown }
            .padding(vertical = ForgeMetrics.space2), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(9.dp).background(if (kcal == null) Forge.colors.textTertiary else tint, CircleShape))
        Column(Modifier.weight(1f).padding(start = ForgeMetrics.space3)) {
            Text(title, style = Forge.type.body, color = Forge.colors.text)
            Text(note, style = Forge.type.caption, color = Forge.colors.textTertiary)
        }
        Text(kcal?.let(::energyKcal) ?: "–", style = Forge.type.headline, color = if (kcal == null) Forge.colors.textTertiary else Forge.colors.text)
        Icon(Icons.Rounded.ChevronRight, null, tint = Forge.colors.textTertiary, modifier = Modifier.size(18.dp))
    }
}

/** iOS `todayBalanceCard`: what was eaten against what today is on course to burn. */
@Composable
private fun TodayCard(p: CoreEnergyPlan.Plan, ownTarget: Boolean, onWrite: (() -> Boolean, (Boolean) -> Unit) -> Unit) {
    var text by remember(p.todayIntakeKcal) { mutableStateOf(p.todayIntakeKcal?.roundToInt()?.toString() ?: "") }
    var saved by remember { mutableStateOf<Boolean?>(null) }
    var saving by remember { mutableStateOf(false) }
    fun write(block: () -> Boolean) { saving = true; saved = null; onWrite(block) { saving = false; saved = it } }
    val w = p.words
    ForgeTitledCard(title = null, blurb = null) {
        TitleWithInfo(p, StudioText.t("Where today lands"), stringResource(R.string.forge_energy_today), null)
        Text(stringResource(R.string.forge_energy_eaten_today), style = Forge.type.subhead, color = Forge.colors.textSecondary,
             modifier = Modifier.padding(top = ForgeMetrics.space2))
        Row(verticalAlignment = Alignment.CenterVertically) {
            OutlinedTextField(value = text, onValueChange = { text = it.filter(Char::isDigit).take(5); saved = null },
                              singleLine = true, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                              suffix = { Text("kcal") }, modifier = Modifier.weight(1f), colors = forgeFieldColors())
            Spacer(Modifier.width(ForgeMetrics.space2))
            TextButton(enabled = !saving && text.isNotEmpty(), onClick = { val kcal = text.toDouble(); write { CoreEnergyPlan.recordIntake(kcal) } }) {
                Text(if (saving) StudioText.t("Saving…") else stringResource(R.string.forge_energy_save))
            }
        }
        val source = w?.nutritionSource
        if (w != null && source != null) Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(source, style = Forge.type.caption, color = Forge.colors.textTertiary, modifier = Modifier.weight(1f))
            if (w.typedToday) TextButton(enabled = !saving, onClick = { write { CoreEnergyPlan.deleteIntake() } }) {
                Text(StudioText.t("Remove manual entry"), style = Forge.type.caption, color = Forge.colors.textSecondary)
            }
        }
        w?.macroMismatch?.let { Text(it, style = Forge.type.caption, color = Forge.colors.textTertiary) }
        saved?.let {
            Text(stringResource(if (it) R.string.forge_energy_saved else R.string.forge_energy_not_saved), style = Forge.type.caption,
                 color = if (it) Forge.colors.textSecondary else ForgeTokens.Color.systemRed.resolve())
        }
        if (p.proteinG != null || p.carbsG != null || p.fatG != null) {
            Row(Modifier.fillMaxWidth().padding(top = ForgeMetrics.space2), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                Macro(StudioText.t("Protein"), p.proteinG, Modifier.weight(1f))
                Macro(StudioText.t("Carbs"), p.carbsG, Modifier.weight(1f))
                Macro(StudioText.t("Fat"), p.fatG, Modifier.weight(1f))
            }
        }
        RowDivider()
        val burn = p.todayProjectedBurnKcal
        val verdict = w?.verdict
        when {
            burn == null -> Text(stringResource(R.string.forge_energy_no_forecast), style = Forge.type.footnote, color = Forge.colors.textSecondary)
            w == null || verdict == null -> {
                Figure(StudioText.t("Projected burn"), energyKcal(burn))
                Text(stringResource(R.string.forge_energy_add_eaten), style = Forge.type.footnote, color = Forge.colors.textSecondary)
            }
            else -> {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text(verdict, style = Forge.type.headline, color = Forge.colors.text)
                        w.maintenance?.let { Text(it, style = Forge.type.caption, color = Forge.colors.textTertiary) }
                    }
                    w.balance?.let { Text(it, style = Forge.type.headline, color = Forge.colors.text) }
                }
                Figure(StudioText.t("Burn, projected"), energyKcal(burn))
                // The diet plan's goal stands on the Food page, so only the page's own rate is named here.
                if (ownTarget) w.target?.let { Figure(StudioText.t("Your target"), it) }
                w.footnote?.let { Text(it, style = Forge.type.caption, color = Forge.colors.textSecondary) }
            }
        }
    }
}

@Composable
private fun Macro(label: String, grams: Double?, modifier: Modifier) {
    val shown = grams?.let { it.roundToInt().toString() + " g" } ?: "–"
    Column(modifier.background(Forge.colors.inset, RoundedCornerShape(ForgeMetrics.innerRadius)).padding(horizontal = 12.dp, vertical = 8.dp)) {
        Text(label, style = Forge.type.caption, color = Forge.colors.textTertiary)
        Text(shown, style = Forge.type.headline, color = Forge.colors.text)
    }
}

@Composable
private fun Figure(label: String, value: String) {
    Row(Modifier.fillMaxWidth().padding(vertical = 3.dp), horizontalArrangement = Arrangement.SpaceBetween) {
        Text(label, style = Forge.type.caption, color = Forge.colors.textSecondary)
        Text(value, style = Forge.type.caption, color = Forge.colors.text)
    }
}

/** iOS `calculatedPage`: the basal rate, how active an ordinary day is, and the formula behind it. */
@Composable
private fun CalculatedCard(p: CoreEnergyPlan.Plan, onLevel: (String) -> Unit, onMeasured: () -> Unit,
                           onFormula: (CoreEnergyPlan.Formula) -> Unit) {
    ForgeTitledCard(title = null, blurb = null) {
        TitleWithInfo(p, StudioText.t("From a published formula"), StudioText.t("Calculated"), "pal")
        val basal = p.formulas.firstOrNull { it.formula == p.currentFormula }?.basalKcal
        if (basal != null) {
            SettingRow(stringResource(R.string.forge_energy_basal), formulaName(p.currentFormula)) {
                Text(kcalPerDay(basal), style = Forge.type.subhead, color = Forge.colors.text)
            }
        } else {
            Text(StudioText.t("Add your height and weight to calculate a basal rate."), style = Forge.type.subhead, color = Forge.colors.textSecondary)
        }
        RowDivider()
        Text(stringResource(R.string.forge_energy_how_active), style = Forge.type.subhead, color = Forge.colors.text,
             modifier = Modifier.padding(top = ForgeMetrics.space2))
        val levels = p.words?.levels.orEmpty()
        levels.forEach { level ->
            Choice(energyActivityName(level.level) + "  " + level.factor, selected = p.activity == level.level, enabled = true) { onLevel(level.level) }
        }
        levels.firstOrNull { it.level == p.activity }?.let {
            Text(StudioText.t("These steps are conventions, not measurements — nobody's day is exactly ×%@. Which is why the figure below is a prediction, not a reading.",
                              it.factor.removePrefix("×")),
                 style = Forge.type.caption, color = Forge.colors.textSecondary)
        }
        RowDivider()
        Formulas(p, onMeasured, onFormula)
    }
}

/** iOS `measuredPage`: what the strap recorded, what food and scale imply, and a day entered by hand. */
@Composable
private fun MeasuredCard(p: CoreEnergyPlan.Plan, onAddDay: () -> Unit) {
    val colors = Forge.colors
    ForgeTitledCard(title = null, blurb = null) {
        TitleWithInfo(p, StudioText.t("What your band recorded"), StudioText.t("Your data"), "quality")
        Text(StudioText.t("Average burn"), style = Forge.type.subhead, color = colors.text, modifier = Modifier.padding(top = ForgeMetrics.space2))
        Text(p.measuredMeanKcal?.let { kcalPerDay(it) } ?: StudioText.t("Not enough measured days"),
             style = Forge.type.title1, color = colors.text)
        Text(burnNote(p), style = Forge.type.caption, color = colors.textSecondary)
        p.words?.composition.orEmpty().forEach { (name, days) -> Figure(name, days.toString()) }
        RowDivider()
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(StudioText.t("Energy balance"), style = Forge.type.subhead, color = colors.text, modifier = Modifier.weight(1f))
            TopicInfo(p, "balance")
        }
        val range = p.words?.balanceRange
        if (p.balanceKcal != null && range != null) {
            Text(kcalPerDay(p.balanceKcal), style = Forge.type.title1, color = colors.text)
            Text(range, style = Forge.type.caption, color = colors.textSecondary)
            Text(StudioText.t("Most people log 10–30 % less than they eat, which drags this figure down and makes the band look like it is overcounting. Worth checking your diary before you blame the band."),
                 style = Forge.type.caption, color = colors.textSecondary)
        } else {
            Text(StudioText.t("Needs about two weeks of food logs and regular weigh-ins. You have %lld so far.", p.intakeDays),
                 style = Forge.type.subhead, color = colors.textSecondary)
        }
        p.thermicEffectKcal?.let {
            RowDivider()
            Figure(StudioText.t("Digesting food"), "≈" + kcalPerDay(it))
            Text(StudioText.t("Digesting food burns energy too, roughly a tenth of the day, more on a high-protein day. It is already part of the burn figures above, so it is shown here and not added again."),
                 style = Forge.type.caption, color = colors.textSecondary)
        }
        ForgeLinkRow(StudioText.t("Add a day by hand"), null, onClick = onAddDay)
    }
}

@Composable
private fun TargetCard(p: CoreEnergyPlan.Plan, dietPace: Double?, onRate: (Double) -> Unit) {
    ForgeTitledCard(title = null, blurb = null) {
        TitleWithInfo(p, StudioText.t("A target"), StudioText.t("Plan"), null)
        if (dietPace != null) {
            // A diet plan sets the pace while it runs; this rate acts again once the plan ends.
            SettingRow(StudioText.t("Aim for")) { Text(energyRateLabel(dietPace), style = Forge.type.subhead, color = Forge.colors.text) }
            Text(stringResource(R.string.forge_energy_pace_from_plan), style = Forge.type.caption, color = Forge.colors.textSecondary)
            return@ForgeTitledCard
        }
        EnergyRateSlider(p.targetKgPerWeek, onRate = onRate)
        val goal = p.goalKgPerWeek
        if (goal != null && p.goalSentence != null) {
            // iOS `WeightGoalRateHint`: the weight goal leads, and taking its rate is the wearer's own tap.
            Column(Modifier.fillMaxWidth().padding(vertical = ForgeMetrics.space2)
                       .background(Forge.colors.inset, RoundedCornerShape(ForgeMetrics.innerRadius)).padding(12.dp)) {
                Text(p.goalSentence, style = Forge.type.footnote, color = Forge.colors.text)
                TextButton(onClick = { onRate(goal) }) { Text(StudioText.t("Use it for the plan"), color = Forge.colors.accent) }
            }
        }
        val delta = p.dailyDeltaKcal
        Text(when {
            p.targetKgPerWeek == 0.0 || delta == null || delta == 0.0 -> stringResource(R.string.forge_energy_eat_burn)
            delta < 0 -> stringResource(R.string.forge_energy_under, abs(delta).roundToInt())
            else -> stringResource(R.string.forge_energy_over, delta.roundToInt())
        }, style = Forge.type.body, color = Forge.colors.text)
        p.words?.let { Text(it.perKilogram, style = Forge.type.caption, color = Forge.colors.textSecondary) }
    }
}

/** The weekly rate as the iPhone sets it: from one kilogram less to half a kilogram more, in steps of 0.05. */
@Composable
internal fun EnergyRateSlider(rate: Double, large: Boolean = false, onRate: (Double) -> Unit) {
    var draft by remember(rate) { mutableStateOf(rate) }
    val label = energyRateLabel(draft)
    if (large) Text(label, style = Forge.type.title1, color = Forge.colors.text)
    else SettingRow(StudioText.t("Aim for")) { Text(label, style = Forge.type.subhead, color = Forge.colors.text) }
    Slider(draft.toFloat().coerceIn(-1f, 0.5f), { draft = (it * 20).roundToInt() / 20.0 }, valueRange = -1f..0.5f, steps = 29,
           onValueChangeFinished = { if (draft != rate) onRate(draft) }, modifier = Modifier.semantics { stateDescription = label },
           colors = SliderDefaults.colors(thumbColor = Forge.colors.accent, activeTrackColor = Forge.colors.accent,
                                          activeTickColor = Color.Transparent, inactiveTickColor = Color.Transparent))
    val ends = Forge.type.caption
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
        Text(StudioText.t("%@/week", "−" + rateText(1.0, 1)), style = ends, color = Forge.colors.textTertiary)
        Text(StudioText.t("%@/week", "+" + rateText(0.5, 1)), style = ends, color = Forge.colors.textTertiary)
    }
}

@Composable
internal fun energyRateLabel(rate: Double): String = when {
    abs(rate) < 0.025 -> stringResource(R.string.forge_energy_hold)
    rate < 0 -> stringResource(R.string.forge_energy_lose, rateText(-rate))
    else -> stringResource(R.string.forge_energy_gain, rateText(rate))
}

@Composable
internal fun energyActivityName(level: String): String = stringResource(when (level) {
    "sedentary" -> R.string.forge_energy_desk
    "moderate" -> R.string.forge_energy_moderate
    "high" -> R.string.forge_energy_high
    "veryHigh" -> R.string.forge_energy_very_high
    else -> R.string.forge_energy_light
})

internal fun energyKcal(value: Double): String =
    java.text.NumberFormat.getIntegerInstance(java.util.Locale.getDefault()).format(value.roundToInt()) + " kcal"

@Composable
private fun formulaName(formula: String): String = when (formula) {
    "revisedHarrisBenedict" -> stringResource(R.string.forge_energy_rhb)
    "katchMcArdle" -> stringResource(R.string.forge_energy_katch)
    "measured" -> stringResource(R.string.forge_energy_rmr)
    else -> "Mifflin–St Jeor"
}

@Composable
private fun Formulas(p: CoreEnergyPlan.Plan, onMeasured: () -> Unit, onFormula: (CoreEnergyPlan.Formula) -> Unit) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(stringResource(R.string.forge_energy_basal_formula), style = Forge.type.subhead, color = Forge.colors.text, modifier = Modifier.weight(1f))
        TopicInfo(p, "formula")
    }
    p.formulas.forEachIndexed { i, f ->
        val figure = f.basalKcal?.let { it.roundToInt().toString() }
        if (f.formula == "measured") {
            val shown = p.measuredBasalDay?.let { d ->
                runCatching { java.time.LocalDate.parse(d).format(java.time.format.DateTimeFormatter.ofLocalizedDate(java.time.format.FormatStyle.MEDIUM)) }.getOrDefault(d)
            }
            val detail = when {
                shown == null -> stringResource(R.string.forge_energy_rmr_none)
                p.measuredBasalOld -> stringResource(R.string.forge_energy_rmr_old, shown)
                else -> stringResource(R.string.forge_energy_rmr_on, shown)
            }
            // Entered again while in use, so the row stays tappable when chosen.
            Choice(formulaName(f.formula), detail, figure, selected = p.currentFormula == f.formula, enabled = true, alwaysTappable = true) { onMeasured() }
        } else {
            val detail = if (!f.available) stringResource(R.string.forge_energy_needs_bodyfat) else f.note
            Choice(formulaName(f.formula), detail, figure, selected = p.currentFormula == f.formula, enabled = f.available,
                   recommended = f.recommended) { onFormula(f) }
        }
        if (i < p.formulas.lastIndex) RowDivider()
    }
    p.words?.let { Text(it.formulaHistory, style = Forge.type.caption, color = Forge.colors.textTertiary) }
    if (p.currentFormula == "katchMcArdle") KatchNote()
}

@Composable
private fun Choice(title: String, detail: String? = null, figure: String? = null, selected: Boolean, enabled: Boolean,
                   alwaysTappable: Boolean = false, recommended: Boolean = false, onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth().clickable(enabled = enabled && (alwaysTappable || !selected), role = Role.RadioButton, onClick = onClick)
            .padding(vertical = ForgeMetrics.space2), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(title, style = Forge.type.body, color = if (enabled) Forge.colors.text else Forge.colors.textTertiary)
            detail?.let { Text(it, style = Forge.type.caption, color = if (recommended) Forge.colors.accent else Forge.colors.textTertiary) }
        }
        figure?.let { Text(it, style = Forge.type.subhead, color = Forge.colors.textSecondary, modifier = Modifier.padding(horizontal = ForgeMetrics.space2)) }
        if (selected) Icon(Icons.Rounded.CheckCircle, contentDescription = null, tint = Forge.colors.accent)
    }
}

/** A weekly rate (stored kg) in the wearer's own unit. */
@Composable
private fun rateText(kg: Double, digits: Int = 2): String {
    val units = com.noop.ui.UnitPrefs.system(LocalContext.current)
    val value = java.text.NumberFormat.getNumberInstance(java.util.Locale.getDefault()).apply { minimumFractionDigits = digits; maximumFractionDigits = digits }
        .format(com.noop.ui.UnitFormatter.mass(kg, units))
    return "$value ${com.noop.ui.UnitFormatter.massUnit(units)}"
}

/** One formatter for every daily figure of this page (iPhone: `kcalPerDay`), so 2,340 and 2221 cannot stand side by side. */
@Composable
private fun kcalPerDay(value: Double): String =
    stringResource(R.string.forge_energy_kcal_day, java.text.NumberFormat.getIntegerInstance().format(value.roundToInt()))
