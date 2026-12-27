package com.noop.ui.forge

import com.noop.core.StudioText

import com.noop.ui.TimeChip
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import com.noop.notif.NotificationMigration
import com.noop.ui.BuzzPatternButton
import com.noop.ui.notificationAppLabel
import com.noop.ui.TestIconButton
import androidx.compose.foundation.layout.Arrangement
import com.noop.notif.WristAlertPolicy
import com.noop.notif.NotifPrefs
import com.noop.notif.PhoneCallAlerts
import com.noop.ui.WristChannelShortcut
import com.noop.notif.InactivityNotifier
import com.noop.alarm.WindDownScheduler
import android.Manifest
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.lifecycle.viewmodel.compose.viewModel
import com.noop.core.CoreTrainingReminders
import com.noop.notif.SessionRatingReminderWorker
import androidx.compose.ui.layout.positionInParent
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.foundation.ScrollState
import android.content.Context
import android.widget.Toast
import android.content.pm.PackageManager
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.DirectionsRun
import androidx.compose.material.icons.automirrored.rounded.TrendingUp
import androidx.compose.material.icons.rounded.Air
import androidx.compose.material.icons.rounded.Battery2Bar
import androidx.compose.material.icons.rounded.Bedtime
import androidx.compose.material.icons.rounded.Chair
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.Forum
import androidx.compose.material.icons.rounded.GraphicEq
import androidx.compose.material.icons.rounded.HourglassBottom
import androidx.compose.material.icons.rounded.MedicalServices
import androidx.compose.material.icons.rounded.OpenInNew
import androidx.compose.material.icons.rounded.Psychology
import androidx.compose.material.icons.rounded.SportsScore
import androidx.compose.material.icons.rounded.Star
import androidx.compose.material.icons.rounded.Sync
import androidx.compose.material.icons.rounded.Timer
import androidx.compose.material.icons.rounded.TrackChanges
import androidx.compose.material.icons.rounded.Vibration
import androidx.compose.material.icons.rounded.WbSunny
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.core.content.ContextCompat
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.noop.R
import com.noop.analytics.ClockFormat
import com.noop.core.CoreRhythm
import com.noop.notif.QuietHoursDnd
import com.noop.notif.ReportAnswerNotifier
import com.noop.notif.TrainingLoadNotifier
import com.noop.notif.WristAlertAccess
import com.noop.ui.AppViewModel
import com.noop.ui.CoachSettingsScreen
import com.noop.ui.CoachSettingsSection
import com.noop.ui.CoachViewModel
import com.noop.ui.coachSectionTitle
import com.noop.ui.BiofeedbackPrefs
import com.noop.ui.ClockPrefs
import com.noop.ui.DoubleTapAction
import com.noop.ui.HapticPrefs
import com.noop.ui.HrCeilingPrefs
import com.noop.ui.InactivityPrefs
import com.noop.ui.NoopPrefs
import com.noop.ui.NotificationAccessPrompt
import com.noop.ui.Palette
import com.noop.ui.ProfileStore
import com.noop.ui.RhythmConsent
import com.noop.ui.cycleOptInApplies
import com.noop.ui.rememberEnabledChannels
import com.noop.ui.rememberWristAlertsEnabled
import com.noop.ui.watchActive
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.time.LocalTime
import java.time.format.DateTimeFormatter

// Fork (DX23876), Android Settings parity, package 3: the two Settings pages iOS builds from `AutomationsView`, Strap
// Actions and Notifications, as Forge pages made of the shared Settings blocks. Every control of the classic
// Automations screen has a home here, on the page iOS puts it on; the per-app wrist alerts (Android only) stay one row
// away. The rules behind the heart-rate ceiling and the Training Load alert are the core's (`CoreAlerts`).

// MARK: - Strap Actions

@Composable
internal fun SettingsShortcutTarget(scroll: ScrollState, jumpToCard: Boolean, content: @Composable () -> Unit) {
    // Only shortcut navigation jumps to the card. Preserve manual scrolling on Back and rotation.
    var jumpPending by rememberSaveable { mutableStateOf(jumpToCard) }
    var cardTop by remember { mutableStateOf<Int?>(null) }
    val anchor = if (jumpPending) Modifier.onGloballyPositioned {
        cardTop = it.positionInParent().y.toInt()
    } else Modifier
    Box(anchor) { content() }
    if (jumpPending) {
        LaunchedEffect(cardTop) {
            val top = cardTop ?: return@LaunchedEffect
            scroll.scrollTo(top)
            jumpPending = false
        }
    }
}

/** Strap gestures and the buzzes of a running session. */
@Composable
internal fun StrapActionsSection(
    viewModel: AppViewModel,
    scroll: ScrollState,
    target: NotificationTarget?,
    onOpen: (ForgeSettingsSub) -> Unit,
    onOpenPage: (ForgeSettingsPage) -> Unit,
) {
    DoubleTapCard(viewModel)
    SettingsShortcutTarget(scroll, target == NotificationTarget.TargetZone) { HapticsCard() }
    val master = rememberWristAlertsEnabled()
    SettingsCard(null, null) {
        LinkRow(stringResource(R.string.forge_tap_setting), null,
                trailingIcon = Icons.Rounded.OpenInNew) { onOpenPage(ForgeSettingsPage.Training) }
        RowDivider()
        LinkRow(
            stringResource(R.string.notif_phone_calls),
            null,
            trailingIcon = Icons.Rounded.OpenInNew,
        ) { onOpenPage(ForgeSettingsPage.WristAlerts) }
        RowDivider()
        LinkRow(
            stringResource(R.string.notif_manage_app_alerts),
            if (master) null else stringResource(R.string.wrist_master_off),
            trailingIcon = Icons.Rounded.OpenInNew,
        ) {
            if (master) onOpen(ForgeSettingsSub.WristAlerts) else onOpenPage(ForgeSettingsPage.WristAlerts)
        }
        LegacyAlertsRow()
    }
}

@Composable
private fun doubleTapLabel(action: DoubleTapAction): String = when (action) {
    DoubleTapAction.NONE -> stringResource(R.string.fsp3_dt_none)
    DoubleTapAction.BUZZ_BACK -> stringResource(R.string.fsp3_dt_buzz_back)
    DoubleTapAction.MARK_MOMENT -> stringResource(R.string.fsp3_dt_mark_moment)
    DoubleTapAction.SLEEP_MARK -> stringResource(R.string.fsp3_dt_sleep_mark)
    DoubleTapAction.HAPTIC_CLOCK -> stringResource(R.string.fsp3_dt_haptic_clock)
    DoubleTapAction.WORKOUT -> StudioText.t("Start or finish a workout")
}

@Composable
private fun DoubleTapCard(viewModel: AppViewModel) {
    val context = LocalContext.current
    val live = rememberLive(viewModel) { it.steady() }
    val action by viewModel.doubleTapAction.collectAsStateWithLifecycle()
    SettingsCard(stringResource(R.string.l10n_automations_screen_double_tap_8d2f1646), stringResource(R.string.fsp3_dt_blurb)) {
        SettingRow(stringResource(R.string.l10n_automations_screen_when_i_double_tap_a1f1e04d)) {
            MenuPicker(doubleTapLabel(action), DoubleTapAction.entries.toList(), label = { doubleTapLabel(it) },
                       onSelect = { viewModel.setDoubleTapAction(it) })
        }
        if (action == DoubleTapAction.WORKOUT) DoubleTapWorkoutRows()
        RowDivider()
        val bonded = live.bonded
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            // Trying out a workout would start one.
            val canTest = bonded && action != DoubleTapAction.NONE && action != DoubleTapAction.WORKOUT
            TextButton(onClick = { viewModel.testDoubleTapAction() }, enabled = canTest) {
                Text(stringResource(R.string.l10n_automations_screen_test_action_266df314),
                     color = if (canTest) Forge.colors.accent else Forge.colors.textSecondary.copy(alpha = 0.5f))
            }
            Spacer(Modifier.weight(1f))
            Box(Modifier.size(ForgeMetrics.space2).background(if (bonded) ForgeTokens.Color.systemGreen.resolve() else ForgeTokens.Color.systemOrange.resolve(), CircleShape))
            Spacer(Modifier.width(ForgeMetrics.space2))
            Text(if (bonded) com.noop.core.StudioText.t("Strap connected") else stringResource(R.string.forge_w_strap_not_connected),
                 style = Forge.type.footnote, color = Forge.colors.textSecondary)
        }
        RecentMarkedMoments()
    }
}

