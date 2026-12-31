package com.noop.ui.forge

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.FormatListBulleted
import androidx.compose.material.icons.rounded.LocationOff
import androidx.compose.material.icons.rounded.OpenInFull
import androidx.compose.material.icons.rounded.Route
import androidx.compose.material.icons.rounded.Timer
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.noop.analytics.RouteMath.LatLng
import com.noop.core.CoreRoutes
import com.noop.core.CoreStudio.objects
import com.noop.core.CoreStudio.str
import com.noop.core.CoreWays
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import com.noop.ui.UnitPrefs
import kotlinx.coroutines.delay
import org.json.JSONObject

/** What `ways.map` answered, ready to draw. */
internal class WaysMapPage(json: JSONObject) {
    private val page = json.optJSONObject("page") ?: JSONObject()
    private val map = page.optJSONObject("map") ?: JSONObject()
    val lines = WaysLine.of(map)
    val sessions = map.optInt("sessions")
    val maxUses = map.optInt("maxUses")
    val usual = WaysArea.of(json.optJSONArray("usualBounds"))
    val all = WaysArea.of(map.optJSONArray("bounds"))
    val years = page.optJSONArray("years")?.let { a -> List(a.length()) { a.optInt(it) } }.orEmpty()
    val families = json.optJSONArray("families").objects().map { it.optString("id") to it.optString("text") }
    val emptyText = json.str("emptyText")
    val onceText = json.optString("onceText")
    val mostText = json.optString("mostText")
}

/** The ground of a drawing of ways. */
@Composable
internal fun Modifier.ways(height: Dp): Modifier = this.height(height).clip(RoundedCornerShape(ForgeMetrics.innerRadius)).background(Forge.colors.inset)

/** All ways, coarse, and where most of them lie: what a place is chosen on. Null until they are read. */
@Composable
internal fun rememberUsualWays(): Pair<List<WaysLine>, WaysArea?>? {
    val context = LocalContext.current
    var ways by remember { mutableStateOf<Pair<List<WaysLine>, WaysArea?>?>(null) }
    LaunchedEffect(Unit) { ways = CoreWays.map(context, detailM = 20.0).json?.let { WaysMapPage(it) }.let { (it?.lines.orEmpty()) to it?.usual } }
    return ways
}

/** "Cycling, 2026", "All sports, all years". */
private fun words(page: WaysMapPage, family: String, year: Int) =
    (page.families.toMap()[family] ?: StudioText.t("All sports")) + ", " + if (year == 0) StudioText.t("all years") else year.toString()

/**
 * Planning a route, every way the wearer took on one map, their routes, new ones, and the places no picture shows (`CoreWays`, `CoreRoutes`). The
 * iPhone's `ForgeWaysPage`. Reads what `CoreRouteRefresh` left behind; it is never started from here.
 *
 * Analysis migration required: no.
 */
@Composable
internal fun ForgeWaysPage(viewModel: AppViewModel, onBack: () -> Unit, onOpen: (MoreDest) -> Unit) = Ways(onBack, onOpen)

