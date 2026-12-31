package com.noop.ui.forge

import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.Redo
import androidx.compose.material.icons.automirrored.rounded.Undo
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.ContentCut
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.MyLocation
import androidx.compose.material.icons.rounded.OpenWith
import androidx.compose.material.icons.rounded.SwapHoriz
import androidx.compose.material.icons.rounded.TouchApp
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import com.noop.analytics.RouteMath
import com.noop.analytics.RouteMath.LatLng
import com.noop.core.CoreAsk.args
import com.noop.core.CoreStudio.dbl
import com.noop.core.CoreStudio.objects
import com.noop.core.CoreStudio.str
import com.noop.core.CoreStudio.strings
import com.noop.core.CoreWayPlan
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import com.noop.ui.UnitFormatter
import com.noop.ui.UnitPrefs
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import org.json.JSONArray
import org.json.JSONObject

/** What `wayplan.edit` answered, ready to draw. [plan] is handed back as it came. */
internal class PlanWire(val json: JSONObject) {
    class Piece(val line: List<LatLng>, val isStraight: Boolean)

    val plan: JSONObject = json.optJSONObject("plan") ?: JSONObject()
    val points: List<LatLng> = json.optJSONArray("points").objects().map { LatLng(it.optDouble("lat"), it.optDouble("lon")) }
    val pieces: List<Piece> = json.optJSONArray("pieces").objects().map { p -> Piece(runCatching { RouteMath.decode(p.optString("polyline")) }.getOrDefault(emptyList()), p.optBoolean("isStraight")) }
    val shapes = json.optJSONArray("shapes").objects().map { it.optString("id") to it.optString("text") }
    val shape: String = json.optString("shape")
    val family: String = json.optString("family")
    val meters = json.optDouble("meters", 0.0)
    val seconds = json.dbl("seconds")
    val notes = json.optJSONArray("noteTexts").strings() + listOf(json.optString("paceText"))
    val isReady = json.optBoolean("isReady")
    val isFull = json.optBoolean("isFull")
    val canReverse = json.optBoolean("canReverse")
    val avoidsSteep = json.optBoolean("avoidsSteep")
    /** Set where map data can lead around steep climbs. */
    val steepText = json.str("steepText")
    fun canSplit(at: Int) = json.optJSONArray("canSplit")?.optBoolean(at) == true
    val credit = json.str("creditText")
}

/**
 * A route while it is planned: the points, the steps back, what the next tap does. Every change is worked out by the core
 * ([CoreWayPlan]), one after the other, so that quick taps build on each other. The iPhone's `PlanRouteModel`.
 */
internal class PlanRouteState private constructor(val id: String?, family: String?, shape: String) {
    enum class Tap { Add, Move, Insert }

    var wire by mutableStateOf<PlanWire?>(null)
        private set
    var name by mutableStateOf("")
    /** The number of the chosen point, from 0. */
    var chosen by mutableStateOf<Int?>(null)
        private set
    var tap by mutableStateOf(Tap.Add)
        private set
    var isBusy by mutableStateOf(false)
        private set
    var refusal by mutableStateOf<String?>(null)
        private set
    private var past by mutableStateOf<List<JSONObject>>(emptyList())
    /** What was taken back, the last one at the end. */
    private var ahead by mutableStateOf<List<JSONObject>>(emptyList())
    private var pace: Double? = null
    private val order = Mutex()
    private val firstFamily = family?.takeIf { it in PlannedRoutes.FAMILIES } ?: "running"
    private val firstShape = shape

    val canUndo get() = past.isNotEmpty()
    val canRedo get() = ahead.isNotEmpty()

    /** The stored route, or an empty plan. A draft stays as it is. */
    suspend fun open(context: Context) {
        if (wire != null) return
        order.withLock {
            if (wire != null) return
            if (id != null) {
                val got = CoreWayPlan.open(context, id)
                val state = got.json?.optJSONObject("state")
                if (state == null) { refusal = got.refusalText ?: StudioText.t("This could not be read."); return }
                refusal = null
                name = got.json?.optString("name").orEmpty()
                wire = PlanWire(state)
            } else wire = empty(context, firstFamily, firstShape)
        }
    }