@Composable
private fun HeartRateCeilingRows(viewModel: AppViewModel, master: Boolean) {
    val context = LocalContext.current
    val profile = remember { ProfileStore.from(context.applicationContext) }
    val ceilingOn by viewModel.zoneCoaching.collectAsStateWithLifecycle()
    val confirmRecovery by viewModel.zoneCoachRecovery.collectAsStateWithLifecycle()
    // The ceiling settings are plain preferences; one counter re-reads them after a change.
    var revision by remember { mutableIntStateOf(0) }
    fun change(block: () -> Unit) { block(); revision++ }
    ToggleRow(stringResource(R.string.fsp3_hc_ceiling), StudioText.t("Buzzes when your heart rate goes over a limit you choose."), ceilingOn,
              info = StudioText.t("Buzz as soon as your smoothed heart rate reaches or exceeds the ceiling, continue at your selected frequency, and confirm when it recovers."),
              icon = Icons.Rounded.Favorite, hue = MenuHue.red) {
        viewModel.setZoneCoaching(it)
    }
    if (ceilingOn && !master) WristAlertsOffLine()
    if (ceilingOn) Column(Modifier.fillMaxWidth().alpha(if (master) 1f else Palette.disabledOpacity)) {
        val mode = remember(context, revision) { HrCeilingPrefs.mode(context) }
        val zone = remember(context, revision) { HrCeilingPrefs.allowedZone(context) }
        val fixed = remember(context, revision) { HrCeilingPrefs.fixedBpm(context) }
        RowDivider()
        SettingRow(stringResource(R.string.fsp3_hc_source)) {
            MenuPicker(master, stringResource(if (mode == HrCeilingPrefs.BPM) R.string.fsp3_hc_source_bpm else R.string.fsp3_hc_source_zone),
                       listOf(HrCeilingPrefs.ZONE, HrCeilingPrefs.BPM),
                       label = { stringResource(if (it == HrCeilingPrefs.BPM) R.string.fsp3_hc_source_bpm else R.string.fsp3_hc_source_zone) },
                       onSelect = { m -> change { HrCeilingPrefs.setMode(context, m) } })
        }
        Help(stringResource(R.string.fsp3_hc_source_help))
        RowDivider()
        if (mode == HrCeilingPrefs.ZONE) {
            SettingRow(stringResource(R.string.fsp3_hc_max_zone)) {
                MenuPicker(master, stringResource(R.string.fsp1_hz_zone, zone), (1..4).toList(),
                           label = { stringResource(R.string.fsp1_hz_zone, it) },
                           onSelect = { z -> change { HrCeilingPrefs.setAllowedZone(context, z) } })
            }
            Help(stringResource(R.string.fsp3_hc_max_zone_help))
        } else {
            SettingRow(stringResource(R.string.fsp3_hc_ceiling)) {
                Stepper("$fixed ${stringResource(R.string.fsp3_hc_bpm)}", enabled = master,
                        onMinus = { change { HrCeilingPrefs.setFixedBpm(context, fixed - 1) } },
                        onPlus = { change { HrCeilingPrefs.setFixedBpm(context, fixed + 1) } })
            }
            Help(stringResource(R.string.fsp3_hc_fixed_help))
        }
        RowDivider()
        val reminder = remember(context, revision) { HrCeilingPrefs.reminderMode(context) }
        SettingRow(stringResource(R.string.fsp3_hc_frequency)) {
            MenuPicker(master, stringResource(if (reminder == HrCeilingPrefs.EVERY_TWO_SECONDS) R.string.fsp3_hc_frequency_two else R.string.fsp1_hz_standard),
                       listOf(HrCeilingPrefs.STANDARD, HrCeilingPrefs.EVERY_TWO_SECONDS),
                       label = { stringResource(if (it == HrCeilingPrefs.EVERY_TWO_SECONDS) R.string.fsp3_hc_frequency_two else R.string.fsp1_hz_standard) },
                       onSelect = { m -> change { HrCeilingPrefs.setReminderMode(context, m) } })
        }
        Help(stringResource(R.string.fsp3_hc_frequency_help))
        RowDivider()
        val scope = remember(context, revision) { HrCeilingPrefs.scope(context) }
        SettingRow(stringResource(R.string.fsp3_hc_monitor)) {
            MenuPicker(master, stringResource(if (scope == HrCeilingPrefs.WORKOUT) R.string.fsp3_hc_monitor_workout else R.string.forge_rating_reminder_always),
                       listOf(HrCeilingPrefs.ALWAYS, HrCeilingPrefs.WORKOUT),
                       label = { stringResource(if (it == HrCeilingPrefs.WORKOUT) R.string.fsp3_hc_monitor_workout else R.string.forge_rating_reminder_always) },
                       onSelect = { m -> change { HrCeilingPrefs.setScope(context, m) } })
        }
        Help(stringResource(R.string.fsp3_hc_monitor_help))
        RowDivider()
        // Android only (A-22): the switch that used to read "Recovery buzz" keeps the wearer's choice. The iPhone
        // always confirms a recovery.
        ToggleRow(stringResource(R.string.fsp3_hc_recovery), stringResource(R.string.fsp3_hc_recovery_help), confirmRecovery, enabled = master) {
            viewModel.setZoneCoachRecovery(it)
        }
        RowDivider()
        // The value the wearer crosses comes from the core, from the zones in force or the fixed value.
        var buzzAt by remember { mutableStateOf<Int?>(null) }
        val zoneKey = profile.hrZoneSet.zones.map { it.lower }
        LaunchedEffect(mode, zone, fixed, profile.hrMax, zoneKey) {
            buzzAt = withContext(Dispatchers.Default) { HrCeilingPrefs.buzzAtBpm(context, profile) }
        }
        buzzAt?.let {
            Text(stringResource(R.string.fsp3_hc_buzz_at, it), style = Forge.type.bodyNumber, color = Forge.colors.accent,
                 modifier = Modifier.padding(vertical = ForgeMetrics.space1))
        }
        Text(stringResource(R.string.fsp3_hc_disclaimer), style = Forge.type.footnote, color = Forge.colors.textSecondary,
             modifier = Modifier.padding(vertical = ForgeMetrics.space1))
    }
}

@Composable
private fun DependentSettings(content: @Composable () -> Unit) {
    Column(Modifier.fillMaxWidth().padding(start = ForgeMetrics.space4)) { content() }
}

/** The explaining line under a picker or stepper row, as iOS prints it beneath the row's label. */
@Composable
private fun Help(text: String) {
    Text(text, style = Forge.type.footnote, color = Forge.colors.textTertiary, modifier = Modifier.padding(bottom = ForgeMetrics.space1))
}

// MARK: - Notifications

