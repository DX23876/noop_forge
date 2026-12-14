package com.noop.ui

import com.noop.R
import com.noop.ble.LiveState
import com.noop.notif.InactivityNotifier
import com.noop.notif.NoopWristChannels
import com.noop.notif.StressCheckInNotifier
import com.noop.notif.WristAlertAccess
import androidx.lifecycle.compose.LifecycleResumeEffect
import com.noop.ui.forge.Forge
import com.noop.ui.forge.FeatureShortcut
import com.noop.ui.forge.ForgeBackdrop
import com.noop.ui.forge.ForgeSceneBackdrop
import com.noop.ui.forge.ForgeSettings
import com.noop.ui.forge.ForgeSettingsPage
import com.noop.ui.forge.Hosted
import androidx.compose.foundation.lazy.rememberLazyListState
import kotlinx.coroutines.delay
import androidx.lifecycle.viewmodel.compose.viewModel
import com.noop.ui.forge.ForgeTokens
import com.noop.ui.forge.resolve
import com.noop.ui.forge.forgeFieldColors
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.material3.OutlinedTextField
import android.app.NotificationManager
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
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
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
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.widthIn
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.produceState
import androidx.compose.ui.platform.LocalConfiguration
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.withContext
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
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
import com.noop.notif.QuietWake
import java.time.ZonedDateTime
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
    object UntilDismissed : BuzzPattern("UntilDismissed", 3)

    companion object {
        const val MAX_PULSES = 8
        val entries: List<BuzzPattern> by lazy { listOf(Single, Double, Triple, Custom(5), UntilTapped, UntilDismissed) }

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

internal fun notificationApps(
    context: Context,
    packageIds: Set<String>,
    ownName: String,
    previous: List<NotifApp> = emptyList(),
    resolve: (String) -> String = { notificationAppLabel(context.packageManager, it) },
): List<NotifApp> {
    val cached = previous.associateBy { it.id }
    val own = NotifApp(context.packageName, ownName)
    return listOf(own) + (packageIds - own.id).map { id ->
        cached[id]?.takeIf { it.name != id } ?: NotifApp(id, resolve(id))
    }.sortedWith(compareBy(String.CASE_INSENSITIVE_ORDER) { app: NotifApp -> app.name }.thenBy { it.id })
}

// MARK: - SharedPreferences store (mirrors the UserDefaults-backed Swift store)

/** Local settings keyed by package and the channel ID supplied by Android. */
internal object NotifPrefs {
    private const val FILE = "noop_notif_prefs"
    private const val APP_PREFIX = "app."
    private const val ENABLED_SUFFIX = ".enabled"
    const val ENABLE_NEW_APPS = "notif.allOtherApps"
    const val MASTER = "notif.masterEnabled"
    private const val SEEN_APPS = "notif.seenApps"
    const val FOLLOW_DND = "notif.followDnd"
    const val TAP_TO_DISMISS = "notif.tapToDismiss"
    const val WORN = "notif.onlyWhenWorn"
    const val QUIET = "notif.quietHoursEnabled"
    const val QUIET_LEAD = "notif.quietBedtimeLead"
    const val QUIET_START = "notif.quietStartMinutes"
    const val QUIET_END = "notif.quietEndMinutes"
    private const val CHANNELS_MIGRATED = "notif.channelSettingsV1"
    private const val BUILT_INS_MIGRATED = "notif.builtInWristAlertsV1"
    private const val APP_DEFAULT_PATTERN = "notif.legacyAppPattern."
    private const val NAMES = "notif.channelName."
    private const val CHOICES = "notif.channelEnabled."
    private const val PATTERNS = "notif.channelPattern."

    private fun prefs(ctx: Context): SharedPreferences {
        val prefs = ctx.applicationContext.getSharedPreferences(FILE, Context.MODE_PRIVATE)
        if (!prefs.getBoolean(CHANNELS_MIGRATED, false)) migrateChannels(prefs)
        if (!prefs.getBoolean(BUILT_INS_MIGRATED, false)) migrateBuiltIns(ctx, prefs)
        return prefs
    }

    // These cues used to buzz directly. Seed each channel once, including hidden timer variants.
    @Synchronized
    private fun migrateBuiltIns(ctx: Context, prefs: SharedPreferences) {
        if (prefs.getBoolean(BUILT_INS_MIGRATED, false)) return
        val edit = prefs.edit()
        fun seed(id: String, enabled: Boolean, pattern: BuzzPattern) {
            val suffix = "${ctx.packageName}:$id"
            if (!prefs.contains(CHOICES + suffix)) edit.putBoolean(CHOICES + suffix, enabled)
            if (!prefs.contains(PATTERNS + suffix)) edit.putString(PATTERNS + suffix, pattern.name)
        }
        val strength = when (InactivityPrefs.getInt(ctx, "inactivity.buzzLoops", 2)) {
            1 -> BuzzPattern.Single
            3 -> BuzzPattern.Triple
            4 -> BuzzPattern.Custom(4)
            else -> BuzzPattern.Double
        }
        seed(InactivityNotifier.CHANNEL_ID, InactivityPrefs.enabled(ctx), strength)
        seed(StressCheckInNotifier.CHANNEL_ID, BiofeedbackPrefs.automaticCheckIns(ctx), BuzzPattern.Single)
        val restEnabled = HapticPrefs.enabled(ctx, "haptics.liftRest")
        for (id in NoopWristChannels.restChannelIds) seed(id, restEnabled, BuzzPattern.Triple)
        edit.putBoolean(BUILT_INS_MIGRATED, true).apply()
    }

    // Main saved a pattern only when the picker changed. Otherwise use its displayed category default.
    private fun legacyAppPattern(app: String, saved: String?): BuzzPattern {
        if (saved != null) return BuzzPattern.fromStored(saved)
        return when (app) {
            "com.whatsapp", "com.google.android.apps.messaging", "com.Slack",
            "org.telegram.messenger", "com.microsoft.teams" -> BuzzPattern.Single
            "us.zoom.videomeetings" -> BuzzPattern.Triple
            else -> BuzzPattern.Double
        }
    }

    // Carry forward the effective choices for known channels once.
    @Synchronized
    private fun migrateChannels(prefs: SharedPreferences) {
        if (prefs.getBoolean(CHANNELS_MIGRATED, false)) return
        val old = prefs.all
        val appsWithChannels = old.keys.filter { it.startsWith(NAMES) }
            .mapTo(mutableSetOf()) { it.removePrefix(NAMES).substringBefore(':') }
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
                    val app = key.removePrefix(APP_PREFIX).removeSuffix(ENABLED_SUFFIX)
                    if (old[key] == true || app in appsWithChannels) seen.add(app)
                    // Main stored one switch per app, with no channel IDs. Keep its delivery
                    // pattern for discovery. Later versions already had individual channel choices.
                    if (old[key] == true && app !in appsWithChannels) {
                        val pattern = legacyAppPattern(app, old["app.$app.pattern"] as? String)
                        edit.putString(APP_DEFAULT_PATTERN + app, pattern.name)
                    }
                    edit.remove(key)
                }
                key.startsWith(APP_PREFIX) && key.endsWith(".pattern") -> edit.remove(key)
            }
        }
        edit.putStringSet(SEEN_APPS, seen).putBoolean(CHANNELS_MIGRATED, true).apply()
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

    fun legacyCallsEnabled(ctx: Context, phone: Boolean): Boolean {
        val source = if (phone) "notif.calls.phoneEnabled" else "notif.calls.voipEnabled"
        val prefs = prefs(ctx)
        return prefs.getBoolean("notif.calls.masterEnabled", false) && prefs.getBoolean(source, false)
    }

    @Synchronized
    fun rememberApp(ctx: Context, id: String, channelId: String, channelName: String? = null,
                    legacyPattern: BuzzPattern? = null) {
        if (id.isBlank()) return
        val prefs = prefs(ctx)
        val seen = prefs.getStringSet(SEEN_APPS, emptySet()).orEmpty()
        val nameKey = "$NAMES$id:$channelId"
        val oldName = prefs.getString(nameKey, null)
        val name = channelName?.takeIf { it.isNotBlank() } ?: oldName ?: channelId
        val suffix = "$id:$channelId"
        val inherited = legacyPattern?.takeIf {
            id != ctx.packageName && !prefs.contains(CHOICES + suffix) && !prefs.contains(PATTERNS + suffix)
        }
        if (id in seen && oldName == name && inherited == null) return
        val edit = prefs.edit()
        if (id !in seen) edit.putStringSet(SEEN_APPS, seen + id)
        if (oldName == null && id != ctx.packageName) {
            // Take the default once per app so later channels follow the same choice.
            val defaultPattern = if (id !in seen && prefs.getBoolean(ENABLE_NEW_APPS, false)) {
                edit.putString(APP_DEFAULT_PATTERN + id, BuzzPattern.Double.name)
                BuzzPattern.Double.name
            } else prefs.getString(APP_DEFAULT_PATTERN + id, null)
            if (inherited == null) defaultPattern?.let { pattern ->
                if (!prefs.contains(CHOICES + suffix)) edit.putBoolean(CHOICES + suffix, true)
                if (!prefs.contains(PATTERNS + suffix)) edit.putString(PATTERNS + suffix, pattern)
            }
        }
        if (inherited != null) {
            edit.putBoolean(CHOICES + suffix, true)
            edit.putString(PATTERNS + suffix, inherited.name)
        }
        if (oldName != name) edit.putString(nameKey, name)
        edit.apply()
    }

    fun observeOwnChannel(ctx: Context, id: String, onChanged: () -> Unit): () -> Unit {
        val prefs = prefs(ctx)
        val suffix = "${ctx.packageName}:$id"
        val choice = CHOICES + suffix
        val pattern = PATTERNS + suffix
        val listener = SharedPreferences.OnSharedPreferenceChangeListener { _, key ->
            if (key == null || key == choice || key == pattern) onChanged()
        }
        prefs.registerOnSharedPreferenceChangeListener(listener)
        onChanged()
        return { prefs.unregisterOnSharedPreferenceChangeListener(listener) }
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

    // The parent needs only enabled IDs. Keep the set current without rescanning all preferences per edit.
    fun observeEnabledChannels(ctx: Context, includeExternal: Boolean = true, onChanged: (Int) -> Unit): () -> Unit {
        val prefs = prefs(ctx)
        val ownPrefix = "$CHOICES${ctx.packageName}:"
        var hidden = emptySet<String>()
        val enabled = mutableSetOf<String>()
        fun tracked(key: String) = key.startsWith(if (includeExternal) CHOICES else ownPrefix)
        fun reload() {
            enabled.clear()
            prefs.all.forEach { (key, value) -> if (tracked(key) && value == true) enabled.add(key) }
        }
        fun publish() {
            onChanged(enabled.size - hidden.count { ownPrefix + it in enabled })
        }
        val listener = SharedPreferences.OnSharedPreferenceChangeListener { _, key ->
            if (key == null) {
                reload()
                publish()
            } else if (tracked(key)) {
                val changed = if (prefs.getBoolean(key, false)) enabled.add(key) else enabled.remove(key)
                if (changed) publish()
            }
        }
        prefs.registerOnSharedPreferenceChangeListener(listener)
        reload()
        val stop = NoopWristChannels.observeHidden(ctx, prefs) { hidden = it; publish() }
        return {
            stop()
            prefs.unregisterOnSharedPreferenceChangeListener(listener)
        }
    }

    private val channelOrder = compareBy(String.CASE_INSENSITIVE_ORDER) { row: WristAlertChannel -> row.label }
        .thenBy { it.id }

    private fun channelIndex(prefs: SharedPreferences, own: String, labels: Map<String, String>)
        : MutableMap<String, List<WristAlertChannel>> {
        val snapshot = prefs.all
        val names = mutableMapOf(own to labels.toMutableMap())
        for ((key, value) in snapshot) {
            if (!key.startsWith(NAMES) || value !is String) continue
            val suffix = key.removePrefix(NAMES)
            names.getOrPut(suffix.substringBefore(':')) { mutableMapOf() }
                .putIfAbsent(suffix.substringAfter(':'), value)
        }
        return names.mapValuesTo(mutableMapOf()) { (app, channels) ->
            channels.map { (id, label) ->
                val suffix = "$app:$id"
                WristAlertChannel(id, label, snapshot[CHOICES + suffix] == true,
                    BuzzPattern.fromStored(snapshot[PATTERNS + suffix] as? String))
            }.sortedWith(channelOrder)
        }
    }

    /** Subscribe on the main thread before loading so a concurrent notification cannot be lost. */
    suspend fun observeChannelIndex(
        ctx: Context,
        initialLabels: Map<String, String>,
        onChanged: (String, List<WristAlertChannel>) -> Unit,
    ): () -> Unit {
        val prefs = prefs(ctx)
        val own = ctx.packageName
        var hidden = emptySet<String>()
        var index = mutableMapOf<String, List<WristAlertChannel>>()
        fun publish(app: String) {
            val rows = index[app].orEmpty()
            onChanged(app, if (app == own) rows.filterNot { it.id in hidden } else rows)
        }
        var loading = true
        var dirty = false
        val listener = SharedPreferences.OnSharedPreferenceChangeListener { _, key ->
            val suffix = when {
                key == null -> null
                key.startsWith(NAMES) -> key.removePrefix(NAMES)
                key.startsWith(CHOICES) -> key.removePrefix(CHOICES)
                key.startsWith(PATTERNS) -> key.removePrefix(PATTERNS)
                else -> return@OnSharedPreferenceChangeListener
            }
            if (loading) {
                dirty = true
                return@OnSharedPreferenceChangeListener
            }
            if (suffix == null) {
                val previous = index.keys
                index = channelIndex(prefs, own, initialLabels)
                (previous + index.keys).forEach(::publish)
                return@OnSharedPreferenceChangeListener
            }
            val app = suffix.substringBefore(':')
            if (app != own && app !in prefs.getStringSet(SEEN_APPS, emptySet()).orEmpty()) {
                if (index.remove(app) != null) onChanged(app, emptyList())
                return@OnSharedPreferenceChangeListener
            }
            val id = suffix.substringAfter(':')
            val rows = index[app].orEmpty()
            val position = rows.indexOfFirst { it.id == id }
            val old = rows.getOrNull(position)
            val label = (if (app == own) initialLabels[id] else null) ?: prefs.getString(NAMES + suffix, null)
            val next = label?.let {
                WristAlertChannel(id, it, prefs.getBoolean(CHOICES + suffix, false),
                    BuzzPattern.fromStored(prefs.getString(PATTERNS + suffix, null)))
            }
            if (old == next) return@OnSharedPreferenceChangeListener
            index[app] = rows.toMutableList().apply {
                when {
                    next == null -> removeAt(position)
                    old == null -> add(next)
                    else -> set(position, next)
                }
                if (next != null && old?.label != next.label) sortWith(channelOrder)
            }
            publish(app)
        }
        prefs.registerOnSharedPreferenceChangeListener(listener)
        val stop = try {
            do {
                dirty = false
                index = withContext(Dispatchers.IO) { channelIndex(prefs, own, initialLabels) }
            } while (dirty)
            loading = false
            index.keys.filterNot { it == own }.forEach(::publish)
            NoopWristChannels.observeHidden(ctx, prefs) { hidden = it; publish(own) }
        } catch (error: Throwable) {
            prefs.unregisterOnSharedPreferenceChangeListener(listener)
            throw error
        }
        return {
            stop()
            prefs.unregisterOnSharedPreferenceChangeListener(listener)
        }
    }

    @Synchronized
    fun removeApp(ctx: Context, id: String) {
        val prefs = prefs(ctx)
        val seen = prefs.getStringSet(SEEN_APPS, emptySet()).orEmpty()
        val edit = prefs.edit().putStringSet(SEEN_APPS, seen - id)
        edit.remove(APP_DEFAULT_PATTERN + id)
        val prefixes = listOf("$NAMES$id:", "$CHOICES$id:", "$PATTERNS$id:")
        for (key in prefs.all.keys) {
            if (prefixes.any { key.startsWith(it) }) edit.remove(key)
        }
        edit.apply()
    }

    private fun followsActiveDnd(ctx: Context): Boolean {
        if (!getBool(ctx, FOLLOW_DND, false)) return false
        return when (ctx.getSystemService(NotificationManager::class.java)?.currentInterruptionFilter) {
            NotificationManager.INTERRUPTION_FILTER_PRIORITY,
            NotificationManager.INTERRUPTION_FILTER_ALARMS,
            NotificationManager.INTERRUPTION_FILTER_NONE -> true
            else -> false
        }
    }

    /** Channel tests ignore Quiet Hours, DND and wear, but still require an enabled, visible channel. */
    fun playablePattern(ctx: Context, appId: String, channelId: String, live: LiveState, test: Boolean): BuzzPattern? {
        if (!live.connected || !live.bonded || !channelEnabled(ctx, appId, channelId)) return null
        val allowed = if (test) getBool(ctx, MASTER, false) else canBuzz(ctx, live.worn)
        if (!allowed || (appId == ctx.packageName && NoopWristChannels.isHidden(ctx, channelId))) return null
        return channelPattern(ctx, appId, channelId)
    }

    fun tapToDismiss(ctx: Context): Boolean = getBool(ctx, TAP_TO_DISMISS, false)

    /** Read at delivery time so queued cues follow changes to wrist settings and wear state. */
    fun canBuzz(ctx: Context, worn: Boolean, at: Calendar? = null, gate: String? = null): Boolean {
        if (!getBool(ctx, MASTER, false) || (!worn && getBool(ctx, WORN, true))) return false
        return when (gate) {
            HapticPrefs.BREATHING, HapticPrefs.INTERVALS, HapticPrefs.LIVE_SESSION,
            HapticPrefs.WORKOUT, HapticPrefs.TARGET_ZONE -> true
            else -> !inQuietHours(ctx, at)
        }
    }

    fun followsSleep(ctx: Context): Boolean =
        when (NoopPrefs.of(ctx).getString(com.noop.core.CoreRhythm.KEY_QUIET_TIMES, null)) {
            "sleep" -> true
            "custom" -> false
            // Match the core for custom windows saved before the schedule picker existed.
            else -> !prefs(ctx).contains(QUIET_START) && !prefs(ctx).contains(QUIET_END)
        }

    const val LEAD_STEP = 5
    const val MAX_LEAD = 240
    fun bedtimeLead(ctx: Context): Int = getInt(ctx, QUIET_LEAD, 0).coerceIn(0, MAX_LEAD) / LEAD_STEP * LEAD_STEP

    /** The reminder lead only affects alerts. Overnight HRV recording keeps the original sleep window. */
    fun alertWindow(ctx: Context): Pair<Int, Int> {
        if (!followsSleep(ctx)) return customTimes(ctx)
        val (start, end) = sleepWindow(ctx)
        val (bedtime, wake) = withBedtimeLead(start, end, bedtimeLead(ctx))
        return bedtime to if (QuietWake.enabled(ctx)) QuietWake.deadline(bedtime, wake, QuietWake.extension(ctx)) else wake
    }

    fun sleepWindow(ctx: Context) =
        runCatching { com.noop.core.CoreRhythm.quietTimes(ctx) }.getOrNull() ?: (23 * 60 to 7 * 60)

    internal fun withBedtimeLead(start: Int, end: Int, lead: Int): Pair<Int, Int> =
        (start - lead + 1440) % 1440 to end

    private fun customTimes(ctx: Context) =
        getInt(ctx, QUIET_START, 22 * 60) to getInt(ctx, QUIET_END, 7 * 60)

    /** Quiet Hours can follow the live Android DND state or the schedule evaluated at [at]. */
    fun inQuietHours(ctx: Context, at: Calendar? = null): Boolean {
        if (!getBool(ctx, QUIET, false)) return false
        if (followsActiveDnd(ctx)) return true
        val (start, end) = alertWindow(ctx)
        val now = at?.let { it.toInstant().atZone(it.timeZone.toZoneId()) } ?: ZonedDateTime.now()
        return QuietWake.active(ctx, now, start, end)
    }

    /**
     * The quiet hours' times from the core's one resolver (`QuietHours`): the sleep window's unless the wearer set
     * their own; the stored times when the core cannot answer.
     */
    fun quietWindow(ctx: Context): Pair<Int, Int> =
        runCatching { com.noop.core.CoreRhythm.quietTimes(ctx) }.getOrNull()
            ?: customTimes(ctx)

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

private enum class StrapStatus { Disconnected, Connecting, Ready }

private fun LiveState.strapStatus() = when {
    !connected -> StrapStatus.Disconnected
    !bonded -> StrapStatus.Connecting
    else -> StrapStatus.Ready
}

@Composable
private fun rememberStrapStatus(vm: AppViewModel): StrapStatus {
    val flow = remember(vm) { vm.live.map { it.strapStatus() }.distinctUntilChanged() }
    val status by flow.collectAsStateWithLifecycle(initialValue = vm.live.value.strapStatus())
    return status
}

@Composable
fun NotificationsSettingsScreen(vm: AppViewModel, targetChannel: String? = null) {
    val context = LocalContext.current
    val status = rememberStrapStatus(vm)
    val masterEnabled = rememberWristAlertsEnabled()
    var appIds by remember(context) { mutableStateOf<Set<String>>(emptySet()) }
    DisposableEffect(context) {
        val stopObserving = NotifPrefs.observeApps(context) { appIds = it }
        onDispose { stopObserving() }
    }
    val ownName = stringResource(R.string.app_name)
    val locales = LocalConfiguration.current.locales
    val channels = remember(context, locales) { mutableStateMapOf<String, List<WristAlertChannel>>() }
    var indexed by remember(context, locales) { mutableStateOf(false) }
    LaunchedEffect(context, locales) {
        val labels = withContext(Dispatchers.IO) { NoopWristChannels.labels(context) }
        val stop = NotifPrefs.observeChannelIndex(context, labels) { app, rows ->
            if (rows.isEmpty()) channels.remove(app) else channels[app] = rows
        }
        try {
            indexed = true
            awaitCancellation()
        } finally {
            stop()
        }
    }
    // Scope cached names to this page and locale. A new package only needs one extra lookup.
    val ids = appIds
    val apps by key(context, locales) {
        produceState<List<NotifApp>>(emptyList(), ids, ownName) {
            val previous = value
            value = withContext(Dispatchers.IO) { notificationApps(context, ids, ownName, previous) }
        }
    }
    if (indexed && apps.isNotEmpty()) {
        AppNotificationsCard(
            apps = apps,
            targetChannel = targetChannel,
            channels = channels,
            masterEnabled = masterEnabled,
            onTest = if (status == StrapStatus.Ready) vm::testChannelAlert else null,
        )
    }
}

@Composable
internal fun rememberEnabledChannels(): Int {
    val context = LocalContext.current
    var counts by remember(context) { mutableStateOf(0) }
    val access = rememberNotificationAccess()
    DisposableEffect(context, access) {
        val stopObserving = NotifPrefs.observeEnabledChannels(context, access) { counts = it }
        onDispose { stopObserving() }
    }
    return counts
}

@Composable
private fun rememberNotificationAccess(): Boolean {
    val context = LocalContext.current
    var granted by remember(context) { mutableStateOf(WristAlertAccess.granted(context)) }
    LifecycleResumeEffect(context) {
        granted = WristAlertAccess.granted(context)
        onPauseOrDispose { }
    }
    return granted
}

@Composable
internal fun NotificationAccessPrompt(onDismiss: () -> Unit, launch: (Intent) -> Unit) {
    val context = LocalContext.current
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.notif_access_title)) },
        text = { Text(stringResource(R.string.notif_access_explanation)) },
        confirmButton = {
            TextButton(onClick = {
                onDismiss()
                if (!WristAlertAccess.openSettings(context, launch)) {
                    android.widget.Toast.makeText(context, R.string.notif_access_unavailable, android.widget.Toast.LENGTH_LONG).show()
                }
            }) { Text(stringResource(R.string.onboarding_cta_continue)) }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text(stringResource(R.string.forge_cancel)) }
        },
    )
}

