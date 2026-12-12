package com.noop.ui

import com.noop.R
import com.noop.notif.NoopWristChannels
import com.noop.ui.forge.ForgeTokens
import com.noop.ui.forge.resolve
import com.noop.ui.forge.forgeFieldColors
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.material3.OutlinedTextField
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.PackageManager
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.TextButton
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
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Clear
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.GraphicEq
import androidx.compose.material.icons.filled.NotificationsActive
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.rounded.ExpandLess
import androidx.compose.material.icons.rounded.ExpandMore
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TimePicker
import androidx.compose.material3.TimePickerDefaults
import androidx.compose.material3.minimumInteractiveComponentSize
import androidx.compose.material3.rememberTimePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import java.util.Calendar

// MARK: - NotificationsSettingsScreen
//
// Android port of NotificationSettingsView.swift. Choose which apps tap your wrist and
// how (per-channel buzz pattern), with a master switch and overnight quiet hours.
//
// The Android notification listener discovers apps from new posts after the user
// grants Notification Access.

// MARK: - Domain model (mirrors NotificationSettingsStore.swift)

/** Keep the pattern and its optional count in one channel preference. */
internal sealed class BuzzPattern(val name: String, val loops: Int) {
    object Single : BuzzPattern("Single", 1)
    object Double : BuzzPattern("Double", 2)
    object Triple : BuzzPattern("Triple", 3)
    data class Custom(val count: Int) : BuzzPattern("Custom:$count", count) {
        init { require(count in 1..MAX_PULSES) }
    }
    object UntilTapped : BuzzPattern("UntilTapped", 1)

    companion object {
        const val MAX_PULSES = 8
        val entries get() = listOf(Single, Double, Triple, Custom(5), UntilTapped)

        fun parseCount(input: String): Int? = input.toIntOrNull()?.takeIf { it in 1..MAX_PULSES }

        fun fromStored(name: String?): BuzzPattern = when {
            name == "Long" -> Custom(5)
            name != null && name.startsWith("Custom:") ->
                name.substringAfter(':').toIntOrNull()?.takeIf { it > 0 }
                    ?.let { Custom(it.coerceAtMost(MAX_PULSES)) } ?: Double
            else -> entries.firstOrNull { it.name == name } ?: Double
        }
    }
}

/** A notification-capable app NOOP can mirror to the wrist. `id` is the persistence key. */
internal data class NotifApp(val id: String, val name: String)

internal data class WristAlertChannel(val id: String, val label: String, val enabled: Boolean, val pattern: BuzzPattern)

// Some packages put the user-facing name on their launcher activity only.
@Suppress("DEPRECATION")
internal fun notificationAppLabel(manager: PackageManager, id: String): String {
    return try {
        val label = manager.getApplicationLabel(manager.getApplicationInfo(id, 0)).toString()
        if (label.isNotBlank() && label != id) return label
        val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER).setPackage(id)
        manager.queryIntentActivities(launcher, 0).firstOrNull()?.loadLabel(manager)
            ?.toString()?.takeIf { it.isNotBlank() } ?: id
    } catch (_: PackageManager.NameNotFoundException) {
        id
    }
}

internal fun notificationApps(context: Context, packageIds: Set<String>, ownName: String): List<NotifApp> {
    val manager = context.packageManager
    val own = NotifApp(context.packageName, ownName)
    return listOf(own) + (packageIds - own.id).map { id ->
        NotifApp(id, notificationAppLabel(manager, id))
    }.sortedWith(compareBy(String.CASE_INSENSITIVE_ORDER) { app: NotifApp -> app.name }.thenBy { it.id })
}

// MARK: - SharedPreferences store (mirrors the UserDefaults-backed Swift store)

/** Local settings keyed by package and the channel ID supplied by Android. */
internal object NotifPrefs {
    private const val FILE = "noop_notif_prefs"
    private const val APP_PREFIX = "app."
    private const val ENABLED_SUFFIX = ".enabled"
    const val MASTER = "notif.masterEnabled"
    private const val SEEN_APPS = "notif.seenApps"
    const val WORN = "notif.onlyWhenWorn"
    const val QUIET = "notif.quietHoursEnabled"
    const val QUIET_START = "notif.quietStartMinutes"
    const val QUIET_END = "notif.quietEndMinutes"
    private const val CHANNELS_MIGRATED = "notif.channelSettingsV1"
    private const val NAMES = "notif.channelName."
    private const val CHOICES = "notif.channelEnabled."
    private const val PATTERNS = "notif.channelPattern."