@Composable
private fun PhoneCallAlertRow(viewModel: AppViewModel, master: Boolean) {
    val context = LocalContext.current
    var enabled by remember { mutableStateOf(PhoneCallAlerts.enabled(context)) }
    LifecycleResumeEffect(context) {
        enabled = PhoneCallAlerts.enabled(context)
        onPauseOrDispose { }
    }
    fun save(value: Boolean) {
        NotifPrefs.setBool(context, NotifPrefs.PHONE_CALLS, value)
        enabled = value
    }
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        save(granted)
        if (!granted) Toast.makeText(context, R.string.notif_phone_denied, Toast.LENGTH_LONG).show()
    }
    val title = stringResource(R.string.notif_phone_calls)
    ToggleRow(title, null, enabled, enabled = master) { requested ->
        if (requested && !PhoneCallAlerts.granted(context)) permission.launch(Manifest.permission.READ_PHONE_STATE)
        else save(requested)
    }
    if (enabled) {
        var pattern by remember(context) { mutableStateOf(PhoneCallAlerts.pattern(context)) }
        val live = rememberLive(viewModel) { it.steady() }
        Row(
            modifier = Modifier.padding(bottom = ForgeMetrics.space2),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2),
        ) {
            BuzzPatternButton(pattern, master, title, phone = true) {
                PhoneCallAlerts.setPattern(context, it)
                pattern = it
            }
            if (live.connected && live.bonded) {
                TestIconButton(master, title) { viewModel.buzzWristAlert(pattern.loops) }
            }
        }
    }
}

@Composable
private fun LegacyAlertsRow() {
    val context = LocalContext.current
    var defaults by remember(context) { mutableStateOf(NotificationMigration.activeDefaults(context)) }
    LifecycleResumeEffect(context) {
        defaults = NotificationMigration.activeDefaults(context)
        onPauseOrDispose { }
    }
    if (defaults.isEmpty()) return
    var open by rememberSaveable { mutableStateOf(false) }
    val title = stringResource(R.string.notif_legacy_settings)
    RowDivider()
    LinkRow(title, null) { open = true }
    if (!open) return
    var disabled by rememberSaveable { mutableStateOf(arrayListOf<String>()) }
    AlertDialog(
        onDismissRequest = { open = false },
        title = { Text(title) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                Text(stringResource(R.string.notif_legacy_help))
                defaults.forEach { key ->
                    val label = when (key) {
                        NotificationMigration.VOIP -> stringResource(R.string.notif_legacy_voip)
                        NotificationMigration.ALARMS -> stringResource(R.string.notif_legacy_alarms)
                        else -> remember(context, key) {
                            notificationAppLabel(context.packageManager, key.removePrefix(NotifPrefs.APP_DEFAULT_PATTERN))
                        }
                    }
                    ToggleRow(label, null, key !in disabled) { checked ->
                        disabled = ArrayList(disabled).apply { if (checked) remove(key) else add(key) }
                    }
                }
            }
        },
        confirmButton = {
            TextButton(onClick = {
                NotificationMigration.disableDefaults(context, disabled.toSet())
                defaults = NotificationMigration.activeDefaults(context)
                open = false
            }) { Text(stringResource(R.string.forge_training_save)) }
        },
        dismissButton = {
            TextButton(onClick = { open = false }) { Text(stringResource(R.string.forge_cancel)) }
        },
    )
}

@Composable
internal fun WristAlertsSection(
    viewModel: AppViewModel,
    onOpen: (ForgeSettingsSub) -> Unit,
    onOpenPage: (ForgeSettingsPage) -> Unit,
) {
    val context = LocalContext.current
    val master = rememberWristAlertsEnabled()
    var accessPrompt by rememberSaveable { mutableStateOf(false) }
    val accessSettings = rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) {
        if (NotifPrefs.getBool(context, NotifPrefs.MASTER, false) && WristAlertAccess.granted(context)) {
            onOpen(ForgeSettingsSub.WristAlerts)
        }
    }
    if (accessPrompt) {
        NotificationAccessPrompt(onDismiss = { accessPrompt = false }) { accessSettings.launch(it) }
    }
    WristAlertsCard(viewModel, master, onOpenStrap = { onOpenPage(ForgeSettingsPage.Strap) }) { requested ->
        NotifPrefs.setBool(context, NotifPrefs.MASTER, requested)
    }
    val count = rememberEnabledChannels()
    SettingsCard(null, null) {
        PhoneCallAlertRow(viewModel, master)
        RowDivider()
        LinkRow(
            stringResource(R.string.notif_manage_app_alerts),
            pluralStringResource(R.plurals.notif_channels_enabled, count, count),
            enabled = master,
        ) {
            if (WristAlertAccess.granted(context)) onOpen(ForgeSettingsSub.WristAlerts)
            else accessPrompt = true
        }
        LegacyAlertsRow()
    }
    SettingsCard(null, null) {
        LinkRow(stringResource(R.string.forge_settings_actions), StudioText.t("Double-tap and buzzes")) { onOpenPage(ForgeSettingsPage.StrapActions) }
    }
}

private data class SessionCue(val key: String, val icon: ImageVector, val hue: MenuHue, val label: String, val help: String)

/**
 * The buzzes of a session in progress, each with its switch (iOS `hapticsCard`). They reach the strap only while the
 * wrist alerts are on, so with the master switch off the card says so and leads there.
 */
@Composable
internal fun HapticsCard() {
    val master = rememberWristAlertsEnabled()
    val context = LocalContext.current
    val cues = listOf(
        SessionCue(HapticPrefs.BREATHING, Icons.Rounded.Air, MenuHue.teal, StudioText.t("Breathing pacer"),
                   StudioText.t("Buzz each inhale and exhale during a breathing or resonance session.")),
        SessionCue(HapticPrefs.INTERVALS, Icons.Rounded.Timer, MenuHue.yellow, stringResource(R.string.haptics_intervals_label),
                   stringResource(R.string.fsp3_haptics_intervals_help)),
        SessionCue(HapticPrefs.LIVE_SESSION, Icons.Rounded.GraphicEq, MenuHue.red, stringResource(R.string.haptics_live_session_label),
                   stringResource(R.string.fsp3_haptics_live_help)),
        // Android only: the phone carries the target zone of a workout, the iPhone leaves it to the watch.
        SessionCue(HapticPrefs.TARGET_ZONE, Icons.Rounded.TrackChanges, MenuHue.orange, stringResource(R.string.target_zone_wrist_alerts),
                   stringResource(R.string.target_zone_wrist_help)),
        SessionCue(HapticPrefs.WORKOUT, Icons.AutoMirrored.Rounded.DirectionsRun, MenuHue.green, stringResource(R.string.haptics_workout_label),
                   stringResource(R.string.fsp3_haptics_workout_help)),
    )
    val on = remember(context) { cues.associate { it.key to mutableStateOf(HapticPrefs.enabled(context, it.key)) } }
    SettingsCard(StudioText.t("Haptics"),
                 StudioText.t("Choose which in-session cues buzz your wrist during a breathing session, timer, or workout.")) {
        if (!master) {
            WristAlertsOffLine()
            WristAlertsShortcut(master)
            RowDivider()
        }
        cues.forEachIndexed { index, cue ->
            if (index > 0) RowDivider()
            val checked = on.getValue(cue.key)
            ToggleRow(cue.label, cue.help, checked.value, icon = cue.icon, hue = cue.hue) {
                checked.value = it
                HapticPrefs.setEnabled(context, cue.key, it)
            }
        }
    }
}

/** What a switch that buzzes says while the master switch is off (iOS says the same line). */
@Composable
private fun WristAlertsOffLine() = Help(stringResource(R.string.training_wrist_disabled))

enum class NotificationTarget(val page: ForgeSettingsPage) {
    Goals(ForgeSettingsPage.Goals),
    TargetZone(ForgeSettingsPage.StrapActions),
}

@Composable
internal fun NotificationShortcut(target: NotificationTarget, label: Int) {
    FeatureShortcut(label) { close ->
        ForgeSettings(viewModel<AppViewModel>(), onClose = close, initialPage = target.page, notificationTarget = target)
    }
}

