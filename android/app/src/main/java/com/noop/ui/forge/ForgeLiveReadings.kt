package com.noop.ui.forge

import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.ErrorOutline
import androidx.compose.material.icons.rounded.ExpandMore
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.noop.ble.LiveState
import com.noop.core.StudioText
import com.noop.core.SwiftCore
import com.noop.oura.OuraWearState
import com.noop.ui.LiquidThread
import com.noop.ui.LiveConsoleReadout
import com.noop.ui.relativeAgoShown
import org.json.JSONObject

/**
 * How the link and the reading are, resolved and worded in the core (`StrapReadingState`, `StrapReadingText`) for both phones:
 * the Live page's pulse, the words beside it and its details all read this one answer.
 */
internal data class StrapReadingWords(val signal: String, val title: String, val detail: String?) {
    val good: Boolean get() = signal == "good"
    val linked: Boolean get() = signal != "notConnected"

    companion object {
        fun parse(json: String?): StrapReadingWords? = runCatching {
            val o = JSONObject(json ?: return null)
            StrapReadingWords(o.getString("signal"), o.getString("title"),
                if (o.isNull("detail")) null else o.getString("detail"))
        }.getOrNull()

        /** Null only without the core. */
        fun of(live: LiveState, activeIsWhoop: Boolean, hasPulse: Boolean, ouraWear: OuraWearState?): StrapReadingWords? {
            if (!SwiftCore.available) return null
            val streams = live.connected && live.streamingLiveHR
            val args = JSONObject()
                .put("connected", live.connected)
                .put("trusted", if (activeIsWhoop) live.bonded || streams else streams)
                .put("fullyPaired", if (activeIsWhoop) live.encryptedBond else true)
                .put("hasPulse", hasPulse)
                .put("worn", if (ouraWear != null) ouraWear == OuraWearState.WORN else live.worn || streams)
                .put("searching", live.scanning)
            return parse(runCatching { SwiftCore.call("strap.signal", args.toString()) }.getOrNull())
        }
    }
}

/**
 * The pulse now as the page's one large figure, its last minutes as a trace, and whether it can be believed, with the
 * step that helps when it cannot (iOS `ForgeLiveHero`).
 */
@Composable
internal fun ForgeLiveHero(bpm: Int?, words: StrapReadingWords?) {
    val colors = Forge.colors
    val tint = if (bpm == null) colors.textTertiary else colors.heart
    // What arrived since the page opened; only for the trace.
    val trace = remember { mutableStateListOf<Double>() }
    LaunchedEffect(bpm) {
        if (bpm == null) return@LaunchedEffect
        trace += bpm.toDouble()
        if (trace.size > 100) trace.removeAt(0)
    }
    ForgeCard(Modifier.fillMaxWidth()) {
        val spoken = if (bpm == null) StudioText.t("Heart rate not available") else StudioText.t("Heart rate %lld beats per minute", bpm)
        Row(Modifier.clearAndSetSemantics { contentDescription = spoken }, verticalAlignment = Alignment.Bottom,
            horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(bpm?.toString() ?: "—", style = forgeFigureStyle(64f), color = tint, modifier = Modifier.alignByBaseline())
            Text("bpm", style = Forge.type.subhead, color = colors.textSecondary, modifier = Modifier.alignByBaseline())
        }
        if (trace.size >= 2) {
            Spacer(Modifier.size(ForgeMetrics.space3))
            LiquidThread(trace.toList(), tint = tint, height = 56.dp, modifier = Modifier.fillMaxWidth())
        }
        if (words != null) {
            Spacer(Modifier.size(ForgeMetrics.space3))
            Row(Modifier.semantics(mergeDescendants = true) {}, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                Icon(if (words.good) Icons.Rounded.CheckCircle else Icons.Rounded.ErrorOutline, contentDescription = null,
                    tint = if (words.good) colors.charge else com.noop.ui.Palette.statusWarningForeground, modifier = Modifier.size(20.dp))
                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(words.title, style = Forge.type.headline, color = colors.text)
                    words.detail?.let { Text(it, style = Forge.type.footnote, color = colors.textSecondary) }
                }
            }
        }
    }
}

/** No link yet: how it is, what helps, one button for it and the way to the devices (iOS `forgeConnectCard`). */
@Composable
internal fun ForgeLiveConnect(words: StrapReadingWords?, scanning: Boolean, onConnect: () -> Unit, onManageDevices: () -> Unit) {
    val colors = Forge.colors
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(Modifier.semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
            Text(words?.title ?: StudioText.t("Not connected"), style = Forge.type.headline, color = colors.text)
            words?.detail?.let { Text(it, style = Forge.type.subhead, color = colors.textSecondary) }
        }
        Spacer(Modifier.size(ForgeMetrics.space3))
        Button(onClick = onConnect, enabled = !scanning, modifier = Modifier.fillMaxWidth().heightIn(min = ForgeMetrics.minHitTarget),
            colors = ButtonDefaults.buttonColors(containerColor = colors.accent, contentColor = colors.onAccent)) {
            Text(if (scanning) StudioText.t("Searching…") else StudioText.t("Scan & connect"), style = Forge.type.headline)
        }
        ForgeLinkRow(StudioText.t("Manage devices"), null, onClick = onManageDevices)
    }
}