/** The page without the app's model, for a workout's page that leads here. */
@Composable
internal fun Ways(onBack: () -> Unit, onOpen: (MoreDest) -> Unit) {
    val context = LocalContext.current
    val units = UnitPrefs.distanceSystem(context)
    var family by rememberSaveable { mutableStateOf("") }
    /** 0: all of them. */
    var year by rememberSaveable { mutableIntStateOf(0) }
    var round by remember { mutableIntStateOf(0) }
    var page by remember { mutableStateOf<WaysMapPage?>(null) }
    var mapFailed by remember { mutableStateOf(false) }
    var own by remember { mutableStateOf<OwnWays?>(null) }
    /** The first of the list, favourites before the others. */
    var first by remember { mutableStateOf<List<OwnWays.Row>>(emptyList()) }
    var ownFailed by remember { mutableStateOf(false) }
    var way by remember { mutableStateOf<ShownWay?>(null) }
    var listsAll by remember { mutableStateOf(false) }
    var large by remember { mutableStateOf(false) }
    var shares by remember { mutableStateOf(false) }
    // What was read before stays while something else is read, also when that fails.
    LaunchedEffect(family, year, round) {
        val got = CoreWays.map(context, family.ifEmpty { null }?.let { listOf(it) }, year.takeIf { it > 0 }, detailM = 20.0).json
        if (got != null) page = WaysMapPage(got)
        mapFailed = got == null
    }
    LaunchedEffect(round, PlannedRoutes.changes) {
        val got = CoreRoutes.own(context).json
        if (got != null) {
            val read = OwnWays.of(got, units)
            CoreRoutes.shelf(context, read.items, "", "", "").json?.let { first = read.rows(it).take(read.few) }
            own = read
        }
        ownFailed = got == null
    }
    val shown = page
    val mine = own
    ForgePlainPage(MoreDest.Ways.pageTitle(), onBack) {
        PlanRouteEntry(mine?.routes?.firstOrNull()?.first)
        if (shown?.years?.isEmpty() == true && mine != null && mine.routes.isEmpty() && mine.courses.isEmpty() && mine.planned.isEmpty()) {
            ForgeCard(Modifier.fillMaxWidth()) { FigureBesideEmpty { ForgeStateLine(ForgeShown.Empty(shown.emptyText.orEmpty())) } }
        } else {
            if (shown == null || shown.years.isNotEmpty()) ForgeCard(Modifier.fillMaxWidth()) {
                Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                    if (shown != null) {
                        WaysChoiceBar(shown, family, year, { family = it }) { year = it }
                        if (shown.lines.isEmpty()) ForgeStateLine(ForgeShown.Empty(shown.emptyText.orEmpty(), StudioText.t("Show all") to { family = ""; year = 0 }))
                        else {
                            Box(Modifier.clickable(role = Role.Button, onClickLabel = StudioText.t("Opens the map large")) { large = true }) {
                                WaysCanvas(shown.lines, shown.usual, StudioText.t("Map of your ways: %@", words(shown, family, year)), Modifier.fillMaxWidth().ways(280.dp))
                                Icon(Icons.Rounded.OpenInFull, contentDescription = null, tint = Forge.colors.text,
                                     modifier = Modifier.align(Alignment.TopEnd).padding(8.dp).background(Forge.colors.surface, CircleShape).padding(8.dp).size(16.dp))
                            }
                            Row(verticalAlignment = Alignment.Bottom) {
                                WaysLegend(shown, Modifier.weight(1f))
                                ForgeTextAction(StudioText.t("Share")) { shares = true }
                            }
                        }
                    }
                    if (mapFailed) ForgeStateLine(ForgeShown.Failed { round++ }) else if (shown == null) ForgeStateLine(ForgeShown.Loading(4))
                }
            }
            Text(StudioText.t("Your routes"), Modifier.padding(top = ForgeMetrics.space3).semantics { heading() }, style = Forge.type.title2, color = Forge.sceneInk.text)
            if (mine != null && first.isNotEmpty()) {
                ShelfRows(first, units, { way = it }) {
                    if (mine.byRef.size > mine.few) {
                        HubDivider(ForgeMetrics.space4)
                        HubRow(Icons.AutoMirrored.Rounded.FormatListBulleted, Forge.colors.trainingAccent, StudioText.t("All your routes"), "", mine.byRef.size.toString()) { listsAll = true }
                    }
                }
            } else if (!ownFailed) ForgeCard(Modifier.fillMaxWidth()) {
                ForgeStateLine(if (mine == null) ForgeShown.Loading()
                               else ForgeShown.Empty(mine.emptyText))
            }
            if (ownFailed) ForgeCard(Modifier.fillMaxWidth()) { ForgeStateLine(ForgeShown.Failed { round++ }) }
        }
        ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
            if (pageReady("newRoutes")) {
                HubRow(Icons.Rounded.Route, Forge.colors.trainingAccent, MoreDest.NewRoutes.pageTitle(), "") { onOpen(MoreDest.NewRoutes) }
                HubDivider(MenuRowLabelInset)
            }
            if (pageReady("speed")) {
                HubRow(Icons.Rounded.Timer, Forge.colors.trainingAccent, MoreDest.Speed.pageTitle(), "") { onOpen(MoreDest.Speed) }
                HubDivider(MenuRowLabelInset)
            }
            HubRow(Icons.Rounded.LocationOff, Forge.colors.trainingAccent, MoreDest.PrivatePlaces.pageTitle(), "") { onOpen(MoreDest.PrivatePlaces) }
        }
    }
    if (listsAll && mine != null) OwnRoutesOverlay(mine, { way = it }) { listsAll = false }
    way?.let { w -> WayOverlay(w) { way = null } }
    if (large && shown != null) ForgeOverlayPage({ large = false }) { WaysLargeMap(shown, family, year) { large = false } }
    if (shares && shown != null) WayShareFlow(ShareSubject.Map(family.ifEmpty { null }, year.takeIf { it > 0 }, words(shown, family, year))) { shares = false }
}