@Composable
internal fun WristAlertsShortcut(master: Boolean) {
    FeatureShortcut(R.string.l10n_notifications_settings_screen_enable_wrist_alerts_462b9e0f, showLink = !master) { close ->
        ForgeSettings(viewModel<AppViewModel>(), onClose = close, initialPage = ForgeSettingsPage.WristAlerts)
    }
}

@Composable
internal fun FeatureShortcut(
    label: Int,
    showLink: Boolean = true,
    title: String = stringResource(label),
    detail: String? = null,
    content: @Composable (close: () -> Unit) -> Unit,
) {
    var open by rememberSaveable(label) { mutableStateOf(false) }
    // Keep the open page in place when enabling alerts hides its shortcut.
    if (showLink) LinkRow(title, detail, trailingIcon = Icons.Rounded.OpenInNew) { open = true }
    if (open) {
        val close = { open = false }
        Dialog(onDismissRequest = close, properties = DialogProperties(usePlatformDefaultWidth = false)) {
            content(close)
        }
    }
}

/**
 * "Alerts and reminders", in the iPhone's groups and order (iOS `alertGroups`): what decides about everything below
 * leads, then the notices by how much they matter (health and the strap itself, the day, training). Last stands what
 * only Android has or keeps on a page of its own. With a watch as the active device there is no strap to buzz, charge
 * or sync, so those rows stay out.
 */
@Composable
internal fun NotificationsSection(viewModel: AppViewModel, onOpen: (ForgeSettingsSub) -> Unit,
                                  onOpenPage: (ForgeSettingsPage) -> Unit) {
    val strap = !viewModel.watchActive()
    val master = rememberWristAlertsEnabled()
    NotificationsOffCard()
    // How much the app says on its own leads the page: every voice below asks it first (iOS `CounterpartSettingsEntry.dial`).
    SettingsCard(title = null, blurb = null) {
        // How much the app says on its own: the coach's topic (ForgeMenuHues).
        TileLinkRow(androidx.compose.material.icons.Icons.Rounded.Forum, MenuTopic.coach.color(),
                    stringResource(R.string.conv_dial_title), stringResource(R.string.conv_dial_entry_sub)) {
            onOpen(ForgeSettingsSub.ConversationDial)
        }
    }
    if (strap) WristMasterCard(master, onOpenPage)
    SettingsCard(StudioText.t("Health and strap"), null) {
        IllnessRow(viewModel)
        if (strap) StressRows()
        FertileRows(viewModel)
        if (strap) {
            BatteryRows(viewModel)
            SyncReminderRow()
        }
    }
    SettingsCard(StudioText.t("Through the day"), null) {
        QuietHoursInline(onOpenPage)
        RowDivider()
        MorningSummaryRow()
        MessagePictureSwitch()
        RowDivider()
        JournalReminderRows()
        if (strap) {
            RowDivider()
            InactivityRows(master)
        }
    }
    SettingsCard(stringResource(R.string.forge_training), null) {
        EffortTargetRow(viewModel)
        RowDivider()
        TrainingLoadRow()
        RowDivider()
        WorkoutSummaryRow(viewModel)
        if (strap) {
            RowDivider()
            HeartRateCeilingRows(viewModel, master)
        }
    }
    SettingsCard(StudioText.t("On other pages"), null) {
        FeatureShortcut(R.string.food_reminder_channel) { close ->
            ForgeSceneBackdrop(ForgeBackdrop.Sky) {
                var setup by rememberSaveable { mutableStateOf(false) }
                androidx.activity.compose.BackHandler(setup) { setup = false }
                if (setup) ForgeFoodSetupPage { setup = false }
                else ForgeFoodDataPage(onBack = close, onSetup = { setup = true }, showNotifications = true)
            }
        }
        RowDivider()
        LinkRow(stringResource(R.string.l10n_smart_alarm_screen_wind_down_nudge_5ca87a0f), null,
                trailingIcon = Icons.Rounded.OpenInNew) { SleepArrival.requestWindDown() }
        RowDivider()
        FeatureShortcut(R.string.forge_body_title) { close ->
            ForgeSceneBackdrop(ForgeBackdrop.Sky) {
                var weight by rememberSaveable { mutableStateOf(false) }
                androidx.activity.compose.BackHandler(weight) { weight = false }
                if (weight) ForgeWeightPage { weight = false }
                else ForgeBodyPage(onBack = close, onOpenWeight = { weight = true }, showNotifications = true)
            }
        }
        RowDivider()
        NotificationShortcut(NotificationTarget.Goals, R.string.goal_notifications)
        RowDivider()
        CoachContactShortcut()
        RowDivider()
        ReportAnswersRow()
    }
}

/** The master switch of everything that buzzes (iOS `wristAlertsRow`), and under it the page with what only Android
 *  has: other apps' notifications, phone calls and the buzz patterns. */
@Composable
private fun WristMasterCard(master: Boolean, onOpenPage: (ForgeSettingsPage) -> Unit) {
    val context = LocalContext.current
    SettingsCard(null, null) {
        ToggleRow(StudioText.t("Wrist alerts"),
                  StudioText.t("Lets the strap buzz for what you turn on below. Off keeps it quiet whatever else is on."), master,
                  icon = Icons.Rounded.Vibration, hue = MenuHue.pink) {
            NotifPrefs.setBool(context, NotifPrefs.MASTER, it)
        }
        if (master) {
            RowDivider()
            LinkRow(StudioText.t("Apps, calls and buzz patterns"), null) { onOpenPage(ForgeSettingsPage.WristAlerts) }
        }
    }
}

/** The quiet hours where the iPhone has them. What only Android offers, the phone's Do Not Disturb, is one row away. */
@Composable
private fun QuietHoursInline(onOpenPage: (ForgeSettingsPage) -> Unit) {
    val context = LocalContext.current
    var quiet by remember { mutableStateOf(NotifPrefs.getBool(context, NotifPrefs.QUIET, false)) }
    ToggleRow(stringResource(R.string.l10n_notifications_settings_screen_quiet_hours_706b24d0),
              StudioText.t("Mute wrist alerts overnight."), quiet, icon = Icons.Rounded.Bedtime, hue = MenuHue.indigo) {
        quiet = it
        NotifPrefs.setBool(context, NotifPrefs.QUIET, it)
        QuietHoursDnd.refresh(context)
    }
    if (quiet) {
        RowDivider()
        QuietHoursRows(enabled = true)
        RowDivider()
        LinkRow(stringResource(R.string.quiet_dnd_heading), null) { onOpenPage(ForgeSettingsPage.QuietHours) }
    }
}

@Composable
private fun CoachContactShortcut() {
    val section = CoachSettingsSection.Contact
    val title = coachSectionTitle(section) ?: stringResource(R.string.notif_own_coach)
    FeatureShortcut(R.string.notif_own_coach, title = title) { close ->
        ForgeSceneBackdrop(ForgeBackdrop.Sky) {
            Hosted(title, close) {
                CoachSettingsScreen(viewModel<CoachViewModel>(), section = section)
            }
        }
    }
}

@Composable
internal fun FoodReminderRows() {
    val context = LocalContext.current
    val prompt = rememberNotificationToggle()
    for ((key, label) in listOf(
        FoodReminders.MORNING to R.string.food_reminder_morning,
        FoodReminders.EVENING to R.string.food_reminder_evening,
    )) {
        var enabled by remember(key) { mutableStateOf(FoodReminders.on(context, key)) }
        ToggleRow(stringResource(label), null, enabled) { value ->
            enabled = value
            prompt(value)
            FoodReminders.set(context, key, value)
        }
        if (enabled) WristChannelShortcut(FoodReminderWorker.CHANNEL)
    }
}

