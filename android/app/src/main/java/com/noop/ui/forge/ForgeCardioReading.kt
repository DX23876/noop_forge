package com.noop.ui.forge

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.EmojiEvents
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.Functions
import androidx.compose.material.icons.rounded.MonitorHeart
import androidx.compose.material.icons.rounded.Speed
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.noop.core.CoreTrainingReports
import com.noop.core.StudioText
import com.noop.ui.UnitFormatter
import com.noop.ui.UnitSystem
import com.noop.ui.WorkoutEditing
import java.text.NumberFormat
import kotlin.math.abs
import kotlin.math.roundToInt

// The readings of the Cardio report, after iOS `CardioView`: how the week was divided by zone and by sport, what the
// two lines of a sport say, and how each figure is made. Every number is the core's; this file words and draws them.

private fun whole(value: Double): String = NumberFormat.getIntegerInstance().format(value.roundToInt())

private fun minutesText(minutes: Double): String {
    val whole = minutes.roundToInt()
    return if (whole < 60) StudioText.t("%lld min", whole) else StudioText.t("%lld h %lld min", whole / 60, whole % 60)
}

/** One bar divided by [shares], with a gap between two so neighbours of a similar colour stay apart. */
@Composable
private fun DividedBar(shares: List<Pair<Float, Color>>, height: Dp, shape: Shape, spoken: String?) {
    Row(Modifier.fillMaxWidth().height(height).clip(shape)
            .then(if (spoken == null) Modifier.clearAndSetSemantics { } else Modifier.clearAndSetSemantics { contentDescription = spoken }),
        horizontalArrangement = Arrangement.spacedBy(2.dp)) {
        shares.filter { it.first > 0f }.forEach { (share, color) -> Box(Modifier.weight(share).height(height).background(color)) }
    }
}

/** The week's measured minutes by heart-rate zone: one bar, then each zone's share and time (iOS `intensityCard`). */
@Composable
internal fun CardioZones(zones: CoreTrainingReports.Zones) = ZoneSplit(zones.minutes)

/** Minutes in the five zones as one divided bar with a share and a time under each. */
@Composable
internal fun ZoneSplit(minutes: List<Double>) {
    val total = minutes.sum()
    val percent = minutes.map { (it / total * 100).roundToInt() }
    val spoken = StudioText.t("Heart-rate zone split: %@",
        percent.mapIndexed { i, share -> StudioText.t("zone %lld %lld percent", i + 1, share) }.joinToString(", "))
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            DividedBar(minutes.mapIndexed { i, value -> value.toFloat() to ThemeZones.of(i + 1).resolve() },
                       34.dp, RoundedCornerShape(ForgeMetrics.space2), spoken)
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
                minutes.forEachIndexed { i, value ->
                    Column(Modifier.weight(1f).semantics(mergeDescendants = true) { }) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
                            Box(Modifier.size(9.dp).background(ThemeZones.of(i + 1).resolve(), CircleShape))
                            Text(androidx.compose.ui.res.stringResource(com.noop.R.string.l10n_live_workout_screen_z_z_d3991a28, i + 1), style = Forge.type.caption, color = Forge.colors.textSecondary)
                        }
                        Text(NumberFormat.getPercentInstance().format(percent[i] / 100.0), style = Forge.type.headline, color = Forge.colors.text)
                        ReportNote(minutesText(value))
                    }
                }
            }
        }
    }
}

/** What the zone split rests on (iOS `zoneProvenanceText`). */
internal fun cardioZoneSource(zones: CoreTrainingReports.Zones): String {
    val base = if (zones.sessionsRead == zones.sessionsPossible) StudioText.t("Measured across all %lld sessions this week.", zones.sessionsRead)
        else StudioText.t("Measured across %lld of %lld sessions this week; the rest had no heart-rate trace complete enough to bin.",
                          zones.sessionsRead, zones.sessionsPossible)
    return if (!zones.usedMinuteBuckets) base else base + " " + StudioText.t("Part of it comes from Apple Health, which stores one averaged heart rate per minute — enough for time in zone, not enough to resolve intervals shorter than a minute.")
}

