package com.noop.ui.forge

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.BeachAccess
import androidx.compose.material.icons.rounded.Bedtime
import androidx.compose.material.icons.rounded.Bolt
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.Healing
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.CoreRead
import com.noop.core.CoreTodayStatus
import com.noop.ui.ProfileStore
import com.noop.ui.legibleOnWash
import com.noop.ui.solidButtonColors
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private data class ActivityChoice(val raw: String, val title: Int, val subtitle: Int, val icon: ImageVector,
                                  val color: ForgeColor)

/** `ActivityStatus.State` with its words, symbol and `ActivityStatusColors` colour. */
private val ACTIVITY_CHOICES = listOf(
    ActivityChoice("active", R.string.forge_as_active, R.string.forge_as_active_sub, Icons.Rounded.Bolt, ForgeTokens.Color.systemGreen),
    ActivityChoice("sick", R.string.forge_as_sick, R.string.forge_as_sick_sub, Icons.Rounded.Bedtime, ForgeTokens.Color.systemRed),
    ActivityChoice("injured", R.string.forge_as_injured, R.string.forge_as_injured_sub, Icons.Rounded.Healing, ForgeTokens.Color.systemOrange),
    ActivityChoice("onBreak", R.string.forge_as_break, R.string.forge_as_break_sub, Icons.Rounded.BeachAccess, ForgeTokens.Color.systemYellow),
)

/**
 * Bumped whenever the status is written, so every surface showing it redraws. iOS gets this from observing
 * the stored key; here one counter does the same job, and keeps the line and the sheet from each holding
 * their own idea of the status.
 */
internal object ActivityStatusRevision {
    val flow = kotlinx.coroutines.flow.MutableStateFlow(0)
    fun bump() { flow.value += 1 }
}

/**
 * The wearer's status under Today's title (owner 2026-11-28), the twin of iOS `ForgeStatusChip`: always there so it can
 * be found, a quiet "Active" or the status in its colour with how long it holds. A tap opens the status sheet.
 */
@Composable
internal fun ForgeStatusChip(symbolOnly: Boolean = false) {
    val context = LocalContext.current
    val revision by ActivityStatusRevision.flow.collectAsState()
    var status by remember { mutableStateOf<CoreTodayStatus.Activity?>(null) }
    var editing by remember { mutableStateOf(false) }
    LaunchedEffect(revision) {
        status = withContext(Dispatchers.IO) { CoreRead.open(context); CoreTodayStatus.activity() }
    }
    val s = status
    val choice = ACTIVITY_CHOICES.firstOrNull { it.raw == s?.state } ?: ACTIVITY_CHOICES.first()
    val active = s == null || s.isActive
    val text = if (active) stringResource(choice.title) else stringResource(choice.title) + " · " + holdsUntilText(s!!)
    Row(Modifier.background(if (active) Forge.colors.inset else choice.color.resolve(), RoundedCornerShape(11.dp))
            .clickable(onClickLabel = com.noop.core.StudioText.t("Change your status"), role = Role.Button) { editing = true }
            .padding(horizontal = 8.dp, vertical = 3.dp),
        verticalAlignment = Alignment.CenterVertically) {
        // Without its words beside the date the symbol says them to a screen reader.
        Icon(choice.icon, if (symbolOnly) text else null, tint = if (active) Forge.colors.textSecondary else Color.White, modifier = Modifier.size(12.dp))
        if (!symbolOnly) Spacer(Modifier.width(4.dp))
        if (!symbolOnly) Text(text, style = Forge.type.caption, color = if (active) Forge.colors.textSecondary else Color.White, maxLines = 1)
    }
    if (editing) {
        ActivityStatusSheet(s?.state ?: "active", onDismiss = { editing = false; ActivityStatusRevision.bump() }) { ActivityStatusRevision.bump() }
    }
}

/**
 * The Log sheet's "Status" entry: the same sheet, opened from anywhere.
 */
@Composable
internal fun ForgeActivityStatusSheetHost(onDismiss: () -> Unit) {
    val context = LocalContext.current
    var current by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(Unit) {
        current = withContext(Dispatchers.IO) { CoreRead.open(context); CoreTodayStatus.activity()?.state } ?: "active"
    }
    val state = current ?: return
    ActivityStatusSheet(state, onDismiss = onDismiss) { ActivityStatusRevision.bump() }
}

/**
 * How long the status holds, in the reader's words. A status set for "today" stores the START of tomorrow,
 * which printed as a date would name a day the wearer never chose.
 */
@Composable
private fun holdsUntilText(status: CoreTodayStatus.Activity): String {
    val until = status.validUntil ?: return stringResource(R.string.forge_as_holds_until_changed)
    val endOfToday = java.util.Calendar.getInstance().apply {
        add(java.util.Calendar.DAY_OF_YEAR, 1)
        set(java.util.Calendar.HOUR_OF_DAY, 0); set(java.util.Calendar.MINUTE, 0)
        set(java.util.Calendar.SECOND, 0); set(java.util.Calendar.MILLISECOND, 0)
    }.timeInMillis / 1000
    if (until <= endOfToday) return stringResource(R.string.forge_as_holds_today)
    val date = java.text.DateFormat.getDateInstance(java.text.DateFormat.MEDIUM)
        .format(java.util.Date(until * 1000))
    return stringResource(R.string.forge_as_holds_until, date)
}

