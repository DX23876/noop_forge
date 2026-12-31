package com.noop.ui.forge

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.ExpandLess
import androidx.compose.material.icons.rounded.ExpandMore
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.analytics.RouteMath.LatLng
import com.noop.core.CoreAnswer
import com.noop.core.CoreRoutes
import com.noop.core.CoreStudio.int
import com.noop.core.CoreStudio.objects
import com.noop.core.CoreStudio.str
import com.noop.core.CoreWorkoutKey
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import com.noop.ui.UnitFormatter
import com.noop.ui.UnitPrefs
import com.noop.ui.elapsedClock
import kotlin.math.roundToLong
import kotlinx.coroutines.launch
import org.json.JSONObject

/*
 * Best times and stretches on the page "Speed and best times" (`routes.*`). The iPhone's `SpeedBests.swift` and `StretchPages.swift`.
 * Analysis migration required: no. Presentation only.
 */

private fun clock(seconds: Double): String = elapsedClock(seconds.roundToLong())

/** The best time over every distance of a sport; a tap shows the first three with their workouts. */
@Composable
internal fun SpeedBests(b: JSONObject?, vm: AppViewModel) {
    SpeedHeading(StudioText.t("Best times"))
    if (b == null) { ForgeCard(Modifier.fillMaxWidth()) { ForgeStateLine(ForgeShown.Loading(4)) }; return }
    val boards = remember(b) { b.optJSONArray("boards").objects() }
    if (boards.isEmpty()) ForgeCard(Modifier.fillMaxWidth()) { FigureBesideEmpty { ForgeStateLine(ForgeShown.Empty(b.optString("emptyText"))) } }
    else ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        var open by rememberSaveable { mutableStateOf<String?>(null) }
        val openWorkout = rememberSessionOpener(vm)
        boards.forEachIndexed { i, board ->
            val title = board.optString("title")
            val places = board.optJSONObject("board")?.optJSONArray("places").objects()
            val best = places.firstOrNull() ?: return@forEachIndexed
            if (i > 0) HubDivider(ForgeMetrics.space4)
            val shown = open == title
            val state = StudioText.t(if (shown) "Expanded" else "Collapsed")
            Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Button) { open = if (shown) null else title }
                    .semantics(mergeDescendants = true) { stateDescription = state }.padding(horizontal = ForgeMetrics.space4, vertical = ForgeMetrics.space3),
                horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
                    Text(title, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
                    Text(shortDate(best.optString("day")), style = Forge.type.footnote, color = Forge.colors.textSecondary)
                }
                Text(clock(best.optDouble("seconds")), style = Forge.type.bodyNumber.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
                Icon(if (shown) Icons.Rounded.ExpandLess else Icons.Rounded.ExpandMore, contentDescription = null, tint = Forge.colors.textTertiary)
            }
            if (shown) places.forEach { p ->
                ForgeBoardRow(p.int("place"), shortDate(p.optString("day")), clock(p.optDouble("seconds")), onOpen = openWorkout(p.optString("sessionId")))
            }
        }
    }
    if (boards.isNotEmpty()) b.str("methodText")?.let { ReportNote(it) }
    b.str("withoutTimesText")?.let { ReportNote(it) }
}

/** What opens a session the core names, null when the app does not hold its workout any more. */
@Composable
private fun rememberSessionOpener(vm: AppViewModel): (String) -> (() -> Unit)? {
    val open = rememberWorkoutOpener(vm)
    val rows by vm.workouts.collectAsState()
    return { id -> ShownWay.Workout.of(id)?.let { w -> rows.firstOrNull { it.startTs == w.startTs && it.sport == w.sport } }?.let { row -> { open(row) } } }
}

/** One stretch as `routes.stretches` gives it. */
internal class ShownStretch(history: JSONObject, wire: JSONObject) {
    val json: JSONObject = history.optJSONObject("stretch") ?: JSONObject()
    val id: String = json.optString("id")
    val name: String? = json.str("name")
    val title: String = name ?: wire.optString("foundName")
    val meters: Double = json.optDouble("meters", 0.0)
    val line: List<LatLng> = json.optJSONArray("line").objects().map { LatLng(it.optDouble("lat"), it.optDouble("lon")) }
    val rows: List<JSONObject> = history.optJSONArray("rows").objects()
    private val texts = wire.optJSONObject("texts")?.optJSONObject(id)
    val passes: String? = texts?.str("passes")
    val previous: String? = texts?.str("previous")
}