    private fun prefs(ctx: Context): SharedPreferences {
        val prefs = ctx.applicationContext.getSharedPreferences(FILE, Context.MODE_PRIVATE)
        if (!prefs.getBoolean(CHANNELS_MIGRATED, false)) migrateChannels(prefs)
        return prefs
    }

    // Carry forward the effective choices for known channels once. New channels always start off.
    @Synchronized
    private fun migrateChannels(prefs: SharedPreferences) {
        if (prefs.getBoolean(CHANNELS_MIGRATED, false)) return
        val old = prefs.all
        val seen = prefs.getStringSet(SEEN_APPS, emptySet()).orEmpty().toMutableSet()
        val edit = prefs.edit()
        for (key in old.keys) {
            when {
                key.startsWith(NAMES) -> {
                    val suffix = key.removePrefix(NAMES)
                    val app = suffix.substringBefore(':')
                    val enabled = old["app.$app.enabled"] == true && old[CHOICES + suffix] != false
                    edit.putBoolean(CHOICES + suffix, enabled)
                    (old["app.$app.pattern"] as? String)?.let { edit.putString(PATTERNS + suffix, it) }
                }
                key.startsWith(APP_PREFIX) && key.endsWith(ENABLED_SUFFIX) -> {
                    seen.add(key.removePrefix(APP_PREFIX).removeSuffix(ENABLED_SUFFIX))
                    edit.remove(key)
                }
                key.startsWith(APP_PREFIX) && key.endsWith(".pattern") -> edit.remove(key)
            }
        }
        edit.putStringSet(SEEN_APPS, seen).remove("notif.allOtherApps").putBoolean(CHANNELS_MIGRATED, true).apply()
    }

    fun getBool(ctx: Context, key: String, default: Boolean) =
        prefs(ctx).getBoolean(key, default)

    fun setBool(ctx: Context, key: String, value: Boolean) =
        prefs(ctx).edit().putBoolean(key, value).apply()

    fun getLong(ctx: Context, key: String, default: Long) =
        prefs(ctx).getLong(key, default)

    fun setLong(ctx: Context, key: String, value: Long) =
        prefs(ctx).edit().putLong(key, value).apply()

    fun getInt(ctx: Context, key: String, default: Int) =
        prefs(ctx).getInt(key, default)

    fun setInt(ctx: Context, key: String, value: Int) =
        prefs(ctx).edit().putInt(key, value).apply()

    fun channelEnabled(ctx: Context, appId: String, channelId: String) =
        prefs(ctx).getBoolean("$CHOICES$appId:$channelId", false)

    fun setChannelEnabled(ctx: Context, appId: String, channelId: String, enabled: Boolean) =
        prefs(ctx).edit().putBoolean("$CHOICES$appId:$channelId", enabled).apply()

    fun channelPattern(ctx: Context, appId: String, channelId: String): BuzzPattern {
        val name = prefs(ctx).getString("$PATTERNS$appId:$channelId", null)
        return BuzzPattern.fromStored(name)
    }

    fun setChannelPattern(ctx: Context, appId: String, channelId: String, pattern: BuzzPattern) =
        prefs(ctx).edit().putString("$PATTERNS$appId:$channelId", pattern.name).apply()

    @Synchronized
    fun rememberApp(ctx: Context, id: String, channelId: String, channelName: String? = null) {
        if (id.isBlank()) return
        val prefs = prefs(ctx)
        val seen = prefs.getStringSet(SEEN_APPS, emptySet()).orEmpty()
        val nameKey = "$NAMES$id:$channelId"
        val oldName = prefs.getString(nameKey, null)
        val name = channelName?.takeIf { it.isNotBlank() } ?: oldName ?: channelId
        if (id in seen && oldName == name) return
        val edit = prefs.edit()
        if (id !in seen) edit.putStringSet(SEEN_APPS, seen + id)
        if (oldName != name) edit.putString(nameKey, name)
        edit.apply()
    }

