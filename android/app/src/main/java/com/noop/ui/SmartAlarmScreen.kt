package com.noop.ui

import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.Undo
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material.icons.rounded.BackHand
import androidx.compose.material.icons.rounded.Battery0Bar
import androidx.compose.material.icons.rounded.BluetoothDisabled
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.HistoryToggleOff
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.noop.R
import com.noop.alarm.SmartAlarmReceiver
import com.noop.alarm.WindDownScheduler
import com.noop.ble.AlarmRefusals
import com.noop.core.StudioText
import com.noop.ui.forge.AlarmStatement
import com.noop.ui.forge.Forge
import com.noop.ui.forge.ForgeMetrics
import com.noop.ui.forge.LoadDisclosure
import com.noop.ui.forge.RowDivider
import com.noop.ui.forge.SettingRow
import com.noop.ui.forge.SettingsCard
import com.noop.ui.forge.Stepper
import com.noop.ui.forge.ToggleRow
import com.noop.ui.forge.rememberAlarmStatement
import com.noop.ui.forge.rememberClockFormatter
import com.noop.ui.forge.rememberNotificationToggle
import java.time.DayOfWeek
import java.time.LocalTime
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter
import java.time.format.TextStyle
import java.util.Locale

/**
 * The Alarms page as the iPhone has it (`SmartAlarmView`): the wake time once, as large as it can be and with the pencil
 * that changes it, the days that differ, then what rings at it, and the evening reminder.
 *
 * Two alarms can ring here. The strap buzzes at the wake time. The phone rings for certain: a system alarm stands at the
 * end of the wake window the moment it is switched on ([com.noop.alarm.SmartAlarmScheduler]), whatever the strap, the
 * link or the app do, and a light phase of sleep may only bring it forward. Both take their time from the one schedule
 * ([AppViewModel.setUsualWake]); a wearer whose two alarms were on with different times keeps both until they join them.
 */
@Composable
fun SmartAlarmScreen(vm: AppViewModel) {
    val strapOn by vm.smartAlarmEnabled.collectAsStateWithLifecycle()
    val buzz by vm.buzzWhoop4Enabled.collectAsStateWithLifecycle()
    // A Health Connect watch is the active device: there is no strap to arm, so what needs one stays out.
    val watch = vm.watchActive()
    val alarmRefused = rememberAlarmRefused() && !watch
    val next = rememberAlarmStatement(vm)
    val whoop5 by vm.strapIsFiveMg.collectAsStateWithLifecycle()
    val whoop5Allowed by vm.whoop5StrapAlarmAllowed.collectAsStateWithLifecycle()
    LaunchedEffect(Unit) { vm.joinWakeTimes() }

    LazyScreenScaffold(title = uiString(R.string.l10n_smart_alarm_screen_alarms_131dd3d6)) {
        item { NextWakeHero(vm, next) }
        // Right under the time the strap will not keep yet (iOS `strapNotSwitchedOnCard`).
        if (!watch) item { StrapNotSwitchedOnCard(vm) }
        item { PerDayCard(vm) }
        if (alarmRefused && (strapOn || buzz)) item { StrapAlarmRefusedCard() }
        // For a watch the phone's alarm is the one there is, so it comes first.
        if (watch) item { PhoneAlarmCard(vm, watch = true) }
        item { if (watch) StrapAlarmNeedsStrapCard() else StrapAlarmCard(vm, strapRefuses = alarmRefused) }
        if (!watch) item { PhoneAlarmCard(vm, watch = false) }
        if (!watch && strapOn && !alarmRefused && (!whoop5 || whoop5Allowed)) item { StrapLimitsCard(whoop5) }
        item { EveningCard(vm, next) }
        item { NotesCard(vm, watch) }
    }
}

private fun minuteTime(minutes: Int): LocalTime = LocalTime.of((minutes / 60).coerceIn(0, 23), minutes % 60)

/**
 * The page's answer first (iOS `windowHero`): the next wake in large figures, the usual time beside it where the next day
 * has one of its own, and the time left until something really rings. The countdown is [rememberAlarmStatement]'s, the
 * same moment the Sleep tab and Today name, so a time that will not ring has none.
 */
