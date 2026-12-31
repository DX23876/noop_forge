package com.noop.ui.forge

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.analytics.RouteMath.LatLng
import com.noop.core.CoreLoops
import com.noop.core.CoreStudio.objects
import com.noop.core.CoreStudio.str
import com.noop.core.CoreStudio.strings
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import com.noop.ui.UnitFormatter
import com.noop.ui.UnitPrefs
import com.noop.ui.UnitSystem
import kotlinx.coroutines.launch
import org.json.JSONObject
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.roundToInt

/**
 * A route by distance or time: new loops out of map data on the phone (`CoreLoops`), without any the wearer's own ways, and the map data itself.
 * While no map data is published and none lies on the phone, the page says that and offers a loop set by hand as well. The iPhone's
 * `ForgeNewRoutesPage`.
 *
 * Analysis migration required: no.
 */
@Suppress("UNUSED_PARAMETER")
@Composable
internal fun ForgeNewRoutesPage(viewModel: AppViewModel, onBack: () -> Unit, onOpen: (MoreDest) -> Unit) = NewRoutes(null, onBack)

/** With a [session] (`StudioSession` as it came) the loops are made for that one and there is nothing to choose. */
@Composable
internal fun NewRoutes(session: JSONObject?, onBack: () -> Unit) {
    val context = LocalContext.current
    val shelf = RegionShelf
    var round by remember { mutableIntStateOf(0) }
    var plans by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(round) { shelf.read(context) }
    ForgePlainPage(MoreDest.NewRoutes.pageTitle(), onBack) {
        val installed = shelf.installed
        val host = shelf.host
        when {
            installed == null || host == null -> ForgeCard(Modifier.fillMaxWidth()) { ForgeStateLine(if (shelf.failed) ForgeShown.Failed { round++ } else ForgeShown.Loading()) }
            installed.isEmpty() && shelf.address == null -> {
                RoutePhotoCard(R.drawable.route_photo_loop, StudioText.t("Set your loop yourself"), StudioText.t("Two or three points are enough. Forge closes the loop and tells you how long it is."))
                ForgeCardButtons(MoreDest.PlanRoute.pageTitle(), tint = Forge.colors.trainingAccent) { plans = true }
                Loops(session, hasMap = false)
                ForgeCard(Modifier.fillMaxWidth()) {
                    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                        Text(host.optString("notYetText"), style = Forge.type.body, color = Forge.colors.text)
                        ForgeQuietText(host.optString("nextText"))
                    }
                }
            }
            else -> {
                Loops(session, hasMap = installed.isNotEmpty())
                RegionsSection()
            }
        }
    }
    if (plans) PlanRouteOverlay(shape = "loop") { plans = false }
}

private enum class LoopPhase { Idle, Searching, Failed, Answered }

