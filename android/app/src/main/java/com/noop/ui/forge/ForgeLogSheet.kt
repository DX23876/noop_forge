package com.noop.ui.forge

import android.text.format.DateFormat
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.DirectionsRun
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.automirrored.rounded.MenuBook
import androidx.compose.material.icons.rounded.Air
import androidx.compose.material.icons.rounded.Bedtime
import androidx.compose.material.icons.rounded.ChatBubble
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.Event
import androidx.compose.material.icons.rounded.Healing
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.KeyboardArrowUp
import androidx.compose.material.icons.rounded.Layers
import androidx.compose.material.icons.rounded.Mic
import androidx.compose.material.icons.rounded.MonitorHeart
import androidx.compose.material.icons.rounded.MonitorWeight
import androidx.compose.material.icons.rounded.PhotoCamera
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.Restaurant
import androidx.compose.material.icons.rounded.Science
import androidx.compose.material.icons.rounded.Timer
import androidx.compose.material.icons.rounded.WaterDrop
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.noop.R
import com.noop.core.CoreJournal
import com.noop.core.CoreQuickLog
import com.noop.core.CoreWeight
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import com.noop.ui.UnitFormatter
import com.noop.ui.UnitPrefs
import com.noop.ui.legibleOnWash
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlin.math.roundToInt

/**
 * What the plus sheet can open. [ForgeLogHost] maps each to a screen that already exists, so the sheet only gathers the
 * entry points. The coach's Photo shows only while its provider reads images, as on iOS. [id] is the shared entry
 * (`PlusMenu.Entry`); the coach's three have none.
 */
internal enum class ForgeLogChoice(val id: String? = null, val icon: ImageVector? = null, val hue: MenuHue = MenuHue.gray) {
    CoachWrite, CoachSpeak, CoachPhoto,
    StartWorkout("startWorkout", Icons.AutoMirrored.Rounded.DirectionsRun, MenuTopic.training.hue),
    Food("food", Icons.Rounded.Restaurant, MenuTopic.food.hue),
    Drink("drink", Icons.Rounded.WaterDrop, MenuTopic.water.hue),
    Journal("journal", Icons.AutoMirrored.Rounded.MenuBook, MenuTopic.journal.hue),
    AddWorkout("addWorkout", Icons.Rounded.Event, MenuHue.yellow),
    Sleep("sleep", Icons.Rounded.Bedtime, MenuTopic.sleep.hue),
    /** The fasting timer: the sheet starts or ends the fast itself. */
    Fasting("fasting", Icons.Rounded.Timer, MenuHue.mint),
    Status("status", Icons.Rounded.Healing, MenuTopic.neutral.hue),
    // Purple and indigo belong to the journal and the sleep, so the lab values take pink, as on iOS.
    HealthRecords("healthRecords", Icons.Rounded.Science, MenuHue.pink),
    Breathe("breathe", Icons.Rounded.Air, MenuHue.cyan),
    LiveHeartRate("liveHeartRate", Icons.Rounded.MonitorHeart, MenuTopic.heart.hue),
    /** The medicine list, from a typed line that named a medicine; no entry of the sheet itself. */
    Medication;

    companion object {
        fun of(id: String?): ForgeLogChoice? = id?.let { i -> entries.firstOrNull { it.id == i } }

        /** The names the sheet remembered before 2026-12-26, as today's entries. */
        fun known(id: String?): String? =
            mapOf("workout" to "addWorkout", "bloodPressure" to "healthRecords", "records" to "healthRecords", "liveHR" to "liveHeartRate")[id] ?: id
    }
}

private const val LAST_ITEM = "forge.logSheet.lastItem"