    fun observeMaster(ctx: Context, onChanged: (Boolean) -> Unit): () -> Unit {
        val prefs = prefs(ctx)
        fun publish() = onChanged(prefs.getBoolean(MASTER, false))
        val listener = SharedPreferences.OnSharedPreferenceChangeListener { _, key ->
            if (key == null || key == MASTER) publish()
        }
        prefs.registerOnSharedPreferenceChangeListener(listener)
        publish()
        return { prefs.unregisterOnSharedPreferenceChangeListener(listener) }
    }

    fun observeApps(ctx: Context, onChanged: (Set<String>) -> Unit): () -> Unit {
        val prefs = prefs(ctx)
        fun publish() = onChanged(prefs.getStringSet(SEEN_APPS, emptySet()).orEmpty())
        val listener = SharedPreferences.OnSharedPreferenceChangeListener { _, key ->
            if (key == null || key == SEEN_APPS) publish()
        }
        prefs.registerOnSharedPreferenceChangeListener(listener)
        publish()
        return { prefs.unregisterOnSharedPreferenceChangeListener(listener) }
    }

    fun observeEnabledChannels(ctx: Context, onChanged: (Map<String, Int>) -> Unit): () -> Unit {
        val prefs = prefs(ctx)
        val ownPrefix = "$CHOICES${ctx.packageName}:"
        var hidden = emptySet<String>()
        // One pass for the parent total and the active bells, including collapsed apps.
        fun publish() {
            val counts = prefs.all.asSequence()
                .filter { (key, value) -> key.startsWith(CHOICES) && value == true }
                .filterNot { (key, _) -> key.startsWith(ownPrefix) && key.removePrefix(ownPrefix) in hidden }
                .groupingBy { it.key.removePrefix(CHOICES).substringBefore(':') }
                .eachCount()
            onChanged(counts)
        }
        val listener = SharedPreferences.OnSharedPreferenceChangeListener { _, key ->
            if (key == null || key.startsWith(CHOICES)) publish()
        }
        prefs.registerOnSharedPreferenceChangeListener(listener)
        val stop = NoopWristChannels.observeHidden(ctx, prefs) { hidden = it; publish() }
        return {
            stop()
            prefs.unregisterOnSharedPreferenceChangeListener(listener)
        }
    }

    fun observeChannels(
        ctx: Context,
        appId: String,
        initialLabels: Map<String, String> = emptyMap(),
        onChanged: (List<WristAlertChannel>) -> Unit,
    ): () -> Unit {
        val prefs = prefs(ctx)
        val labelPrefix = "$NAMES$appId:"
        var hidden = emptySet<String>()
        fun publish() {
            val labels = initialLabels.toMutableMap()
            for ((key, value) in prefs.all) {
                if (key.startsWith(labelPrefix) && value is String) {
                    labels.putIfAbsent(key.removePrefix(labelPrefix), value)
                }
            }
            labels.keys.removeAll(hidden)
            val channels = labels.map { (id, label) ->
                WristAlertChannel(id, label, channelEnabled(ctx, appId, id), channelPattern(ctx, appId, id))
            }.sortedWith(compareBy(String.CASE_INSENSITIVE_ORDER) { channel: WristAlertChannel -> channel.label }.thenBy { it.id })
            onChanged(channels)
        }
        val choicePrefix = "$CHOICES$appId:"
        val patternPrefix = "$PATTERNS$appId:"
        val listener = SharedPreferences.OnSharedPreferenceChangeListener { _, key ->
            if (key == null || key.startsWith(labelPrefix) || key.startsWith(choicePrefix) || key.startsWith(patternPrefix)) publish()
        }
        prefs.registerOnSharedPreferenceChangeListener(listener)
        val stop = if (appId == ctx.packageName) {
            NoopWristChannels.observeHidden(ctx, prefs) { hidden = it; publish() }
        } else {
            publish()
            null
        }
        return {
            stop?.invoke()
            prefs.unregisterOnSharedPreferenceChangeListener(listener)
        }
    }