@Composable
private fun NextWakeHero(vm: AppViewModel, next: AlarmStatement?) {
    val usual by vm.phoneAlarmTargetMinutes.collectAsStateWithLifecycle()
    val overrides by vm.phoneAlarmDayOverrides.collectAsStateWithLifecycle()
    val phoneOn by vm.phoneAlarmEnabled.collectAsStateWithLifecycle()
    val follows by vm.smartAlarmFollowsPhone.collectAsStateWithLifecycle()
    val strapOn by vm.smartAlarmEnabled.collectAsStateWithLifecycle()
    val clock = rememberClockFormatter()
    val nowMs by produceState(System.currentTimeMillis()) {
        while (true) { kotlinx.coroutines.delay(60_000L); value = System.currentTimeMillis() }
    }
    val wake = nextWakeMinutes(usual, overrides, java.util.Calendar.getInstance().apply { timeInMillis = nowMs })
    var editing by rememberSaveable { mutableStateOf(false) }
    val title = StudioText.t("Your usual wake time")
    SettingsCard(null, null) {
        Column(Modifier.fillMaxWidth().clickable(role = Role.Button, onClickLabel = title) { editing = true }
                   .semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
            Text(minuteTime(wake).format(clock), style = NoopType.number(56f, FontWeight.Bold), color = Forge.colors.text, maxLines = 1)
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(if (wake == usual) title else title + " " + minuteTime(usual).format(clock),
                     style = Forge.type.subhead, color = Forge.colors.textSecondary)
                Icon(Icons.Rounded.Edit, contentDescription = null, tint = Forge.colors.textSecondary, modifier = Modifier.size(16.dp))
            }
        }
        next?.fireAt?.let { fire ->
            Column(Modifier.padding(top = ForgeMetrics.space3), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(countdown(fire, next.readAtMs), style = NoopType.number(22f), color = Forge.colors.accent)
                Text(fireStamp(fire, next, followed = strapOn && follows), style = Forge.type.footnote, color = Forge.colors.textSecondary)
            }
        }
    }
    if (editing) {
        TimeDialog(title, usual, note = if (strapOn && follows && !phoneOn) {
            StudioText.t("The wind-down reminder uses this time. Your strap alarm follows your phone's alarm instead.")
        } else {
            StudioText.t("Your alarms and the wind-down reminder use this time. It only wakes you when an alarm is on.")
        }, onDismiss = { editing = false }) { editing = false; vm.setUsualWake(it) }
    }
}

/** The minute of the next wake from [now]: today's while it is still ahead, otherwise tomorrow's (iOS `nextWakeMinutes`). */
internal fun nextWakeMinutes(usual: Int, overrides: Map<Int, Int>, now: java.util.Calendar): Int {
    val today = now.get(java.util.Calendar.DAY_OF_WEEK)
    val minute = now.get(java.util.Calendar.HOUR_OF_DAY) * 60 + now.get(java.util.Calendar.MINUTE)
    val todays = overrides[today] ?: usual
    return if (minute < todays) todays else overrides[today % 7 + 1] ?: usual
}

/** "Alarm in 8 hours 12 minutes". Both ends come from one reading, so it cannot disagree with the line under it. */
@Composable
private fun countdown(fire: ZonedDateTime, readAtMs: Long): String {
    val left = ((fire.toInstant().toEpochMilli() - readAtMs) / 60_000L).toInt()
    // Under a minute there is no useful number left, and "in 0 minutes" reads like a bug.
    if (left < 1) return stringResource(R.string.l10n_smart_alarm_screen_alarm_in_less_than_a_minute_9821dce0)
    val (days, hours, minutes) = countdownParts(left)
    val parts = buildList {
        if (days > 0) add(pluralStringResource(R.plurals.alarm_countdown_days, days, days))
        if (hours > 0) add(pluralStringResource(R.plurals.alarm_countdown_hours, hours, hours))
        if (minutes > 0) add(pluralStringResource(R.plurals.alarm_countdown_minutes, minutes, minutes))
    }
    return uiString(R.string.l10n_smart_alarm_screen_alarm_in_1_s_688166e3, parts.joinToString(" "))
}