    private suspend fun empty(context: Context, family: String, shape: String): PlanWire? {
        val first = CoreWayPlan.edit(context, null, args("action" to "family", "family" to family), pace).json ?: return null
        val second = CoreWayPlan.edit(context, first.optJSONObject("plan"), args("action" to "shape", "shape" to shape), pace).json
        return PlanWire(second ?: first)
    }

    suspend fun readPace(context: Context, family: String) {
        val read = CoreWayPlan.pace(context, family)
        order.withLock {
            if (wire?.family != family) return
            pace = read
            CoreWayPlan.edit(context, wire?.plan, null, pace).json?.let { wire = PlanWire(it) }
        }
    }

    suspend fun tapped(context: Context, at: LatLng) {
        val i = chosen
        val place = args("lat" to at.lat, "lon" to at.lon)
        val doing = tap
        tap = Tap.Add
        when {
            doing == Tap.Move && i != null -> edit(context, place.put("action", "move").put("index", i))
            doing == Tap.Insert && i != null -> {
                val before = wire?.points?.size ?: 0
                edit(context, place.put("action", "insert").put("index", i))
                if ((wire?.points?.size ?: 0) > before) chosen = i + 1
            }
            else -> { chosen = null; edit(context, place.put("action", "add")) }
        }
    }

    fun choose(i: Int?) { chosen = i; tap = Tap.Add }
    /** Waits for the tap that says where; a second press takes it back. */
    fun wait(next: Tap) { tap = if (tap == next) Tap.Add else next }

    suspend fun removeChosen(context: Context) {
        val i = chosen ?: return
        choose(null)
        edit(context, args("action" to "remove", "index" to i))
    }

    suspend fun edit(context: Context, change: JSONObject) = step {
        val before = wire ?: return@step
        val got = CoreWayPlan.edit(context, before.plan, change, pace)
        val next = got.json?.let { PlanWire(it) }
        if (next == null) { refusal = got.refusalText ?: StudioText.t("This could not be read."); return@step }
        if (next.plan.toString() != before.plan.toString()) keep(before.plan)
        wire = next
    }

    /** Everything away, which can be undone as every step. */
    suspend fun startOver(context: Context) = step {
        val before = wire ?: return@step
        choose(null)
        val next = empty(context, before.family, before.shape) ?: return@step
        keep(before.plan)
        wire = next
    }

    suspend fun undo(context: Context) = step {
        val last = past.lastOrNull() ?: return@step
        choose(null)
        val next = CoreWayPlan.edit(context, last, null, pace).json ?: return@step
        wire?.let { ahead = ahead + it.plan }
        past = past.dropLast(1)
        wire = PlanWire(next)
    }

    suspend fun redo(context: Context) = step {
        val last = ahead.lastOrNull() ?: return@step
        choose(null)
        val next = CoreWayPlan.edit(context, last, null, pace).json ?: return@step
        wire?.let { past = past + it.plan }
        ahead = ahead.dropLast(1)
        wire = PlanWire(next)
    }

    /** Stores both parts as routes of their own. True when they are there. */
    suspend fun split(context: Context, at: Int): Boolean {
        var done = false
        step {
            val plan = wire?.plan ?: return@step
            val got = CoreWayPlan.split(context, plan, at, name)
            done = got.json?.has("ids") == true
            if (!done) refusal = got.refusalText ?: StudioText.t("That could not be saved. Nothing was changed.")
        }
        if (done) { drafts.remove(id.orEmpty()); PlannedRoutes.changed() }
        return done
    }

    /** The stored route's id, or null with a sentence that says why not. */
    suspend fun save(context: Context): String? {
        var saved: String? = null
        step {
            val plan = wire?.plan ?: return@step
            val got = CoreWayPlan.save(context, plan, name, id)
            saved = got.json?.optString("id")
            if (saved == null) refusal = got.refusalText ?: StudioText.t("That could not be saved. Nothing was changed.")
        }
        if (saved != null) { drafts.remove(id.orEmpty()); PlannedRoutes.changed() }
        return saved
    }

    private fun keep(plan: JSONObject) {
        past = (past + plan).takeLast(100)
        ahead = emptyList()
        drafts[id.orEmpty()] = this
    }

    private suspend fun step(work: suspend () -> Unit) = order.withLock {
        isBusy = true
        refusal = null
        try { work() } finally { isBusy = false }
    }