/**
 * Everything the console used to prove itself with, folded: battery, wear, pairing and sync as plain rows, the spacing
 * of the last beats and the last event for whoever looks for them, and the strap's housekeeping (iOS `ForgeLiveDetails`;
 * the housekeeping stands on iOS's Devices page).
 */
@Composable
internal fun ForgeLiveDetails(live: LiveState, words: StrapReadingWords?, deviceName: String, activeIsWhoop: Boolean,
                              ouraBatteryPct: Int?, rmssd: Double?, maxHr: Int, zone5Bpm: Int, canSync: Boolean,
                              onSync: () -> Unit, onBuzz: (() -> Unit)?, onRefresh: () -> Unit, onManageDevices: () -> Unit) {
    val colors = Forge.colors
    var open by remember { mutableStateOf(false) }
    val none = StudioText.t("Not yet")
    val full = live.connected && live.bonded
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(Modifier.animateContentSize(), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            val fold = if (open) StudioText.t("Expanded") else StudioText.t("Collapsed")
            Row(Modifier.fillMaxWidth().heightIn(min = ForgeMetrics.minHitTarget)
                    .clickable(role = Role.Button) { open = !open }.semantics { stateDescription = fold },
                verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(StudioText.t("Details"), style = Forge.type.headline, color = colors.text)
                    Text(StudioText.t("Battery, last sync and the raw signal"), style = Forge.type.caption, color = colors.textSecondary)
                }
                Icon(Icons.Rounded.ExpandMore, contentDescription = null, tint = colors.textTertiary,
                    modifier = Modifier.size(20.dp).rotate(if (open) 180f else 0f))
            }
            if (open) {
                DetailRow(StudioText.t("Device"), deviceName)
                val level = LiveConsoleReadout.batteryPercent(activeIsWhoop, live.batteryPct, ouraBatteryPct)?.let { "$it%" }
                DetailRow(StudioText.t("Battery"), when {
                    level == null -> none
                    live.charging == true -> "$level · " + StudioText.t("Charging")
                    else -> level
                })
                DetailRow(StudioText.t("Worn"), when (words?.signal) {
                    null, "notConnected", "connecting" -> none
                    "offWrist" -> StudioText.t("No")
                    else -> StudioText.t("Yes")
                })
                DetailRow(StudioText.t("Pairing"), when {
                    !activeIsWhoop || live.encryptedBond -> StudioText.t("Complete")
                    live.bonded -> StudioText.t("Pulse only")
                    else -> none
                })
                DetailRow(StudioText.t("Last sync"), if (live.backfilling) StudioText.t("Fetching data")
                    else live.lastSyncAt?.let { relativeAgoShown(it) } ?: StudioText.t("Never"))
                val problem = remember(live.lastSyncError) { live.lastSyncError?.text() }
                if (problem != null && !live.backfilling) {
                    Text(problem, style = Forge.type.footnote, color = com.noop.ui.Palette.statusWarningForeground)
                }
                DetailRow(StudioText.t("Highest heart rate"), "$maxHr bpm")
                DetailRow(StudioText.t("Top zone starts at"), "$zone5Bpm bpm")
                HorizontalDivider(color = colors.divider)
                DetailRow(StudioText.t("Time between beats"), live.rr.lastOrNull()?.let { "$it ms" } ?: none)
                if (rmssd != null) DetailRow(StudioText.t("HRV right now"), "${Math.round(rmssd)} ms")
                val beats = live.rrRecent.takeLast(18)
                if (beats.size >= 2) {
                    LiquidThread(beats.map { it.toDouble() }, tint = colors.charge, height = 44.dp, modifier = Modifier.fillMaxWidth())
                }
                DetailRow(StudioText.t("Last event"), if (full) live.lastEvent ?: none else none)
                HorizontalDivider(color = colors.divider)
                Column {
                    if (canSync) ForgeLinkRow(StudioText.t("Sync now"), null, busy = live.backfilling, onClick = onSync)
                    if (full) ForgeLinkRow(StudioText.t("Refresh battery"), null, onClick = onRefresh)
                    if (full && onBuzz != null) ForgeLinkRow(StudioText.t("Buzz strap"), null, onClick = onBuzz)
                    ForgeLinkRow(StudioText.t("Manage devices"), null, onClick = onManageDevices)
                }
            }
        }
    }
}

@Composable
private fun DetailRow(label: String, value: String) {
    Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}) {
        Text(label, style = Forge.type.subhead, color = Forge.colors.textSecondary, modifier = Modifier.weight(1f))
        Spacer(Modifier.width(ForgeMetrics.space3))
        Text(value, style = Forge.type.subhead, color = Forge.colors.text, textAlign = TextAlign.End)
    }
}