/** The sheet's durations (`SharedActivityStatusSheet.DurationChoice`); the date of one's own stands after them. */
private val DURATIONS = listOf("untilChanged" to R.string.forge_as_until_changed, "today" to R.string.forge_as_today,
                               "threeDays" to R.string.forge_as_3days, "thisWeek" to R.string.forge_as_week)

/**
 * Fork (DX23876), Android parity plan 2.3: the pill row above Today's Momentum card, as `LiquidTodayView.synthesisSection`
 * draws it: the readiness word (Push, Maintain, Rest) in its level's colour, and the wearer's activity status with a
 * pencil, which opens the status sheet. Both come from the shared core.
 */
@Composable
internal fun TodayStatusPills(onReadiness: (() -> Unit)? = null) {
    val context = LocalContext.current
    var revision by remember { mutableIntStateOf(0) }
    var status by remember { mutableStateOf<CoreTodayStatus.Status?>(null) }
    var editing by remember { mutableStateOf(false) }
    LaunchedEffect(revision) {
        status = withContext(Dispatchers.IO) {
            CoreRead.open(context)
            val profile = ProfileStore.from(context)
            CoreTodayStatus.read(profile.hrMax.toDouble(), profile.sex, dismissedTrainingWorkouts(context))
        }
    }
    val s = status ?: return
    val word = when (s.level) {
        "primed" -> R.string.today_readiness_push
        "balanced" -> R.string.today_readiness_maintain
        "strained", "rundown" -> R.string.today_readiness_rest
        else -> null
    }
    val levelColor = when (s.level) {
        "primed" -> Forge.colors.accent
        "balanced" -> ForgeTokens.Color.systemGreen.resolve()
        "strained" -> ForgeTokens.Color.systemOrange.resolve()
        else -> ForgeTokens.Color.systemRed.resolve()
    }
    val activity = ACTIVITY_CHOICES.firstOrNull { it.raw == s.activity } ?: ACTIVITY_CHOICES.first()
    val activityColor = activity.color.resolve()
    Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2), verticalAlignment = Alignment.CenterVertically) {
        if (word != null) {
            // In the word's own case, as iOS's `readinessHeroPill` and `ActivityStatusChipCompact` show it.
            Text(stringResource(word), style = Forge.type.overline, color = levelColor.legibleOnWash(0.12f),
                 // Tapping the verdict opens what shaped the Charge, as iOS's `showChargeBreakdown`.
                 modifier = Modifier.background(levelColor.copy(alpha = 0.12f), CircleShape)
                     .then(if (onReadiness != null) Modifier.clickable(role = Role.Button, onClick = onReadiness) else Modifier)
                     .padding(horizontal = ForgeMetrics.space3, vertical = ForgeMetrics.space1))
        }
        Row(Modifier.background(activityColor.copy(alpha = 0.14f), CircleShape)
                .clickable(onClickLabel = com.noop.core.StudioText.t("Change your status"), role = Role.Button) { editing = true }
                .padding(horizontal = 10.dp, vertical = 5.dp),
            verticalAlignment = Alignment.CenterVertically) {
            Icon(activity.icon, null, tint = activityColor.legibleOnWash(0.14f), modifier = Modifier.size(14.dp))
            Spacer(Modifier.width(5.dp))
            Text(stringResource(activity.title), style = Forge.type.overline, color = activityColor.legibleOnWash(0.14f), maxLines = 1)
            Spacer(Modifier.width(5.dp))
            Icon(Icons.Rounded.Edit, null, tint = activityColor.legibleOnWash(0.14f), modifier = Modifier.size(12.dp))
        }
    }
    if (editing) {
        ActivityStatusSheet(s.activity, onDismiss = { editing = false; revision++ }) { revision++ }
    }
}

/**
 * `SharedActivityStatusSheet`: the four states with their subtitles, how long, Apply. The sheet writes the status itself and tells
 * [onApplied]; while a plan is followed its last step asks what happens to it ([PlanPauseStep]).
 */
