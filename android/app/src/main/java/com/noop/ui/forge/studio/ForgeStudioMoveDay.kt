package com.noop.ui.forge.studio

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.noop.core.CoreAnswer
import com.noop.core.CorePlanMove
import com.noop.core.CoreRunWalk
import com.noop.core.CoreStudio
import com.noop.core.CoreStudio.objects
import com.noop.core.CoreStudio.str
import com.noop.core.StudioText
import com.noop.ui.forge.Forge
import com.noop.ui.forge.ForgeCard
import com.noop.ui.forge.ForgeFollowLine
import com.noop.ui.forge.ForgeFollows
import com.noop.ui.forge.ForgeMetrics
import com.noop.ui.forge.ForgeQuietText
import com.noop.ui.forge.ForgeShown
import com.noop.ui.forge.ForgeStateLine
import com.noop.ui.forge.PlanChip
import com.noop.ui.forge.PlanChipGrid
import com.noop.ui.forge.PlanChoiceRow
import com.noop.ui.forge.PlanHeading
import com.noop.ui.forge.forgeSheetGlow
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject

/**
 * A planned day on another day of its week (iOS `StudioMoveDaySheet`): choose the day, then a way, see what follows, do it. Rules
 * are told and never forbid; only what cannot be (a day gone by, a race) is refused, with its reason. Ways, words and warnings
 * come from the core (`studio.plan.moveDay*`). Without [plan] it is the followed one; [sessionId] null moves the whole day.
 *
 * Analysis migration required: no.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun StudioMoveDaySheet(plan: JSONObject?, from: String, sessionId: String?, onChanged: (JSONObject) -> Unit, onDismiss: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    // The plan as it was when the sheet opened: what is moved is read from it, and Undo stores it again.
    val given = remember { plan }
    var head by remember { mutableStateOf<CoreAnswer?>(null) }
    var again by remember { mutableIntStateOf(0) }
    var to by remember { mutableStateOf<String?>(null) }
    var options by remember { mutableStateOf<List<JSONObject>>(emptyList()) }
    var way by remember { mutableStateOf<String?>(null) }
    var refusal by remember { mutableStateOf<String?>(null) }
    var notice by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    var moved by remember { mutableStateOf(false) }
    val notRead = StudioText.t("The plan could not be read. Please try again.")
    LaunchedEffect(again) {
        if (given == null) withContext(Dispatchers.IO) { CoreStudio.load(context) }
        head = CorePlanMove.studioDays(context, given, from, sessionId)
    }
    val h = head?.json
    val before = h?.optJSONObject("plan")
    LaunchedEffect(to, before == null) {
        val day = to ?: return@LaunchedEffect
        val source = before ?: return@LaunchedEffect
        if (moved) return@LaunchedEffect
        val out = CorePlanMove.studioPreview(context, source, from, day, sessionId).json
        options = out?.optJSONArray("options").objects()
        way = options.firstOrNull()?.str("way")
        refusal = if (out == null) notRead else out.str("refusalText")
    }

    fun move(chosen: String, day: String, source: JSONObject) {
        scope.launch {
            busy = true
            val next = CorePlanMove.studioMove(context, source, from, day, chosen, sessionId).json
            val stored = next?.optJSONObject("plan")
            moved = stored != null
            notice = next?.str("notice")
            refusal = if (stored != null) null else next?.str("refusalText") ?: StudioText.t("That did not work. Your plan is unchanged.")
            stored?.let(onChanged)
            runCatching { StudioReminderScheduler.replanIfChanged(context) }
            busy = false
        }
    }
    fun putBack(source: JSONObject) {
        scope.launch {
            busy = true
            val stored = withContext(Dispatchers.IO) { CoreStudio.update(context, source) } != null
            if (stored) { moved = false; notice = null; refusal = null; onChanged(source) }
            else refusal = StudioText.t("This could not be saved. Please try again.")
            runCatching { StudioReminderScheduler.replanIfChanged(context) }
            busy = false
        }
    }

    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true), containerColor = Forge.colors.canvas) {
        Column(Modifier.fillMaxWidth().forgeSheetGlow().verticalScroll(rememberScrollState()).navigationBarsPadding()
                   .padding(horizontal = ForgeMetrics.screenPadding).padding(bottom = ForgeMetrics.space4),
               verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space4)) {
            if (h == null) {
                ForgeStateLine(if (head == null) ForgeShown.Loading(3) else ForgeShown.Failed { head = null; again++ })
                return@Column
            }
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(h.optString("title"), Modifier.semantics { heading() }, style = Forge.type.title2, color = Forge.colors.text)
                Text(h.optString("names"), style = Forge.type.headline, color = Forge.colors.text)
                ForgeQuietText(h.optString("fromText"))
                Text(h.optString("note"), style = Forge.type.caption, color = Forge.colors.textSecondary)
            }
            if (!moved) Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                PlanHeading(StudioText.t("To which day?"))
                val training = StudioText.t("has training")
                PlanChipGrid(h.optJSONArray("days").objects(), 4) { d, m ->
                    val trains = d.optBoolean("busy")
                    PlanChip(d.optString("text"), to == d.optString("day"), m, enabled = d.optBoolean("open"), dot = trains,
                             name = d.optString("name") + if (trains) ", $training" else "") { to = d.optString("day") }
                }
                Text(StudioText.t("A dot marks a day with training."), style = Forge.type.caption, color = Forge.colors.textSecondary)
            }
            if (!moved && options.size > 1) ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
                options.forEachIndexed { i, o -> PlanChoiceRow(o.optString("wayText"), on = way == o.str("way"), divider = i > 0) { way = o.str("way") } }
            }
            val option = options.firstOrNull { it.str("way") == way }
            val day = to
            if (option != null && day != null && before != null) {
                val fits = h.optString("fits")
                ForgeFollows(
                    lines = option.optJSONArray("steps").objects().map {
                        ForgeFollowLine(it.str("title") ?: h.optString("names"), it.str("fromText"), it.optString("toText"))
                    },
                    nothing = fits, act = StudioText.t("Move it"), title = option.optString("wayText"),
                    warnings = option.optJSONArray("warnings").objects().map { it.optString("dayText") + ": " + it.optString("text") }.ifEmpty { listOf(fits) },
                    undo = if (moved) ({ putBack(before) }) else null, refusal = refusal ?: notice, busy = busy, tint = Forge.colors.trainingAccent,
                ) { move(option.optString("way"), day, before) }
            } else refusal?.let { Text(it, style = Forge.type.body, color = Forge.colors.text) }
        }
    }
}

/**
 * Walking breaks in the easy and long runs of a plan that is not the programme itself (iOS `StudioWalkBreaksSheet`). [onDone] hears
 * whether anything was changed.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun StudioWalkBreaksSheet(onDone: (Boolean) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var read by remember { mutableStateOf<CoreAnswer?>(null) }
    var again by remember { mutableIntStateOf(0) }
    var changed by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    LaunchedEffect(again) { read = CoreRunWalk.breaks(context) }
    fun set(key: String?) {
        scope.launch {
            busy = true
            val out = if (key == null) CoreRunWalk.noBreaks(context) else CoreRunWalk.breaks(context, key)
            failed = out.json == null
            if (out.json != null) { read = out; changed = true }
            busy = false
        }
    }
    ModalBottomSheet(onDismissRequest = { onDone(changed) }, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true), containerColor = Forge.colors.canvas) {
        Column(Modifier.fillMaxWidth().forgeSheetGlow().verticalScroll(rememberScrollState()).navigationBarsPadding()
                   .padding(horizontal = ForgeMetrics.screenPadding).padding(bottom = ForgeMetrics.space4),
               verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space4)) {
            val r = read?.json ?: run {
                ForgeStateLine(if (read == null) ForgeShown.Loading(3) else ForgeShown.Failed { read = null; again++ })
                return@Column
            }
            PlanHeading(r.optString("title"))
            ForgeQuietText(r.optString("why"))
            val suggested = StudioText.t("Fits your longest run of the last weeks")
            ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
                PlanChoiceRow(StudioText.t("Without walking breaks"), on = r.optBoolean("none"), divider = false, enabled = !busy) { set(null) }
                r.optJSONArray("choices").objects().forEach { c ->
                    PlanChoiceRow(c.optString("text"), on = c.optBoolean("chosen"), divider = true, enabled = !busy,
                                  note = suggested.takeIf { c.optBoolean("suggested") }) { set(c.optString("key")) }
                }
            }
            if (failed) Text(StudioText.t("This could not be saved. Please try again."), style = Forge.type.body, color = Forge.colors.text)
        }
    }
}
