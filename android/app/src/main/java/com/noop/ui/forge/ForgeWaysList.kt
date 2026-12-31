package com.noop.ui.forge

import android.content.Context
import android.content.ContextWrapper
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.History
import androidx.compose.material.icons.rounded.MyLocation
import androidx.compose.material.icons.rounded.Share
import androidx.compose.material.icons.rounded.Star
import androidx.compose.material.icons.rounded.StarBorder
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.lifecycle.viewmodel.compose.viewModel
import com.noop.analytics.RouteMath.LatLng
import com.noop.core.CoreRoutes
import com.noop.core.CoreWayPlan
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import com.noop.ui.UnitFormatter
import com.noop.ui.UnitPrefs
import com.noop.ui.UnitSystem
import kotlinx.coroutines.launch

/*
 * A way in a list, its page, and the list of all own routes. The iPhone's `WayRow`, `WayPage` and `OwnRoutesPage`.
 * Analysis migration required: no. Presentation only.
 */

/**
 * A page above a sheet or a dialog. Those have a window of their own, and [ForgeOverlayPage] draws below it; this one brings its own
 * place for further pages, so what is opened from it lies above it again.
 */
@Composable
internal fun WaysWindow(onDismiss: () -> Unit, content: @Composable () -> Unit) =
    Dialog(onDismiss, DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
        ForgeOverlayHost { ForgeSceneBackdrop(ForgeBackdrop.Canvas) { content() } }
    }

/** Where the title of a [WayRow] starts, for the line between two. */
internal val WayRowInset = 76.dp

/** One way in a list: its outline, what it is, for a session why it fits, and the way to its page. */
@Composable
internal fun WayRow(way: ShownWay, onOpen: (ShownWay) -> Unit, isFavourite: Boolean = false, /** How far it starts from the wearer, where the list is sorted by that. */ away: String? = null) {
    Row(Modifier.fillMaxWidth().heightIn(min = 64.dp).clickable(role = Role.Button) { onOpen(way) }.semantics(mergeDescendants = true) {}
            .padding(horizontal = ForgeMetrics.space4, vertical = ForgeMetrics.space2),
        horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3), verticalAlignment = Alignment.CenterVertically) {
        WayShape(way.line, Modifier.size(48.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(way.title, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
            (listOf(way.summary, away, way.taken) + way.fits).forEach { line ->
                if (!line.isNullOrEmpty()) Text(line, style = Forge.type.footnote, color = Forge.colors.textSecondary)
            }
        }
        if (isFavourite) Icon(Icons.Rounded.Star, contentDescription = StudioText.t("Favorite"), tint = Forge.colors.trainingAccent, modifier = Modifier.size(16.dp))
        Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = Forge.colors.textTertiary, modifier = Modifier.size(18.dp))
    }
}

/** Ways under each other on one card. */
@Composable
internal fun WayRows(ways: List<ShownWay>, onOpen: (ShownWay) -> Unit, after: (@Composable () -> Unit)? = null) {
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        ways.forEachIndexed { i, way ->
            if (i > 0) HubDivider(WayRowInset)
            WayRow(way, onOpen)
        }
        after?.invoke()
    }
}

/** One choice out of a few, on one line that scrolls sideways. [label] says for TalkBack what is chosen here. */
@Composable
internal fun WaysChips(label: String, items: List<Pair<String, String>>, chosen: String, training: Boolean = false, onChoose: (String) -> Unit) {
    Row(Modifier.fillMaxWidth().semantics { contentDescription = label }.horizontalScroll(rememberScrollState()),
        horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2), verticalAlignment = Alignment.CenterVertically) {
        items.forEach { (id, title) ->
            Box(Modifier.heightIn(min = 48.dp).semantics(mergeDescendants = true) { selected = id == chosen }, contentAlignment = Alignment.Center) {
                ForgeCapsuleChip(title, chosen = id == chosen, training = training) { onChoose(id) }
            }
        }
    }
}

