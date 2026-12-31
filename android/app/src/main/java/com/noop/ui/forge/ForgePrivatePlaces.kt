package com.noop.ui.forge

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.LocationOff
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.analytics.RouteMath.LatLng
import com.noop.core.CoreAnswer
import com.noop.core.CoreShare
import com.noop.core.CoreStudio.objects
import com.noop.core.CoreStudio.strings
import com.noop.core.CoreWayPlan
import com.noop.core.CoreWays
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import com.noop.ui.UnitFormatter
import com.noop.ui.UnitPrefs
import kotlinx.coroutines.launch
import org.json.JSONObject
import kotlin.math.roundToInt

/**
 * The places no shared picture may show (`CoreWays.places`): what the circle does, the places, and one that cannot be read by name,
 * because until it is gone nothing can be shared. The iPhone's `ForgePrivatePlacesPage`.
 *
 * Analysis migration required: no.
 */
@Suppress("UNUSED_PARAMETER")
@Composable
internal fun ForgePrivatePlacesPage(viewModel: AppViewModel, onBack: () -> Unit, onOpen: (MoreDest) -> Unit) = PrivatePlaces(onBack)

@Composable
internal fun PrivatePlaces(onBack: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val units = UnitPrefs.distanceSystem(context)
    var round by remember { mutableIntStateOf(0) }
    var page by remember { mutableStateOf<JSONObject?>(null) }
    var question by remember { mutableStateOf<JSONObject?>(null) }
    /** Whether files leave the places out as well (`wayplan.files`); null until it is read. */
    var files by remember { mutableStateOf<JSONObject?>(null) }
    var failed by remember { mutableStateOf(false) }
    /** The place being changed; an empty one is new. */
    var edited by remember { mutableStateOf<JSONObject?>(null) }
    LaunchedEffect(round) {
        val got = CoreWays.places(context).json
        if (got != null) page = got
        files = CoreWayPlan.files(context).json ?: files
        failed = got == null
        // Beside a place that cannot be read the core knows no answer; the page then offers nothing.
        question = CoreShare.place(context, map = true).json?.takeIf { it.optBoolean("ask") }
    }
    ForgePlainPage(MoreDest.PrivatePlaces.pageTitle(), onBack) {
        page?.let { p ->
            if (p.optJSONArray("places").objects().isEmpty()) RoutePhotoCard(R.drawable.route_photo_private, StudioText.t("Keep your front door to yourself"),
                                                                            StudioText.t("Mark your home once and it stays out of every picture."), room = 88.dp)
            Text(p.optString("text"), style = Forge.type.body, color = Forge.colors.text)
            ForgeQuietText(p.optString("limitText"))
            val unreadable = p.optJSONArray("unreadableIds").strings()
            if (unreadable.isNotEmpty()) ForgeCard(Modifier.fillMaxWidth()) {
                Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                    Text(p.optString("unreadableText"), style = Forge.type.subhead, color = Forge.colors.text)
                    unreadable.forEach { id ->
                        ForgeCardButtons(StudioText.t("Delete"), StudioText.t("Try again"), tint = ForgeTokens.Color.systemRed.resolve(), onSecond = { round++ }) {
                            scope.launch { failed = !CoreWays.deletePlace(context, id).ok; round++ }
                        }
                    }
                }
            }
            question?.let { q -> PlaceQuestionCard(q) { round++ } }
            val places = p.optJSONArray("places").objects()
            ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
                places.forEach { place ->
                    HubRow(Icons.Rounded.LocationOff, Forge.colors.trainingAccent, place.optString("name").ifEmpty { StudioText.t("Private place") },
                           StudioText.t("Hidden within %@", UnitFormatter.distanceFromMeters(place.optDouble("radiusM"), units))) { edited = place }
                    HubDivider(MenuRowLabelInset)
                }
                HubRow(Icons.Rounded.Add, Forge.colors.trainingAccent, StudioText.t("Add a place"), if (places.isEmpty()) StudioText.t("Your home, for example") else "") { edited = JSONObject() }
            }
            files?.let { f ->
                ForgeCard(Modifier.fillMaxWidth()) {
                    ForgeToggleRow(f.optString("titleText"), f.optString("detailText"), f.optBoolean("hides")) { on ->
                        scope.launch { CoreWayPlan.files(context, on).json.let { failed = it == null; if (it != null) files = it } }
                    }
                }
            }
        }
        if (failed) ForgeCard(Modifier.fillMaxWidth()) { ForgeStateLine(ForgeShown.Failed { round++ }) }
        else if (page == null) ForgeCard(Modifier.fillMaxWidth()) { ForgeStateLine(ForgeShown.Loading()) }
    }
    edited?.let { place -> page?.let { p -> PrivatePlaceSheet(place, p, { round++ }) { edited = null } } }
}