/** Days are carried because an alarm on one weekday can be a week out, and "151 hours" is not an answer. */
internal fun countdownParts(totalMinutes: Int): Triple<Int, Int, Int> =
    Triple(totalMinutes / (24 * 60), totalMinutes % (24 * 60) / 60, totalMinutes % 60)

/** The day and time it rings: the half a countdown leaves open. It also says where a time that is not the page's came from. */
@Composable
private fun fireStamp(fire: ZonedDateTime, next: AlarmStatement, followed: Boolean): String {
    val stamp = fire.format(DateTimeFormatter.ofPattern(
        android.text.format.DateFormat.getBestDateTimePattern(Locale.getDefault(), "EEEdMMM"), Locale.getDefault())) +
        " " + fire.format(rememberClockFormatter())
    return when {
        next.fromStrap && followed -> StudioText.t("%@, from your phone alarm", stamp)
        next.lightPhase -> StudioText.t("%@, earlier if you sleep lightly", stamp)
        else -> stamp
    }
}

/**
 * "Different wake time per day" (iOS `perDaySection`): switched on it lists all seven days, whatever the alarms' days,
 * since the evening reminder comes every day. Switched off, every day is at the usual time again.
 */
@Composable
private fun PerDayCard(vm: AppViewModel) {
    val usual by vm.phoneAlarmTargetMinutes.collectAsStateWithLifecycle()
    val overrides by vm.phoneAlarmDayOverrides.collectAsStateWithLifecycle()
    var opened by rememberSaveable { mutableStateOf(false) }
    val on = opened || overrides.isNotEmpty()
    SettingsCard(null, null) {
        ToggleRow(StudioText.t("Different wake time per day"),
                  StudioText.t("For example later at the weekend. The strap alarm and the evening reminder follow these times."), on) {
            opened = it
            if (!it) vm.clearWakeOverrides()
        }
        if (on) {
            Column(Modifier.padding(top = ForgeMetrics.space2), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
                for (day in listOf(2, 3, 4, 5, 6, 7, 1)) {
                    WeekdayRow(day, usual, overrides[day]) { opened = true; vm.setWakeOverride(day, it) }
                }
            }
            Text(StudioText.t("Days you leave alone use the usual wake time above."), style = Forge.type.footnote,
                 color = Forge.colors.textTertiary, modifier = Modifier.padding(top = ForgeMetrics.space2))
        }
    }
}

/** One weekday: its time, and the way back to the usual one where it has its own. A day with its own time is set off. */
@Composable
private fun WeekdayRow(day: Int, usual: Int, own: Int?, onSet: (Int?) -> Unit) {
    val name = DayOfWeek.of(if (day == 1) 7 else day - 1).getDisplayName(TextStyle.FULL_STANDALONE, Locale.getDefault())
    val surface = if (own != null) Modifier.background(Forge.colors.inset, RoundedCornerShape(ForgeMetrics.space3)) else Modifier
    Row(Modifier.fillMaxWidth().then(surface).padding(horizontal = ForgeMetrics.space3, vertical = ForgeMetrics.space1),
        verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(name, style = Forge.type.subhead, color = if (own != null) Forge.colors.text else Forge.colors.textSecondary)
            // Without this the usual time showing through reads like a decision made for that day.
            if (own == null) Text(StudioText.t("no time of its own"), style = Forge.type.caption, color = Forge.colors.textTertiary)
        }
        if (own != null) {
            val clear = StudioText.t("Clear %@ override, use the default wake time", name)
            IconButton(onClick = { onSet(null) }) {
                Icon(Icons.AutoMirrored.Rounded.Undo, contentDescription = clear, tint = Forge.colors.textTertiary, modifier = Modifier.size(18.dp))
            }
        }
        TimeChip(minutes = own ?: usual, accessibilityLabel = StudioText.t("%@ wake time", name), onPicked = { onSet(it) })
    }
}

/**
 * The strap's silent buzz (iOS `strapAlarmCard`): whether it buzzes at the wake time and on which days, or at the phone's
 * own next alarm instead ("Use the phone's alarm").
 */