/** One way over the page it was opened from: the lines, its figures, what to look out for, and what can be done with it. */
@Composable
internal fun WayOverlay(way: ShownWay, onDismiss: () -> Unit) = ForgeOverlayPage(onDismiss) {
    ForgeSceneBackdrop(ForgeBackdrop.Canvas) { WayPage(way, onDismiss) }
}

@Composable
private fun WayPage(opened: ShownWay, onBack: () -> Unit) {
    val vm = activityViewModel()
    val context = LocalContext.current
    var way by remember(opened) { mutableStateOf(opened) }
    // A planned route is read again after it was changed; once it is deleted its page closes.
    if (opened.plannedId != null) LaunchedEffect(opened.plannedId, PlannedRoutes.changes) {
        when (val read = PlannedRoutes.read(context, opened.plannedId)) {
            is PlannedRoutes.Read.Here -> way = read.way
            PlannedRoutes.Read.Gone -> onBack()
            PlannedRoutes.Read.Failed -> Unit
        }
    }
    var shares by rememberSaveable { mutableStateOf(false) }
    var large by rememberSaveable { mutableStateOf(false) }
    var pacing by remember(opened) { mutableStateOf<WayPacing?>(null) }
    LaunchedEffect(way) { pacing = CoreWayPlan.look(context, way.ref, way.family)?.let { WayPacing(it, it.optDouble("meters", 0.0)) } }
    var best by remember(opened) { mutableStateOf<ShownWay.Fact?>(null) }
    LaunchedEffect(way.polyline) { best = CoreWayPlan.best(context, way.polyline, way.family, way.workout?.sport)?.let { ShownWay.Fact(it.optString("titleText"), it.optString("valueText")) } }
    // The time of the sections and the time among the figures are one.
    val facts = way.facts(pacing?.seconds) + listOfNotNull(best)
    ForgePlainPage(way.title, onBack) {
        ForgeWayMap(listOf(ForgeWay(listOf(way.line))), StudioText.t("Map of the route: %@", way.title), height = 320.dp, credit = way.credit) { large = true }
        if (way.canBeFollowed) FollowRouteButton(way.id, way.title, way.family)
        way.notes.forEach { ForgeQuietText(it) }
        ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
            facts.forEachIndexed { i, fact ->
                if (i > 0) HubDivider(ForgeMetrics.space4)
                Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).semantics(mergeDescendants = true) {}.padding(horizontal = ForgeMetrics.space4, vertical = ForgeMetrics.space2),
                    horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3), verticalAlignment = Alignment.CenterVertically) {
                    Text(fact.label, Modifier.weight(1f), style = Forge.type.subhead, color = Forge.colors.textSecondary)
                    Text(fact.value, Modifier.weight(1f, fill = false), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
                }
            }
        }
        pacing?.let { WayPaceCard(it, way.family, way.title) }
        // Without a pace nobody can say when it ends.
        if (pacing?.seconds != null) WayBeforeCard(way)
        ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
            WayFavouriteRow(way)
            val last = way.workout
            if (vm != null && last != null) LastWorkoutRow(vm, last)
            HubRow(Icons.Rounded.Share, Forge.colors.trainingAccent, StudioText.t("Share a picture"), "") { shares = true }
        }
        way.plannedId?.let { PlannedWayActions(it, way.title, way.exportNote) }
    }
    if (shares) WayShareFlow(ShareSubject.Line(way.polyline, way.credit, way.exportNote)) { shares = false }
    if (large) ForgeOverlayPage({ large = false }) { WayLargeMap(way) { large = false } }
}

/**
 * One way over the whole page, to move and zoom, over the wearer's other ways and the streets. Where they stand is asked for only when
 * its button is tapped. The iPhone's map on [WayPage] can be moved where it is.
 */