@Composable
internal fun SleepAlertsCard(viewModel: AppViewModel, onAlarms: () -> Unit) {
    val wake = rememberTomorrowWake(viewModel)
    val clock = rememberClockFormatter()
    val windDown by viewModel.windDownEnabled.collectAsStateWithLifecycle()
    val context = LocalContext.current
    val detail = if (windDown) {
        val store = remember(context) { com.noop.alarm.WindDownStore.from(context) }
        val reminder = wake.minusMinutes((store.sleepNeedMinutes + store.leadMinutes).toLong())
        stringResource(R.string.forge_sl_reminder_at, reminder.format(clock))
    } else null
    SettingsCard(stringResource(R.string.nav_notifications), detail) {
        SmartAlarmRow(rememberAlarmStatement(viewModel)?.row.orEmpty(), onAlarms)
        RowDivider()
        ToggleRow(
            stringResource(R.string.l10n_smart_alarm_screen_wind_down_nudge_5ca87a0f),
            StudioText.t("A calm evening reminder, timed from your wake time and usual sleep need. It's a suggestion, not an alarm."),
            windDown,
            onChange = viewModel::setWindDownEnabled,
        )
        if (windDown) WristChannelShortcut(WindDownScheduler.CHANNEL_ID)
    }
}

@Composable
private fun WristAlertsCard(
    viewModel: AppViewModel,
    master: Boolean,
    onOpenStrap: () -> Unit,
    onMasterChange: (Boolean) -> Unit,
) {
    val context = LocalContext.current
    // Without "Keep connected in the background" the link to the strap ends when NOOP closes, and every wrist alert
    // with it. Read again on resume, since the switch sits on the Strap page.
    var background by remember { mutableStateOf(NoopPrefs.backgroundConnection(context)) }
    LifecycleResumeEffect(context) {
        background = NoopPrefs.backgroundConnection(context)
        onPauseOrDispose { }
    }
    SettingsCard(null, null) {
        ToggleRow(stringResource(R.string.l10n_notifications_settings_screen_enable_wrist_alerts_462b9e0f),
                  stringResource(R.string.fsp3_wrist_master_help), master, onChange = onMasterChange)
        com.noop.ui.WristAlertStatus(viewModel)
        if (master && !background) {
            RowDivider()
            LinkRow(stringResource(R.string.l10n_settings_screen_keep_connected_in_the_background_44499d45),
                    stringResource(R.string.wrist_background_off), onClick = onOpenStrap)
        }
        RowDivider()
        WristAlertBehaviour(enabled = master)
    }
}

@Composable
private fun WristAlertBehaviour(enabled: Boolean) {
    val context = LocalContext.current
    var worn by remember { mutableStateOf(NotifPrefs.getBool(context, NotifPrefs.WORN, true)) }
    ToggleRow(stringResource(R.string.l10n_notifications_settings_screen_only_buzz_when_worn_6211cee3),
              null, worn, enabled = enabled) {
        worn = it
        NotifPrefs.setBool(context, NotifPrefs.WORN, it)
    }

}

@Composable
internal fun QuietHoursSection() {
    val context = LocalContext.current
    var quiet by remember { mutableStateOf(NotifPrefs.getBool(context, NotifPrefs.QUIET, false)) }
    var followDnd by remember { mutableStateOf(NotifPrefs.getBool(context, NotifPrefs.FOLLOW_DND, false)) }
    var dnd by remember { mutableStateOf(QuietHoursDnd.enabled(context)) }
    var prompt by rememberSaveable { mutableStateOf(false) }
    fun changeDnd(requested: Boolean) {
        dnd = QuietHoursDnd.setEnabled(context, requested)
        if (dnd != requested) Toast.makeText(context, R.string.quiet_dnd_error, Toast.LENGTH_LONG).show()
    }
    val settings = rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) {
        changeDnd(QuietHoursDnd.granted(context))
    }
    LifecycleResumeEffect(context) {
        dnd = QuietHoursDnd.enabled(context)
        QuietHoursDnd.refresh(context)
        onPauseOrDispose { }
    }
    SettingsCard(null, null) {
        ToggleRow(stringResource(R.string.l10n_notifications_settings_screen_quiet_hours_706b24d0),
                  stringResource(R.string.notif_quiet_detail), quiet) {
            quiet = it
            NotifPrefs.setBool(context, NotifPrefs.QUIET, it)
            QuietHoursDnd.refresh(context)
        }
    }
    SettingsCard(null, null) { QuietHoursRows(enabled = quiet) }
    SettingsCard(stringResource(R.string.quiet_dnd_heading), null) {
        ToggleRow(stringResource(R.string.wrist_follow_dnd), stringResource(R.string.wrist_follow_dnd_help),
                  followDnd, enabled = quiet) {
            followDnd = it
            NotifPrefs.setBool(context, NotifPrefs.FOLLOW_DND, it)
        }
        RowDivider()
        ToggleRow(stringResource(R.string.quiet_dnd), stringResource(R.string.quiet_dnd_detail), dnd, enabled = quiet) {
            if (it && !QuietHoursDnd.granted(context)) prompt = true else changeDnd(it)
        }
        RowDivider()
        LinkRow(stringResource(R.string.quiet_dnd_schedule), null, enabled = quiet && dnd,
                trailingIcon = Icons.Rounded.OpenInNew) {
            if (!QuietHoursDnd.openSchedule(context)) {
                Toast.makeText(context, R.string.quiet_dnd_error, Toast.LENGTH_LONG).show()
            }
        }
    }
    if (prompt) {
        AlertDialog(
            onDismissRequest = { prompt = false },
            title = { Text(stringResource(R.string.quiet_dnd_access)) },
            text = { Text(stringResource(R.string.quiet_dnd_explanation)) },
            confirmButton = {
                TextButton(onClick = {
                    prompt = false
                    if (!QuietHoursDnd.openSettings(context) { settings.launch(it) }) {
                        Toast.makeText(context, R.string.quiet_dnd_error, Toast.LENGTH_LONG).show()
                    }
                }) { Text(stringResource(R.string.onboarding_cta_continue)) }
            },
            dismissButton = {
                TextButton(onClick = { prompt = false }) { Text(stringResource(R.string.forge_cancel)) }
            },
        )
    }
}