/**
 * The plus (usability round, 2026-12-26), as iOS's `ForgeLogSheet`: what is due first, then what most people log every day,
 * large and always in the same places, the weight as a number that is typed right here, and everything else under "More".
 * The order, the names and what is due come from the core (`journal.plusSheet`).
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun ForgeLogSheet(viewModel: AppViewModel, coachOn: Boolean, coachPhotos: Boolean, onDismiss: () -> Unit,
                           onPick: (ForgeLogChoice) -> Unit) {
    val context = LocalContext.current
    val app = context.applicationContext
    val scope = rememberCoroutineScope()
    // Plus tapped to the sheet's first frame (`NoopTrace`, W2-7).
    LaunchedEffect(Unit) {
        com.noop.NoopTrace.nextFrame()
        com.noop.NoopTrace.plusSheetShown()
    }
    val prefs = remember { com.noop.ui.NoopPrefs.of(context) }
    // The entry picked last, offered again when it stands under "More" (iOS `forge.logSheet.lastItem`, same key).
    val lastId = remember { ForgeLogChoice.known(prefs.getString(LAST_ITEM, null)) }
    var content by remember { mutableStateOf<CoreQuickLog.PlusSheet?>(null) }
    var revision by remember { mutableIntStateOf(0) }
    var showsMore by remember { mutableStateOf(false) }
    // What a tap in the sheet itself did, said where the tapped entry stands: above, or under "More".
    var fastNote by remember { mutableStateOf<String?>(null) }
    var fastNoteOnTop by remember { mutableStateOf(false) }
    // True while a weigh-in of today, saved here, stands: the line that asked for it goes in the same moment.
    var weighedIn by remember { mutableStateOf(false) }
    LaunchedEffect(revision) {
        val running = viewModel.activeWorkout.value != null
        withContext(Dispatchers.IO) { com.noop.core.CoreRead.open(app); CoreQuickLog.plusSheet(app, running) }?.let { content = it }
    }
    val pick: (ForgeLogChoice) -> Unit = { choice ->
        if (choice == ForgeLogChoice.Fasting) scope.launch {
            // Starting or ending a fast is no entry to log again, and it needs no page: the sheet does it and says so.
            fastNoteOnTop = content?.more.orEmpty().none { it.first == ForgeLogChoice.Fasting.id }
            val ending = withContext(Dispatchers.IO) {
                (com.noop.core.CoreFasting.state(app)?.running != null).also { toggleFast(app) }
            }
            fastNote = StudioText.t(if (ending) "Fast ended" else "Fast started. Nutrition shows the clock.")
            revision += 1
        } else {
            choice.id?.let { prefs.edit().putString(LAST_ITEM, it).apply() }
            onPick(choice)
        }
    }
    val waterOn = remember { com.noop.ui.NoopPrefs.hydrationTracking(context) }
    ModalBottomSheet(onDismissRequest = onDismiss, containerColor = Forge.colors.canvas,
                     sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        Column(Modifier.fillMaxWidth().forgeSheetGlow().verticalScroll(rememberScrollState()).imePadding().navigationBarsPadding()
                   .padding(horizontal = ForgeMetrics.gutter).padding(bottom = ForgeMetrics.space4).heightIn(min = 360.dp),
               verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            val sheet = content
            val block: @Composable (String) -> Unit = { name ->
                when (name) {
                    "frequent" -> Tiles(sheet?.frequent.orEmpty(), pick)
                    "weight" -> WeightRow(sheet?.lastKg) { weighedIn = it }
                    "water" -> if (waterOn) WaterCounter(viewModel)
                    "quickLog" -> ForgeQuickLogCard()
                }
            }
            ForgeQuickLineField(viewModel, coachOn, onPick)
            if (fastNoteOnTop) fastNote?.let { NoteLine(it) }
            sheet?.due?.forEach { (name, line) ->
                // A line above each due part says why it stands first; the parts keep their full look below.
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    if (name != "workout" && !(name == "weight" && weighedIn)) Text(line, style = Forge.type.footnote, color = Forge.colors.textSecondary)
                    when (name) {
                        "workout" -> WideRow(ForgeLogChoice.StartWorkout, null, line, trailing = Icons.AutoMirrored.Rounded.KeyboardArrowRight, pick)
                        "fast" -> WideRow(ForgeLogChoice.Fasting, null, sheet.title("fasting"), trailing = Icons.AutoMirrored.Rounded.KeyboardArrowRight, pick)
                        "journal" -> WideRow(ForgeLogChoice.Journal, null, sheet.title("journal"), trailing = Icons.AutoMirrored.Rounded.KeyboardArrowRight, pick)
                        else -> block(name)
                    }
                }
            }
            DueDoses()
            sheet?.blocks?.forEach { block(it) }
            if (coachOn) CoachRow(coachPhotos, onPick)
            JournalSets()
            val again = sheet?.more?.firstOrNull { it.first == lastId }
            if (again != null && !showsMore) ForgeLogChoice.of(again.first)?.let {
                WideRow(it, stringResource(R.string.forge_log_again), again.second, trailing = Icons.Rounded.Refresh, pick)
            }
            if (sheet != null) More(showsMore, onToggle = { showsMore = !showsMore }) {
                Tiles(sheet.more, pick)
            }
            if (!fastNoteOnTop) fastNote?.let { NoteLine(it) }
        }
    }
}

private fun CoreQuickLog.PlusSheet.title(id: String): String =
    (frequent + more).firstOrNull { it.first == id }?.second.orEmpty()

/** Two in a row, so the words keep their room at large text sizes. */
@Composable
private fun Tiles(entries: List<Pair<String, String>>, onPick: (ForgeLogChoice) -> Unit) {
    val shown = entries.mapNotNull { (id, title) -> ForgeLogChoice.of(id)?.let { it to title } }
    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        shown.chunked(2).forEach { row ->
            Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                row.forEach { (choice, title) ->
                    Row(Modifier.weight(1f).fillMaxHeight().heightIn(min = 56.dp)
                            .background(forgeCardSurface(), RoundedCornerShape(ForgeMetrics.groupedRadius))
                            .clickable(role = Role.Button) { onPick(choice) }
                            .padding(horizontal = ForgeMetrics.space3, vertical = ForgeMetrics.space2),
                        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        Mark(choice)
                        Text(title, style = Forge.type.subhead.copy(fontWeight = FontWeight.Medium), color = Forge.colors.text)
                    }
                }
                if (row.size == 1) Spacer(Modifier.weight(1f))
            }
        }
    }
}

