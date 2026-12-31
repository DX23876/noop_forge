package com.noop.ui.forge

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.analytics.RouteMath
import com.noop.analytics.RouteMath.LatLng
import com.noop.core.CoreShare
import com.noop.core.CoreStudio.str
import com.noop.core.CoreStudio.strings
import com.noop.core.CoreWays
import com.noop.core.StudioText
import com.noop.ui.UnitFormatter
import com.noop.ui.UnitPrefs
import kotlinx.coroutines.launch
import org.json.JSONObject

/** The app name on a shared picture. A name, never translated. */
private const val BRAND_WORD = "Forge"

/*
 * A picture of ways for others: first the question whether the usual start is private, then only what may be seen, on a plain ground
 * without streets. What is left out is decided in the core (`ways.shareLine`, `forSharing`), never here. The iPhone's `WayShareFlow`.
 * Analysis migration required: no.
 */

internal sealed interface ShareSubject {
    /** [words]: "Cycling, 2026". */
    data class Map(val family: String?, val year: Int?, val words: String) : ShareSubject
    data class Line(val polyline: String, val credit: String?, val note: String? = null) : ShareSubject
}

/** What stands on the picture. The lines have been through the core's hiding already. */
private class WayPicture(val lines: List<WaysLine>, val area: WaysArea?, val title: String?, val figure: String, val option: String, val credit: String?)

private sealed interface SharePhase {
    data object Reading : SharePhase
    class Asks(val question: JSONObject) : SharePhase
    class Ready(val picture: WayPicture) : SharePhase
    /** Nothing of the line is left to show, or a private place cannot be read, so nothing leaves the phone. */
    class Not(val text: String, val blocked: Boolean) : SharePhase
    data object Failed : SharePhase
}

@Composable
internal fun WayShareFlow(subject: ShareSubject, onDismiss: () -> Unit) {
    val context = LocalContext.current
    val units = UnitPrefs.distanceSystem(context)
    var round by remember { mutableIntStateOf(0) }
    var phase by remember { mutableStateOf<SharePhase>(SharePhase.Reading) }
    var places by remember { mutableStateOf(false) }
    LaunchedEffect(subject, round) {
        val line = subject as? ShareSubject.Line
        val asked = CoreShare.place(context, polyline = line?.polyline, map = line == null)
        if (asked.json?.optBoolean("ask") == true) { phase = SharePhase.Asks(asked.json); return@LaunchedEffect }
        val got = if (asked.json == null) asked else when (subject) {
            is ShareSubject.Map -> CoreWays.map(context, subject.family?.let { listOf(it) }, subject.year, detailM = 20.0, forSharing = true)
            is ShareSubject.Line -> CoreWays.shareLine(context, subject.polyline)
        }
        val json = got.json
        phase = when {
            json == null -> got.refusalText?.let { SharePhase.Not(it, blocked = got.refusal == "unreadable") } ?: SharePhase.Failed
            json.str("emptyText") != null -> SharePhase.Not(json.optString("emptyText"), blocked = false)
            subject is ShareSubject.Map -> json.optJSONObject("page")?.optJSONObject("map")?.let { map ->
                SharePhase.Ready(WayPicture(WaysLine.of(map), WaysArea.of(json.optJSONArray("usualBounds")), subject.words, StudioText.t("%lld workouts", map.optInt("sessions")),
                                            StudioText.t("Number of workouts"), null))
            } ?: SharePhase.Failed
            else -> {
                val parts = json.optJSONArray("polylines").strings().map { RouteMath.decode(it) }
                SharePhase.Ready(WayPicture(parts.map { WaysLine(it, 3) }, WaysArea.of(parts), null, UnitFormatter.distanceFromMeters(json.optDouble("shownMeters"), units),
                                            StudioText.t("Length of the line you see"), line?.credit))
            }
        }
    }
    val now = phase
    if (now is SharePhase.Ready) {
        ForgeShareSheet("forge-way", onDismiss, listOf(ForgePictureOption("figure", now.picture.option, true)),
                        note = listOfNotNull(StudioText.t("Start, end and private places are hidden. Streets are left out."), (subject as? ShareSubject.Line)?.note).joinToString(" ")) { on, _ -> WayPictureView(now.picture, "figure" in on) }
        return
    }
    StrengthSheet(StudioText.t("Share a picture"), onDismiss, confirm = StudioText.t("Share"), canConfirm = false, onConfirm = {}) {
        when (now) {
            is SharePhase.Asks -> PlaceQuestionCard(now.question) { round++ }
            is SharePhase.Not -> ForgeStateLine(ForgeShown.Empty(now.text, if (now.blocked) StudioText.t("Private places") to { places = true } else null))
            SharePhase.Failed -> ForgeStateLine(ForgeShown.Failed { round++ })
            else -> ForgeStateLine(ForgeShown.Loading(4))
        }
        // Read again when the way back leads here: the place may be gone.
        if (places) WaysWindow({ places = false; round++ }) { PrivatePlaces { places = false; round++ } }
    }
}

/** The shared picture itself: the lines on a plain ground, and what they are. */
@Composable
private fun WayPictureView(picture: WayPicture, showsFigure: Boolean) {
    Column(Modifier.fillMaxSize().background(Forge.colors.canvas).padding(20.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        WaysCanvas(picture.lines, picture.area, StudioText.t("The picture you are about to share"), Modifier.fillMaxWidth().weight(1f))
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Bottom) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                if (showsFigure) ForgeFigureText(picture.figure, forgeFigureStyle(28f), Forge.colors.text)
                picture.title?.let { Text(it, style = Forge.type.subhead, color = Forge.colors.textSecondary) }
                picture.credit?.let { Text(it, style = Forge.type.caption, color = Forge.colors.textSecondary) }
            }
            Text(BRAND_WORD, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.textSecondary)
        }
    }
}

/**
 * "Many of your workouts start here. Is this place private?": the core found the place ([question], `share.workout.place`), the wearer
 * decides and is not asked about it again. The circle shows them how much is meant and leaves the phone nowhere.
 */
@Composable
internal fun PlaceQuestionCard(question: JSONObject, onAnswered: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var busy by remember(question) { mutableStateOf(false) }
    var failed by remember(question) { mutableStateOf(false) }
    val at = LatLng(question.optDouble("lat"), question.optDouble("lon"))
    val radius = question.optDouble("radiusM", 500.0)
    val near = rememberUsualWays()
    fun answer(isPrivate: Boolean) {
        busy = true
        scope.launch {
            val done = if (isPrivate) CoreWays.savePlace(context, StudioText.t("Where I often start"), at.lat, at.lon, radius) else CoreShare.notPrivate(context, at.lat, at.lon)
            busy = false
            failed = !done.ok
            if (done.ok) onAnswered()
        }
    }
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            Text(question.optString("text"), Modifier.semantics { heading() }, style = Forge.type.headline, color = Forge.colors.text)
            WaysCanvas(near?.first.orEmpty(), WaysArea.around(at, radius * 2), StudioText.t("Map of the place where you often start"), Modifier.fillMaxWidth().ways(180.dp),
                       quiet = true, ground = rememberGround(at, radius * 3), marks = true, circleM = radius)
            ForgeQuietText(question.optString("whatText"))
            if (failed) MarkedNote(StudioText.t("That was not saved. Try again."), warning = true)
            ForgeCardButtons(question.optString("yesText"), question.optString("noText"), busy = busy, onSecond = { answer(false) }) { answer(true) }
        }
    }
}