@Composable
private fun QuietHoursRows(enabled: Boolean) {
    val context = LocalContext.current
    var followsSleep by remember { mutableStateOf(WristAlertPolicy.followsSleep(context)) }
    ToggleRow(stringResource(R.string.notif_quiet_follow_sleep), StudioText.t("Quiet from your usual bedtime to your usual wake time, as your nights show them."),
              followsSleep, enabled = enabled) {
        followsSleep = it
        CoreRhythm.setQuietFollowsSleep(context, it)
        QuietHoursDnd.refresh(context)
    }
    RowDivider()
    val controls = Modifier.fillMaxWidth().alpha(if (enabled) 1f else Palette.disabledOpacity)
    if (followsSleep) {
        var lead by remember { mutableIntStateOf(WristAlertPolicy.bedtimeLead(context)) }
        fun adjust(delta: Int) {
            val value = (lead + delta).coerceIn(0, WristAlertPolicy.MAX_LEAD)
            if (lead == value) return
            lead = value
            NotifPrefs.setInt(context, NotifPrefs.QUIET_LEAD, value)
            QuietHoursDnd.scheduleEdited(context)
        }
        Column(controls) {
            SettingRow(stringResource(R.string.quiet_lead)) {
                Stepper("$lead ${stringResource(R.string.forge_unit_min)}", enabled = enabled,
                    onMinus = { adjust(-WristAlertPolicy.LEAD_STEP) }, onPlus = { adjust(WristAlertPolicy.LEAD_STEP) })
            }
        }
        RowDivider()
        var detectWake by remember { mutableStateOf(WristAlertPolicy.endWhenAwake(context)) }
        var extra by remember { mutableIntStateOf(WristAlertPolicy.wakeExtension(context)) }
        ToggleRow(stringResource(R.string.quiet_end_awake), StudioText.t("Ends once your strap shows that you are up."),
                  detectWake, enabled = enabled, info = stringResource(R.string.quiet_end_awake_help)) {
            detectWake = it
            NotifPrefs.setBool(context, NotifPrefs.QUIET_END_WHEN_AWAKE, it)
            QuietHoursDnd.refresh(context)
        }
        if (detectWake) {
            fun adjustLimit(delta: Int) {
                val value = (extra + delta).coerceIn(0, WristAlertPolicy.MAX_WAKE_EXTENSION)
                if (value == extra) return
                extra = value
                NotifPrefs.setInt(context, NotifPrefs.QUIET_WAKE_EXTENSION, value)
                QuietHoursDnd.scheduleEdited(context)
            }
            RowDivider()
            Column(controls) {
                SettingRow(stringResource(R.string.quiet_wake_limit)) {
                    Stepper("$extra ${stringResource(R.string.forge_unit_min)}", enabled = enabled,
                        onMinus = { adjustLimit(-WristAlertPolicy.WAKE_STEP) }, onPlus = { adjustLimit(WristAlertPolicy.WAKE_STEP) })
                }
            }
        }
        var window by remember { mutableStateOf<Pair<Int, Int>?>(null) }
        LaunchedEffect(context) {
            window = withContext(Dispatchers.IO) { WristAlertPolicy.sleepWindow(context) }
        }
        // The window as the core draws it from the values on screen (`QuietHours.alertWindow`).
        val alert = remember(window, lead, detectWake, extra) {
            window?.let {
                WristAlertPolicy.quiet(context, lead = lead, endWhenAwake = detectWake, extension = extra, enabled = true)
            }
        }
        val start = alert?.start
        val end = alert?.end
        if (start != null && end != null) {
            val format = DateTimeFormatter.ofPattern(ClockFormat.hourMinutePattern(ClockPrefs.uses24Hour(context)))
            fun time(minute: Int) = LocalTime.of(minute / 60, minute % 60).format(format)
            if (detectWake) {
                RowDivider()
                Help(stringResource(R.string.quiet_wake_range, time(start), time(end)))
            } else Help("${time(start)} – ${time(end)}")
        }
    } else {
        var start by remember { mutableIntStateOf(NotifPrefs.getInt(context, NotifPrefs.QUIET_START, 22 * 60)) }
        var end by remember { mutableIntStateOf(NotifPrefs.getInt(context, NotifPrefs.QUIET_END, 7 * 60)) }
        Row(controls, verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.l10n_notifications_settings_screen_from_3f66052a), style = Forge.type.body, color = Forge.colors.text)
            Spacer(Modifier.weight(1f))
            TimeChip(start, stringResource(R.string.notif_quiet_start), enabled = enabled) {
                start = it
                NotifPrefs.setInt(context, NotifPrefs.QUIET_START, it)
                QuietHoursDnd.scheduleEdited(context)
            }
            Text(stringResource(R.string.fsp3_in_to), style = Forge.type.body, color = Forge.colors.textSecondary,
                 modifier = Modifier.padding(horizontal = ForgeMetrics.space2))
            TimeChip(end, stringResource(R.string.notif_quiet_end), enabled = enabled) {
                end = it
                NotifPrefs.setInt(context, NotifPrefs.QUIET_END, it)
                QuietHoursDnd.scheduleEdited(context)
            }
        }
    }
}

@Composable
private fun InactivityIntervalRow(title: String, minutes: Int, onChange: (Int) -> Unit) {
    val range = InactivityPrefs.intervalMinutes
    val step = InactivityPrefs.INTERVAL_STEP_MIN
    SettingRow(title) {
        Stepper(
            "$minutes ${stringResource(R.string.forge_unit_min)}",
            onMinus = { onChange((minutes - step).coerceIn(range)) },
            onPlus = { onChange((minutes + step).coerceIn(range)) },
        )
    }
}

@Composable
private fun InactivityOptions() {
    val context = LocalContext.current
    var threshold by remember { mutableIntStateOf(InactivityPrefs.thresholdMinutes(context)) }
    var reNudge by remember { mutableIntStateOf(InactivityPrefs.reNudgeMinutes(context)) }
    var activeHours by remember { mutableStateOf(InactivityPrefs.activeHoursEnabled(context)) }
    var start by remember { mutableIntStateOf(InactivityPrefs.activeStartMinutes(context)) }
    var end by remember { mutableIntStateOf(InactivityPrefs.activeEndMinutes(context)) }
    InactivityIntervalRow(stringResource(R.string.l10n_automations_screen_sitting_for_e464c472), threshold) {
        threshold = it
        InactivityPrefs.setInt(context, InactivityPrefs.THRESHOLD_MIN, it)
    }
    Help(stringResource(R.string.fsp3_in_sitting_help))
    RowDivider()
    InactivityIntervalRow(StudioText.t("Remind again every"), reNudge) {
        reNudge = it
        InactivityPrefs.setInt(context, InactivityPrefs.RENUDGE_MIN, it)
    }
    Help(stringResource(R.string.fsp3_in_renudge_help))
    RowDivider()
    ToggleRow(stringResource(R.string.l10n_automations_screen_only_during_active_hours_29c53fc9),
              StudioText.t("Silent outside the hours you set."), activeHours) {
        activeHours = it; InactivityPrefs.setBool(context, InactivityPrefs.ACTIVE_HOURS_ENABLED, it)
    }
    if (activeHours) {
        RowDivider()
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.l10n_automations_screen_from_3f66052a), style = Forge.type.body, color = Forge.colors.text)
            Spacer(Modifier.weight(1f))
            TimeChip(start, stringResource(R.string.fsp3_in_start_a11y)) { start = it; InactivityPrefs.setInt(context, InactivityPrefs.ACTIVE_START_MIN, it) }
            Text(stringResource(R.string.fsp3_in_to), style = Forge.type.body, color = Forge.colors.textSecondary,
                 modifier = Modifier.padding(horizontal = ForgeMetrics.space2))
            TimeChip(end, stringResource(R.string.fsp3_in_end_a11y)) { end = it; InactivityPrefs.setInt(context, InactivityPrefs.ACTIVE_END_MIN, it) }
        }
    }
}

@Composable
private fun IllnessRow(viewModel: AppViewModel) {
    val illnessWatch by viewModel.illnessWatchEnabled.collectAsStateWithLifecycle()
    // The watch stays on without the permission: its banner on Today needs none.
    val toggle = rememberNotificationToggle(viewModel::setIllnessWatchEnabled) { viewModel.setIllnessWatchEnabled(true) }
    ToggleRow(
        StudioText.t("Early signs of illness"),
        StudioText.t("A note when several body values drift from your usual together, at most once a day."),
        illnessWatch,
        info = StudioText.t("Compares your resting heart rate, HRV, skin temperature and breathing with your last 28 days and needs at least 14 of them. A rough hint for information only, not a diagnosis."),
        icon = Icons.Rounded.MedicalServices, hue = MenuHue.red,
        onChange = toggle,
    )
}