    companion object {
        /** What was planned and not saved is there again when the page is opened again, until the app ends. */
        private val drafts = mutableMapOf<String, PlanRouteState>()
        fun of(id: String?, family: String?, shape: String) = drafts[id.orEmpty()] ?: PlanRouteState(id, family, shape)
        fun forget(id: String) { drafts.remove(id) }
    }
}

/**
 * Planning a route: the drawing above, what the route comes to and its few choices below. While a point is chosen its actions stand in
 * that place. The iPhone's `PlanRoutePage`; it lies on Apple's map there, while this app has none and draws the map data on the phone
 * and the wearer's own ways.
 *
 * Analysis migration required: no.
 */
@Suppress("UNUSED_PARAMETER")
@Composable
internal fun ForgePlanRoutePage(viewModel: AppViewModel, onBack: () -> Unit, onOpen: (MoreDest) -> Unit) = PlanRoute(null, null, "oneWay", {}, onBack)

/** The same over the page it is opened from. [onSaved] is told the route before the page closes. */
@Composable
internal fun PlanRouteOverlay(id: String? = null, family: String? = null, shape: String = "oneWay", onSaved: (ShownWay) -> Unit = {}, onDismiss: () -> Unit) =
    ForgeOverlayPage(onDismiss) { ForgeSceneBackdrop(ForgeBackdrop.Canvas) { PlanRoute(id, family, shape, onSaved, onDismiss) } }

@Composable
private fun PlanRoute(id: String?, family: String?, shape: String, onSaved: (ShownWay) -> Unit, onBack: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val state = remember { PlanRouteState.of(id, family, shape) }
    val wire = state.wire
    var here by remember { mutableStateOf<LatLng?>(null) }
    var where by remember { mutableStateOf<WhereIAm?>(null) }
    LaunchedEffect(Unit) { state.open(context) }
    LaunchedEffect(wire?.family) { wire?.family?.let { state.readPace(context, it) } }
    val findMe = rememberWhereIAm { got ->
        where = got
        if (got is WhereIAm.Here) here = got.at
    }
    fun save() {
        scope.launch {
            val saved = state.save(context) ?: return@launch
            (PlannedRoutes.read(context, saved) as? PlannedRoutes.Read.Here)?.let { onSaved(it.way) }
            onBack()
        }
    }
    Column(Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding().imePadding()) {
        Column(Modifier.padding(horizontal = ForgeMetrics.gutterDetail)) {
            PageTitle(if (id == null) MoreDest.PlanRoute.pageTitle() else StudioText.t("Change the route"), onBack) {
                TextButton(onClick = ::save, enabled = wire?.isReady == true && !state.isBusy) { Text(StudioText.t("Save"), style = Forge.type.headline) }
            }
        }
        PlanMap(state, here, findMe, Modifier.fillMaxWidth().weight(0.56f))
        Column(Modifier.fillMaxWidth().weight(0.44f).verticalScroll(rememberScrollState()).padding(horizontal = ForgeMetrics.gutterDetail, vertical = ForgeMetrics.space4),
               verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space4)) {
            val chosen = state.chosen
            if (wire != null) {
                if (chosen != null) PlanPoint(state, wire, chosen) { scope.launch { if (state.split(context, chosen)) onBack() } } else PlanFigures(state, wire)
            }
            where?.let { WhereIAmNote(it, StudioText.t("Move the map to your start.")) }
            if (wire != null && chosen == null) PlanChoices(state, wire)
            state.refusal?.let { MarkedNote(it, warning = true) }
        }
    }
}

/** How far around the middle the map data is drawn. */
private const val GROUND_REACH = 2_500.0

/**
 * The drawing a route is planned on: a tap sets a point, a tap on a point chooses it. Straight pieces are dashed, so that nobody takes
 * them for a path. Under it lie the streets and paths of the map data on the phone and the wearer's own ways.
 */