@OptIn(ExperimentalMaterial3Api::class, androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
@Composable
internal fun ActivityStatusSheet(current: String, onDismiss: () -> Unit, onApplied: () -> Unit) {
    val colors = Forge.colors
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val asksPlan = pageReady("planPause")
    var asking by remember { mutableStateOf<String?>(null) }
    fun apply(state: String, duration: String, until: Long?) {
        scope.launch {
            withContext(Dispatchers.IO) { CoreTodayStatus.setActivity(state, duration, until) }
            onApplied()
            if (asksPlan && planPauseAsks(context, state)) asking = state else onDismiss()
        }
    }
    var picked by remember { mutableStateOf(current) }
    var duration by remember { mutableStateOf("untilChanged") }
    var customDay by remember { mutableStateOf(java.time.LocalDate.now()) }
    var pickingDay by remember { mutableStateOf(false) }
    ForgeBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
                     containerColor = colors.canvas) {
        asking?.let { set ->
            Column(Modifier.fillMaxWidth().forgeSheetGlow().verticalScroll(rememberScrollState()).navigationBarsPadding()
                       .padding(horizontal = ForgeMetrics.screenPadding).padding(bottom = ForgeMetrics.space4),
                   verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space4)) { PlanPauseStep(set, onDone = onDismiss) }
            return@ForgeBottomSheet
        }
        Column(Modifier.fillMaxWidth().forgeSheetGlow().navigationBarsPadding().padding(horizontal = ForgeMetrics.screenPadding)
                   .padding(bottom = ForgeMetrics.space4),
               verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            Text(stringResource(R.string.forge_as_title), style = Forge.type.title2, color = colors.text)
            ACTIVITY_CHOICES.forEach { c ->
                val tint = c.color.resolve()
                Row(Modifier.fillMaxWidth().clickable(role = Role.RadioButton) { picked = c.raw }
                        .background(if (picked == c.raw) tint.copy(alpha = 0.10f) else Color.Transparent, RoundedCornerShape(ForgeMetrics.buttonRadius))
                        .padding(ForgeMetrics.space3),
                    verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.size(32.dp).background(tint.copy(alpha = 0.16f), CircleShape), contentAlignment = Alignment.Center) {
                        Icon(c.icon, null, tint = tint.legibleOnWash(0.10f), modifier = Modifier.size(18.dp))
                    }
                    Spacer(Modifier.width(ForgeMetrics.space3))
                    Column(Modifier.weight(1f)) {
                        Text(stringResource(c.title), style = Forge.type.headline, color = colors.text)
                        Text(stringResource(c.subtitle), style = Forge.type.subhead, color = colors.textSecondary)
                    }
                    if (picked == c.raw) Icon(Icons.Rounded.Check, null, tint = tint.legibleOnWash(0.10f))
                }
            }
            if (picked != "active") {
                Text(stringResource(R.string.forge_as_valid_for), style = Forge.type.overline,
                     color = colors.textSecondary)
                androidx.compose.foundation.layout.FlowRow(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2),
                                                           verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                    DURATIONS.forEach { (raw, label) -> DurationPill(stringResource(label), duration == raw) { duration = raw } }
                    // A tap opens the calendar at once; the pill then carries the chosen day.
                    val own = if (duration == "custom") customDay.format(java.time.format.DateTimeFormatter.ofLocalizedDate(java.time.format.FormatStyle.MEDIUM))
                              else com.noop.core.StudioText.t("Custom date")
                    DurationPill(own, duration == "custom") { pickingDay = true }
                }
            }
            Button(colors = solidButtonColors(), onClick = { apply(picked, duration, if (duration == "custom")
                customDay.atTime(12, 0).atZone(java.time.ZoneId.systemDefault()).toEpochSecond() else null) }, modifier = Modifier.fillMaxWidth()) {
                Text(stringResource(R.string.forge_as_apply), style = Forge.type.headline)
            }
        }
    }
    if (pickingDay) StatusDayPicker(customDay, onDismiss = { pickingDay = false }) {
        customDay = it; duration = "custom"; pickingDay = false
    }
}

@Composable
private fun DurationPill(label: String, on: Boolean, onClick: () -> Unit) {
    val colors = Forge.colors
    Text(label, style = Forge.type.footnote, color = if (on) colors.onAccentFixed else colors.text,
         modifier = Modifier.background(if (on) colors.accentFill else colors.inset, CircleShape)
             .clickable(role = Role.RadioButton, onClick = onClick)
             .padding(horizontal = 12.dp, vertical = 7.dp))
}

/** The day the status ends, today or later: a status that ended yesterday would be none. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun StatusDayPicker(day: java.time.LocalDate, onDismiss: () -> Unit, onPick: (java.time.LocalDate) -> Unit) {
    val utc = java.time.ZoneOffset.UTC
    val firstDay = java.time.LocalDate.now().atStartOfDay(utc).toInstant().toEpochMilli()
    val state = androidx.compose.material3.rememberDatePickerState(
        initialSelectedDateMillis = day.atStartOfDay(utc).toInstant().toEpochMilli(),
        selectableDates = object : androidx.compose.material3.SelectableDates {
            override fun isSelectableDate(utcTimeMillis: Long): Boolean = utcTimeMillis >= firstDay
        })
    androidx.compose.material3.DatePickerDialog(
        onDismissRequest = onDismiss,
        confirmButton = {
            androidx.compose.material3.TextButton(onClick = {
                state.selectedDateMillis?.let { onPick(java.time.Instant.ofEpochMilli(it).atZone(utc).toLocalDate()) }
            }) { Text(stringResource(R.string.forge_library_ok)) }
        },
        dismissButton = { androidx.compose.material3.TextButton(onClick = onDismiss) { Text(stringResource(android.R.string.cancel)) } },
    ) { androidx.compose.material3.DatePicker(state) }
}