/** What the loops should be like, and the answer (`loops.find`). */
@Composable
private fun Loops(session: JSONObject?, hasMap: Boolean) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val units = UnitPrefs.distanceSystem(context)
    var choices by remember { mutableStateOf<JSONObject?>(null) }
    var sport by rememberSaveable { mutableStateOf("running") }
    /** In the wearer's unit. */
    var length by rememberSaveable { mutableDoubleStateOf(8.0) }
    var byTime by rememberSaveable { mutableStateOf(false) }
    var minutes by rememberSaveable { mutableDoubleStateOf(45.0) }
    var ground by rememberSaveable { mutableStateOf("any") }
    var hills by rememberSaveable { mutableStateOf("any") }
    var phase by remember { mutableStateOf(LoopPhase.Idle) }
    var place by remember { mutableStateOf<WhereIAm?>(null) }
    var result by remember { mutableStateOf<JSONObject?>(null) }
    var longer by remember { mutableStateOf(false) }
    var looser by remember { mutableStateOf(false) }
    var way by remember { mutableStateOf<ShownWay?>(null) }
    LaunchedEffect(Unit) { choices = CoreLoops.choices(context).json }
    val unit = if (units == UnitSystem.IMPERIAL) 1609.344 else 1000.0
    val range = choices?.optJSONObject("ranges")?.optJSONObject(sport)?.let { ceil(it.optDouble("shortestM") / unit).toFloat()..floor(it.optDouble("longestM") / unit).toFloat() }
    val chosen = range?.let { length.coerceIn(it.start.toDouble(), it.endInclusive.toDouble()) } ?: length
    fun search(at: LatLng) {
        scope.launch {
            val list = RegionShelf.rows.takeIf { it.isNotEmpty() }?.let { CoreLoops.savedList(context) }
            val got = if (session != null) CoreLoops.find(context, at.lat, at.lon, session, longer, looser, list)
                      else CoreLoops.find(context, at.lat, at.lon, sport, meters = if (byTime) null else chosen * unit, minutes = if (byTime) minutes else null, ground = ground, hills = hills, longer = longer, looser = looser, list = list)
            result = got.json ?: result
            phase = if (got.json == null) LoopPhase.Failed else LoopPhase.Answered
        }
    }
    val findMe = rememberWhereIAm { got ->
        place = got
        if (got is WhereIAm.Here) search(got.at) else phase = LoopPhase.Idle
    }
    fun find(withLonger: Boolean, withLooser: Boolean) {
        if (phase == LoopPhase.Searching) return
        longer = withLonger
        looser = withLooser
        phase = LoopPhase.Searching
        findMe()
    }
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space4)) {
            choices?.str(if (hasMap) "title" else "wishTitle")?.let { Text(it, Modifier.semantics { heading() }, style = Forge.type.headline, color = Forge.colors.text) }
            if (session != null) Text(StudioText.t("For: %@", session.optString("title")), style = Forge.type.body, color = Forge.colors.text)
            else {
                val sports = listOf("running", "cycling")
                ForgeSegmented(listOf(StudioText.t("Running"), StudioText.t("Cycling")), sports.indexOf(sport)) { sport = sports[it] }
                WaysChips(choices?.str("wishTitle").orEmpty(), listOf("distance" to StudioText.t("Distance"), "time" to StudioText.t("Time")), if (byTime) "time" else "distance") { byTime = it == "time" }
                if (byTime) {
                    val shown = durationWords(minutes)
                    val spoken = StudioText.t("Time")
                    Column {
                        Text(shown, style = Forge.type.body, color = Forge.colors.text)
                        Slider(minutes.toFloat(), { minutes = (it / 5).roundToInt() * 5.0 }, Modifier.semantics { contentDescription = spoken; stateDescription = shown }, valueRange = 20f..240f,
                               colors = SliderDefaults.colors(thumbColor = Forge.colors.trainingAccent, activeTrackColor = Forge.colors.trainingAccent))
                    }
                } else range?.let { possible ->
                    val shown = UnitFormatter.distanceFromMeters(chosen * unit, units)
                    val spoken = StudioText.t("Distance")
                    Column {
                        Text(shown, style = Forge.type.body, color = Forge.colors.text)
                        Slider(chosen.toFloat(), { length = it.roundToInt().toDouble() }, Modifier.semantics { contentDescription = spoken; stateDescription = shown }, valueRange = possible,
                               colors = SliderDefaults.colors(thumbColor = Forge.colors.trainingAccent, activeTrackColor = Forge.colors.trainingAccent))
                    }
                }
                if (hasMap) {
                    WaysChips(StudioText.t("Surface"), choices.options("ground"), ground) { ground = it }
                    WaysChips(StudioText.t("Up and down"), choices.options("hills"), hills) { hills = it }
                }
            }
            ForgeCardButtons(if (hasMap) StudioText.t("Find loops from here") else choices?.str("wishFindText").orEmpty(), tint = Forge.colors.trainingAccent, busy = phase == LoopPhase.Searching) { find(withLonger = false, withLooser = false) }
            choices?.str(if (hasMap) "methodText" else "wishMethodText")?.let { ForgeQuietText(it) }
        }
    }
    val answer = result
    when (phase) {
        LoopPhase.Idle -> place?.let { got -> if (got !is WhereIAm.Here) ForgeCard(Modifier.fillMaxWidth()) { WhereIAmNote(got, if (hasMap) StudioText.t("New loops start where you are, so they need it.") else StudioText.t("Routes near you can only be found with it.")) } }
        LoopPhase.Searching -> ForgeCard(Modifier.fillMaxWidth()) { ForgeStateLine(ForgeShown.Loading(4)) }
        LoopPhase.Failed -> ForgeCard(Modifier.fillMaxWidth()) { ForgeStateLine(ForgeShown.Failed { find(longer, looser) }) }
        LoopPhase.Answered -> if (answer != null) LoopAnswer(answer, units, hasMap, { way = it }) { offer -> find(longer || offer == "longer", offer == "looser") }
    }
    way?.let { w -> WayOverlay(w) { way = null } }
}

private fun JSONObject?.options(key: String) = this?.optJSONArray(key).objects().map { it.optString("id") to it.optString("text") }

@Composable
private fun LoopAnswer(answer: JSONObject, units: UnitSystem, hasMap: Boolean, onOpen: (ShownWay) -> Unit, onOffer: (String) -> Unit) {
    val context = LocalContext.current
    val loops = remember(answer) { answer.optJSONArray("loops").objects().mapNotNull { ShownWay.loop(it, answer.str("creditText"), units) } }
    if (loops.isNotEmpty()) {
        WayRows(loops, onOpen)
        // The makers of the map data are named beside what was made of it, with the way to their terms.
        answer.str("creditText")?.let { credit ->
            Text(credit, Modifier.heightIn(min = 48.dp).clickable { runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(answer.optString("creditUrl")))) } }.wrapContentHeight(),
                 style = Forge.type.footnote.copy(textDecoration = TextDecoration.Underline), color = Forge.sceneInk.secondary)
        }
    }
    val own = answer.optJSONObject("own")
    val ownWays = remember(answer) {
        own?.let { o -> o.optJSONArray("routes").objects().mapNotNull { ShownWay.suggestion(it, units) } + o.optJSONArray("turned").objects().mapNotNull { ShownWay.turned(it, o, units) } }.orEmpty()
    }
    if (ownWays.isNotEmpty()) WayRows(ownWays, onOpen)
    // Without any map data the page has said that already.
    val missing = answer.str("missingText")?.takeIf { hasMap || answer.str("missing") != "noRegion" }
    val ownText = own?.let { it.str("missingText") ?: it.str("titleText") }
    val notes = listOfNotNull(answer.str("unfinishedText")) + answer.optJSONArray("brokenTexts").strings() + listOfNotNull(answer.str("oldText")) +
        if (loops.isEmpty()) emptyList() else listOfNotNull(answer.str("climbMethodText"), answer.str("careText"))
    val offers = answer.optJSONArray("offers").objects()
    if (notes.isEmpty() && offers.isEmpty() && missing == null && ownText == null) return
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            missing?.let { Text(it, style = Forge.type.body, color = Forge.colors.text) }
            ownText?.let { if (missing == null && ownWays.isEmpty()) Text(it, style = Forge.type.body, color = Forge.colors.text) else ForgeQuietText(it) }
            notes.forEach { ForgeQuietText(it) }
            offers.forEach { offer -> ForgeCardButtons(offer.optString("text"), tint = Forge.colors.trainingAccent) { onOffer(offer.optString("id")) } }
        }
    }
}