/** Marks a private place or changes one: the own ways under a circle that stands still, a name, how far around it is hidden. */
@Composable
private fun PrivatePlaceSheet(place: JSONObject, limits: JSONObject, onDone: () -> Unit, onDismiss: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val units = UnitPrefs.distanceSystem(context)
    val id = place.optString("id").ifEmpty { null }
    val known = if (id == null) null else LatLng(place.optDouble("lat"), place.optDouble("lon"))
    var name by remember { mutableStateOf(place.optString("name")) }
    var radius by remember { mutableDoubleStateOf(if (id == null) limits.optDouble("usualRadiusM") else place.optDouble("radiusM")) }
    /** Where the drawing is sent to, and what the wearer chose with it. */
    var target by remember { mutableStateOf(known) }
    var middle by remember { mutableStateOf(known) }
    var where by remember { mutableStateOf<WhereIAm?>(null) }
    var busy by remember { mutableStateOf(false) }
    var refusal by remember { mutableStateOf<String?>(null) }
    var asksDelete by remember { mutableStateOf(false) }
    val ways = rememberUsualWays()
    val findMe = rememberWhereIAm { got ->
        busy = false
        where = got
        if (got is WhereIAm.Here) { target = got.at; middle = got.at }
    }
    fun write(change: suspend () -> CoreAnswer) {
        busy = true
        scope.launch {
            val done = change()
            busy = false
            if (done.ok) { onDone(); onDismiss() } else refusal = done.refusalText ?: StudioText.t("That was not saved. Try again.")
        }
    }
    val area = target?.let { at -> remember(at) { WaysArea.around(at, 1_500.0) } } ?: ways?.second?.middle?.let { at -> remember(at) { WaysArea.around(at, 1_500.0) } }
    val distance = UnitFormatter.distanceFromMeters(radius, units)
    ForgeOverlayPage(onDismiss) { ForgeSceneBackdrop(ForgeBackdrop.Canvas) { ForgePlainPage(StudioText.t(if (id == null) "Add a place" else "Private place"), onDismiss) {
        if (area != null) {
            val streets = rememberGround(middle ?: area.middle, 1_800.0)
            WaysCanvas(ways?.first.orEmpty(), area, StudioText.t("Map to choose the place"), Modifier.fillMaxWidth().ways(300.dp), moves = true, quiet = true, ground = streets, circleM = radius, onMiddle = { middle = it })
            ForgeQuietText(StudioText.t("Move the map until the circle lies on the place."))
        } else if (ways != null) ForgeQuietText(StudioText.t("Without a recorded route there is no map here. Go to the place and use where you are."))
        ForgeTextAction(StudioText.t("Use where I am now")) { if (!busy) { busy = true; findMe() } }
        where?.let { WhereIAmNote(it, StudioText.t("Choose the place on the map.")) }
        OutlinedTextField(name, { name = it }, Modifier.fillMaxWidth(), singleLine = true, label = { Text(StudioText.t("Name")) }, placeholder = { Text(StudioText.t("Home")) },
                          colors = OutlinedTextFieldDefaults.colors(focusedContainerColor = Forge.colors.surface, unfocusedContainerColor = Forge.colors.surface,
                                                                    focusedTextColor = Forge.colors.text, unfocusedTextColor = Forge.colors.text))
        Text(StudioText.t("Hidden within %@", distance), style = Forge.type.body, color = Forge.colors.text)
        val spoken = StudioText.t("How far around it is hidden")
        Slider(radius.toFloat(), { radius = (it / 100).roundToInt() * 100.0 }, Modifier.semantics { contentDescription = spoken; stateDescription = distance },
               valueRange = limits.optDouble("minRadiusM").toFloat()..limits.optDouble("maxRadiusM").toFloat(),
               colors = SliderDefaults.colors(thumbColor = Forge.colors.accent, activeTrackColor = Forge.colors.accent))
        refusal?.let { MarkedNote(it, warning = true) }
        ForgeCardButtons(StudioText.t("Save"), if (id == null) null else StudioText.t("Delete this place"), busy = busy || middle == null, onSecond = { asksDelete = true }) {
            middle?.let { at -> write { CoreWays.savePlace(context, name, at.lat, at.lon, radius, id) } }
        }
    } } }
    if (asksDelete && id != null) AlertDialog(onDismissRequest = { asksDelete = false }, title = { Text(StudioText.t("Delete this place?")) },
        text = { Text(StudioText.t("Pictures you share after this show the routes around it.")) },
        confirmButton = { TextButton({ asksDelete = false; write { CoreWays.deletePlace(context, id) } }) { Text(StudioText.t("Delete"), color = ForgeTokens.Color.systemRed.resolve()) } },
        dismissButton = { TextButton({ asksDelete = false }) { Text(StudioText.t("Cancel")) } })
}