@Composable
private fun StrapAlarmCard(vm: AppViewModel, strapRefuses: Boolean) {
    val context = LocalContext.current
    val smartAlarm by vm.smartAlarmEnabled.collectAsStateWithLifecycle()
    val alarmWeekdays by vm.smartAlarmWeekdays.collectAsStateWithLifecycle()
    val followsPhone by vm.smartAlarmFollowsPhone.collectAsStateWithLifecycle()
    val followedEpoch by vm.followedPhoneAlarmEpochSec.collectAsStateWithLifecycle()
    val bonded = vm.live.collectAsStateWithLifecycle().value.bonded
    // The phone alarm may have moved while this screen was closed and no broadcast reached an open app.
    LaunchedEffect(followsPhone) { if (followsPhone) vm.refreshFollowedPhoneAlarm() }
    val whoop5AlarmAllowed by vm.whoop5StrapAlarmAllowed.collectAsStateWithLifecycle()
    val whoop5 by vm.strapIsFiveMg.collectAsStateWithLifecycle()

    SettingsCard(uiString(R.string.l10n_smart_alarm_screen_strap_wake_alarm_1828fff3), null) {
        ToggleRow(uiString(R.string.l10n_smart_alarm_screen_wake_me_with_a_strap_buzz_1681ba1d),
                  StudioText.t("The strap buzzes at your wake time, even if Forge is closed."), smartAlarm,
                  onChange = { vm.setSmartAlarmEnabled(it) })
        if (!smartAlarm) return@SettingsCard
        RowDivider()
        ToggleRow(stringResource(R.string.phone_alarm_follow_label), stringResource(R.string.phone_alarm_follow_help), followsPhone,
                  onChange = { vm.setSmartAlarmFollowsPhone(it) })
        if (followsPhone) {
            // Said once, from the one resolver the strap is armed from; nothing until the core answered, since "no alarm"
            // would be a claim nobody checked yet. The time itself stands at the top of the page.
            val plan by produceState<com.noop.core.CoreAlarm.Plan?>(null, followedEpoch) {
                value = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { vm.strapAlarmPlan() }
            }
            val fire = plan?.fireEpochSec?.takeIf { !strapRefuses }
            val line = when {
                plan == null -> null
                fire != null -> stringResource(R.string.phone_alarm_follow_next, phoneAlarmFireLabel(fire, ClockPrefs.uses24Hour(context)))
                strapRefuses -> StudioText.t("Strap alarm not set")
                else -> stringResource(R.string.phone_alarm_follow_none)
            }
            if (line != null) CardNote(line)
        } else {
            RowDivider()
            StrapOwnTimes(vm)
            AlarmWeekdayPicker(selected = alarmWeekdays,
                onToggle = { dow -> vm.setSmartAlarmWeekdays(toggledSmartAlarmWeekday(dow, alarmWeekdays)) })
        }
        when {
            // Said once, at the top of the page (`StrapNotSwitchedOnCard`).
            whoop5 && !whoop5AlarmAllowed -> Unit
            !bonded -> CardNote(StudioText.t("The strap gets this alarm when it connects."))
            whoop5 -> CardNote(StudioText.t("The strap buzzes at your wake time. This works on many 5.0 and MG straps but is not certain yet, so keep a second alarm for anything you cannot miss."))
            // Asks a 4.0 what it really has stored (#1706). A 5.0/MG does not answer that.
            else -> {
                RowDivider()
                NoopButton(text = uiString(R.string.smart_alarm_check_strap_alarm), kind = NoopButtonKind.Secondary, fullWidth = true,
                           onClick = { vm.ble.getStrapAlarm() })
                CardNote(uiString(R.string.smart_alarm_check_strap_alarm_help))
            }
        }
    }
}

/**
 * Only for a wearer whose strap alarm and phone alarm were on with different times before the page asked once: the strap
 * keeps its times, can still be set here, and one tap puts it on the wake time above.
 */