/** The week's moving time by sport, shown once there is more than one (iOS `sportMix`). */
@Composable
internal fun CardioSportMix(r: CoreTrainingReports.Cardio, units: UnitSystem) {
    // Two sports may share a colour (rowing and swimming are both water); a repeat is stepped down.
    val seen = mutableMapOf<Color, Int>()
    val colors = r.sports.map { sport ->
        val tint = forgeSportTint(sport.name)
        val repeats = seen[tint] ?: 0
        seen[tint] = repeats + 1
        if (repeats == 0) tint else tint.copy(alpha = maxOf(0.4f, 1f - repeats * 0.3f))
    }
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            DividedBar(r.sports.mapIndexed { i, sport -> sport.minutes.toFloat() to colors[i] }, 14.dp, CircleShape, null)
            r.sports.forEachIndexed { i, sport ->
                val detail = listOfNotNull(minutesText(sport.minutes),
                    sport.distanceM.takeIf { it > 0 }?.let { UnitFormatter.distanceFromMeters(it, units) },
                    if (sport.sessions == 1) StudioText.t("1 session") else StudioText.t("%lld sessions", sport.sessions)).joinToString(" · ")
                Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) { }, verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                    Box(Modifier.size(8.dp).background(colors[i], CircleShape))
                    Text(WorkoutEditing.shownSport(sport.name), Modifier.weight(1f), style = Forge.type.subhead, color = Forge.colors.text)
                    ReportNote(detail)
                }
            }
        }
    }
}

/** This week's minutes on the wearer's own usual span (iOS `weekAgainstUsual`). */
@Composable
internal fun CardioAgainstUsual(minutes: Double, usual: CoreTrainingReports.Range) {
    val scale = maxOf(minutes, usual.upper, 1.0)
    Spacer(Modifier.height(ForgeMetrics.space3))
    Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) { }, verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        ReportNote(StudioText.t("vs your usual"))
        UsualRangeBar((minutes / scale).toFloat(), (usual.lower / scale).toFloat()..(usual.upper / scale).toFloat(),
                      TrainingLane.Cardio.color, Modifier.weight(1f))
        ReportNote(StudioText.t("%lld–%lld min", usual.lower.roundToInt(), usual.upper.roundToInt()))
    }
}

/** The sport that carried the week and the week's heart rate, side by side (iOS `activityTiles`). */
@Composable
internal fun CardioWeekTiles(r: CoreTrainingReports.Cardio, units: UnitSystem, onSport: (String) -> Unit) {
    val top = r.loadShares.firstOrNull()
    if (top == null && r.averageHr == null) return
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.gap)) {
        top?.let { share ->
            val pace = r.topSportPace?.let {
                when (share.modality) {
                    "foot", "swimming" -> reportPace(it, share.modality, units)
                    "cycling", "rowing" -> UnitFormatter.speedFromKilometersPerHour(3600 / it, units)
                    else -> null
                }
            }
            WeekTile(com.noop.ui.sportIcon(share.sport), forgeSportTint(share.sport), StudioText.t("Most used activity"),
                     WorkoutEditing.shownSport(share.sport),
                     listOfNotNull(StudioText.t("%lld %% of this week's cardio", (share.share * 100).roundToInt()), pace).joinToString(" · ")) {
                onSport(share.sport)
            }
        }
        r.averageHr?.let { hr ->
            WeekTile(Icons.Rounded.Favorite, Forge.colors.heart, StudioText.t("Average heart rate"), StudioText.t("%lld bpm", hr.roundToInt()),
                     r.typicalAverageHr?.let { StudioText.t("usual %lld bpm", it.roundToInt()) }, null)
        }
    }
}

@Composable
private fun RowScope.WeekTile(icon: ImageVector, tint: Color, title: String, headline: String, detail: String?, onClick: (() -> Unit)?) {
    ForgeCard(Modifier.weight(1f).then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier)
                  .semantics(mergeDescendants = true) { }) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
            ForgeCategoryMark(icon, tint, 32.dp)
            ReportNote(title)
            Text(headline, style = Forge.type.headline.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
            detail?.let { ReportNote(it) }
        }
    }
}

