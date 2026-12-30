package com.noop.ui.forge

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.DirectionsBike
import androidx.compose.material.icons.automirrored.rounded.DirectionsRun
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.Pool
import androidx.compose.material.icons.rounded.Rowing
import androidx.compose.material.icons.rounded.Star
import androidx.compose.material.icons.rounded.StarBorder
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.core.ChartFigure
import com.noop.core.CoreTrainingProgress
import com.noop.core.CoreTrainingReports
import com.noop.core.StudioText
import com.noop.ui.Sparkline
import com.noop.ui.legibleText
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** At most this many tracks stand first (`ProgressTracks.shownLimit`); the core refuses more, this only dims the star. */
private const val SHOWN_LIMIT = 4
private const val LIST = "list"

/**
 * "Fitness and progress": the few lifts and sports the wearer chose lead (iOS `TrainingProgressSection`), then [rest]. The
 * full list and one track's page open over it and come back to the same place.
 */
@Composable
internal fun ForgeFitnessPage(revision: Int, onClose: () -> Unit, rest: @Composable () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var page by remember { mutableStateOf(ForgeTabCache.get<CoreTrainingProgress.Page>("training.progress")) }
    // The pages open over this one: the list, and a track's id. A track opened from the list goes back to it.
    var open by rememberSaveable { mutableStateOf(emptyList<String>()) }
    val scroll = rememberScrollState()
    val listScroll = rememberScrollState()
    LaunchedEffect(revision) {
        page = withContext(Dispatchers.IO) { CoreTrainingProgress.read(context, dismissedTrainingWorkouts(context)) }
            ?.also { ForgeTabCache.put("training.progress", it) } ?: page
    }
    val back = { open = open.dropLast(1) }
    if (open.isNotEmpty()) BackHandler { back() }
    val p = page
    val track = p?.tracks?.firstOrNull { it.id == open.lastOrNull() }
    when {
        track != null -> ProgressColumn(rememberScrollState()) {
            PageTitle(track.name, back)
            TrackDetail(track)
        }
        p != null && open.lastOrNull() == LIST -> ProgressColumn(listScroll) {
            PageTitle(StudioText.t("Your progress"), back)
            ReportNote(StudioText.t("Tap the star to choose what is shown first. Up to four fit."))
            listOf("Strength" to p.tracks.filter { it.isLift }, "Cardio" to p.tracks.filter { !it.isLift }).forEach { (title, tracks) ->
                if (tracks.isNotEmpty()) TrackGroup(StudioText.t(title), tracks, p.shown, onOpen = { open = open + it }) { id ->
                    scope.launch {
                        val shown = withContext(Dispatchers.IO) { CoreTrainingProgress.toggle(context, id, p.shown) }
                        page = p.copy(shown = shown).also { ForgeTabCache.put("training.progress", it) }
                    }
                }
            }
        }
        else -> ProgressColumn(scroll) {
            PageTitle(StudioText.t("Fitness and progress"), onClose)
            if (p != null) ProgressSection(p) { open = open + it }
            rest()
        }
    }
}

@Composable
private fun ProgressColumn(scroll: androidx.compose.foundation.ScrollState, content: @Composable () -> Unit) =
    Column(Modifier.fillMaxSize().verticalScroll(scroll).statusBarsPadding().navigationBarsPadding().padding(ForgeMetrics.screenPadding),
           verticalArrangement = Arrangement.spacedBy(ForgeMetrics.gap)) { content() }

@Composable
private fun ProgressSection(page: CoreTrainingProgress.Page, onOpen: (String) -> Unit) {
    val shown = page.shown.mapNotNull { id -> page.tracks.firstOrNull { it.id == id } }
    ForgeSectionLabel(StudioText.t("Your progress"), style = Forge.type.title2, color = Forge.colors.text)
    ForgeCard(Modifier.fillMaxWidth()) {
        if (shown.isEmpty()) {
            Text(StudioText.t("Log a lift or record a workout to see your progress here."), style = Forge.type.subhead,
                 color = Forge.colors.textSecondary)
        } else Column {
            shown.forEach { track ->
                TrackRow(track, showsSymbol = true) { onOpen(track.id) }
                StrengthRule()
            }
            Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable { onOpen(LIST) }, verticalAlignment = Alignment.CenterVertically) {
                Text(StudioText.t("Show all and choose"), style = Forge.type.subhead, color = Forge.colors.text, modifier = Modifier.weight(1f))
                Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, contentDescription = null, tint = Forge.colors.textTertiary)
            }
        }
    }
}

