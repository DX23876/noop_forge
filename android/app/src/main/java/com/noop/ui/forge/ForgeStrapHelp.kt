package com.noop.ui.forge

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.OpenInNew
import androidx.compose.material.icons.rounded.BatterySaver
import androidx.compose.material.icons.rounded.Bluetooth
import androidx.compose.material.icons.rounded.BugReport
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.RadioButtonUnchecked
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.Sensors
import androidx.compose.material.icons.rounded.SettingsInputAntenna
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.ble.BackgroundHealth
import com.noop.ble.StrapRadio
import com.noop.core.CoreAnswer
import com.noop.core.CoreStrapHelp
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject

/*
 * The connection help (iOS `StrapHelpList`): what is wrong, the steps from easy to laborious with the next one open, and
 * the report when none helped. The judgement and every word are the core's (`strap.help`, `StrapHelpPage`); this only draws
 * them and presses the buttons the app has already.
 *
 * Analysis migration required: no.
 */

/** The core's `StrapHelpPage`. */
internal data class StrapHelpWords(
    val reason: String?, val radio: String?, val text: String, val detail: String?, val steps: List<Step>, val next: String?,
    val progress: String?, val nothingHelped: String?, val report: String?,
) {
    data class Step(val step: String, val title: String, val detail: String, val done: Boolean, val seen: Boolean, val note: String?,
                    val action: String?, val button: String?)

    companion object {
        private fun JSONObject.text(k: String) = if (!has(k) || isNull(k)) null else optString(k)

        fun parse(o: JSONObject): StrapHelpWords? = runCatching {
            val steps = o.getJSONArray("steps")
            StrapHelpWords(
                reason = o.text("reason"), radio = o.text("radio"), text = o.getString("text"), detail = o.text("detail"),
                steps = (0 until steps.length()).map { i ->
                    val s = steps.getJSONObject(i)
                    Step(s.getString("step"), s.getString("title"), s.getString("detail"), s.getBoolean("done"), s.getBoolean("seen"),
                         s.text("note"), s.text("action"), s.text("button"))
                },
                next = o.text("next"), progress = o.text("progress"), nothingHelped = o.text("nothingHelped"), report = o.text("report"),
            )
        }.getOrNull()
    }
}

@Suppress("UNUSED_PARAMETER")
@Composable
internal fun ForgeStrapHelpPage(viewModel: AppViewModel, onBack: () -> Unit, onOpen: (MoreDest) -> Unit) {
    BackHandler(onBack = onBack)
    val context = LocalContext.current
    val view = LocalView.current
    val scope = rememberCoroutineScope()
    val live = rememberLive(viewModel) { it.steady() }
    val whoop by viewModel.activeIsWhoop.collectAsState()
    val radio = com.noop.ui.rememberStrapRadio()
    var page by remember { mutableStateOf<StrapHelpWords?>(null) }
    var failed by remember { mutableStateOf(false) }
    var again by remember { mutableIntStateOf(0) }
    val now by rememberUpdatedState(live)

    suspend fun facts(): JSONObject = withContext(Dispatchers.IO) {
        com.noop.core.CoreRead.open(context)
        strapFacts(viewModel, now, whoop).also(viewModel.ble::putPairingSeen)
            // The phones known to end apps in the background, as in the strap settings.
            .put("backgroundLimited", BackgroundHealth.isAggressiveVendor() && !BackgroundHealth.isBatteryExempt(context))
    }
    fun show(answer: CoreAnswer) {
        val read = answer.json?.let(StrapHelpWords::parse)
        if (read != null) page = read
        failed = read == null
    }
    // Every ten seconds: whoever stands here holds the strap in hand and waits for the tick.
    LaunchedEffect(live.connected, live.scanning, live.batteryPct, live.charging, whoop, radio, again) {
        while (true) {
            show(CoreStrapHelp.read(context, facts()))
            delay(10_000)
        }
    }

    ForgePlainPage(MoreDest.StrapHelp.pageTitle(), onBack) {
        Text(StudioText.t("Step by step when your strap does not connect."), style = Forge.type.subhead, color = Forge.sceneInk.secondary)
        val shown = page
        if (shown == null) {
            if (failed) ForgeCard(Modifier.fillMaxWidth()) { ForgeStateLine(ForgeShown.Failed { again++; Unit }) } else ForgePageLoading(cards = 2)
        } else {
            HelpVerdict(shown)
            if (shown.steps.isNotEmpty()) ForgeCard(Modifier.fillMaxWidth()) {
                var open by remember { mutableStateOf(emptySet<String>()) }
                shown.steps.forEachIndexed { i, step ->
                    if (i > 0) RowDivider()
                    HelpStepRow(viewModel, shown, step, isOpen = step.step == shown.next || step.step in open,
                                onToggle = { open = if (step.step in open) open - step.step else open + step.step },
                                onTick = {
                                    ForgeHaptic.SELECTION.play(view)
                                    scope.launch { show(CoreStrapHelp.tick(context, facts(), step.step, !step.done)) }
                                })
                }
            }
            if (shown.nothingHelped == null) shown.report?.let { ForgeTextAction(it) { openReport() } }
        }
    }
}