@Composable
private fun StrapOwnTimes(vm: AppViewModel) {
    val minutes by vm.smartAlarmMinutes.collectAsStateWithLifecycle()
    val overrides by vm.smartAlarmDayOverrides.collectAsStateWithLifecycle()
    val usual by vm.phoneAlarmTargetMinutes.collectAsStateWithLifecycle()
    val usualOverrides by vm.phoneAlarmDayOverrides.collectAsStateWithLifecycle()
    val phoneOn by vm.phoneAlarmEnabled.collectAsStateWithLifecycle()
    val buzz by vm.buzzWhoop4Enabled.collectAsStateWithLifecycle()
    if (!strapTimesDiffer(strapRings = true, phoneRings = phoneOn || buzz, usual = usual to usualOverrides, strap = minutes to overrides)) return
    val clock = rememberClockFormatter()
    Column(Modifier.padding(vertical = ForgeMetrics.space2), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        Text(StudioText.t("Your strap still buzzes at its own time, %@.", minuteTime(minutes).format(clock)),
             style = Forge.type.subhead, color = Forge.colors.text)
        for (day in listOf(2, 3, 4, 5, 6, 7, 1)) {
            val own = overrides[day] ?: continue
            val name = DayOfWeek.of(if (day == 1) 7 else day - 1).getDisplayName(TextStyle.FULL_STANDALONE, Locale.getDefault())
            Text(name + " " + minuteTime(own).format(clock), style = Forge.type.footnote, color = Forge.colors.textSecondary)
        }
        NoopButton(text = StudioText.t("Use the wake time above"), kind = NoopButtonKind.Secondary, fullWidth = true,
                   onClick = { vm.joinStrapToUsualWake() })
    }
    RowDivider()
}

/**
 * The alarm this phone rings itself. It stands at the end of the wake window from the moment it is on, and the page names
 * that latest time next to it, because it is the promise.
 */
@Composable
private fun PhoneAlarmCard(vm: AppViewModel, watch: Boolean) {
    val context = LocalContext.current
    val enabled by vm.phoneAlarmEnabled.collectAsStateWithLifecycle()
    val usual by vm.phoneAlarmTargetMinutes.collectAsStateWithLifecycle()
    val overrides by vm.phoneAlarmDayOverrides.collectAsStateWithLifecycle()
    val windowMinutes by vm.phoneAlarmWindowMinutes.collectAsStateWithLifecycle()
    val weekdays by vm.phoneAlarmWeekdays.collectAsStateWithLifecycle()
    val buzz by vm.buzzWhoop4Enabled.collectAsStateWithLifecycle()
    // The system page where exact alarms are allowed gives no answer back, so it is read again on every return.
    var canSchedule by remember { mutableStateOf(vm.canScheduleExactAlarms()) }
    var asked by rememberSaveable { mutableStateOf(false) }
    LifecycleResumeEffect(Unit) {
        canSchedule = vm.canScheduleExactAlarms()
        // Switched on, sent to allow it, back with the permission: what they asked for, without a second tap.
        if (asked && canSchedule) vm.setPhoneAlarmEnabled(true)
        asked = false
        onPauseOrDispose { }
    }
    val nowMs by produceState(System.currentTimeMillis()) {
        while (true) { kotlinx.coroutines.delay(60_000L); value = System.currentTimeMillis() }
    }
    // The next ring's own day decides the time named here, so a day with its own wake time names that one.
    val latest = (com.noop.alarm.SmartAlarmScheduler.nextWindowStartMinutes(
        now = java.util.Calendar.getInstance().apply { timeInMillis = nowMs }, weekdays = weekdays, windowMinutes = windowMinutes,
        defaultTarget = usual) { overrides[it] ?: usual } + windowMinutes) % (24 * 60)
    val clock = rememberClockFormatter()

    SettingsCard(StudioText.t("Phone alarm"), null) {
        ToggleRow(uiString(R.string.l10n_smart_alarm_screen_wake_me_with_a_smart_alarm_bbbd082d),
                  if (watch) uiString(R.string.watch_alarm_plain_explainer) else uiString(R.string.alarm_window_help), enabled) { want ->
            if (want && !vm.canScheduleExactAlarms()) {
                asked = true
                requestExactAlarmAccess(context)
            } else {
                vm.setPhoneAlarmEnabled(want)
            }
            canSchedule = vm.canScheduleExactAlarms()
        }
        if (enabled && !canSchedule) {
            Text(uiString(R.string.l10n_smart_alarm_screen_noop_doesn_t_have_permission_to_5b67cef0),
                 style = Forge.type.footnote, color = Palette.statusWarningForeground,
                 modifier = Modifier.fillMaxWidth().clickable(role = Role.Button) { asked = true; requestExactAlarmAccess(context) }
                     .padding(vertical = ForgeMetrics.space2))
        } else if (enabled) {
            // A promise, so only while the system holds the alarm.
            CardNote(uiString(R.string.l10n_smart_alarm_screen_a_backup_alarm_is_set_for_cf8b94fb, minuteTime(latest).format(clock)))
        }
        if (enabled) {
            RowDivider()
            SettingRow(uiString(R.string.l10n_smart_alarm_screen_window_length_46179fcb),
                       StudioText.t("The phone rings this long after your wake time at the latest.")) {
                Stepper(uiString(R.string.l10n_smart_alarm_screen_windowminutes_min_bd89fd82, windowMinutes),
                        onMinus = { vm.setPhoneAlarmWindowMinutes(windowMinutes - 5) },
                        onPlus = { vm.setPhoneAlarmWindowMinutes(windowMinutes + 5) })
            }
            RowDivider()
            AlarmWeekdayPicker(selected = weekdays,
                               onToggle = { dow -> vm.setPhoneAlarmWeekdays(toggledSmartAlarmWeekday(dow, weekdays)) })
            if (canSchedule) WristChannelShortcut(SmartAlarmReceiver.CHANNEL_ID)
        }
        // The older switch that buzzes the strap at these times. It becomes the strap alarm above by itself; it only stays
        // for a wearer whose strap alarm rings at other times or on other days, and only so it can be switched off.
        if (buzz && !watch) {
            RowDivider()
            ToggleRow(StudioText.t("The strap buzzes at these times too"), null, true, onChange = { vm.setBuzzWhoop4Enabled(false) })
        }
    }
}