/** The stretches the wearer named and the ways they use often. */
@Composable
internal fun StretchesSection(wire: JSONObject?, vm: AppViewModel, onChange: () -> Unit) {
    var opened by remember { mutableStateOf<ShownStretch?>(null) }
    SpeedHeading(StudioText.t("Parts of your routes"))
    if (wire == null) { ForgeCard(Modifier.fillMaxWidth()) { ForgeStateLine(ForgeShown.Loading(3)) }; return }
    val all = remember(wire) {
        val s = wire.optJSONObject("stretches")
        (s?.optJSONArray("named").objects() + s?.optJSONArray("found").objects()).map { ShownStretch(it, wire) }
    }
    if (all.isEmpty()) ForgeCard(Modifier.fillMaxWidth()) { ForgeStateLine(ForgeShown.Empty(wire.optString("emptyText"))) }
    else ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        val units = UnitPrefs.distanceSystem(LocalContext.current)
        all.forEachIndexed { i, s ->
            if (i > 0) HubDivider(WayRowInset)
            Row(Modifier.fillMaxWidth().heightIn(min = 64.dp).clickable(role = Role.Button) { opened = s }.semantics(mergeDescendants = true) {}
                    .padding(horizontal = ForgeMetrics.space4, vertical = ForgeMetrics.space2),
                horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3), verticalAlignment = Alignment.CenterVertically) {
                WayShape(s.line, Modifier.size(48.dp))
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(s.title, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
                    Text(UnitFormatter.distanceFromMeters(s.meters, units), style = Forge.type.footnote, color = Forge.colors.textSecondary)
                    s.passes?.let { Text(it, style = Forge.type.footnote, color = Forge.colors.textSecondary) }
                }
                s.rows.minOfOrNull { it.optDouble("seconds") }?.let {
                    Text(clock(it), style = Forge.type.bodyNumber.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
                }
                Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = Forge.colors.textTertiary, modifier = Modifier.size(18.dp))
            }
        }
    }
    opened?.let { s -> WaysWindow({ opened = null }) { StretchPage(s, vm, onChange) { opened = null } } }
}

/** One stretch: its line, every time over it, and its name. */
@Composable
private fun StretchPage(s: ShownStretch, vm: AppViewModel, onChange: () -> Unit, onBack: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val units = UnitPrefs.distanceSystem(context)
    var asksName by rememberSaveable { mutableStateOf(false) }
    var asksForget by rememberSaveable { mutableStateOf(false) }
    var refusal by remember { mutableStateOf<String?>(null) }
    fun change(act: suspend () -> CoreAnswer) {
        scope.launch {
            val done = act()
            if (done.ok) { onChange(); onBack() } else refusal = done.refusalText ?: StudioText.t("This could not be saved. Try again.")
        }
    }
    val openWorkout = rememberSessionOpener(vm)
    ForgePlainPage(s.title, onBack) {
        ForgeWayMap(listOf(ForgeWay(listOf(s.line))), StudioText.t("Map of the route: %@", s.title))
        Text(UnitFormatter.distanceFromMeters(s.meters, units), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
        s.passes?.let { ForgeQuietText(it) }
        s.previous?.let { ForgeQuietText(it) }
        if (s.rows.isNotEmpty()) ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
            s.rows.forEachIndexed { i, row ->
                if (i > 0) HubDivider(ForgeMetrics.space6)
                ForgeBoardRow(row.int("place")?.takeIf { it <= 3 }, shortDate(row.optString("day")), clock(row.optDouble("seconds")),
                              onOpen = openWorkout(row.optString("sessionId")))
            }
        }
        refusal?.let { Text(it, style = Forge.type.body, color = Forge.colors.text) }
        ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
            HubRow(Icons.Rounded.Edit, Forge.colors.trainingAccent, StudioText.t(if (s.name == null) "Give it a name" else "Rename"), "") { asksName = true }
            if (s.name != null) {
                HubDivider(MenuRowLabelInset)
                HubRow(Icons.Rounded.Delete, ForgeTokens.Color.systemRed.resolve(), StudioText.t("Remove this stretch"), "") { asksForget = true }
            }
        }
    }
    if (asksName) {
        var name by rememberSaveable { mutableStateOf(s.name.orEmpty()) }
        AlertDialog(onDismissRequest = { asksName = false }, title = { Text(StudioText.t("Name of the stretch")) },
            text = { OutlinedTextField(name, { name = it }, label = { Text(StudioText.t("Name")) }, singleLine = true) },
            confirmButton = { TextButton({ asksName = false; change { CoreRoutes.nameStretch(context, s.json, name) } }) { Text(StudioText.t("Save")) } },
            dismissButton = { TextButton({ asksName = false }) { Text(StudioText.t("Cancel")) } })
    }
    if (asksForget) AlertDialog(onDismissRequest = { asksForget = false }, title = { Text(StudioText.t("Remove this stretch?")) },
        text = { Text(StudioText.t("Your workouts stay. Only the name and the comparison go.")) },
        confirmButton = { TextButton({ asksForget = false; change { CoreRoutes.forgetStretch(context, s.id) } }) { Text(StudioText.t("Remove"), color = ForgeTokens.Color.systemRed.resolve()) } },
        dismissButton = { TextButton({ asksForget = false }) { Text(StudioText.t("Cancel")) } })
}