@Composable
private fun PlanMap(state: PlanRouteState, here: LatLng?, onLocate: () -> Unit, modifier: Modifier) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val wire = state.wire
    val own = rememberUsualWays()
    val speaks = remember { context.screenReaderOn() }
    /** Where the stored route or the draft lies, once. */
    var start by remember { mutableStateOf<WaysArea?>(null) }
    LaunchedEffect(wire != null) { if (start == null) start = wire?.pieces?.map { it.line }?.let { WaysArea.of(it) } ?: wire?.points?.firstOrNull()?.let { WaysArea.around(it, 1_500.0) } }
    val area = here?.let { at -> remember(at) { WaysArea.around(at, 1_500.0) } } ?: start ?: own?.second?.middle?.let { at -> remember(at) { WaysArea.around(at, 1_500.0) } }
    var middle by remember(area) { mutableStateOf(area?.middle) }
    var ground by remember { mutableStateOf<JSONObject?>(null) }
    LaunchedEffect(middle) {
        val at = middle ?: return@LaunchedEffect
        // While the fingers still move, the last one asks.
        delay(250)
        ground = CoreWayPlan.ground(context, at.lat, at.lon, GROUND_REACH).json ?: ground
    }
    val streets = remember(ground) { listOf("roads", "ways").flatMap { key -> ground?.optJSONArray(key).strings() }.mapNotNull { p -> runCatching { RouteMath.decode(p) }.getOrNull()?.takeIf { it.size > 1 }?.let { WaysLine(it, 0) } } }
    // The own ways are drawn stronger than the streets, all of them grey under the route.
    val lines = remember(streets, own) { streets + own?.first.orEmpty().map { WaysLine(it.points, if (streets.isEmpty()) 1 else 3) } }
    val colors = Forge.colors
    val measurer = rememberTextMeasurer()
    val number = Forge.type.caption.copy(fontWeight = FontWeight.Bold, color = colors.text)
    val points = wire?.points.orEmpty()
    val pieces = wire?.pieces.orEmpty()
    fun set(at: LatLng) { scope.launch { state.tapped(context, at) } }
    val over: DrawScope.((LatLng) -> Offset) -> Unit = { place ->
        pieces.forEach { piece ->
            val path = Path()
            piece.line.forEachIndexed { i, p -> place(p).let { if (i == 0) path.moveTo(it.x, it.y) else path.lineTo(it.x, it.y) } }
            drawPath(path, colors.trainingAccent, style = Stroke(5.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round,
                pathEffect = if (piece.isStraight) PathEffect.dashPathEffect(floatArrayOf(2.dp.toPx(), 9.dp.toPx())) else null))
        }
        here?.let { at ->
            drawCircle(colors.surface, 9.dp.toPx(), place(at))
            drawCircle(colors.accent, 6.dp.toPx(), place(at))
        }
        points.forEachIndexed { i, p ->
            val at = place(p)
            val isChosen = state.chosen == i
            val radius = (if (isChosen) 18.dp else 13.dp).toPx()
            val ring = (if (isChosen) 5.dp else 3.dp).toPx()
            drawCircle(colors.surface, radius, at)
            drawCircle(colors.trainingAccent, radius - ring / 2, at, style = Stroke(ring))
            val text = measurer.measure((i + 1).toString(), number)
            drawText(text, topLeft = Offset(at.x - text.size.width / 2f, at.y - text.size.height / 2f))
        }
    }
    Box(modifier.background(colors.inset)) {
        if (area != null) {
            WaysCanvas(lines, area, MoreDest.PlanRoute.pageTitle(), Modifier.fillMaxSize(), moves = true, quiet = true, onMiddle = { middle = it },
                onTap = { at, perDp ->
                    // While a point waits for its new place, a tap beside another one is that place.
                    val near = if (state.tap != PlanRouteState.Tap.Add) null else points.indices.minByOrNull { RouteMath.haversineMeters(points[it], at) }
                    if (near != null && RouteMath.haversineMeters(points[near], at) <= 24 * perDp) state.choose(if (state.chosen == near) null else near) else set(at)
                }, over = over)
            // Said where it is missed: this app has no map of its own.
            if (streets.isEmpty() && ground != null && points.size < 2) Text(
                if (own?.first.isNullOrEmpty()) StudioText.t("There is no map behind it here yet. A GPX file from another app shows a route best for now.") else StudioText.t("There is no map behind it here yet. The grey lines are ways you have recorded."),
                Modifier.align(Alignment.BottomStart).padding(ForgeMetrics.space3).background(colors.surface, RoundedCornerShape(ForgeMetrics.innerRadius)).padding(ForgeMetrics.space3),
                style = Forge.type.footnote, color = colors.text)
        } else if (own != null) Column(Modifier.align(Alignment.Center).padding(ForgeMetrics.space6), horizontalAlignment = Alignment.CenterHorizontally) {
            Text(StudioText.t("Without a recorded route there is no map here. Go to the place and use where you are."), style = Forge.type.body, color = colors.text)
            ForgeTextAction(StudioText.t("Use where I am now"), onClick = onLocate)
        }
        Column(Modifier.align(Alignment.TopEnd).padding(ForgeMetrics.space3), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            MapTool(Icons.AutoMirrored.Rounded.Undo, StudioText.t("Undo"), state.canUndo) { scope.launch { state.undo(context) } }
            MapTool(Icons.AutoMirrored.Rounded.Redo, StudioText.t("Redo"), state.canRedo) { scope.launch { state.redo(context) } }
            MapTool(Icons.Rounded.MyLocation, StudioText.t("Show where I am"), true, onLocate)
            MapTool(Icons.Rounded.Delete, StudioText.t("Start over"), points.isNotEmpty()) { scope.launch { state.startOver(context) } }
        }
        // Without a finger on the drawing the point goes into its middle, and the points are chosen from a row.
        if (speaks && area != null) {
            Icon(Icons.Rounded.Add, contentDescription = null, tint = colors.text, modifier = Modifier.align(Alignment.Center))
            Column(Modifier.align(Alignment.BottomCenter).padding(ForgeMetrics.space3)) {
                if (points.isNotEmpty()) WaysChips(StudioText.t("Points of the route"), points.indices.map { it.toString() to StudioText.t("Point %lld", it + 1) }, state.chosen?.toString().orEmpty()) { chosen ->
                    chosen.toInt().let { state.choose(if (state.chosen == it) null else it) }
                }
                Box(Modifier.heightIn(min = 48.dp).background(colors.surface, CircleShape).clip(CircleShape).clickable(role = Role.Button) { middle?.let(::set) }.padding(horizontal = ForgeMetrics.space4),
                    contentAlignment = Alignment.Center) { Text(StudioText.t("Set a point in the middle of the map"), style = Forge.type.subhead, color = colors.text) }
            }
        }
    }
}