@Composable
private fun CardNote(text: String) {
    Text(text, style = Forge.type.footnote, color = Forge.colors.textSecondary,
         modifier = Modifier.fillMaxWidth().padding(vertical = ForgeMetrics.space1))
}

/**
 * The evening reminder (iOS `windDownCard`), with the time it comes at and what really wakes them, which a reminder could
 * be mistaken for.
 */
@Composable
private fun EveningCard(vm: AppViewModel, next: AlarmStatement?) {
    val context = LocalContext.current
    val windDown by vm.windDownEnabled.collectAsStateWithLifecycle()
    val usual by vm.phoneAlarmTargetMinutes.collectAsStateWithLifecycle()
    val overrides by vm.phoneAlarmDayOverrides.collectAsStateWithLifecycle()
    val clock = rememberClockFormatter()
    val change = rememberNotificationToggle(vm::setWindDownEnabled)
    SettingsCard(StudioText.t("Evening"), null) {
        ToggleRow(uiString(R.string.l10n_smart_alarm_screen_remind_me_to_wind_down_4839f0d0),
                  StudioText.t("A calm evening reminder, timed from your wake time and usual sleep need. It's a suggestion, not an alarm."),
                  windDown, onChange = change)
        if (!windDown) return@SettingsCard
        RowDivider()
        val wake = nextWakeMinutes(usual, overrides, java.util.Calendar.getInstance())
        val at = com.noop.alarm.WindDownStore.from(context).nudgeMinuteOfDay(wake)
        CardNote(StudioText.t("You'll be reminded around %@.", minuteTime(at).format(clock)))
        next?.fireAt?.let { fire ->
            val moment = fire.dayOfWeek.getDisplayName(TextStyle.FULL_STANDALONE, Locale.getDefault()) + " " + fire.format(clock)
            CardNote(if (next.fromStrap) StudioText.t("Your strap alarm is what wakes you, next on %@.", moment)
                     else StudioText.t("Your phone alarm is what wakes you, next on %@.", moment))
        }
        WristChannelShortcut(WindDownScheduler.CHANNEL_ID)
    }
}

