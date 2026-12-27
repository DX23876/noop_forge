package com.noop.ui.forge

import android.content.Context
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.EmojiPeople
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import com.noop.ui.NoopPrefs

/**
 * The switches of the Extras page: what a person has to want before the app shows anything of it. Off until the wearer turns one on;
 * off again hides the matter and deletes nothing. The keys are the iPhone's (`ExtraFeatures`) and a backup's. The cycle keeps its
 * own switches; Extras is a second door to them.
 *
 * Analysis migration required: no. Presentation only.
 */
internal object ForgeExtras {
    const val SOBER = "extras.sober"
    const val MEDICATION = "extras.medication"
    const val FIGURE = "extras.figure"
    /** Forgecore stands under Experiments, not under Extras. */
    const val FORGECORE = "experiments.forgecore"

    private var changes by mutableIntStateOf(0)

    /** Read in a composition, it is drawn again when a switch is flipped. */
    fun isOn(context: Context, key: String): Boolean {
        changes
        return NoopPrefs.of(context).getBoolean(key, false)
    }

    fun set(context: Context, key: String, on: Boolean) {
        NoopPrefs.of(context).edit().putBoolean(key, on).apply()
        changes++
        // Off, nothing is reminded of and the journal asks for its medicines again.
        if (key == MEDICATION) com.noop.notif.MedicationReminder.refreshSoon(context)
    }

    /** A switch that lives elsewhere (the cycle's) was flipped. */
    fun changed() { changes++ }
}

/**
 * Extras: the one place for what a person has to want first. Only what is built is offered ([pageReady]), so nobody is shown a
 * switch without a page behind it.
 */
@Composable
internal fun ForgeExtrasPage(viewModel: AppViewModel, onBack: () -> Unit, onOpen: (MoreDest) -> Unit) {
    val context = LocalContext.current
    val sober = pageReady("sober"); val medication = pageReady("medication"); val figure = pageReady("figure"); val bodyScan = pageReady("bodyScan")
    val cycleOn by viewModel.cycleTrackingEnabled.collectAsState()
    val cycleHidden by viewModel.cycleAwarenessHidden.collectAsState()
    val cycle = cycleOn && !cycleHidden
    val cycleOffered = pageSwitches(context).cycleOffered

    @Composable
    fun Switched(dest: MoreDest, text: String, key: String) =
        ForgeExtraRow(dest.icon, dest.menuHue, dest.pageTitle(), StudioText.t(text), ForgeExtras.isOn(context, key), { onOpen(dest) }) { ForgeExtras.set(context, key, it) }

    val rows = buildList<@Composable () -> Unit> {
        if (sober) add { Switched(MoreDest.Sober, "Counts the days since you stopped something. Nobody else sees it.", ForgeExtras.SOBER) }
        if (medication) add { Switched(MoreDest.Medication, "Your medicines with their times, a reminder and a tick when taken.", ForgeExtras.MEDICATION) }
        if (cycleOffered) add {
            ForgeExtraRow(MoreDest.Cycle.icon, MoreDest.Cycle.menuHue, MoreDest.Cycle.pageTitle(),
                          StudioText.t("Reads a rough cycle phase from your skin temperature at night. Not for contraception."), cycle, { onOpen(MoreDest.Cycle) }) { on ->
                // The same switches as on the Health page. On also brings back a cycle card hidden there.
                if (on) viewModel.setCycleAwarenessHidden(false)
                viewModel.setCycleTrackingEnabled(on)
                ForgeExtras.changed()
            }
        }
        if (figure) add {
            ForgeExtraRow(Icons.Rounded.EmojiPeople, MenuHue.orange, StudioText.t("The figure"),
                          StudioText.t("A small person on Today who stands the way you are doing."), ForgeExtras.isOn(context, ForgeExtras.FIGURE), null) {
                ForgeExtras.set(context, ForgeExtras.FIGURE, it)
            }
        }
    }
    // Only what the wearer uses can be locked here; the health records belong to everybody.
    val lockable = PrivateArea.entries.filter {
        when (it) {
            PrivateArea.sober -> sober && ForgeExtras.isOn(context, ForgeExtras.SOBER)
            PrivateArea.medication -> medication && ForgeExtras.isOn(context, ForgeExtras.MEDICATION)
            PrivateArea.bodyScan -> bodyScan
            PrivateArea.cycle -> cycleOffered && cycle
            PrivateArea.healthRecords -> true
        }
    }

    ForgePlainPage(MoreDest.Extras.pageTitle(), onBack) {
        Text(StudioText.t("Things not everyone needs. Turn on what you want to use. Turning one off hides it and deletes nothing."),
             style = Forge.type.subhead, color = Forge.sceneInk.secondary)
        if (rows.isNotEmpty()) ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
            Column { rows.forEachIndexed { i, row -> if (i > 0) HubDivider(MenuRowLabelInset); row() } }
        }
        LockSwitches(lockable)
    }
}

@Composable
private fun LockSwitches(areas: List<PrivateArea>) {
    val context = LocalContext.current
    var noCode by remember { mutableStateOf(false) }
    var freed by remember { mutableStateOf<PrivateArea?>(null) }
    val check = rememberPhoneCheck { passed ->
        freed?.takeIf { passed }?.let { PrivateLock.setLocked(context, it, false) }
        freed = null
    }
    SettingsCard(title = StudioText.t("Lock"),
                 blurb = StudioText.t(if (noCode) "This phone has no code, so nothing can be locked. Set a code in the phone's settings."
                                      else "A locked page opens with your finger, your face or the code of this phone. The overview of recent apps shows nothing of it.")) {
        areas.forEachIndexed { i, area ->
            if (i > 0) RowDivider()
            ToggleRow(area.dest.pageTitle(), null, PrivateLock.isLocked(context, area)) { on ->
                noCode = !PrivateLock.hasCode(context)
                when {
                    on -> if (!noCode) PrivateLock.setLocked(context, area, true)
                    // Taking a lock off needs the check, else anybody holding the phone could do it.
                    PrivateLock.needsCheck(context, area) -> { freed = area; check() }
                    else -> PrivateLock.setLocked(context, area, false)
                }
            }
        }
    }
}