    @Synchronized
    fun removeApp(ctx: Context, id: String) {
        val prefs = prefs(ctx)
        val seen = prefs.getStringSet(SEEN_APPS, emptySet()).orEmpty()
        val edit = prefs.edit().putStringSet(SEEN_APPS, seen - id)
        val prefixes = listOf("$NAMES$id:", "$CHOICES$id:", "$PATTERNS$id:")
        for (key in prefs.all.keys) {
            if (prefixes.any { key.startsWith(it) }) edit.remove(key)
        }
        edit.apply()
    }

    /** Read at delivery time so queued cues follow changes to wrist settings and wear state. */
    fun canBuzz(ctx: Context, worn: Boolean, at: Calendar = Calendar.getInstance()): Boolean =
        getBool(ctx, MASTER, false) && (worn || !getBool(ctx, WORN, true)) && !inQuietHours(ctx, at)

    /** Whether a wrist buzz is muted at [at] (now by default). */
    fun inQuietHours(ctx: Context, at: Calendar = Calendar.getInstance()): Boolean {
        if (!getBool(ctx, QUIET, false)) return false
        val (start, end) = quietWindow(ctx)
        return quietAt(at.get(Calendar.HOUR_OF_DAY) * 60 + at.get(Calendar.MINUTE), start, end)
    }

    /**
     * The quiet hours' times from the core's one resolver (`QuietHours`): the sleep window's unless the wearer set
     * their own; the stored times when the core cannot answer.
     */
    fun quietWindow(ctx: Context): Pair<Int, Int> =
        runCatching { com.noop.core.CoreRhythm.quietTimes(ctx) }.getOrNull()
            ?: (getInt(ctx, QUIET_START, 22 * 60) to getInt(ctx, QUIET_END, 7 * 60))

    /** The quiet window may wrap midnight (e.g. 22:00 -> 07:00); [minute] is the minute of the day. */
    internal fun quietAt(minute: Int, start: Int, end: Int): Boolean =
        if (start <= end) minute in start until end else (minute >= start || minute < end)
}

// MARK: - Screen

@Composable
internal fun rememberWristAlertsEnabled(): Boolean {
    val context = LocalContext.current
    var enabled by remember(context) { mutableStateOf(NotifPrefs.getBool(context, NotifPrefs.MASTER, false)) }
    DisposableEffect(context) {
        val stopObserving = NotifPrefs.observeMaster(context) { enabled = it }
        onDispose { stopObserving() }
    }
    return enabled
}

@Composable
fun NotificationsSettingsScreen(vm: AppViewModel) {
    val context = LocalContext.current
    val live by vm.live.collectAsStateWithLifecycle()

    val masterEnabled = rememberWristAlertsEnabled()
    val enabledChannels = rememberEnabledChannels()
    var appIds by remember(context) { mutableStateOf<Set<String>?>(null) }
    DisposableEffect(context) {
        val stopObserving = NotifPrefs.observeApps(context) { appIds = it }
        onDispose { stopObserving() }
    }
    val ownName = stringResource(R.string.app_name)
    val apps = remember(context, appIds, ownName) {
        appIds?.let { notificationApps(context, it, ownName) }.orEmpty()
    }

    ScreenScaffold(title = null, topPadding = Metrics.space8) {
        AppNotificationsCard(
            apps = apps,
            activeApps = enabledChannels.keys,
            masterEnabled = masterEnabled,
            onTest = if (live.connected && live.bonded) {
                { appId, channelId -> vm.testChannelAlert(appId, channelId) }
            } else null,
        )
    }
}

@Composable
internal fun rememberEnabledChannels(): Map<String, Int> {
    val context = LocalContext.current
    var counts by remember(context) { mutableStateOf(emptyMap<String, Int>()) }
    DisposableEffect(context) {
        val stopObserving = NotifPrefs.observeEnabledChannels(context) { counts = it }
        onDispose { stopObserving() }
    }
    return counts
}

// MARK: - Strap status