@Composable
private fun TrackGroup(title: String, tracks: List<CoreTrainingProgress.Track>, shown: List<String>, onOpen: (String) -> Unit,
                       onStar: (String) -> Unit) {
    ForgeSectionLabel(title, style = Forge.type.title2, color = Forge.colors.text)
    ForgeCard(Modifier.fillMaxWidth()) {
        Column {
            tracks.forEachIndexed { i, track ->
                if (i > 0) StrengthRule()
                Row(verticalAlignment = Alignment.CenterVertically) {
                    val on = track.id in shown
                    // The last one stays and a fifth does not fit; a star that would do nothing is drawn as such.
                    val usable = if (on) shown.size > 1 else shown.size < SHOWN_LIMIT
                    val label = (if (on) StudioText.t("Shown first") else StudioText.t("Show first")) + ", " + track.name
                    IconButton(onClick = { onStar(track.id) }, enabled = usable) {
                        Icon(if (on) Icons.Rounded.Star else Icons.Rounded.StarBorder, contentDescription = label,
                             tint = if (on) ForgeTokens.StrandPalette.statusWarningForeground.resolve() else Forge.colors.textTertiary,
                             modifier = Modifier.alpha(if (usable || on) 1f else 0.4f))
                    }
                    TrackRow(track, showsSymbol = false, modifier = Modifier.weight(1f)) { onOpen(track.id) }
                }
            }
        }
    }
}

@Composable
private fun TrackRow(track: CoreTrainingProgress.Track, showsSymbol: Boolean, modifier: Modifier = Modifier, onClick: () -> Unit) {
    val color = track.color
    val large = LocalDensity.current.fontScale >= 1.3f
    Row(modifier.fillMaxWidth().clickable(onClick = onClick).padding(vertical = ForgeMetrics.space2)
            .semantics(mergeDescendants = true) {},
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        if (showsSymbol) Icon(track.symbol, contentDescription = null, tint = color, modifier = Modifier.size(24.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(track.name, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
            if (track.verdict.isNotEmpty())
                Text(track.verdict, style = Forge.type.caption.copy(fontWeight = FontWeight.SemiBold), color = track.verdictColor)
            ReportNote(track.detail)
        }
        if (track.curve.size > 1 && track.hasVerdict && !large) Sparkline(track.curve, Modifier.width(64.dp).height(28.dp), color)
        Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, contentDescription = null, tint = Forge.colors.textTertiary)
    }
}

/** One track in full: the verdict, the curve over a chosen span, and its best and latest value. */
@Composable
private fun TrackDetail(track: CoreTrainingProgress.Track) {
    // Days back; null is everything.
    var span by rememberSaveable { mutableStateOf<Int?>(365) }
    val points = remember(track, span) {
        val from = span?.let { LocalDate.now().minusDays(it - 1L).toString() }.orEmpty()
        track.points.filter { it.day >= from }
    }
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                if (track.verdict.isNotEmpty()) Text(track.verdict, style = Forge.type.title2, color = track.verdictColor)
                Text(track.detail, style = Forge.type.subhead, color = Forge.colors.textSecondary)
            }
            Segmented(listOf(90, 365, null), span, { StudioText.t(when (it) { 90 -> "3 months"; 365 -> "1 year"; else -> "All" }) }) { span = it }
            ReportNote(track.measureTitle)
            if (points.size < 2) Text(StudioText.t("Too few sessions"), style = Forge.type.subhead, color = Forge.colors.textSecondary)
            else TrackChart(track, points)
        }
    }
    val best = track.best
    val latest = track.points.lastOrNull()
    if (best != null && latest != null) ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            TrackFact(StudioText.t(if (track.direction == "none") "Longest" else "Best"), best)
            StrengthRule()
            TrackFact(StudioText.t("Last"), latest)
        }
    }
    ReportNote(track.explanation)
}

@Composable
private fun TrackChart(track: CoreTrainingProgress.Track, points: List<CoreTrainingProgress.Point>) {
    // Up is always better: fewer heartbeats are drawn turned over, and read out as they are.
    val sign = if (track.lowerIsBetter) -1 else 1
    val texts = remember(points) { points.associate { sign * it.value to it.text } }
    ReportChart(points.map { CoreTrainingReports.Point(it.day, it.startTs, sign * it.value) }, track.color, track.measureTitle,
                ChartFigure.Number(track.decimals, track.unit), spoken = { sign * it }, heading = false) { texts[it].orEmpty() }
}

@Composable
private fun TrackFact(title: String, point: CoreTrainingProgress.Point) {
    Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, style = Forge.type.subhead, color = Forge.colors.text)
            ReportNote(LocalDate.parse(point.day).format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(Locale.getDefault())))
        }
        Text(point.text, style = Forge.type.title2, color = Forge.colors.text)
    }
}

private val CoreTrainingProgress.Track.hasVerdict: Boolean get() = direction == "better" || direction == "worse"

private val CoreTrainingProgress.Track.color: Color
    @Composable get() = (if (isLift) TrainingLane.Strength else TrainingLane.Cardio).color

private val CoreTrainingProgress.Track.verdictColor: Color
    @Composable get() = when (direction) {
        "better" -> ForgeTokens.StrandPalette.statusPositive.resolve().legibleText()
        "worse" -> ForgeTokens.StrandPalette.statusCritical.resolve().legibleText()
        else -> Forge.colors.textSecondary
    }

private val CoreTrainingProgress.Track.symbol: ImageVector
    get() = when {
        isLift -> TrainingLane.Strength.icon
        modality == "foot" -> Icons.AutoMirrored.Rounded.DirectionsRun
        modality == "cycling" -> Icons.AutoMirrored.Rounded.DirectionsBike
        modality == "swimming" -> Icons.Rounded.Pool
        modality == "rowing" -> Icons.Rounded.Rowing
        else -> Icons.Rounded.Favorite
    }