/** A round button over the drawing; faint while there is nothing to do for it. */
@Composable
private fun MapTool(icon: ImageVector, label: String, enabled: Boolean, onClick: () -> Unit) =
    Box(Modifier.size(48.dp).alpha(if (enabled) 1f else 0.45f).clip(CircleShape).background(Forge.colors.surface).clickable(enabled = enabled, role = Role.Button, onClick = onClick),
        contentAlignment = Alignment.Center) { Icon(icon, contentDescription = label, tint = Forge.colors.text, modifier = Modifier.size(22.dp)) }

/** How far, how long and how much up, with what is to be known about the line. Before the second point: what to do. */
@Composable
private fun PlanFigures(state: PlanRouteState, wire: PlanWire) {
    val units = UnitPrefs.distanceSystem(LocalContext.current)
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        if (wire.points.size < 2) {
            Text(if (wire.points.isEmpty()) StudioText.t("Tap the map to set your start.") else StudioText.t("Tap where you want to go next."), style = Forge.type.headline, color = Forge.sceneInk.text)
            Text(StudioText.t("Tap a point to move or delete it."), style = Forge.type.body, color = Forge.sceneInk.secondary)
            return@Column
        }
        Row(Modifier.semantics(mergeDescendants = true) {}, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space4), verticalAlignment = Alignment.CenterVertically) {
            Text(UnitFormatter.distanceFromMeters(wire.meters, units), style = Forge.type.title1, color = Forge.sceneInk.text)
            Column(Modifier.weight(1f)) {
                wire.seconds?.let { Text(StudioText.t("About %@", durationWords(it / 60)), style = Forge.type.headline, color = Forge.sceneInk.text) }
                Text(ShownWay.climbWords(wire.json, units), style = Forge.type.body, color = Forge.sceneInk.secondary)
            }
            val looking = StudioText.t("Looking for the way")
            if (state.isBusy) CircularProgressIndicator(Modifier.size(18.dp).semantics { contentDescription = looking }, color = Forge.sceneInk.secondary, strokeWidth = 2.dp)
        }
        (wire.notes + listOfNotNull(wire.credit)).forEach { Text(it, style = Forge.type.footnote, color = Forge.sceneInk.secondary) }
    }
}