/** The sport and the year of the map. Each row stands only where there is more than one to choose from. */
@Composable
private fun WaysChoiceBar(page: WaysMapPage, family: String, year: Int, onFamily: (String) -> Unit, onYear: (Int) -> Unit) {
    if (page.families.size > 1) WaysChips(StudioText.t("Sport"), listOf("" to StudioText.t("All sports")) + page.families, family, onChoose = onFamily)
    if (page.years.size > 1) WaysChips(StudioText.t("Year"), listOf("0" to StudioText.t("All years")) + page.years.map { it.toString() to it.toString() }, year.toString()) { onYear(it.toInt()) }
}

/** What thin and thick lines mean, and how many workouts are drawn. */
@Composable
private fun WaysLegend(page: WaysMapPage, modifier: Modifier = Modifier) {
    Column(modifier.semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
        Text(StudioText.t("%lld workouts", page.sessions), style = Forge.type.subhead, color = Forge.colors.text)
        if (page.maxUses > 1) listOf(page.onceText to 0, page.mostText to (page.lines.maxOfOrNull { it.level } ?: 0)).forEach { (uses, level) ->
            Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2), verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.width(24.dp).height(WaysLevel.width(level).dp).clearAndSetSemantics {}.background(Forge.colors.trainingAccent.copy(alpha = WaysLevel.opacity(level)), CircleShape))
                Text(uses, style = Forge.type.footnote, color = Forge.colors.textSecondary)
            }
        }
    }
}

/**
 * The map of all ways over the whole screen. It starts where most ways lie; "Show everything" also brings the far ones into sight.
 * Closer up the lines are read again with more detail, and the coarser ones stay until those are there.
 */
@Composable
private fun WaysLargeMap(start: WaysMapPage, family: String, year: Int, onClose: () -> Unit) {
    val context = LocalContext.current
    var sport by rememberSaveable { mutableStateOf(family) }
    var chosenYear by rememberSaveable { mutableIntStateOf(year) }
    var page by remember { mutableStateOf(start) }
    var detail by remember { mutableStateOf(20.0) }
    var showsAll by rememberSaveable { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    /** What the fingers moved it to; null while it lies where it started. */
    var middle by remember(showsAll) { mutableStateOf<LatLng?>(null) }
    var perDp by remember(showsAll) { mutableStateOf<Double?>(null) }
    val area = if (showsAll) page.all else page.usual
    val ground = rememberGround(middle ?: area?.middle, perDp?.let { it * WAYS_SCREEN_DP } ?: area?.reachM ?: 0.0)
    LaunchedEffect(sport, chosenYear, detail) {
        // While the fingers still move, the last one asks.
        delay(250)
        val got = CoreWays.map(context, sport.ifEmpty { null }?.let { listOf(it) }, chosenYear.takeIf { it > 0 }, detail).json
        if (got != null) page = WaysMapPage(got)
        failed = got == null
    }
    Column(Modifier.fillMaxSize().background(Forge.colors.canvas).safeDrawingPadding().padding(horizontal = ForgeMetrics.gutterDetail), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        PageTitle(MoreDest.Ways.pageTitle(), onClose)
        WaysCanvas(page.lines, area, StudioText.t("Map of your ways: %@", words(page, sport, chosenYear)),
                   Modifier.fillMaxWidth().weight(1f).clip(RoundedCornerShape(ForgeMetrics.cardRadius)).background(Forge.colors.inset), moves = true, ground = ground, onMiddle = { middle = it },
                   onZoom = { perDp = it; detail = if (it < 8) 5.0 else if (it < 40) 20.0 else 80.0 })
        if (failed) ForgeQuietText(StudioText.t("This could not be read.")) else page.emptyText?.let { ForgeQuietText(it) }
        WaysChoiceBar(page, sport, chosenYear, { sport = it }) { chosenYear = it }
        Row(verticalAlignment = Alignment.Bottom) {
            WaysLegend(page, Modifier.weight(1f))
            if (page.all != page.usual) ForgeTextAction(StudioText.t(if (showsAll) "Show where I usually am" else "Show everything")) { showsAll = !showsAll }
        }
    }
}