@Composable
private fun Mark(choice: ForgeLogChoice) {
    choice.icon?.let { Icon(it, contentDescription = null, tint = choice.hue.symbol(), modifier = Modifier.size(24.dp)) }
}

/** An entry at the whole width: a due one, or the one logged last when it stands under "More". */
@Composable
private fun WideRow(choice: ForgeLogChoice, over: String?, title: String, trailing: ImageVector, onPick: (ForgeLogChoice) -> Unit) {
    val colors = Forge.colors
    ForgeCard(Modifier.fillMaxWidth().clickable(role = Role.Button) { onPick(choice) }, contentPadding = ForgeMetrics.space3) {
        Row(Modifier.heightIn(min = 40.dp), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3), verticalAlignment = Alignment.CenterVertically) {
            Mark(choice)
            Column(Modifier.weight(1f)) {
                over?.let { Text(it, style = Forge.type.footnote, color = colors.textSecondary) }
                Text(title, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = colors.text)
            }
            Icon(trailing, contentDescription = null, tint = colors.textTertiary, modifier = Modifier.size(20.dp))
        }
    }
}

@Composable
private fun More(open: Boolean, onToggle: () -> Unit, content: @Composable () -> Unit) {
    val state = StudioText.t(if (open) "Expanded" else "Collapsed")
    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        Row(Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onToggle).semantics { stateDescription = state }.heightIn(min = 48.dp),
            verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.nav_more), style = Forge.type.subhead.copy(fontWeight = FontWeight.Medium), color = Forge.colors.text,
                 modifier = Modifier.weight(1f))
            Icon(if (open) Icons.Rounded.KeyboardArrowUp else Icons.Rounded.KeyboardArrowDown, contentDescription = null,
                 tint = Forge.colors.textSecondary, modifier = Modifier.size(22.dp))
        }
        if (open) content()
    }
}

@Composable
private fun NoteLine(text: String) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Icon(Icons.Rounded.CheckCircle, contentDescription = null, tint = ForgeTokens.StrandPalette.statusPositive.resolve(), modifier = Modifier.size(16.dp))
        Text(text, style = Forge.type.footnote, color = Forge.colors.text)
    }
}

/**
 * The weight as a number in the wearer's own unit, typed in the plus sheet itself (owner, 2026-12-26: at most two taps), as
 * iOS's `ForgeLogWeightRow`. It starts from the last weigh-in and from today; the day is one tap away. A note or a water mark
 * opens the weight page's own form. What was saved is said at once and can be taken back right there.
 */