@Composable
internal fun WristAlertStatus(vm: AppViewModel, master: Boolean) {
    val live by vm.live.collectAsStateWithLifecycle()
    Column(Modifier.padding(vertical = Metrics.space8)) {
        if (live.connected) {
            PillButton(
                label = uiString(R.string.l10n_notifications_settings_screen_test_buzz_deeab5ae),
                icon = Icons.Filled.GraphicEq,
                enabled = live.bonded,
                onClick = { vm.buzzWristAlert(2) },
            )
            if (!master && live.bonded) {
                Text(stringResource(R.string.notif_test_off), style = NoopType.footnote,
                     color = Palette.textSecondary, modifier = Modifier.padding(top = Metrics.space4))
            }
        } else {
            StatePill(stringResource(R.string.forge_w_strap_not_connected), tone = StrandTone.Critical)
        }
    }
}

// MARK: - App notifications

internal fun filterNotificationApps(apps: List<NotifApp>, query: String): List<NotifApp> {
    val term = query.trim()
    if (term.isEmpty()) return apps
    return apps.filter { it.name.contains(term, ignoreCase = true) || it.id.contains(term, ignoreCase = true) }
}

@Composable
private fun AppNotificationsCard(
    apps: List<NotifApp>,
    activeApps: Set<String>,
    masterEnabled: Boolean,
    onTest: ((String, String) -> Unit)?,
) {
    var query by rememberSaveable { mutableStateOf("") }
    val matches = remember(apps, query) { filterNotificationApps(apps, query) }
    val rowState = rememberSaveableStateHolder()
    Text(stringResource(R.string.notif_apps_discovery), style = NoopType.subhead, color = Palette.textSecondary)
    OutlinedTextField(
        value = query,
        onValueChange = { query = it },
        modifier = Modifier.fillMaxWidth(),
        label = { Text(stringResource(R.string.notif_search_apps)) },
        leadingIcon = { Icon(Icons.Filled.Search, contentDescription = null) },
        trailingIcon = {
            if (query.isNotEmpty()) {
                IconButton(onClick = { query = "" }) {
                    Icon(Icons.Filled.Clear, stringResource(R.string.l10n_workouts_screen_clear_search_67300d0f))
                }
            }
        },
        colors = forgeFieldColors(),
        singleLine = true,
    )
    NoopCard(padding = Metrics.space16, tint = Palette.accent) {
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(Metrics.space8)) {
            val help = when {
                matches.isEmpty() -> R.string.forge_more_no_results
                apps.size <= 1 -> R.string.notif_discovered_apps_empty
                else -> R.string.notif_app_gestures
            }
            Text(stringResource(help), style = NoopType.subhead, color = Palette.textSecondary)
            Column(Modifier.alphaIf(if (masterEnabled) 1f else Palette.disabledOpacity)) {
                matches.forEachIndexed { idx, app ->
                    key(app.id) {
                        rowState.SaveableStateProvider(app.id) {
                            AppRow(app, app.id in activeApps, masterEnabled, onTest)
                        }
                        if (idx < matches.lastIndex) RowDivider()
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun AppRow(
    app: NotifApp,
    active: Boolean,
    interactive: Boolean,
    onTest: ((String, String) -> Unit)?,
) {
    // Initialise from the saved channel choices. Subsequent edits leave the row where the user put it.
    var channelsExpanded by rememberSaveable(app.id) { mutableStateOf(active) }
    val context = LocalContext.current
    var confirmRemoval by rememberSaveable(app.id) { mutableStateOf(false) }
    val removable = app.id != context.packageName
    val removeLabel = stringResource(R.string.l10n_devices_screen_remove_e963907d)
    if (confirmRemoval) {
        AlertDialog(
            onDismissRequest = { confirmRemoval = false },
            title = { Text(stringResource(R.string.notif_remove_app, app.name)) },
            text = { Text(stringResource(R.string.notif_remove_app_detail)) },
            confirmButton = {
                TextButton(onClick = {
                    confirmRemoval = false
                    NotifPrefs.removeApp(context, app.id)
                }) { Text(removeLabel) }
            },
            dismissButton = {
                TextButton(onClick = { confirmRemoval = false }) { Text(stringResource(R.string.forge_cancel)) }
            },
        )
    }
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .minimumInteractiveComponentSize()
            .clip(RoundedCornerShape(10.dp))
            .combinedClickable(
                onClickLabel = stringResource(R.string.notif_app_channels),
                onClick = { channelsExpanded = !channelsExpanded },
                onLongClickLabel = if (removable) removeLabel else null,
                onLongClick = if (removable) ({ confirmRemoval = true }) else null,
            )
            .padding(horizontal = Metrics.space8, vertical = Metrics.space4),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Box(
            modifier = Modifier
                .size(34.dp)
                .clip(RoundedCornerShape(8.dp))
                .background(Palette.surfaceInset),
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                Icons.Filled.NotificationsActive,
                contentDescription = null,
                tint = if (active) ForgeTokens.Color.systemBlue.resolve() else Palette.textSecondary,
                modifier = Modifier.size(Metrics.iconSmall),
            )
        }

        Row(
            modifier = Modifier.weight(1f)
                .minimumInteractiveComponentSize(),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(app.name, style = NoopType.body, color = Palette.textPrimary, modifier = Modifier.weight(1f))
            Icon(
                if (channelsExpanded) Icons.Rounded.ExpandLess else Icons.Rounded.ExpandMore,
                contentDescription = null,
                tint = Palette.textSecondary,
                modifier = Modifier.size(Metrics.iconSmall),
            )
        }
    }
    if (channelsExpanded) AppChannelSettings(app.id, interactive, onTest)
}

@Composable
private fun AppChannelSettings(appId: String, interactive: Boolean, onTest: ((String, String) -> Unit)?) {
    val context = LocalContext.current
    var channels by remember(context, appId) { mutableStateOf(emptyList<WristAlertChannel>()) }
    DisposableEffect(context, appId) {
        val labels = if (appId == context.packageName) NoopWristChannels.labels(context) else emptyMap()
        val stopObserving = NotifPrefs.observeChannels(context, appId, labels) { channels = it }
        onDispose { stopObserving() }
    }
    Column(modifier = Modifier.padding(start = Metrics.space16, top = Metrics.space8, bottom = Metrics.space4)) {
        Text(stringResource(R.string.notif_app_channels), style = NoopType.subhead, color = Palette.textSecondary)
        if (channels.isEmpty()) {
            Text(stringResource(R.string.notif_app_channels_empty), style = NoopType.footnote, color = Palette.textTertiary)
        }
        channels.forEach { channel ->
            key(channel.id) {
                val label = if (channel.label.isBlank()) stringResource(R.string.notif_default_channel) else channel.label
                FormToggleRow(
                    label = label,
                    checked = channel.enabled,
                    enabled = interactive,
                    onChange = { NotifPrefs.setChannelEnabled(context, appId, channel.id, it) },
                )
                if (channel.enabled) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(Metrics.space8),
                    ) {
                        PatternMenu(channel.pattern, interactive, label) {
                            NotifPrefs.setChannelPattern(context, appId, channel.id, it)
                        }
                        if (onTest != null) TestIconButton(interactive, label) { onTest(appId, channel.id) }
                    }
                    if (channel.pattern == BuzzPattern.UntilTapped) {
                        Text(
                            stringResource(R.string.notif_until_tapped_help),
                            style = NoopType.footnote,
                            color = Palette.textTertiary,
                        )
                    }
                }
            }
        }
    }
}

// MARK: - Pattern menu (DropdownMenu replacing the macOS Menu)

@Composable
private fun BuzzPattern.localizedLabel(menu: Boolean = false): String = when (this) {
    BuzzPattern.UntilTapped -> stringResource(R.string.notif_until_tapped)
    is BuzzPattern.Custom -> if (menu) stringResource(R.string.forge_ap_custom)
        else stringResource(R.string.forge_ap_custom) + " ($count)"
    else -> pluralStringResource(R.plurals.notif_buzz_count, loops, loops)
}

@Composable
private fun CustomBuzzDialog(current: Int?, onDismiss: () -> Unit, onConfirm: (BuzzPattern) -> Unit) {
    var input by rememberSaveable { mutableStateOf(current?.toString().orEmpty()) }
    val count = BuzzPattern.parseCount(input)
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.forge_ap_custom)) },
        text = {
            OutlinedTextField(
                value = input,
                onValueChange = { if (it.all(Char::isDigit)) input = it },
                label = { Text(stringResource(R.string.notif_custom_buzz_count, BuzzPattern.MAX_PULSES)) },
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                isError = input.isNotEmpty() && count == null,
                singleLine = true,
            )
        },
        confirmButton = {
            TextButton(enabled = count != null, onClick = {
                count?.let { onConfirm(BuzzPattern.Custom(it)) }
            }) { Text(stringResource(R.string.forge_training_save)) }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text(stringResource(R.string.forge_cancel)) }
        },
    )
}