/** Settings, Help: the report is made there and shows itself before it goes anywhere. */
private fun openReport() = ForgeHelpRequest.open("settingsHelp")

@Composable
private fun HelpVerdict(page: StrapHelpWords) {
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                Icon(if (page.reason == null) Icons.Rounded.CheckCircle else Icons.Rounded.SettingsInputAntenna, null,
                     tint = if (page.reason == null) ForgeTokens.StrandPalette.statusPositive.resolve() else Forge.colors.textSecondary,
                     modifier = Modifier.size(24.dp))
                Text(page.text, style = Forge.type.title2.copy(fontWeight = FontWeight.Bold), color = Forge.colors.text,
                     modifier = Modifier.weight(1f).semantics { heading() })
            }
            (page.nothingHelped ?: page.detail)?.let { Text(it, style = Forge.type.body, color = Forge.colors.textSecondary) }
            page.progress?.let { Text(it, style = Forge.type.subhead, color = Forge.colors.textSecondary) }
            if (page.nothingHelped != null) page.report?.let { PillButton(Icons.Rounded.BugReport, it) { openReport() } }
        }
    }
}

@Composable
private fun HelpStepRow(viewModel: AppViewModel, page: StrapHelpWords, step: StrapHelpWords.Step, isOpen: Boolean,
                        onToggle: () -> Unit, onTick: () -> Unit) {
    val next = step.step == page.next
    val state = StudioText.t(if (step.done) "Done" else "Not done yet")
    val opened = StudioText.t(if (isOpen) "Expanded" else "Closed")
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        // What the app sees for itself cannot be ticked by hand.
        Box(Modifier.size(48.dp)
                .then(if (step.seen) Modifier else Modifier.toggleable(value = step.done, role = Role.Checkbox) { onTick() })
                .semantics { contentDescription = step.title; stateDescription = state },
            contentAlignment = Alignment.Center) {
            Icon(if (step.done) Icons.Rounded.CheckCircle else Icons.Rounded.RadioButtonUnchecked, null,
                 tint = if (step.done) ForgeTokens.StrandPalette.statusPositive.resolve() else Forge.colors.textTertiary,
                 modifier = Modifier.size(24.dp))
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            Column(Modifier.fillMaxWidth()
                       .then(if (next) Modifier else Modifier.clickable(role = Role.Button, onClick = onToggle).semantics { stateDescription = opened })
                       .heightIn(min = 48.dp), verticalArrangement = Arrangement.Center) {
                if (next) Text(StudioText.t("Next step"), style = Forge.type.footnote, color = Forge.colors.accent)
                Text(step.title, style = if (next) Forge.type.body.copy(fontWeight = FontWeight.SemiBold) else Forge.type.body,
                     color = if (step.done) Forge.colors.textSecondary else Forge.colors.text)
            }
            if (isOpen) {
                Text(step.detail, style = Forge.type.subhead, color = Forge.colors.textSecondary)
                step.note?.let { Text(it, style = Forge.type.footnote, color = Forge.colors.textTertiary) }
                if (!step.done) step.button?.let { HelpStepButton(viewModel, page.radio, step.action, it, main = next) }
            }
        }
    }
}

/** One solid button on the page, the next step's; a step opened by hand has the quiet one. */
@Composable
private fun HelpStepButton(viewModel: AppViewModel, radio: String?, action: String?, label: String, main: Boolean) {
    val context = LocalContext.current
    val uri = LocalUriHandler.current
    val connect = com.noop.ui.rememberRequestScan { viewModel.connect() }
    val fixBluetooth = com.noop.ui.rememberStrapRadioFix(when (radio) {
        "off" -> StrapRadio.OFF
        "notAllowed" -> StrapRadio.NOT_ALLOWED
        else -> StrapRadio.UNKNOWN
    })
    val (icon, run) = when (action) {
        "bluetooth" -> Icons.Rounded.Bluetooth to fixBluetooth
        "connect" -> Icons.Rounded.Refresh to connect
        "devices" -> Icons.Rounded.Sensors to { ForgeHelpRequest.open("devices") }
        "batterySettings" -> Icons.Rounded.BatterySaver to {
            runCatching { context.startActivity(BackgroundHealth.batteryExemptionIntent(context)) }.onFailure {
                runCatching { context.startActivity(BackgroundHealth.appBatterySettingsIntent(context)) }
            }
            Unit
        }
        "firmwareHelp" -> Icons.AutoMirrored.Rounded.OpenInNew to { uri.openUri(STRAP_ACCESS_HELP_URL) }
        else -> return
    }
    if (main) PillButton(icon, label, onClick = run) else ForgeTextAction(label, onClick = run)
}