/** When an armed strap alarm still wakes nobody (iOS `strapAlarmLimitsCard`, same words): each is something that happens. */
@Composable
private fun StrapLimitsCard(whoop5: Boolean) {
    SettingsCard(StudioText.t("When the strap will not wake you"), null) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space4)) {
            Limit(Icons.Rounded.BluetoothDisabled, StudioText.t("It never reached the strap"),
                  StudioText.t("The strap holds one wake at a time and gets it from Forge when it connects. If it stays out of reach of this phone from the moment you set or change the alarm until your wake time, it does not get that wake."))
            Limit(Icons.Rounded.HistoryToggleOff, StudioText.t("The strap did not keep the time"),
                  if (whoop5) StudioText.t("A 5.0 or MG strap is not asked what it stored, so Forge cannot tell whether it kept your wake time.")
                  else StudioText.t("Each time Forge sends your wake time it asks the strap what it stored. If the strap keeps answering with another time or none, a warning appears on this page."))
            Limit(Icons.Rounded.Battery0Bar, StudioText.t("The battery runs empty"),
                  StudioText.t("A strap with no charge cannot buzz. Charge it before bed when it is low."))
            Limit(Icons.Rounded.BackHand, StudioText.t("It is not on your wrist"),
                  StudioText.t("The buzz is the only signal, and you will not feel it from the bedside table."))
        }
    }
}

@Composable
private fun Limit(icon: ImageVector, title: String, detail: String) {
    Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        Icon(icon, contentDescription = null, tint = Forge.colors.textSecondary, modifier = Modifier.size(20.dp))
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
            Text(detail, style = Forge.type.footnote, color = Forge.colors.textSecondary)
        }
    }
}

/** What each alarm can and cannot do, folded away at the foot of the page (iOS `honestyCard`). */
@Composable
private fun NotesCard(vm: AppViewModel, watch: Boolean) {
    // A watch wearer reads all there is to say beside the switch.
    if (watch) return
    val phoneOn by vm.phoneAlarmEnabled.collectAsStateWithLifecycle()
    SettingsCard(null, null) {
        LoadDisclosure(StudioText.t("The strap alarm is a silent buzz, not a sound")) {
            CardNote(if (phoneOn) StudioText.t("The strap buzzes on your wrist and makes no sound. The phone alarm is the one you can hear.")
                     else StudioText.t("The strap buzzes on your wrist and makes no sound. Switch on the phone alarm too for anything you cannot miss."))
        }
    }
    if (phoneOn) SettingsCard(null, null) {
        LoadDisclosure(uiString(R.string.l10n_smart_alarm_screen_how_the_smart_wake_works_8cf34930)) {
            CardNote(uiString(R.string.l10n_smart_alarm_screen_while_you_re_inside_the_window_8700ca3b))
            CardNote(uiString(R.string.l10n_smart_alarm_screen_this_is_a_coarse_cue_from_d6bbabe7))
        }
    }
}

/** The strap wake-alarm for a watch wearer: it needs a strap, so it only says so and offers nothing. */
@Composable
private fun StrapAlarmNeedsStrapCard() {
    SettingsCard(uiString(R.string.l10n_smart_alarm_screen_strap_wake_alarm_1828fff3), null) {
        CardNote(uiString(R.string.watch_alarm_needs_strap))
    }
}

/** Whether the strap did not take the alarm, live: the answer can arrive while the page is open, and it is judged once
 *  the repeats had their time (`AlarmReadback.SETTLED_AFTER_S`). */
@Composable
private fun rememberAlarmRefused(): Boolean {
    val prefs = NoopPrefs.of(LocalContext.current)
    var refused by remember { mutableStateOf(AlarmRefusals.strapRefuses(prefs)) }
    DisposableEffect(prefs) {
        val listener = SharedPreferences.OnSharedPreferenceChangeListener { _, key ->
            if (key == null || key.startsWith("alarm.")) refused = AlarmRefusals.strapRefuses(prefs)
        }
        prefs.registerOnSharedPreferenceChangeListener(listener)
        onDispose { prefs.unregisterOnSharedPreferenceChangeListener(listener) }
    }
    LaunchedEffect(prefs) {
        while (true) {
            kotlinx.coroutines.delay(10_000L)
            refused = AlarmRefusals.strapRefuses(prefs)
        }
    }
    return refused
}