/** Marks a part of a workout's way as a stretch: from, to, a name. */
@Composable
internal fun MarkStretchPage(workout: CoreWorkoutKey, onBack: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val units = UnitPrefs.distanceSystem(context)
    var way by remember { mutableStateOf<JSONObject?>(null) }
    var looked by remember { mutableStateOf(false) }
    /** Why there is nothing to choose from. */
    var noRoute by remember { mutableStateOf<String?>(null) }
    var from by rememberSaveable { mutableFloatStateOf(0f) }
    var to by rememberSaveable { mutableFloatStateOf(0f) }
    var name by rememberSaveable { mutableStateOf("") }
    var refusal by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    LaunchedEffect(workout) {
        val answer = CoreRoutes.way(context, workout)
        way = answer.json
        noRoute = answer.refusalText
        if (to == 0f) way?.let { to = minOf(it.optDouble("meters").toFloat(), 1_000f) }
        looked = true
    }
    ForgePlainPage(StudioText.t("Make a stretch"), onBack) {
        val w = way
        if (w == null) {
            ForgeCard(Modifier.fillMaxWidth()) {
                ForgeStateLine(if (looked) ForgeShown.Empty(noRoute.orEmpty()) else ForgeShown.Loading(5))
            }
            return@ForgePlainPage
        }
        val points = remember(w) { w.optJSONArray("points").objects().map { LatLng(it.optDouble("lat"), it.optDouble("lon")) to it.optDouble("m") } }
        val meters = w.optDouble("meters").toFloat()
        val shortest = w.optDouble("shortest").toFloat()
        fun far(m: Float) = UnitFormatter.distanceFromMeters(m.toDouble(), units)
        ForgeWayMap(listOf(ForgeWay(listOf(points.map { it.first }), strong = false), ForgeWay(listOf(points.filter { it.second in from.toDouble()..to.toDouble() }.map { it.first }))),
                    StudioText.t("The chosen part, from %@ to %@", far(from), far(to)))
        ForgeQuietText(StudioText.t("Every later workout over this part is timed, in this direction."))
        ForgeCard(Modifier.fillMaxWidth()) {
            Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                WaySlider(StudioText.t("From"), from, 0f..maxOf(1f, meters - shortest), ::far) { from = it; to = maxOf(to, it + shortest) }
                WaySlider(StudioText.t("To"), to, shortest..maxOf(shortest + 1f, meters), ::far) { to = it; from = minOf(from, maxOf(0f, it - shortest)) }
                OutlinedTextField(name, { name = it }, Modifier.fillMaxWidth(), label = { Text(StudioText.t("Name of the stretch")) }, singleLine = true)
            }
        }
        refusal?.let { Text(it, style = Forge.type.body, color = Forge.colors.text) }
        ForgeCardButtons(StudioText.t("Save"), tint = Forge.colors.trainingAccent, busy = busy) {
            busy = true
            scope.launch {
                val done = CoreRoutes.markStretch(context, workout, from.toDouble(), to.toDouble(), name)
                busy = false
                if (done.ok) onBack() else refusal = done.refusalText ?: StudioText.t("This could not be saved. Try again.")
            }
        }
    }
}

@Composable
private fun WaySlider(title: String, value: Float, range: ClosedFloatingPointRange<Float>, say: (Float) -> String, onMove: (Float) -> Unit) {
    Column {
        Row(Modifier.fillMaxWidth()) {
            Text(title, Modifier.weight(1f), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
            Text(say(value), style = Forge.type.bodyNumber, color = Forge.colors.textSecondary)
        }
        Slider(value.coerceIn(range), { onMove((it / 10).roundToLong() * 10f) }, Modifier.semantics { contentDescription = title; stateDescription = say(value) }, valueRange = range)
    }
}