@Composable
private fun PatternMenu(
    pattern: BuzzPattern,
    enabled: Boolean,
    appName: String,
    onSelect: (BuzzPattern) -> Unit,
) {
    var expanded by remember(enabled) { mutableStateOf(false) }
    var editing by rememberSaveable(enabled) { mutableStateOf(false) }
    if (enabled && editing) {
        CustomBuzzDialog((pattern as? BuzzPattern.Custom)?.count, onDismiss = { editing = false }) {
            editing = false
            onSelect(it)
        }
    }
    val shape = RoundedCornerShape(50)
    Box {
        Row(
            modifier = Modifier
                .clip(shape)
                .background(Palette.surfaceInset)
                .border(1.dp, Palette.hairline, shape)
                .clickable(enabled = enabled) { expanded = true }
                .padding(horizontal = 10.dp, vertical = 5.dp)
                .semantics { contentDescription = uiString(R.string.l10n_notifications_settings_screen_buzz_pattern_for_appname_905a31bd, appName) },
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(5.dp),
        ) {
            Icon(
                Icons.Filled.GraphicEq,
                contentDescription = null,
                tint = Palette.textSecondary,
                modifier = Modifier.size(12.dp),
            )
            Text(pattern.localizedLabel(), style = NoopType.caption, color = Palette.textSecondary)
        }
        DropdownMenu(
            expanded = expanded,
            onDismissRequest = { expanded = false },
            modifier = Modifier.background(Palette.surfaceOverlay),
        ) {
            BuzzPattern.entries.forEach { p ->
                DropdownMenuItem(
                    text = {
                        Text(
                            p.localizedLabel(menu = true),
                            style = NoopType.body,
                            color = if (p::class == pattern::class) Palette.accent else Palette.textPrimary,
                        )
                    },
                    onClick = {
                        expanded = false
                        if (p is BuzzPattern.Custom) editing = true else onSelect(p)
                    },
                )
            }
        }
    }
}

