package com.noop.ui.forge

import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.ErrorOutline
import androidx.compose.material.icons.rounded.ExpandMore
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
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
import com.noop.ui.StrandTone
import com.noop.ui.relativeAgoShown
import kotlinx.coroutines.flow.StateFlow
import org.json.JSONObject

/**
 * How the link and the reading are, resolved and worded in the core (`StrapReadingState`, `StrapReadingText`) for both phones:
 * the Live page's pulse, the words beside it and its details all read this one answer.
 */
internal data class StrapReadingWords(val signal: String, val title: String, val detail: String?) {
    val good: Boolean get() = signal == "good"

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
            val args = linkFacts(live, activeIsWhoop)
                .put("hasPulse", hasPulse)
                .put("worn", if (ouraWear != null) ouraWear == OuraWearState.WORN else live.worn || streams)
            return parse(runCatching { SwiftCore.call("strap.signal", args.toString()) }.getOrNull())
        }
    }
}

/** The facts about the link both answers below start from. Full pairing is `encryptedBond`, never `bonded`: a 5.0/MG sets
 *  that one over the open profile, and buzzing, alarms and sync wait for the full pairing (#69, #1635). */
private fun linkFacts(live: LiveState, activeIsWhoop: Boolean): JSONObject {
    val streams = live.connected && live.streamingLiveHR
    return JSONObject()
        .put("connected", live.connected)
        .put("trusted", if (activeIsWhoop) live.bonded || streams else streams)
        .put("fullyPaired", if (activeIsWhoop) live.encryptedBond else true)
        .put("searching", live.scanning)
}

/**
 * The link alone, in the core's words (`StrapLinkState`, `StrapReadingText.link`): every pill and row that says whether
 * the strap is there reads this, so no two screens word one link differently.
 */
internal data class StrapLinkWords(val link: String, val title: String, val detail: String) {
    /** Quiet for a strap that is simply out of reach, never red: nothing is broken (iOS `StrapLinkState.tone`). */
    val tone: StrandTone get() = when (link) {
        "connected" -> StrandTone.Positive
        "partlyPaired", "connecting" -> StrandTone.Warning
        else -> StrandTone.Neutral
    }

    companion object {
        fun parse(json: String?): StrapLinkWords? = runCatching {
            val o = JSONObject(json ?: return null)
            StrapLinkWords(o.getString("link"), o.getString("title"), o.getString("detail"))
        }.getOrNull()

        /** Null only without the core. */
        fun of(live: LiveState, activeIsWhoop: Boolean = true): StrapLinkWords? {
            if (!SwiftCore.available) return null
            val args = linkFacts(live, activeIsWhoop).put("known", live.bonded || live.encryptedBond)
            return parse(runCatching { SwiftCore.call("strap.link", args.toString()) }.getOrNull())
        }
    }
}

/** [StrapLinkWords.of], asked again only when the link changed. */
@Composable
internal fun rememberLinkWords(live: LiveState, activeIsWhoop: Boolean = true): StrapLinkWords? =
    remember(live.connected, live.bonded, live.encryptedBond, live.streamingLiveHR, live.scanning, activeIsWhoop) {
        StrapLinkWords.of(live, activeIsWhoop)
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
                    tint = if (words.good) colors.good else com.noop.ui.Palette.statusWarningForeground, modifier = Modifier.size(20.dp))
                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(words.title, style = Forge.type.headline, color = colors.text)
                    words.detail?.let { Text(it, style = Forge.type.footnote, color = colors.textSecondary) }
                }
            }
        }
    }
}

/** [StrapReadingWords.of], asked again only when one of its facts changed, not with every value the strap sends. */
@Composable
internal fun rememberReadingWords(live: LiveState, activeIsWhoop: Boolean, hasPulse: Boolean, ouraWear: OuraWearState?): StrapReadingWords? =
    remember(live.connected, live.bonded, live.encryptedBond, live.streamingLiveHR, live.worn, live.scanning,
             activeIsWhoop, hasPulse, ouraWear) { StrapReadingWords.of(live, activeIsWhoop, hasPulse, ouraWear) }