// MARK: - Strap status

@Composable
internal fun WristAlertStatus(vm: AppViewModel) {
    val status = rememberStrapStatus(vm)
    Column(Modifier.padding(vertical = Metrics.space8)) {
        if (status != StrapStatus.Disconnected) {
            PillButton(
                label = uiString(R.string.l10n_notifications_settings_screen_test_buzz_deeab5ae),
                icon = Icons.Filled.GraphicEq,
                enabled = status == StrapStatus.Ready,
                onClick = { vm.buzzWristAlert(2) },
            )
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

internal fun ownChannelListIndex(rows: List<WristAlertChannel>, target: String): Int? {
    // The discovery header, help and NOOP app row precede its channels. NOOP is always first.
    val index = rows.indexOfFirst { it.id == target }
    return if (index < 0) null else index + 3
}

@Composable
private fun AppNotificationsCard(
    apps: List<NotifApp>,
    targetChannel: String?,
    channels: Map<String, List<WristAlertChannel>>,
    masterEnabled: Boolean,
    onTest: ((String, String) -> Unit)?,
) {
    var query by rememberSaveable { mutableStateOf("") }
    val chrome = LocalHostedChrome.current
    val gap = chrome?.rowSpacing ?: Metrics.gap
    val radius = chrome?.cardRadius ?: Metrics.cardRadius
    // Expansion belongs to the package, including when filtering or recycling off-screen rows.
    val context = LocalContext.current
    val own = context.packageName
    val access = rememberNotificationAccess()
    val matches = remember(apps, query, own, access) {
        if (access) filterNotificationApps(apps, query) else apps.filter { it.id == own }
    }
    var accessPrompt by rememberSaveable { mutableStateOf(false) }
    if (!access && accessPrompt) {
        NotificationAccessPrompt(onDismiss = { accessPrompt = false }) { context.startActivity(it) }
    }
    var enableNewApps by remember(context) {
        mutableStateOf(NotifPrefs.getBool(context, NotifPrefs.ENABLE_NEW_APPS, false))
    }
    var expandedApps by rememberSaveable {
        val active = channels.filterValues { rows -> rows.any { it.enabled } }.keys.toSet()
        mutableStateOf(if (targetChannel == null) active else active + own)
    }
    val listState = rememberLazyListState()
    var pending by rememberSaveable(targetChannel) { mutableStateOf(targetChannel) }
    var highlighted by remember { mutableStateOf<String?>(null) }
    val targetIndex = pending?.takeIf { (!access || query.isEmpty()) && own in expandedApps }?.let {
        ownChannelListIndex(channels[own].orEmpty(), it)
    }
    LaunchedEffect(targetIndex) {
        if (targetIndex != null) {
            listState.scrollToItem(targetIndex, -listState.layoutInfo.viewportSize.height / 4)
            highlighted = pending
            pending = null
        }
    }
    LaunchedEffect(highlighted) {
        if (highlighted != null) {
            delay(3000)
            highlighted = null
        }
    }
    val help = when {
        matches.isEmpty() -> R.string.forge_more_no_results
        !access || apps.size <= 1 -> R.string.notif_discovered_apps_empty
        else -> R.string.notif_app_gestures
    }
    val modifier = if (chrome == null) Modifier else Modifier.widthIn(max = chrome.maxContentWidth)
    LazyColumn(
        modifier.fillMaxSize().padding(horizontal = chrome?.horizontalPadding ?: Metrics.screenPadding),
        state = listState,
        contentPadding = androidx.compose.foundation.layout.PaddingValues(bottom = Metrics.space24),
    ) {
        item(key = "header") {
            Column(verticalArrangement = Arrangement.spacedBy(gap), modifier = Modifier.padding(bottom = gap)) {
                chrome?.header?.invoke(null, null, null)
                if (access) {
                    FormToggleRow(
                        label = stringResource(R.string.notif_enable_new_apps),
                        checked = enableNewApps,
                        enabled = masterEnabled,
                    ) { enabled ->
                        NotifPrefs.setBool(context, NotifPrefs.ENABLE_NEW_APPS, enabled)
                        enableNewApps = enabled
                    }
                    Text(stringResource(R.string.notif_apps_discovery), style = NoopType.subhead, color = Palette.textSecondary)
                    AppSearch(query) { query = it }
                }
            }
        }
        item(key = "help") {
            val shape = if (access && matches.isEmpty()) RoundedCornerShape(radius)
                else RoundedCornerShape(topStart = radius, topEnd = radius)
            Text(stringResource(help), style = NoopType.subhead, color = Palette.textSecondary,
                 modifier = Modifier.fillMaxWidth().clip(shape).frostedCardSurface(cornerRadius = 0.dp)
                     .padding(Metrics.space16))
        }
        matches.forEachIndexed { index, app ->
            val rows = channels[app.id].orEmpty()
            val interactive = masterEnabled
            val active = interactive && rows.any { it.enabled }
            val expanded = app.id in expandedApps
            val last = access && index == matches.lastIndex
            item(key = "app:${app.id}", contentType = "app") {
                AlertListRow(last && (!expanded || rows.isEmpty()), interactive) {
                    if (index > 0) RowDivider()
                    AppRow(app, active, expanded, interactive) {
                        expandedApps = if (expanded) expandedApps - app.id else expandedApps + app.id
                    }
                    if (expanded) {
                        Column(Modifier.padding(start = Metrics.space16, top = Metrics.space8)) {
                            Text(stringResource(R.string.notif_app_channels), style = NoopType.subhead, color = Palette.textSecondary)
                            if (rows.isEmpty()) {
                                Text(stringResource(R.string.notif_app_channels_empty), style = NoopType.footnote, color = Palette.textTertiary)
                            }
                        }
                    }
                }
            }
            if (expanded) {
                items(rows, key = { "channel:${app.id}:${it.id}" }, contentType = { "channel" }) { channel ->
                    val target = app.id == own && channel.id == targetChannel
                    AlertListRow(last && channel.id == rows.last().id, interactive,
                        highlighted = target && highlighted == channel.id) {
                        AppChannelRow(app.id, channel, interactive, onTest)
                        if (target && NoopWristChannels.shared(channel.id)) {
                            Text(stringResource(R.string.wrist_shared_help), style = NoopType.footnote,
                                color = Palette.textSecondary, modifier = Modifier.padding(start = Metrics.space16))
                        }
                    }
                }
            }
        }
        if (!access) {
            item(key = "notification-access") {
                AlertListRow(last = true, enabled = true) {
                    RowDivider()
                    Button(
                        onClick = { accessPrompt = true },
                        enabled = masterEnabled,
                        modifier = Modifier.fillMaxWidth().padding(top = gap),
                        colors = ButtonDefaults.buttonColors(
                            containerColor = Palette.statusWarning,
                            contentColor = DarkTokens.surfaceBase,
                        ),
                        contentPadding = androidx.compose.foundation.layout.PaddingValues(
                            horizontal = Metrics.space16, vertical = Metrics.space12,
                        ),
                    ) {
                        Icon(Icons.Filled.NotificationsActive, contentDescription = null,
                            modifier = Modifier.size(Metrics.iconSmall))
                        Spacer(Modifier.width(Metrics.space8))
                        Text(stringResource(R.string.notif_access_other_apps), style = NoopType.subhead)
                    }
                }
            }
        }
    }
}

@Composable
private fun AlertListRow(last: Boolean, enabled: Boolean, highlighted: Boolean = false, content: @Composable () -> Unit) {
    val radius = LocalHostedChrome.current?.cardRadius ?: Metrics.cardRadius
    val edge = if (last) Modifier.clip(RoundedCornerShape(bottomStart = radius, bottomEnd = radius)) else Modifier
    Column(edge.fillMaxWidth().frostedCardSurface(cornerRadius = 0.dp)
        .then(if (highlighted) Modifier.background(Palette.accent.copy(alpha = 0.18f)) else Modifier)
        .padding(horizontal = Metrics.space16).padding(bottom = if (last) Metrics.space16 else 0.dp)
        .alpha(if (enabled) 1f else Palette.disabledOpacity)) {
        content()
    }
}

@Composable
private fun AppSearch(query: String, onChange: (String) -> Unit) {
    OutlinedTextField(
        value = query,
        onValueChange = onChange,
        modifier = Modifier.fillMaxWidth(),
        label = { Text(stringResource(R.string.notif_search_apps)) },
        leadingIcon = { Icon(Icons.Filled.Search, contentDescription = null) },
        trailingIcon = {
            if (query.isNotEmpty()) {
                IconButton(onClick = { onChange("") }) {
                    Icon(Icons.Filled.Clear, stringResource(R.string.l10n_workouts_screen_clear_search_67300d0f))
                }
            }
        },
        colors = forgeFieldColors(),
        singleLine = true,
    )
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun AppRow(
    app: NotifApp,
    active: Boolean,
    channelsExpanded: Boolean,
    interactive: Boolean,
    onToggle: () -> Unit,
) {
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
                enabled = interactive,
                onClickLabel = stringResource(R.string.notif_app_channels),
                onClick = onToggle,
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
}

@Composable
internal fun WristChannelShortcut(id: String) {
    val context = LocalContext.current
    val app = context.packageName
    val master = rememberWristAlertsEnabled()
    val label = NoopWristChannels.label(id) { context.getString(it) }
    fun read() = WristAlertChannel(id, label, NotifPrefs.channelEnabled(context, app, id),
        NotifPrefs.channelPattern(context, app, id))
    var channel by remember(context, id, label) { mutableStateOf(read()) }
    DisposableEffect(context, id, label) {
        val stop = NotifPrefs.observeOwnChannel(context, id) { channel = read() }
        onDispose { stop() }
    }
    val shared = NoopWristChannels.shared(id)
    val pattern = if (channel.enabled) channel.pattern.localizedLabel() else stringResource(R.string.forge_st_off)
    val detail = when {
        !master -> stringResource(R.string.wrist_master_off)
        shared -> stringResource(R.string.wrist_shared_pattern, pattern)
        else -> pattern
    }
    FeatureShortcut(R.string.wrist_channel_link, detail = detail) { close ->
        val vm = viewModel<AppViewModel>()
        if (!master) {
            ForgeSettings(vm, onClose = close, initialPage = ForgeSettingsPage.WristAlerts)
        } else {
            ForgeSceneBackdrop(ForgeBackdrop.Sky) {
                Hosted(stringResource(R.string.fsp3_wrist_apps), close) {
                    NotificationsSettingsScreen(vm, targetChannel = id)
                }
            }
        }
    }
}

@Composable
private fun AppChannelRow(
    appId: String,
    channel: WristAlertChannel,
    interactive: Boolean,
    onTest: ((String, String) -> Unit)?,
) {
    val context = LocalContext.current
    Column(Modifier.padding(start = Metrics.space16)) {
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
            val help = when (channel.pattern) {
                BuzzPattern.UntilTapped -> R.string.notif_until_tapped_help.takeIf { NotifPrefs.tapToDismiss(context) }
                BuzzPattern.UntilDismissed -> R.string.notif_until_dismissed_help
                else -> null
            }
            if (help != null) {
                Text(
                    stringResource(help),
                    style = NoopType.footnote,
                    color = Palette.textTertiary,
                )
            }
        }
    }
}

// MARK: - Pattern menu (DropdownMenu replacing the macOS Menu)

@Composable
private fun BuzzPattern.localizedLabel(menu: Boolean = false): String = when (this) {
    BuzzPattern.UntilTapped -> stringResource(R.string.notif_until_tapped)
    BuzzPattern.UntilDismissed -> stringResource(R.string.notif_until_dismissed)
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
    val colors = Forge.colors
    val tint = if (enabled) colors.accent else colors.textTertiary
    Row(
        modifier = Modifier
            .clip(shape)
            .background(colors.accent.copy(alpha = if (enabled) 0.12f else 0.04f))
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