// MARK: - Test buttons

@Composable
private fun TestIconButton(enabled: Boolean, appName: String, onClick: () -> Unit) {
    val shape = RoundedCornerShape(8.dp)
    val tint = if (enabled) Palette.accent else Palette.textTertiary
    Box(
        modifier = Modifier
            .size(28.dp)
            .clip(shape)
            .background(Palette.accent.copy(alpha = if (enabled) 0.12f else 0.04f))
            .border(1.dp, tint.copy(alpha = 0.30f), shape)
            .clickable(enabled = enabled, onClick = onClick)
            .semantics { contentDescription = uiString(R.string.l10n_notifications_settings_screen_test_appname_buzz_dbae5be3, appName) },
        contentAlignment = Alignment.Center,
    ) {
        Icon(Icons.Filled.PlayArrow, contentDescription = null, tint = tint, modifier = Modifier.size(15.dp))
    }
}

@Composable
private fun PillButton(label: String, icon: ImageVector, enabled: Boolean, onClick: () -> Unit) {
    val shape = RoundedCornerShape(50)
    val tint = if (enabled) Palette.accent else Palette.textTertiary
    Row(
        modifier = Modifier
            .clip(shape)
            .background(Palette.accent.copy(alpha = if (enabled) 0.12f else 0.04f))
            .border(1.dp, tint.copy(alpha = 0.30f), shape)
            .clickable(enabled = enabled, onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(14.dp))
        Text(label, style = NoopType.caption, color = tint)
    }
}

