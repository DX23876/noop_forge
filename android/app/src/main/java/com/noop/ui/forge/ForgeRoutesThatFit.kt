package com.noop.ui.forge

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Map
import androidx.compose.material.icons.rounded.Route
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import com.noop.analytics.RouteMath.LatLng
import com.noop.core.CoreRoutes
import com.noop.core.CoreStudio.dbl
import com.noop.core.CoreStudio.objects
import com.noop.core.CoreStudio.str
import com.noop.core.StudioText
import com.noop.ui.UnitFormatter
import com.noop.ui.UnitPrefs
import org.json.JSONObject

/**
 * Own ways that fit a planned session (`CoreRoutes.suggest`), in its sheet: the best one in a line, all of them behind it. Nothing for
 * a session no way belongs to and for a wearer without a recorded one. The iPhone's `RoutesThatFitRow`.
 *
 * Analysis migration required: no.
 */
@Composable
internal fun RoutesThatFitRow(session: JSONObject) {
    val context = LocalContext.current
    val units = UnitPrefs.distanceSystem(context)
    // The sheet makes a new object of the same session whenever it reads its plan again.
    val key = session.toString()
    var result by remember(key) { mutableStateOf<JSONObject?>(null) }
    var failed by remember(key) { mutableStateOf(false) }
    var near by remember(key) { mutableStateOf<LatLng?>(null) }
    var round by remember(key) { mutableIntStateOf(0) }
    var open by remember(key) { mutableStateOf(false) }
    LaunchedEffect(key, near, round) {
        val got = CoreRoutes.suggest(context, session, near?.lat, near?.lon).json
        if (got != null) result = got
        failed = got == null
    }
    val now = result
    if (if (now == null) !failed else now.str("missing") == "noSession" || now.str("missing") == "noRoutes") return
    val ways = remember(now) { now?.optJSONArray("suggestions").objects().mapNotNull { ShownWay.suggestion(it, units) } }
    val line = if (now == null) StudioText.t("This could not be read. Tap to try again.") else ways.firstOrNull()?.let { "${it.title} · ${it.summary}" } ?: now.str("missingText").orEmpty()
    HubRow(Icons.Rounded.Map, Forge.colors.trainingAccent, StudioText.t("Routes that fit"), line) { if (now == null) round++ else open = true }
    if (open && now != null) WaysWindow({ open = false }) { RoutesThatFit(session, now, ways, failed, { round++ }, { near = it }) { open = false } }
}

/** All of them, nearest first when the wearer wants that, and the way to a new one. */
@Composable
private fun RoutesThatFit(session: JSONObject, result: JSONObject, ways: List<ShownWay>, failed: Boolean, onRetry: () -> Unit, onNear: (LatLng) -> Unit, onBack: () -> Unit) {
    val context = LocalContext.current
    var way by remember { mutableStateOf<ShownWay?>(null) }
    var makesNew by remember { mutableStateOf(false) }
    var place by remember { mutableStateOf<WhereIAm?>(null) }
    var asking by remember { mutableStateOf(false) }
    val findMe = rememberWhereIAm { got ->
        asking = false
        place = got
        if (got is WhereIAm.Here) onNear(got.at)
    }
    LaunchedEffect(Unit) { RegionShelf.read(context) }
    ForgePlainPage(result.optString("title"), onBack) {
        if (ways.isEmpty()) ForgeCard(Modifier.fillMaxWidth()) {
            Text(result.str("missingText").orEmpty(), style = Forge.type.body, color = Forge.colors.text)
            result.str("nearestText")?.let { ForgeQuietText("$it: " + UnitFormatter.distanceFromMeters(result.dbl("nearestM") ?: 0.0, UnitPrefs.distanceSystem(context))) }
        } else {
            WayRows(ways, { way = it })
            when (val at = place) {
                null -> {
                    ForgeTextAction(StudioText.t("Near me first")) { if (!asking) { asking = true; findMe() } }
                    ForgeQuietText(StudioText.t("Your phone then asks if Forge may see where you are. It is used for this list and kept nowhere."))
                }
                is WhereIAm.Here -> Unit
                else -> WhereIAmNote(at, StudioText.t("The routes stay in the order of how well they fit."))
            }
            result.str("methodText")?.let { ForgeQuietText(it) }
        }
        // Only where there is map data to make one of. Hills are looked for on own routes alone.
        if (pageReady("newRoutes") && result.optJSONObject("way")?.optString("kind") != "hills" && (RegionShelf.address != null || !RegionShelf.installed.isNullOrEmpty())) {
            ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
                HubRow(Icons.Rounded.Route, Forge.colors.trainingAccent, StudioText.t("Find a new one"), "") { makesNew = true }
            }
        }
        if (failed) ForgeCard(Modifier.fillMaxWidth()) { ForgeStateLine(ForgeShown.Failed(onRetry)) }
    }
    way?.let { w -> WayOverlay(w) { way = null } }
    if (makesNew) ForgeOverlayPage({ makesNew = false }) { ForgeSceneBackdrop(ForgeBackdrop.Canvas) { NewRoutes(session) { makesNew = false } } }
}