/**
 * A 5.0/MG alarm that reads "on" and never reaches the strap, because the one-time consent is missing (iOS
 * `strapNotSwitchedOnCard`). It stood below the weekday picker, under a switch that already read "on", so wearers set
 * a time and slept through it.
 */
@Composable
private fun StrapNotSwitchedOnCard(vm: AppViewModel) {
    val smartAlarm by vm.smartAlarmEnabled.collectAsStateWithLifecycle()
    val allowed by vm.whoop5StrapAlarmAllowed.collectAsStateWithLifecycle()
    val whoop5 by vm.strapIsFiveMg.collectAsStateWithLifecycle()
    LaunchedEffect(Unit) { vm.refreshWhoop5StrapAlarmAllowed() }
    if (!smartAlarm || !whoop5 || allowed) return
    NoopCard(padding = 20.dp) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Icon(Icons.Filled.Warning, contentDescription = null, tint = Palette.statusWarningForeground)
                Text(
                    StudioText.t("Your strap will not buzz yet. On a WHOOP 5.0 or MG the strap alarm is still being tested, so it has to be switched on once. Keep a second alarm for anything you cannot miss."),
                    style = NoopType.subhead, color = Palette.textPrimary,
                )
            }
            NoopButton(text = StudioText.t("Switch on the strap alarm"), fullWidth = true,
                       onClick = { vm.allowWhoop5StrapAlarm() })
        }
    }
}

/** The strap keeps another alarm than the one sent (iOS `strapRejectedCard`, same words). */
@Composable
private fun StrapAlarmRefusedCard() {
    val context = LocalContext.current
    val answer = AlarmRefusals.answer(NoopPrefs.of(context), System.currentTimeMillis())
    NoopCard(padding = 20.dp) {
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Icon(Icons.Filled.Warning, contentDescription = null, tint = Palette.statusWarningForeground,
                 modifier = Modifier.size(20.dp))
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(StudioText.t("Your strap isn't accepting the alarm"), style = NoopType.headline, color = Palette.textPrimary)
                if (answer != null) {
                    val day24 = ClockPrefs.uses24Hour(context)
                    val wanted = phoneAlarmFireLabel(answer.wantedEpoch, day24)
                    Text(
                        if (answer.heldEpoch == null) {
                            StudioText.t("Your strap last reported no alarm, so it will not buzz at %@.", wanted)
                        } else {
                            StudioText.t("Your strap last reported an alarm for %@, not for %@.",
                                         phoneAlarmFireLabel(answer.heldEpoch, day24), wanted)
                        },
                        style = NoopType.subhead, color = Palette.textPrimary,
                    )
                }
                Text(
                    StudioText.t("Set an alarm on your phone until this is solved. Forge sends the time again whenever the strap connects. If it keeps happening, restart the strap on the Devices page or charge it fully."),
                    style = NoopType.footnote, color = Palette.textSecondary,
                )
            }
        }
    }
}

/** The followed phone alarm as a short weekday and the time in the Clock setting: "Thu 06:30". */
private fun phoneAlarmFireLabel(fireSec: Long, is24h: Boolean): String {
    val day = java.text.SimpleDateFormat("EEE", java.util.Locale.getDefault()).format(java.util.Date(fireSec * 1000L))
    return "$day ${clockTimeLabel(fireSec, is24h)}"
}

/** Open the system page where the user grants the exact-alarm special-access permission (API 31+).
 *  There's no runtime dialog for this; the user toggles it in Settings and returns. */
private fun requestExactAlarmAccess(context: android.content.Context) {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
    runCatching {
        context.startActivity(
            Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:${context.packageName}"))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
    }.onFailure {
        // Fall back to the app-details page if the OEM lacks the specific action.
        runCatching {
            context.startActivity(
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${context.packageName}"))
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            )
        }
    }
}