@Composable
private fun StressRows() {
    val context = LocalContext.current
    var stress by remember { mutableStateOf(BiofeedbackPrefs.checkInEnabled(context)) }
    var nudge by remember { mutableStateOf(BiofeedbackPrefs.autoNudge(context)) }
    var stressQuiet by remember { mutableStateOf(BiofeedbackPrefs.quietHours(context)) }
    // The wearer's own quiet times. The core is asked off the main thread; until it answers the stored times stand.
    var night by remember { mutableStateOf(com.noop.notif.WristAlertPolicy.quietWindow(context)) }
    LaunchedEffect(Unit) { night = withContext(Dispatchers.IO) { com.noop.notif.WristAlertPolicy.quietWindow(context) } }
    var resonance by remember { mutableStateOf(BiofeedbackPrefs.useResonancePace(context)) }
    fun setAutomatic(value: Boolean) {
        nudge = value
        BiofeedbackPrefs.setAutoNudge(context, value)
    }
    val toggleNudge = rememberNotificationToggle(::setAutomatic) { granted ->
        if (stress) setAutomatic(granted)
    }
    RowDivider()
    ToggleRow(stringResource(R.string.notif_stress_check_ins),
              StudioText.t("Offers a minute of calm breathing when you seem tense while sitting still."), stress,
              info = StudioText.t("When a fresh, non-exercise HRV dip is detected while you're still, Forge offers a one-minute guided breath: a single confirming buzz and a dismissible card. Never an alarm, never a diagnosis."),
              icon = Icons.Rounded.Psychology, hue = MenuHue.purple) {
        stress = it
        BiofeedbackPrefs.setCheckInEnabled(context, it)
        if (!it) nudge = false
    }
    if (stress) {
        RowDivider()
        ToggleRow(StudioText.t("Ask on its own"), StudioText.t("With this off you start the breathing yourself."), nudge,
                  onChange = toggleNudge)
        RowDivider()
        ToggleRow(StudioText.t("Respect quiet hours"), BiofeedbackPrefs.quietHoursLine(context, night), stressQuiet) {
            stressQuiet = it; BiofeedbackPrefs.setQuietHours(context, it)
        }
        RowDivider()
        ToggleRow(stringResource(R.string.fsp3_hc_resonance), StudioText.t("Breathes at the calm pace found for you."), resonance,
                  info = StudioText.t("Breathe at the pace your last “find my pace” sweep locked in, if you have one. Otherwise a calm 5.5 breaths/min.")) {
            resonance = it; BiofeedbackPrefs.setUseResonancePace(context, it)
        }
    }
}

/** The reminder for the fertile days stands with the other reminders; cycle awareness itself is on Profile, as on iOS. */
@Composable
private fun FertileRows(viewModel: AppViewModel) {
    val hidden by viewModel.cycleAwarenessHidden.collectAsStateWithLifecycle()
    val tracking by viewModel.cycleTrackingEnabled.collectAsStateWithLifecycle()
    if (hidden || !tracking) return
    RowDivider()
    FertileReminderToggles()
}

/**
 * Settings › Profile, "Cycle awareness" (iOS `AutomationsView(scope: .cycle)`). Not offered on a male profile (it reads
 * a menstrual temperature shift); still shown while on, so it can be turned off, as the Health tab gates its own offer.
 */
@Composable
internal fun CycleAwarenessCard(viewModel: AppViewModel) {
    val context = LocalContext.current
    val profile = remember { ProfileStore.from(context.applicationContext) }
    val hidden by viewModel.cycleAwarenessHidden.collectAsStateWithLifecycle()
    val tracking by viewModel.cycleTrackingEnabled.collectAsStateWithLifecycle()
    if (!tracking && !cycleOptInApplies(profile.sex)) return
    SettingsCard(stringResource(R.string.l10n_settings_screen_cycle_awareness_ffb94783),
                 StudioText.t("Optional, on-device reads from your nightly signals. Each is off by default: for awareness only, never a diagnosis.")) {
        ToggleRow(stringResource(R.string.l10n_settings_screen_show_cycle_awareness_59709019), StudioText.t("The cycle card on Today and in Health."), !hidden,
                  info = StudioText.t("Shows the cycle-awareness card on Today and in Health. Turn off to hide it entirely — a private choice, never based on your age. You can turn it back on here any time.")) { show ->
            viewModel.setCycleAwarenessHidden(!show)
        }
        if (!hidden) {
            RowDivider()
            ToggleRow(stringResource(R.string.l10n_settings_screen_cycle_awareness_ffb94783), StudioText.t("Reads a rough cycle phase from your skin temperature at night."), tracking,
                      info = stringResource(R.string.fsp3_hi_cycle_help)) {
                viewModel.setCycleTrackingEnabled(it)
            }
        }
    }
}

/**
 * Settings › Lab, "Rhythm" (iOS `AutomationsView(scope: .rhythm)`). The picture reads a strap's beats, which a watch
 * never stores; a watch wearer sees the switch only while it is still on, so it can be turned off.
 */
@Composable
internal fun RhythmCard(viewModel: AppViewModel, onOpen: (ForgeSettingsSub) -> Unit) {
    val context = LocalContext.current
    var rhythm by remember { mutableStateOf(RhythmConsent.isEnabled(context)) }
    if (viewModel.watchActive() && !rhythm) return
    SettingsCard(StudioText.t("Rhythm"), null) {
        ToggleRow(StudioText.t("Heart rhythm picture"),
                  StudioText.t("Draws the time between your heartbeats."), rhythm, info = stringResource(R.string.fsp3_hi_rhythm_help)) {
            // Enabling only un-gates the experimental item; the screen still shows its consent note on first open.
            rhythm = it
            NoopPrefs.of(context).edit().putBoolean(RhythmConsent.KEY_ENABLED, it).apply()
        }
        if (rhythm) {
            RowDivider()
            LinkRow(stringResource(R.string.fsp3_hi_open), null) { onOpen(ForgeSettingsSub.Rhythm) }
        }
    }
}

@Composable
private fun BatteryRows(viewModel: AppViewModel) {
    val alerts by viewModel.batteryAlertsEnabled.collectAsStateWithLifecycle()
    val predictive by viewModel.predictiveBatteryAlertsEnabled.collectAsStateWithLifecycle()
    val toggle = rememberNotificationToggle(viewModel::setBatteryAlertsEnabled)
    RowDivider()
    ToggleRow(StudioText.t("Strap battery"), StudioText.t("When it is down to 15 percent and when it is full."), alerts,
              icon = Icons.Rounded.Battery2Bar, hue = MenuHue.green, onChange = toggle)
    if (alerts) {
        RowDivider()
        ToggleRow(StudioText.t("Battery will run out soon"),
                  StudioText.t("A reminder to charge tonight when about one day is left."), predictive,
                  icon = Icons.Rounded.HourglassBottom, hue = MenuHue.yellow) { viewModel.setPredictiveBatteryAlertsEnabled(it) }
    }
}

/** iOS `syncReminderRow`. Why a gap opens differs, so the longer explanation is Android's own. */
@Composable
private fun SyncReminderRow() {
    val context = LocalContext.current
    var on by remember { mutableStateOf(com.noop.notif.SyncReminder.enabled(context)) }
    val toggle = rememberNotificationToggle({
        on = it
        com.noop.notif.SyncReminder.setEnabled(context, it)
    })
    RowDivider()
    ToggleRow(StudioText.t("Remind me when syncing stops"),
              StudioText.t("A silent notification when Forge has not synced for 3 hours."), on,
              info = StudioText.t("Your phone can stop Forge in the background, and a strap out of reach cannot sync. This is how you notice."),
              icon = Icons.Rounded.Sync, hue = MenuHue.blue, onChange = toggle)
}

/** One explanation for both summaries, behind their info symbols (iOS `summaryHelp`). */
@Composable
private fun summaryHelp(): String =
    StudioText.t("Your figures as a short notification. When your coach writes about the same night or workout, only the coach does.")

@Composable
private fun MorningSummaryRow() {
    val context = LocalContext.current
    var morning by remember { mutableStateOf(NoopPrefs.morningReportEnabled(context)) }
    val toggle = rememberNotificationToggle({
        morning = it
        NoopPrefs.setMorningReportEnabled(context, it)
    })
    ToggleRow(StudioText.t("Morning summary"), StudioText.t("Last night's scores once they are in"), morning, info = summaryHelp(),
              icon = Icons.Rounded.WbSunny, hue = MenuHue.yellow, onChange = toggle)
}