/**
 * No link yet, for whatever device is active: how it is, what helps, one button for it where there is one, and the way
 * to the devices (iOS `forgeConnectCard`). [action] is null for a device this page cannot connect.
 */
@Composable
internal fun ForgeLiveConnect(title: String, detail: String?, action: String?, enabled: Boolean, onAction: () -> Unit,
                              onManageDevices: () -> Unit) {
    val colors = Forge.colors
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(Modifier.semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
            Text(title, style = Forge.type.headline, color = colors.text)
            detail?.let { Text(it, style = Forge.type.subhead, color = colors.textSecondary) }
        }
        Spacer(Modifier.size(ForgeMetrics.space3))
        if (action != null) ForgeLiveButton(action, enabled, onAction)
        ForgeLinkRow(StudioText.t("Manage devices"), null, onClick = onManageDevices)
    }
}

/** The page's one filled button: look for the strap, or reach the ring again. */
@Composable
internal fun ForgeLiveButton(text: String, enabled: Boolean, onClick: () -> Unit) {
    val colors = Forge.colors
    Button(onClick = onClick, enabled = enabled, modifier = Modifier.fillMaxWidth().heightIn(min = ForgeMetrics.minHitTarget),
        colors = ButtonDefaults.buttonColors(containerColor = colors.accentFill, contentColor = colors.onAccent)) {
        Text(text, style = Forge.type.headline)
    }
}

/** The HRV reading's row, on the page whenever the live readings are: greyed out, with what is missing, until the strap
 *  is paired (iOS `hrvReadingRow`). */
@Composable
internal fun ForgeHrvReadingRow(enabled: Boolean, onClick: () -> Unit) {
    val colors = Forge.colors
    ForgeCard(Modifier.fillMaxWidth()) {
        Row(Modifier.fillMaxWidth().heightIn(min = ForgeMetrics.minHitTarget)
                .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
                .alpha(if (enabled) 1f else 0.45f).padding(vertical = ForgeMetrics.space1),
            verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(StudioText.t("HRV reading"), style = Forge.type.body, color = colors.text)
                Text(if (enabled) StudioText.t("Sit still for 60 seconds. Forge measures how much the time between your heartbeats varies.")
                     else StudioText.t("Works with a strap that is paired with Forge."), style = Forge.type.caption, color = colors.textSecondary)
            }
            Spacer(Modifier.width(ForgeMetrics.space2))
            Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = colors.textTertiary, modifier = Modifier.size(18.dp))
        }
    }
}

/**
 * Everything the console used to prove itself with, folded: battery, wear, pairing and sync as plain rows, the spacing
 * of the last beats and the last event for whoever looks for them, and the strap's housekeeping (iOS `ForgeLiveDetails`;
 * the housekeeping stands on iOS's Devices page).
 */
@Composable
internal fun ForgeLiveDetails(live: LiveState, packets: StateFlow<String?>, words: StrapReadingWords?, deviceName: String, activeIsWhoop: Boolean,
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
                    null, "notConnected", "searching", "connecting" -> none
                    "offWrist" -> StudioText.t("No")
                    else -> StudioText.t("Yes")
                })
                DetailRow(StudioText.t("Pairing"), when {
                    !activeIsWhoop || live.encryptedBond -> StudioText.t("Complete")
                    live.bonded -> StudioText.t("Pulse only")
                    else -> none
                })
                DetailRow(StudioText.t("Last sync"), if (live.backfilling) com.noop.core.CoreCatchUp.line(StudioText.t("Fetching data"), live.historyCatchUp)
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
                    Text(StudioText.t("Recent intervals: %@ ms", beats.takeLast(5).joinToString(" · ")), style = Forge.type.caption,
                         color = colors.textTertiary)
                }
                val packet by packets.collectAsState()
                DetailRow(StudioText.t("Last packet"), if (full) packet ?: none else none)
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