@Composable
private fun WayLargeMap(way: ShownWay, onClose: () -> Unit) {
    val colors = Forge.colors
    val whole = remember(way) { WaysArea.of(listOf(way.line)) }
    var area by remember(way) { mutableStateOf(whole) }
    /** Counts up to lay the drawing on [area] again, also when only the fingers moved it away. */
    var round by remember { mutableStateOf(0) }
    var middle by remember(area, round) { mutableStateOf(area?.middle) }
    var reach by remember(area, round) { mutableStateOf(area?.reachM ?: 0.0) }
    var here by remember { mutableStateOf<LatLng?>(null) }
    var where by remember { mutableStateOf<WhereIAm?>(null) }
    val own = rememberUsualWays()
    val ground = rememberGround(middle, reach)
    val findMe = rememberWhereIAm { got ->
        where = got
        if (got is WhereIAm.Here) { here = got.at; area = WaysArea.around(got.at, 700.0); round += 1 }
    }
    val lines = remember(own) { own?.first.orEmpty().map { WaysLine(it.points, 0) } }
    Column(Modifier.fillMaxSize().background(colors.canvas).safeDrawingPadding().padding(horizontal = ForgeMetrics.gutterDetail), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        PageTitle(way.title, onClose)
        Box(Modifier.fillMaxWidth().weight(1f).clip(RoundedCornerShape(ForgeMetrics.cardRadius)).background(colors.inset)) {
            key(round) {
                WaysCanvas(lines, area, StudioText.t("Map of the route: %@", way.title), Modifier.fillMaxSize(), moves = true, quiet = true, ground = ground,
                           onZoom = { reach = it * WAYS_SCREEN_DP }, onMiddle = { middle = it }, over = { place ->
                    val path = Path()
                    way.line.forEachIndexed { i, p -> place(p).let { if (i == 0) path.moveTo(it.x, it.y) else path.lineTo(it.x, it.y) } }
                    drawPath(path, colors.trainingAccent, style = Stroke(5.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
                    way.line.firstOrNull()?.let { drawStart(place(it), colors.trainingAccent, colors.surface) }
                    here?.let { drawHere(place(it), colors.accent, colors.surface) }
                })
            }
            Box(Modifier.align(Alignment.TopEnd).padding(ForgeMetrics.space3)) { MapTool(Icons.Rounded.MyLocation, StudioText.t("Show where I am"), true, findMe) }
        }
        where?.let { WhereIAmNote(it, StudioText.t("The route is shown all the same.")) }
        ForgeTextAction(StudioText.t("Show the whole route")) { area = whole; round += 1 }
    }
}

/** Nothing when the workout is not among the ones the app holds any more. */
@Composable
private fun LastWorkoutRow(vm: AppViewModel, workout: ShownWay.Workout) {
    val open = rememberWorkoutOpener(vm)
    val rows by vm.workouts.collectAsState()
    val row = remember(rows, workout) { rows.firstOrNull { it.startTs == workout.startTs && it.sport == workout.sport } } ?: return
    HubRow(Icons.Rounded.History, Forge.colors.trainingAccent, StudioText.t("Open the last workout"), "") { open(row) }
    HubDivider(MenuRowLabelInset)
}

/** Routes of the list under each other on one card. */
@Composable
internal fun ShelfRows(rows: List<OwnWays.Row>, units: UnitSystem, onOpen: (ShownWay) -> Unit, after: (@Composable () -> Unit)? = null) {
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        rows.forEachIndexed { i, row ->
            if (i > 0) HubDivider(WayRowInset)
            WayRow(row.way, onOpen, row.isFavourite, row.awayM?.let { StudioText.t("Starts %@ from you", UnitFormatter.distanceFromMeters(it, units)) })
        }
        after?.invoke()
    }
}

/** Every route of the wearer, planned or taken: searched, by sport, and in the order they ask for (`RouteShelf`). */
@Composable
internal fun OwnRoutesOverlay(own: OwnWays, onOpen: (ShownWay) -> Unit, onDismiss: () -> Unit) = ForgeOverlayPage(onDismiss) {
    ForgeSceneBackdrop(ForgeBackdrop.Canvas) {
        val context = LocalContext.current
        val units = UnitPrefs.distanceSystem(context)
        var search by rememberSaveable { mutableStateOf("") }
        var family by rememberSaveable { mutableStateOf("") }
        var order by rememberSaveable { mutableStateOf("favourites") }
        var here by remember { mutableStateOf<LatLng?>(null) }
        var where by remember { mutableStateOf<WhereIAm?>(null) }
        var looks by remember { mutableStateOf(false) }
        var rows by remember { mutableStateOf<List<OwnWays.Row>?>(null) }
        var emptyText by remember { mutableStateOf("") }
        // The nearest first needs to know where the wearer is; asked for only when this order is tapped.
        val findMe = rememberWhereIAm { got ->
            looks = false
            if (got is WhereIAm.Here) { here = got.at; order = "nearest" } else where = got
        }
        LaunchedEffect(own, search, family, order, here) {
            val at = here.takeIf { order == "nearest" }
            val got = CoreRoutes.shelf(context, own.items, search, family, order, at?.lat, at?.lon).json ?: return@LaunchedEffect
            rows = own.rows(got)
            emptyText = got.optString("emptyText")
        }
        ForgePlainPage(StudioText.t("All your routes"), onDismiss) {
            SearchField(search, placeholder = StudioText.t("Search routes")) { search = it }
            if (own.families.size > 1) WaysChips(StudioText.t("Sport"), listOf("" to StudioText.t("All sports")) + own.families, family) { family = it }
            WaysChips(StudioText.t("Order"), own.orders, order) { chosen ->
                where = null
                if (chosen != "nearest" || here != null) order = chosen else if (!looks) { looks = true; findMe() }
            }
            val looking = StudioText.t("Looking for where you are")
            if (looks) CircularProgressIndicator(Modifier.size(20.dp).semantics { contentDescription = looking }, color = Forge.sceneInk.secondary, strokeWidth = 2.dp)
            where?.let { WhereIAmNote(it, StudioText.t("The other orders work without it.")) }
            rows?.let { shown ->
                if (shown.isEmpty()) ForgeCard(Modifier.fillMaxWidth()) { ForgeStateLine(ForgeShown.Empty(emptyText)) } else ShelfRows(shown, units, onOpen)
            }
        }
    }
}

/** Marks a route as a favourite, on its page. Nothing for a way that is not in the wearer's list yet. */
@Composable
private fun WayFavouriteRow(way: ShownWay) {
    if (way.ref.startsWith("line:")) return
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var marked by remember(way.ref) { mutableStateOf<Boolean?>(null) }
    var failed by remember(way.ref) { mutableStateOf(false) }
    LaunchedEffect(way.ref) { marked = CoreRoutes.favourite(context, way.ref, way.polyline).json?.optBoolean("isFavourite") }
    val on = marked == true
    HubRow(if (on) Icons.Rounded.Star else Icons.Rounded.StarBorder, Forge.colors.trainingAccent, if (on) StudioText.t("Remove from favorites") else StudioText.t("Add to favorites"),
           if (failed) StudioText.t("That could not be saved. Nothing was changed.") else "") {
        if (marked != null) scope.launch {
            val now = CoreRoutes.favourite(context, way.ref, way.polyline, !on).json?.takeIf { it.has("isFavourite") }?.optBoolean("isFavourite")
            failed = now == null
            if (now != null) { marked = now; PlannedRoutes.changed() }
        }
    }
    HubDivider(MenuRowLabelInset)
}

/**
 * The app's own model, also from inside a sheet or a page above another one. Asked of the activity and not of the nearest owner: a
 * page of the navigation would make a second one.
 */
@Composable
internal fun activityViewModel(): AppViewModel? {
    var context: Context = LocalContext.current
    while (context is ContextWrapper && context !is ComponentActivity) context = context.baseContext
    val owner = context as? ComponentActivity ?: return null
    return viewModel<AppViewModel>(viewModelStoreOwner = owner)
}