/** What a sport's pace and heart cost are doing, in words: a falling pace number is the faster one (iOS `paceTrendFact`). */
@Composable
internal fun CardioTrendFacts(p: CoreTrainingReports.SportProgress, units: UnitSystem) {
    p.paceTrend?.let { trend ->
        val speed = p.metric == "speed"
        val better = if (speed) trend.slopePerWeek > 0 else trend.slopePerWeek < 0
        ReportFact(if (speed) StudioText.t("Speed trend") else StudioText.t("Pace trend"),
            if (trend.unclear) StudioText.t("no clear direction")
            else (if (better) StudioText.t("faster") else StudioText.t("slower")) + " " +
                StudioText.t("%@ per week", cardioRate(abs(trend.slopePerWeek), p.metric, p.modality, units)))
    }
    p.efficiencyTrend?.let { trend ->
        val perUnit = if (units == UnitSystem.IMPERIAL) trend.slopePerWeek / UnitFormatter.MILES_PER_KILOMETER else trend.slopePerWeek
        val rate = (if (perUnit < 0) "−" else "+") + whole(abs(perUnit))
        ReportFact(StudioText.t("Heart cost"),
            if (trend.unclear) StudioText.t("no clear direction")
            else if (units == UnitSystem.IMPERIAL) StudioText.t("%@ per week", "$rate /${UnitFormatter.distanceUnit(units)}")
            else StudioText.t("%@ beats/km per week", rate))
    }
}

/** The short word under the lines; the long one stands in "How it works". */
internal fun cardioLineNote(p: CoreTrainingReports.SportProgress): String =
    (if (p.metric == "speed") StudioText.t("Each point is one session's average speed.")
     else StudioText.t("Each point is one session's average pace.")) + " " +
        StudioText.t("Heart cost is the beats a kilometre costs you. It moves with heat, hills and sleep too, so read the direction over weeks rather than two sessions against each other.")

/** The distance groups from short to long. */
internal val cardioBands = listOf("short", "medium", "long", "veryLong")

internal fun cardioFastest(band: String): String = when (band) {
    "short" -> StudioText.t("Fastest short")
    "medium" -> StudioText.t("Fastest medium")
    "long" -> StudioText.t("Fastest long")
    else -> StudioText.t("Fastest very long")
}

/** The page before the first cardio session (iOS `emptyState`). */
@Composable
internal fun CardioNothingYet(days: Int) = ForgeCard(Modifier.fillMaxWidth()) {
    ReportHeading(StudioText.t("No cardio sessions in the last %lld days.", days))
    ReportNote(StudioText.t("Record or import a run, ride, swim or row. Forge then shows its pace, distance, heart-rate intensity and load."))
}

/** Where each figure of the page comes from (iOS `explainers`). */
@Composable
internal fun CardioExplainers(zones: CoreTrainingReports.Zones?) {
    var open by remember { mutableStateOf<String?>(null) }
    val measured = zones?.takeIf { it.minutes.sum() > 0 }
    val items = listOfNotNull(
        ExplainerItem("load", Icons.Rounded.Functions, StudioText.t("Cardio load"), StudioText.t("How time and heart-rate intensity become one total")),
        ExplainerItem("pace", Icons.Rounded.Speed, StudioText.t("Pace and heart cost"), StudioText.t("What the two lines can and cannot say")),
        ExplainerItem("bests", Icons.Rounded.EmojiEvents, StudioText.t("Your bests"), StudioText.t("How sessions are compared fairly")),
        measured?.let { ExplainerItem("zones", Icons.Rounded.MonitorHeart, StudioText.t("Intensity"), StudioText.t("Where the zone split comes from")) },
    )
    ExplainerRows(items) { open = it.id }
    val shown = items.firstOrNull { it.id == open } ?: return
    ExplainerSheet(shown.title, when (shown.id) {
        "load" -> StudioText.t("Cardio load compares the last seven days with your own recent cardio. +18% means the current week was about one fifth higher than usual; it is a comparison, not a score.\n\nBehind the comparison each session counts for how long it lasted and how hard your heart worked in it, so an easy hour counts for less than an hour near your limit.\n\nRest days count as zero. Higher or lower is not automatically good or bad, so read load beside Charge and your own session ratings. A comparison appears once enough history is available.")
        "pace" -> StudioText.t("A point is one session's average: its moving time over its distance. Only sessions that recorded both appear, and an average says nothing about how the session was paced inside, since Forge stores one distance and one duration rather than splits.\n\nHeart cost is the beats a kilometre costs you: average heart rate times minutes, divided by kilometres. It falls when the same distance costs your heart less. Heat, hills, wind and sleep move it too, so it is read over weeks.")
        "bests" -> StudioText.t("Bests include your farthest session, longest session and fastest average pace for similar session lengths.\n\nA short run and a half marathon are kept in separate distance groups because their paces are not directly comparable. These are whole-session averages, not kilometre splits.")
        else -> measured?.let(::cardioZoneSource).orEmpty()
    }, onDismiss = { open = null }) { }
}