@Composable
private fun WeightRow(lastKg: Double?, onWeighedIn: (Boolean) -> Unit) {
    val context = LocalContext.current
    val app = context.applicationContext
    val colors = Forge.colors
    val scope = rememberCoroutineScope()
    val focus = LocalFocusManager.current
    val fmt = rememberWeightFormat(UnitPrefs.system(context))
    var text by remember { mutableStateOf(TextFieldValue()) }
    // The saved weigh-in: its id for the undo and what it says.
    var saved by remember { mutableStateOf<Pair<String, String>?>(null) }
    // Another day than today; the time of day stays now's.
    var day by remember { mutableStateOf<LocalDate?>(null) }
    val today = LocalDate.now()
    val at = { day?.atTime(LocalTime.now())?.atZone(ZoneId.systemDefault())?.toInstant()?.coerceAtMost(Instant.now()) ?: Instant.now() }
    var failed by remember { mutableStateOf(false) }
    var saving by remember { mutableStateOf(false) }
    var editing by remember { mutableStateOf<WeighInDraft?>(null) }
    val source = remember { MutableInteractionSource() }
    val focused by source.collectIsFocusedAsState()
    // The last weigh-in stands in the field until the wearer types; a value they are typing is never replaced.
    LaunchedEffect(lastKg) { if (!focused && saved == null && lastKg != null) text = TextFieldValue(fmt.number(lastKg)) }
    // The old number is selected as the field opens, so typing replaces it.
    LaunchedEffect(focused) { if (focused) { saved = null; text = text.copy(selection = TextRange(0, text.text.length)) } }
    // The core's plausibility bounds, as the weight page's own form has them.
    val kg = weightForStore(text.text, fmt.units)?.takeIf { it in 25.0..400.0 }
    fun store(value: Double, at: Instant, note: String?, mark: String?) {
        saving = true
        scope.launch {
            val id = withContext(Dispatchers.IO) {
                CoreWeight.logWeighIn(app, value, at, note, mark).also { if (it != null) com.noop.notif.BodyMeasurementReminder.refresh(app) }
            }
            saving = false
            failed = id == null
            if (id != null) {
                saved = id to fmt.mass(value)
                text = TextFieldValue(fmt.number(value))
                onWeighedIn(at.atZone(ZoneId.systemDefault()).toLocalDate() == LocalDate.now())
            }
        }
    }
    fun save() { if (kg != null && !saving) { focus.clearFocus(); store(kg, at(), null, null) } }
    // Takes the weigh-in back: the row, the line that asked for it and the old number are there again.
    fun undo(id: String) {
        if (saving) return
        saving = true
        scope.launch {
            val ok = withContext(Dispatchers.IO) { CoreWeight.deleteWeight(app, id).also { if (it) com.noop.notif.BodyMeasurementReminder.refresh(app) } }
            saving = false
            failed = !ok
            if (ok) { saved = null; onWeighedIn(false); lastKg?.let { text = TextFieldValue(fmt.number(it)) } }
        }
    }
    val dayName = day?.format(DateTimeFormatter.ofPattern(DateFormat.getBestDateTimePattern(Locale.getDefault(), "EEEMMMd"), Locale.getDefault()))
        ?: StudioText.t("Today")
    val name = stringResource(R.string.forge_log_weight)
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = ForgeMetrics.space3) {
        Column {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Icon(Icons.Rounded.MonitorWeight, contentDescription = null, tint = MenuTopic.body.hue.symbol(), modifier = Modifier.size(24.dp))
                Text(name, style = Forge.type.subhead.copy(fontWeight = FontWeight.Medium), color = colors.text, modifier = Modifier.weight(1f))
                BasicTextField(
                    text, onValueChange = { v -> if (v.text.length <= 6 && v.text.all { it.isDigit() || it == '.' || it == ',' }) text = v },
                    singleLine = true, interactionSource = source, cursorBrush = SolidColor(colors.accent),
                    textStyle = Forge.type.bodyNumber.copy(color = colors.text, textAlign = TextAlign.End),
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal, imeAction = ImeAction.Done),
                    keyboardActions = KeyboardActions(onDone = { save() }),
                    modifier = Modifier.semantics { contentDescription = name },
                    decorationBox = { field ->
                        Row(Modifier.background(colors.inset, RoundedCornerShape(ForgeMetrics.tileRadius)).heightIn(min = 48.dp).padding(horizontal = ForgeMetrics.space3),
                            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                            Box(Modifier.width(IntrinsicSize.Min).widthIn(min = 44.dp), contentAlignment = Alignment.CenterEnd) { field() }
                            Text(fmt.unit, style = Forge.type.footnote, color = colors.textSecondary)
                        }
                    })
                Box(Modifier.heightIn(min = 48.dp).widthIn(min = 48.dp).clickable(enabled = kg != null && !saving, role = Role.Button) { save() },
                    contentAlignment = Alignment.Center) {
                    Text(stringResource(R.string.forge_lay_save), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold),
                         color = if (kg == null) colors.textTertiary else colors.accent)
                }
            }
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                val warning = ForgeTokens.StrandPalette.statusWarningForeground.resolve()
                Box(Modifier.weight(1f)) {
                    val done = saved
                    if (failed) Text(StudioText.t("Not saved. Try again."), style = Forge.type.footnote, color = warning)
                    else if (text.text.isNotEmpty() && kg == null) Text(
                        stringResource(R.string.wt_weight_invalid, UnitFormatter.massText(25.0, fmt.units, 0), UnitFormatter.massText(400.0, fmt.units, 0)),
                        style = Forge.type.footnote, color = warning)
                    else if (done != null) NoteLine(StudioText.t("Logged: %@", done.second))
                }
                val done = saved
                if (done != null) QuietLink(StudioText.t("Undo")) { undo(done.first) }
                else {
                    QuietLink(dayName, label = StudioText.t("Day: %@", dayName), hint = StudioText.t("Changes the day of the weigh-in")) {
                        val shown = day ?: today
                        android.app.DatePickerDialog(context, { _, y, m, d -> day = LocalDate.of(y, m + 1, d).takeIf { it != LocalDate.now() } },
                                                     shown.year, shown.monthValue - 1, shown.dayOfMonth)
                            .apply { datePicker.maxDate = System.currentTimeMillis() }.show()
                    }
                    QuietLink(StudioText.t("Add a note")) { editing = WeighInDraft(null, kg ?: lastKg, at(), null) }
                }
            }
        }
    }
    editing?.let { draft ->
        // Over the sheet, in a window of its own: a page of the shell would lie under it.
        androidx.compose.ui.window.Dialog(onDismissRequest = { editing = null },
            properties = androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth = false)) {
            ForgeSceneBackdrop(ForgeBackdrop.Canvas) {
                WeighInEditor(draft, fmt, onCancel = { editing = null },
                              onSave = { value, at, note, mark -> editing = null; store(value, at, note, mark) }, onDelete = null)
            }
        }
    }
}