// MARK: - Time chip (TimePickerDialog → HH:mm). Reused by the Automations smart-alarm time too.

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun TimeChip(
    minutes: Int,
    accessibilityLabel: String,
    onPicked: (Int) -> Unit,
) {
    var showPicker by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(50)
    val hour = minutes / 60
    val minute = minutes % 60
    Text(
        text = uiString(R.string.l10n_notifications_settings_screen_02d_02d_ce23a78c, hour, minute),
        style = NoopType.number(15f),
        color = Palette.accent,
        modifier = Modifier
            .clip(shape)
            .background(Palette.surfaceInset)
            .border(1.dp, Palette.hairline, shape)
            .clickable { showPicker = true }
            .padding(horizontal = 12.dp, vertical = 6.dp)
            .semantics { contentDescription = accessibilityLabel },
    )

    if (showPicker) {
        // Material3 1.2.x has TimePicker + rememberTimePickerState but not a packaged
        // TimePickerDialog, so we wrap the picker in a plain Dialog ourselves.
        val state = rememberTimePickerState(
            initialHour = hour,
            initialMinute = minute,
            is24Hour = true,
        )
        Dialog(onDismissRequest = { showPicker = false }) {
            Column(
                modifier = Modifier
                    .clip(RoundedCornerShape(20.dp))
                    .background(Palette.surfaceOverlay)
                    .border(1.dp, Palette.hairline, RoundedCornerShape(20.dp))
                    .padding(20.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(16.dp),
            ) {
                Text(accessibilityLabel, style = NoopType.headline, color = Palette.textPrimary)
                TimePicker(
                    state = state,
                    colors = TimePickerDefaults.colors(
                        clockDialColor = Palette.surfaceInset,
                        clockDialSelectedContentColor = Palette.surfaceBase,
                        clockDialUnselectedContentColor = Palette.textPrimary,
                        selectorColor = Palette.accent,
                        periodSelectorBorderColor = Palette.hairline,
                        timeSelectorSelectedContainerColor = Palette.accentMuted,
                        timeSelectorUnselectedContainerColor = Palette.surfaceInset,
                        timeSelectorSelectedContentColor = Palette.accent,
                        timeSelectorUnselectedContentColor = Palette.textPrimary,
                    ),
                )
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.End),
                ) {
                    Text(
                        uiString(R.string.l10n_notifications_settings_screen_cancel_77dfd213),
                        style = NoopType.body,
                        color = Palette.textSecondary,
                        modifier = Modifier
                            .clip(RoundedCornerShape(50))
                            .clickable { showPicker = false }
                            .padding(horizontal = 16.dp, vertical = 8.dp),
                    )
                    Text(
                        uiString(R.string.l10n_notifications_settings_screen_set_448ab73b),
                        style = NoopType.body,
                        color = Palette.accent,
                        modifier = Modifier
                            .clip(RoundedCornerShape(50))
                            .clickable {
                                onPicked(state.hour * 60 + state.minute)
                                showPicker = false
                            }
                            .padding(horizontal = 16.dp, vertical = 8.dp),
                    )
                }
            }
        }
    }
}

// MARK: - Label + help + switch row (mirrors FormToggleRow)

@Composable
private fun FormToggleRow(
    label: String,
    help: String? = null,
    checked: Boolean,
    enabled: Boolean = true,
    onChange: (Boolean) -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .minimumInteractiveComponentSize()
            .padding(vertical = Metrics.space4),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(label, style = NoopType.body, color = Palette.textPrimary)
            if (help != null) Text(help, style = NoopType.footnote, color = Palette.textTertiary)
        }
        Spacer(Modifier.width(16.dp))
        NoopSwitch(checked = checked, onChange = onChange, enabled = enabled, label = label)
    }
}

// MARK: - Shared bits

@Composable
private fun NoopSwitch(
    checked: Boolean,
    onChange: (Boolean) -> Unit,
    enabled: Boolean = true,
    label: String,
) {
    Switch(
        checked = checked,
        onCheckedChange = onChange,
        enabled = enabled,
        colors = SwitchDefaults.colors(
            checkedThumbColor = Palette.surfaceBase,
            checkedTrackColor = Palette.accent,
            uncheckedThumbColor = Palette.textSecondary,
            uncheckedTrackColor = Palette.surfaceInset,
            uncheckedBorderColor = Palette.hairline,
        ),
        modifier = Modifier.semantics { contentDescription = label },
    )
}

@Composable
private fun RowDivider() {
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .height(1.dp)
            .padding(vertical = 4.dp)
            .background(Palette.hairline),
    )
}

/** Apply a uniform alpha to a subtree (dims disabled app rows). */
private fun Modifier.alphaIf(value: Float): Modifier = this.alpha(value)