@Composable
private fun ReportAnswersRow() {
    val context = LocalContext.current
    fun enabled() = ReportAnswerNotifier.isOn(context) && !needsNotificationPermission(context)
    var on by remember { mutableStateOf(enabled()) }
    LifecycleResumeEffect(context) {
        on = enabled()
        onPauseOrDispose { }
    }
    fun save(value: Boolean) {
        ReportAnswerNotifier.setOn(context, value)
        on = value
    }
    ToggleRow(stringResource(R.string.report_notice_switch), stringResource(R.string.report_notice_switch_detail), on,
              onChange = rememberNotificationToggle(::save))
}

@Composable
private fun EffortTargetRow(viewModel: AppViewModel) {
    val context = LocalContext.current
    var strain by remember { mutableStateOf(NoopPrefs.strainTargetEnabled(context)) }
    val toggle = rememberNotificationToggle({
        strain = it
        NoopPrefs.setStrainTargetEnabled(context, it)
    })
    ToggleRow(StudioText.t("Effort target reached"),
              StudioText.t("When your effort gets to the range that fits your recovery today."), strain,
              info = if (viewModel.watchActive()) stringResource(R.string.fsp3_st_toggle_help_watch)
                     else StudioText.t("Posts after your strap syncs and Forge scores the day — not the exact second you cross it. At most once per day."),
              icon = Icons.Rounded.SportsScore, hue = MenuHue.orange, onChange = toggle)
}

@Composable
private fun TrainingLoadRow() {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var load by remember { mutableStateOf(TrainingLoadNotifier.enabled(context)) }
    fun set(value: Boolean) {
        load = value
        if (value) scope.launch(Dispatchers.IO) { TrainingLoadNotifier.enable(context) } else TrainingLoadNotifier.disable(context)
    }
    ToggleRow(StudioText.t("Training load"),
              StudioText.t("When your strength or endurance training of the last seven days is well above your usual."), load,
              info = StudioText.t("It tells you once and again only after your training was back to your usual. It says how much it was, never whether that is good or bad."),
              icon = Icons.AutoMirrored.Rounded.TrendingUp, hue = MenuHue.blue, onChange = rememberNotificationToggle(::set))
}

@Composable
private fun WorkoutSummaryRow(viewModel: AppViewModel) {
    val context = LocalContext.current
    var workout by remember { mutableStateOf(NoopPrefs.postWorkoutReportEnabled(context)) }
    val toggle = rememberNotificationToggle({
        workout = it
        NoopPrefs.setPostWorkoutReportEnabled(context, it)
        // Enabling summaries should only notify for future workouts.
        if (it) viewModel.seedWorkoutReportFrontier()
    })
    ToggleRow(StudioText.t("Workout summary"), StudioText.t("A short summary after a workout"), workout, info = summaryHelp(),
              icon = Icons.AutoMirrored.Rounded.DirectionsRun, hue = MenuHue.green, onChange = toggle)
}

@Composable
private fun InactivityRows(master: Boolean) {
    val context = LocalContext.current
    var inactivity by remember { mutableStateOf(InactivityPrefs.enabled(context)) }
    ToggleRow(
        stringResource(R.string.l10n_automations_screen_inactivity_reminder_ca49b1ba),
        StudioText.t("A buzz when you have been sitting for too long."), inactivity,
        info = StudioText.t("Read from the strap's movement at every sync, so it can come a sync or two late."),
        icon = Icons.Rounded.Chair, hue = MenuHue.teal,
    ) {
        inactivity = it
        InactivityPrefs.setBool(context, InactivityPrefs.ENABLED, it)
    }
    if (inactivity) {
        if (!master) WristAlertsOffLine()
        DependentSettings { InactivityOptions() }
        // How strong it buzzes and whether until tapped is this alert's buzz pattern on Android.
        WristChannelShortcut(InactivityNotifier.CHANNEL_ID)
    }
}

/** When Forge asks how hard a workout was, on the Training page under "Logging sets" as on iOS. */
@Composable
internal fun SessionRatingRow() {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var rating by remember { mutableStateOf(CoreTrainingReminders.prompt(context)) }
    val ratingIds = listOf("off", "whenUseful", "always")
    val ratingLabels = listOf(stringResource(R.string.forge_rating_reminder_off),
        stringResource(R.string.forge_rating_reminder_useful), stringResource(R.string.forge_rating_reminder_always))
    SettingsChoiceRow(stringResource(R.string.forge_st_rating), Icons.Rounded.Star, ratingIds, rating,
                      label = { ratingLabels[ratingIds.indexOf(it).coerceAtLeast(0)] }, tint = MenuHue.yellow.color(),
                      caption = StudioText.t("Asks after a workout how hard it was."),
                      info = stringResource(R.string.forge_st_rating_note)) { choice ->
        rating = choice
        NoopPrefs.of(context).edit().putString(CoreTrainingReminders.PREFERENCE, choice).apply()
        scope.launch(Dispatchers.IO) { SessionRatingReminderWorker.synchronize(context) }
    }
}

/**
 * With no callback, only prompt. Food and goals save their choices independently of permission. When notifications stay
 * off, a switch says why instead of flipping back without a word, with the way to the system settings (as on iPhone).
 */
@Composable
internal fun rememberNotificationToggle(
    change: (Boolean) -> Unit = {},
    onResult: (Boolean) -> Unit = change,
): (Boolean) -> Unit {
    val context = LocalContext.current
    var refused by rememberSaveable { mutableStateOf(false) }
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        onResult(granted)
        refused = !granted
    }
    if (refused) {
        AlertDialog(
            onDismissRequest = { refused = false },
            title = { Text(stringResource(R.string.notif_off_title)) },
            text = { Text(stringResource(R.string.notif_off_why)) },
            confirmButton = {
                TextButton(onClick = { refused = false; openNotificationSettings(context) }) {
                    Text(stringResource(R.string.notif_off_open))
                }
            },
            dismissButton = {
                TextButton(onClick = { refused = false }) { Text(stringResource(R.string.l10n_breathe_screen_not_now_e4571490)) }
            },
        )
    }
    return { enabled ->
        if (enabled && needsNotificationPermission(context)) permission.launch(Manifest.permission.POST_NOTIFICATIONS)
        else {
            change(enabled)
            // Allowed for the app, yet switched off for it in the system settings.
            refused = enabled && !notificationsAllowed(context)
        }
    }
}

/** One line with the way to the system settings, shown only while notifications are off and read again whenever the app
 *  comes back to the front (iOS `NotificationsOffRow`). */
@Composable
private fun NotificationsOffCard() {
    val context = LocalContext.current
    var off by remember { mutableStateOf(!notificationsAllowed(context)) }
    LifecycleResumeEffect(context) {
        off = !notificationsAllowed(context)
        onPauseOrDispose { }
    }
    if (!off) return
    SettingsCard(null, null) {
        Help(stringResource(R.string.notif_off_line))
        TextButton(onClick = { openNotificationSettings(context) }) {
            Text(stringResource(R.string.notif_off_open), color = Forge.colors.accent)
        }
    }
}

private fun notificationsAllowed(context: Context): Boolean =
    androidx.core.app.NotificationManagerCompat.from(context).areNotificationsEnabled()

internal fun openNotificationSettings(context: Context) {
    runCatching {
        context.startActivity(android.content.Intent(android.provider.Settings.ACTION_APP_NOTIFICATION_SETTINGS)
            .putExtra(android.provider.Settings.EXTRA_APP_PACKAGE, context.packageName))
    }
}

internal fun needsNotificationPermission(context: Context): Boolean =
    Build.VERSION.SDK_INT >= 33 &&
        ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