/** The shape, the sport and the name. */
@Composable
private fun PlanChoices(state: PlanRouteState, wire: PlanWire) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var families by remember { mutableStateOf<JSONArray?>(null) }
    LaunchedEffect(Unit) { families = CoreWayPlan.families(context).rows }
    WaysChips(StudioText.t("Shape"), wire.shapes, wire.shape) { scope.launch { state.edit(context, args("action" to "shape", "shape" to it)) } }
    families?.let { all ->
        WaysChips(StudioText.t("Sport"), all.objects().map { it.optString("id") to it.optString("text") }, wire.family) { scope.launch { state.edit(context, args("action" to "family", "family" to it)) } }
    }
    OutlinedTextField(state.name, { state.name = it }, Modifier.fillMaxWidth(), singleLine = true, label = { Text(StudioText.t("Name, if you like")) },
                      colors = OutlinedTextFieldDefaults.colors(focusedContainerColor = Forge.colors.surface, unfocusedContainerColor = Forge.colors.surface,
                                                                focusedTextColor = Forge.colors.text, unfocusedTextColor = Forge.colors.text))
    if (wire.canReverse || wire.steepText != null) ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        if (wire.canReverse) HubRow(Icons.Rounded.SwapHoriz, Forge.colors.trainingAccent, StudioText.t("Turn the direction around"), "") { scope.launch { state.edit(context, args("action" to "reverse")) } }
        if (wire.canReverse && wire.steepText != null) HubDivider(ForgeMetrics.space4)
        wire.steepText?.let { words ->
            Box(Modifier.padding(horizontal = ForgeMetrics.space4)) { ForgeToggleRow(words, null, wire.avoidsSteep) { on -> scope.launch { state.edit(context, args("action" to "avoidSteep", "on" to on)) } } }
        }
    }
}

/** What can be done with the chosen point. */
@Composable
private fun PlanPoint(state: PlanRouteState, wire: PlanWire, index: Int, onSplit: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val tint = Forge.colors.trainingAccent
    var asksSplit by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(StudioText.t("Point %lld", index + 1), Modifier.weight(1f).semantics { heading() }, style = Forge.type.headline, color = Forge.sceneInk.text)
        ForgeTextAction(StudioText.t("Done")) { state.choose(null) }
    }
    if (state.tap != PlanRouteState.Tap.Add) Text(if (state.tap == PlanRouteState.Tap.Move) StudioText.t("Tap the new place on the map.") else StudioText.t("Tap where the new point goes."),
                                                  style = Forge.type.body, color = Forge.sceneInk.text)
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        HubRow(if (state.tap == PlanRouteState.Tap.Move) Icons.Rounded.TouchApp else Icons.Rounded.OpenWith, tint, StudioText.t("Move"), "") { state.wait(PlanRouteState.Tap.Move) }
        HubDivider(MenuRowLabelInset)
        if (!wire.isFull) {
            HubRow(if (state.tap == PlanRouteState.Tap.Insert) Icons.Rounded.TouchApp else Icons.Rounded.Add, tint, StudioText.t("Add a point after it"), "") { state.wait(PlanRouteState.Tap.Insert) }
            HubDivider(MenuRowLabelInset)
        }
        if (wire.canSplit(index)) {
            HubRow(Icons.Rounded.ContentCut, tint, StudioText.t("Cut the route in two here"), "") { asksSplit = true }
            HubDivider(MenuRowLabelInset)
        }
        HubRow(Icons.Rounded.Delete, ForgeTokens.Color.systemRed.resolve(), StudioText.t("Delete"), "") { scope.launch { state.removeChosen(context) } }
    }
    if (asksSplit) AlertDialog(onDismissRequest = { asksSplit = false }, title = { Text(StudioText.t("Cut the route in two here")) },
        text = { Text(StudioText.t("Both parts are saved as routes of their own. A route you saved before stays as it is.")) },
        confirmButton = { TextButton({ asksSplit = false; onSplit() }) { Text(StudioText.t("Save both parts")) } },
        dismissButton = { TextButton({ asksSplit = false }) { Text(StudioText.t("Cancel")) } })
}
