package com.noop.ui.forge

import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.content.ContextWrapper
import android.os.Build
import android.view.WindowManager
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Lock
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.noop.BuildConfig
import com.noop.core.CoreForeground
import com.noop.core.StudioText
import com.noop.ui.NoopPrefs

/**
 * What can be locked. The first three are locked until the wearer takes the lock off; the cycle and the health records had none, so
 * there it is only offered. The names are the iPhone's (`PrivateArea`).
 */
internal enum class PrivateArea(val dest: MoreDest, val lockedByDefault: Boolean) {
    sober(MoreDest.Sober, true), medication(MoreDest.Medication, true), bodyScan(MoreDest.BodyScan, true),
    cycle(MoreDest.Cycle, false), healthRecords(MoreDest.Biomarkers, false);

    val key: String get() = "lock.$name"
}

/**
 * The lock of the private pages: the phone's own check (finger, face or the phone's code), once per area until the app leaves the
 * screen, and nothing of a private page in the overview of recent apps. The settings stay on this phone and are not in a backup: a
 * new phone locks again by itself.
 *
 * Analysis migration required: no. Presentation only.
 */
internal object PrivateLock {
    private var opened by mutableStateOf(emptySet<PrivateArea>())
    /** Counts a changed lock, for the pages that show it. */
    private var changes by mutableIntStateOf(0)
    /** The phone's check lies over the app, which is no reason to lock again. */
    private var checking = false
    private var showing = 0

    init {
        CoreForeground.addBackgroundListener { if (!checking) opened = emptySet() }
    }

    fun isLocked(context: Context, area: PrivateArea): Boolean {
        changes
        return NoopPrefs.of(context).getBoolean(area.key, area.lockedByDefault)
    }

    /** The photo tools cannot answer the phone's check: the demo opens the pages, [ForgeDemoStart.EXTRA_LOCKED] shows the lock. */
    fun isOpen(context: Context, area: PrivateArea): Boolean =
        !isLocked(context, area) || area in opened || (BuildConfig.ENABLE_DEMO && !ForgeDemoStart.locked)

    fun open(area: PrivateArea) { opened = opened + area }

    /** Who may take a lock off without the check: whoever just passed it, or nobody can on a phone without a code. */
    fun needsCheck(context: Context, area: PrivateArea): Boolean = area !in opened && hasCode(context)

    fun setLocked(context: Context, area: PrivateArea, on: Boolean) {
        NoopPrefs.of(context).edit().putBoolean(area.key, on).apply()
        // Locked just now: the next visit asks.
        if (on) opened = opened - area
        changes++
    }

    fun hasCode(context: Context): Boolean = context.getSystemService(KeyguardManager::class.java)?.isDeviceSecure == true

    fun checkStarts() { checking = true }

    fun checkEnds(passed: Boolean) {
        checking = false
        // The app may have been left from inside the check.
        if (!passed) opened = emptySet()
    }

    /** While a private page is on the screen, the overview of recent apps shows none of it. */
    fun showed(activity: Activity?) { if (showing++ == 0) cover(activity, true) }
    fun hid(activity: Activity?) { if (showing > 0 && --showing == 0) cover(activity, false) }

    private fun cover(activity: Activity?, on: Boolean) {
        if (activity == null) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) activity.setRecentsScreenshotEnabled(!on)
        // Older phones know only the flag that also keeps the wearer from taking a picture; the demo needs its pictures.
        else if (BuildConfig.ENABLE_DEMO) Unit
        else if (on) activity.window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        else activity.window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }
}

private tailrec fun Context.activity(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.activity()
    else -> null
}

/** The phone's own check as a function to call; [onDone] hears whether it passed. False at once on a phone without a code. */
@Composable
internal fun rememberPhoneCheck(onDone: (Boolean) -> Unit): () -> Boolean {
    val context = LocalContext.current
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
        val passed = result.resultCode == Activity.RESULT_OK
        PrivateLock.checkEnds(passed)
        onDone(passed)
    }
    return {
        // The system's own screen; it takes finger or face where the phone has them set up.
        @Suppress("DEPRECATION")
        val screen = context.getSystemService(KeyguardManager::class.java)
            ?.createConfirmDeviceCredentialIntent(StudioText.t("Open your private pages"), null)
        if (screen == null) false else {
            PrivateLock.checkStarts()
            runCatching { launcher.launch(screen) }.onFailure { PrivateLock.checkEnds(false) }.isSuccess
        }
    }
}

/** Something private is on the screen as long as this is composed: the overview of recent apps shows none of it. */
@Composable
internal fun PrivateOnScreen() {
    val context = LocalContext.current
    DisposableEffect(Unit) {
        val activity = context.activity()
        PrivateLock.showed(activity)
        onDispose { PrivateLock.hid(activity) }
    }
}

/**
 * The lock in front of a private page. The page itself is not built before the check passed, so nothing of it is read or drawn.
 */
@Composable
internal fun ForgePrivateGate(area: PrivateArea, onBack: () -> Unit, content: @Composable () -> Unit) {
    val context = LocalContext.current
    if (PrivateLock.isOpen(context, area)) {
        PrivateOnScreen()
        content()
        return
    }
    var noCode by remember { mutableStateOf(!PrivateLock.hasCode(context)) }
    var asked by rememberSaveable { mutableStateOf(false) }
    val check = rememberPhoneCheck { if (it) PrivateLock.open(area) }
    fun ask() { noCode = !check() && !PrivateLock.hasCode(context) }
    // Asked once by itself; after a no the button asks again.
    LaunchedEffect(Unit) { if (!asked && !noCode) { asked = true; ask() } }
    ForgePlainPage(area.dest.pageTitle(), onBack) {
        ForgeCard(Modifier.fillMaxWidth()) {
            androidx.compose.foundation.layout.Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2), verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Rounded.Lock, contentDescription = null, tint = Forge.colors.text, modifier = Modifier.size(20.dp))
                    Text(StudioText.t("This page is locked"), Modifier.semantics { heading() }, style = Forge.type.headline, color = Forge.colors.text)
                }
                ForgeQuietText(StudioText.t(
                    if (noCode) "This phone has no code, so it cannot check that it is you. Set a code in the phone's settings to lock this page."
                    else "Only you should see it. Open it with your finger, your face or the code of this phone."))
                ForgeCardButtons(StudioText.t(if (noCode) "Open without a lock" else "Open")) { if (noCode) PrivateLock.open(area) else ask() }
            }
        }
    }
}

/**
 * A private page behind its switch and its lock. While the switch is off the page is Extras, where it can be turned on: so an old
 * way in never leads to a page the wearer has not asked for. The photo tools' start routes open the page itself.
 */
@Composable
internal fun ForgeSwitchedPage(area: PrivateArea, viewModel: com.noop.ui.AppViewModel, onBack: () -> Unit, onOpen: (MoreDest) -> Unit, content: @Composable () -> Unit) {
    val context = LocalContext.current
    val isOn = when (area) {
        PrivateArea.sober -> ForgeExtras.isOn(context, ForgeExtras.SOBER)
        PrivateArea.medication -> ForgeExtras.isOn(context, ForgeExtras.MEDICATION)
        PrivateArea.bodyScan, PrivateArea.cycle, PrivateArea.healthRecords -> true
    } || ForgeDemoStart.requested(context)
    if (isOn) ForgePrivateGate(area, onBack, content) else ForgeExtrasPage(viewModel, onBack, onOpen)
}