@Composable
private fun QuietLink(text: String, label: String? = null, hint: String? = null, onClick: () -> Unit) {
    // A quiet capsule in a 48 dp target: as bare small words these did not read as buttons (iOS `pill`).
    Box(Modifier.heightIn(min = 48.dp).clickable(role = Role.Button, onClickLabel = hint, onClick = onClick)
            .then(if (label == null) Modifier else Modifier.semantics { contentDescription = label }),
        contentAlignment = Alignment.Center) {
        Text(text, style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.accent,
             modifier = Modifier.background(Forge.colors.inset, RoundedCornerShape(50)).padding(horizontal = ForgeMetrics.space3, vertical = 7.dp))
    }
}

/** Water counted in place: the day's total and two taps that add a cup or a bottle, the amounts the water page logs. */
@Composable
private fun WaterCounter(viewModel: AppViewModel) {
    val colors = Forge.colors
    val cyan = ForgeTokens.Color.systemCyan.resolve()
    val scope = rememberCoroutineScope()
    val repo = viewModel.repo
    val context = LocalContext.current
    val units = remember { UnitPrefs.system(context) }
    val quick = remember { com.noop.core.CoreWater.quick(units) }
    val today by viewModel.today.collectAsStateWithLifecycle()
    val goalMl = com.noop.analytics.HydrationGoal.dailyGoalMl(remember { com.noop.ui.ProfileStore.from(context).sex }, today?.strain)
    var totalMl by remember { mutableStateOf<Double?>(null) }
    suspend fun read() { totalMl = runCatching { com.noop.analytics.HydrationStore.total(repo) }.getOrNull() }
    LaunchedEffect(Unit) { read() }
    fun add(ml: Int) { scope.launch { runCatching { com.noop.analytics.HydrationStore.log(context, repo, ml) }; read() } }
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = ForgeMetrics.space3) {
        Row(Modifier.heightIn(min = 52.dp), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3), verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.WaterDrop, contentDescription = null, tint = cyan, modifier = Modifier.size(24.dp))
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(stringResource(R.string.forge_log_water_today), style = Forge.type.caption, color = colors.textSecondary)
                // As the water tile writes it: the goal's figure only once the goal is reached.
                Text(remember(totalMl, goalMl) { com.noop.core.CoreWater.total(totalMl ?: 0.0, units, goalMl.toDouble()).text },
                     style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = colors.text)
            }
            WaterButton(R.string.forge_log_plus_cup, cyan) { add(quick.cupMl) }
            WaterButton(R.string.forge_log_plus_bottle, cyan) { add(quick.bottleMl) }
        }
    }
}

@Composable
private fun WaterButton(title: Int, tint: Color, onClick: () -> Unit) {
    Box(Modifier.heightIn(min = 44.dp).background(tint.copy(alpha = 0.14f), CircleShape)
            .clickable(role = Role.Button, onClick = onClick).padding(horizontal = ForgeMetrics.space3), contentAlignment = Alignment.Center) {
        Text(stringResource(title), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = tint.legibleOnWash(0.14f))
    }
}

/** Logging through the coach, one quiet row (iOS `coachRow`). */
@Composable
private fun CoachRow(photos: Boolean, onPick: (ForgeLogChoice) -> Unit) {
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        CoachButton(R.string.forge_log_write, Icons.Rounded.ChatBubble, Modifier.weight(1f)) { onPick(ForgeLogChoice.CoachWrite) }
        CoachButton(R.string.forge_log_speak, Icons.Rounded.Mic, Modifier.weight(1f)) { onPick(ForgeLogChoice.CoachSpeak) }
        if (photos) CoachButton(R.string.forge_log_photo, Icons.Rounded.PhotoCamera, Modifier.weight(1f)) { onPick(ForgeLogChoice.CoachPhoto) }
    }
}

@Composable
private fun CoachButton(title: Int, icon: ImageVector, modifier: Modifier, onClick: () -> Unit) {
    val colors = Forge.colors
    Row(modifier.heightIn(min = 48.dp).background(colors.inset, CircleShape)
            .clickable(role = Role.Button, onClickLabel = stringResource(R.string.forge_log_with_coach), onClick = onClick)
            .padding(horizontal = ForgeMetrics.space2),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally)) {
        Icon(icon, contentDescription = null, tint = colors.accent, modifier = Modifier.size(18.dp))
        Text(stringResource(title), style = Forge.type.subhead.copy(fontWeight = FontWeight.Medium), color = colors.text)
    }
}

/** The journal's one-tap sets ("Morning": creatine, magnesium): one tap enters all of them for today, now. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun JournalSets() {
    val app = LocalContext.current.applicationContext
    val scope = rememberCoroutineScope()
    val colors = Forge.colors
    var stacks by remember { mutableStateOf(emptyList<CoreJournal.Stack>()) }
    var applied by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(Unit) {
        stacks = withContext(Dispatchers.IO) { runCatching { CoreJournal.stacks(app) }.getOrDefault(emptyList()) }
    }
    if (stacks.isEmpty()) return
    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        Text(stringResource(R.string.jb_your_sets), style = Forge.type.footnote, color = colors.textSecondary)
        FlowRow(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2),
                verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            stacks.forEach { stack ->
                val done = applied == stack.id
                Row(Modifier.heightIn(min = 44.dp).background(colors.inset, CircleShape)
                        .clickable(enabled = !done, role = Role.Button) {
                            scope.launch {
                                val day = com.noop.ui.journalToday()
                                val ok = withContext(Dispatchers.IO) {
                                    CoreJournal.applyStack(app, stack.id, day, com.noop.ui.JournalBookState.minuteNow())
                                }
                                if (ok) { com.noop.notif.JournalReminder.noteLogged(app, day); applied = stack.id }
                            }
                        }.padding(horizontal = 14.dp),
                    horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2), verticalAlignment = Alignment.CenterVertically) {
                    Icon(if (done) Icons.Rounded.CheckCircle else Icons.Rounded.Layers, contentDescription = null,
                         tint = colors.accent, modifier = Modifier.size(18.dp))
                    Text(stack.name, style = Forge.type.subhead.copy(fontWeight = FontWeight.Medium), color = colors.text)
                }
            }
        }
    }
}

/** A picked photo as base64 PNG with its long side at most 1024 px, as iOS scales it before the coach reads it. */
internal fun coachPhotoPng(context: android.content.Context, uri: android.net.Uri): String? = runCatching {
    val source = context.contentResolver.openInputStream(uri)?.use { android.graphics.BitmapFactory.decodeStream(it) } ?: return null
    val scale = kotlin.math.min(1.0, 1_024.0 / kotlin.math.max(source.width, source.height).coerceAtLeast(1))
    val bitmap = android.graphics.Bitmap.createScaledBitmap(source, (source.width * scale).toInt().coerceAtLeast(1),
                                                            (source.height * scale).toInt().coerceAtLeast(1), true)
    val out = java.io.ByteArrayOutputStream()
    bitmap.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, out)
    android.util.Base64.encodeToString(out.toByteArray(), android.util.Base64.NO_WRAP)
}.getOrNull()
