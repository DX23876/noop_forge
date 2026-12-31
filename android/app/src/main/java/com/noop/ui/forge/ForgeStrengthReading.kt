package com.noop.ui.forge

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.rounded.Accessibility
import androidx.compose.material.icons.rounded.BatteryFull
import androidx.compose.material.icons.rounded.CalendarMonth
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.Functions
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.noop.core.CoreTrainingReports
import com.noop.core.StudioText
import com.noop.ui.UnitSystem
import java.text.NumberFormat
import kotlin.math.abs
import kotlin.math.roundToInt

// The readings of the Strength report, after iOS `StrengthView` and `StrengthCards`: which muscles did the work against
// the wearer's own usual, how the sides compare, what a movement's line rests on, and how each figure is made. Every
// number is the core's; this file words and draws them.

private fun figure(value: Double, digits: Int): String = NumberFormat.getNumberInstance().apply {
    minimumFractionDigits = digits; maximumFractionDigits = digits
}.format(value)

/** "12 working sets · 9.4 weighted sets", the measured figure behind the load. */
internal fun strengthLoadFigure(sets: Int, weighted: Double): String =
    StudioText.t("%lld working sets", sets) + " · " + StudioText.t("%@ weighted sets", figure(weighted, 1))

/** "usual 7", or "usual 5–8" when the wearer's middle weeks differ. */
private fun usualSets(range: CoreTrainingReports.Range): String {
    val low = range.lower.roundToInt(); val high = range.upper.roundToInt()
    return if (low == high) StudioText.t("usual %lld", low) else StudioText.t("usual %lld–%lld", low, high)
}

/** One bar a muscle: the week's sets over the shaded middle of the last eight active weeks (iOS `muscleRow`). */
@Composable
internal fun StrengthMuscleSets(r: CoreTrainingReports.Strength, onMuscle: (String) -> Unit) {
    val rows = r.muscles.filter { it.primarySets > 0 || it.usualSets != null }
        .sortedWith(compareByDescending<CoreTrainingReports.Muscle> { it.primarySets }.thenBy { it.id })
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            if (rows.isEmpty()) { ReportNote(StudioText.t("No sessions in this week.")); return@Column }
            // The busiest muscle or the top of its usual range, so a muscle inside its range never fills the bar.
            val scale = maxOf(rows.maxOf { it.primarySets.toDouble() }, rows.maxOf { it.usualSets?.upper ?: 0.0 }, 1.0)
            rows.forEach { MuscleSetsRow(it, scale) { onMuscle(it.id) } }
            if (r.unattributedSets > 0) ReportNote(StudioText.t(
                "%lld sets couldn't be matched to a muscle group — their exercise isn't in the synced catalogue yet.",
                r.unattributedSets))
            if (r.weekDay != null) ReportNote(StudioText.t("This week is still running, and the band beside each muscle is made of your COMPLETE weeks — so a bar sitting below it today is not yet a shortfall."))
            VolumeRange(r)
            ReportNote(StudioText.t("Counted sets: each one counts once, on its exercise's primary muscle. The map above is a different figure — an estimate that also weighs how heavy the set was for you and credits indirect work, so its totals are larger than the sets you did."))
        }
    }
}

@Composable
private fun MuscleSetsRow(muscle: CoreTrainingReports.Muscle, scale: Double, onClick: () -> Unit) {
    val name = hevyMuscleName(muscle.id)
    val usual = muscle.usualSets?.let(::usualSets)
    val band = muscle.band?.let { bandLabel(it) }
    val spoken = listOfNotNull(name + ": " + StudioText.t("%lld working sets", muscle.primarySets), usual, band).joinToString(", ")
    Row(// "Other", cardio and the whole body name no muscle anyone could feel.
        Modifier.fillMaxWidth().clickable(enabled = muscle.id !in setOf("other", "cardio", "full_body"), onClick = onClick)
            .padding(vertical = ForgeMetrics.space2).semantics(mergeDescendants = true) { contentDescription = spoken },
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        Text(name, Modifier.weight(1.1f).clearAndSetSemantics { }, style = Forge.type.subhead, color = Forge.colors.text, maxLines = 2)
        UsualRangeBar((muscle.primarySets / scale).toFloat(), muscle.usualSets?.let { (it.lower / scale).toFloat()..(it.upper / scale).toFloat() },
                      Forge.colors.effort, Modifier.weight(1.2f))
        Text(NumberFormat.getIntegerInstance().format(muscle.primarySets), Modifier.width(26.dp).clearAndSetSemantics { },
             style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text, textAlign = TextAlign.End)
        Text(usual.orEmpty(), Modifier.weight(0.9f).clearAndSetSemantics { }, style = Forge.type.caption,
             color = Forge.colors.textSecondary, maxLines = 2)
        Icon(bandIcon(muscle.band), contentDescription = null, Modifier.size(16.dp),
             tint = if (muscle.band == null) Forge.colors.textTertiary else bandColor(muscle.band))
    }
}

/** A filled bar over the hatched usual range, as iOS's `TypicalRangeBar`. */
@Composable
internal fun UsualRangeBar(value: Float, usual: ClosedFloatingPointRange<Float>?, color: Color, modifier: Modifier) {
    val track = Forge.colors.inset; val hatch = Forge.colors.textTertiary
    Canvas(modifier.height(10.dp)) {
        val round = CornerRadius(size.height / 2)
        drawRoundRect(track, cornerRadius = round)
        drawRoundRect(color, size = Size(size.width * value.coerceIn(0f, 1f), size.height), cornerRadius = round)
        usual?.let { hatched(size.width * it.start.coerceIn(0f, 1f), size.width * it.endInclusive.coerceIn(0f, 1f), hatch) }
    }
}

private fun androidx.compose.ui.graphics.drawscope.DrawScope.hatched(from: Float, to: Float, color: Color) {
    val end = maxOf(to, from + 2.dp.toPx()); val step = 4.dp.toPx()
    clipRect(from, 0f, end, size.height) {
        var x = from - size.height
        while (x < end) {
            drawLine(color, Offset(x, size.height), Offset(x + size.height, 0f), 1.dp.toPx())
            x += step
        }
    }
}

/** The week against the span research supports, only once the week is complete (iOS `volumeRangeLine`). */
@Composable
private fun VolumeRange(r: CoreTrainingReports.Strength) {
    val v = r.volumeRange ?: return
    if (v.trained <= 0) return
    StrengthRule()
    if (r.weekDay != null) {
        ReportNote(StudioText.t("Weekly sets are judged against the researched range once the week is complete."))
        return
    }
    val parts = buildList {
        if (v.inside > 0) add(StudioText.t("%lld inside 10–20", v.inside))
        if (v.below > 0) add(StudioText.t("%lld below", v.below))
        if (v.above > 0) add(StudioText.t("%lld above", v.above))
    }.joinToString(", ")
    Text(if (v.inside == v.trained) StudioText.t("All %lld muscles you trained this week sit inside 10–20 sets.", v.trained)
         else StudioText.t("Of the %lld muscles you trained this week: %@.", v.trained, parts),
         style = Forge.type.caption, color = Forge.colors.text)
    ReportNote(StudioText.t("The 10–20 set range comes from hypertrophy research on challenging sets. Forge counts logged working sets and cannot confirm proximity to failure when RPE is missing, so this is rough context — not a target, safety limit, or range for strength or power work."))
}

// MARK: - Balance

private fun sides(axis: String): Pair<String, String> = when (axis) {
    "pushPull" -> StudioText.t("Push muscles") to StudioText.t("Pull muscles")
    "upperLower" -> StudioText.t("Upper body") to StudioText.t("Lower body")
    else -> StudioText.t("Quads") to StudioText.t("Hips & hamstrings")
}

/** Push against pull, upper against lower, quads against hips, over the wearer's own usual split (iOS `balanceCard`). */
@Composable
internal fun StrengthBalanceCard(r: CoreTrainingReports.Strength) {
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space4)) {
            r.balance.filter { it.setsA + it.setsB > 0 }.forEach { BalanceRow(it) }
            r.offAxis?.takeIf { it.sets > 0 }?.let { off ->
                val names = off.groups.map { hevyMuscleName(it) }.joinToString(", ")
                ReportNote(StudioText.t("%lld sets are on none of these axes (%@) — a deadlift filed under lower back sits outside push and pull, and is not counted as either.",
                                        off.sets, names))
            }
            ReportNote(StudioText.t("Sides are added up from each set's primary muscle — there is no list of \"push exercises\": a set lands where its exercise's primary muscle sits. The hatched part is YOUR usual ratio over the last eight weeks; Forge ships no target ratio, because there is no measured one to ship."))
        }
    }
}

@Composable
private fun BalanceRow(b: CoreTrainingReports.Balance) {
    val (a, z) = sides(b.axis)
    val one = Forge.colors.effort; val two = TrainingTint.cyan
    val ratio = b.ratio?.let { "${figure(it, 2)} : 1" }
        ?: StudioText.t("no %@ sets this week", (if (b.setsA == 0) a else z).lowercase())
    val usual = b.usualRatio?.let {
        if (abs(it.upper - it.lower) < 0.005) StudioText.t("· your usual %.2f", it.lower)
        else StudioText.t("· your usual %.2f–%.2f", it.lower, it.upper)
    }
    Column(Modifier.semantics(mergeDescendants = true) { }, verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Text(listOf(a, b.setsA).joinToString(" "), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
            Text(listOf(b.setsB, z).joinToString(" "), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
        }
        val share = (b.shareA ?: 0.5).toFloat()
        val hatch = Forge.colors.textTertiary; val middle = Forge.colors.canvas
        Canvas(Modifier.fillMaxWidth().height(12.dp)) {
            val round = CornerRadius(size.height / 2)
            drawRoundRect(two.copy(alpha = 0.45f), cornerRadius = round)
            drawRoundRect(one, size = Size(size.width * share.coerceIn(0f, 1f), size.height), cornerRadius = round)
            // r sets on one side for each on the other: that side holds r / (1 + r) of the bar.
            b.usualRatio?.let {
                hatched((size.width * it.lower / (1 + it.lower)).toFloat(), (size.width * it.upper / (1 + it.upper)).toFloat(), hatch)
            }
            drawLine(middle, Offset(size.width / 2, 0f), Offset(size.width / 2, size.height), 1.5.dp.toPx())
        }
        ReportNote(listOfNotNull(ratio, usual).joinToString(" "))
    }
}

// MARK: - A movement

/** The core's repetition bands (`StrengthRepBand`), few to many. */
private val repBands = listOf("oneToThree" to "1–3", "fourToSix" to "4–6", "sevenToTwelve" to "7–12", "thirteenPlus" to "13+")

/** What the line means, how the rating moved, and the measured bests beside it (iOS `trendFacts`, `recordsStrip`). */
@Composable
internal fun StrengthMovementFacts(e: CoreTrainingReports.Exercise, units: UnitSystem, onOpen: (String) -> Unit) {
    val weight = { kg: Double -> strengthWeight(kg, units) }
    e.trend?.let { trend ->
        val rate = (if (trend.slopePerWeek < 0) "−" else "+") + weight(abs(trend.slopePerWeek))
        ReportFact(if (e.isVolume) StudioText.t("Volume trend") else StudioText.t("Strength trend"),
                   if (trend.unclear) StudioText.t("no clear direction") else StudioText.t("%@ per week", rate))
    }
    e.effortTrend?.let {
        ReportFact(StudioText.t("RPE"), when (it) {
            "steady" -> StudioText.t("steady")
            "rising" -> StudioText.t("rising")
            "easing" -> StudioText.t("easing")
            else -> StudioText.t("rarely rated")
        })
    }
    ReportNote(if (e.isVolume) StudioText.t("Volume load per session (weight × reps). This movement has no one-rep-max estimate — the estimate is only defined for weight-and-reps exercises — so the honest progression question is whether you are doing more of it.")
               else StudioText.t("Estimated 1RM (Epley) from each session's best working set — a projection, not a lift you performed. When you logged RPE or RIR, remaining reps are included; without a rating, completed reps are used. Sets whose completed plus remaining reps exceed 12 are left out. The trend beside it is the median of every pairwise slope, so one bad session cannot flip it."))
    val bests = buildList {
        e.heaviestSet?.let { add(Triple(StudioText.t("Heaviest set"), weight(it.value) + (it.reps?.let { n -> " × $n" } ?: ""), it)) }
        repBands.forEach { (band, reps) ->
            e.repRecords[band]?.let { add(Triple(StudioText.t("Best %@ reps", reps), weight(it.value), it)) }
        }
        e.bestSessionVolume?.let { add(Triple(StudioText.t("Best session"), weight(it.value), it)) }
        e.bestEstimatedOneRepMax?.let { add(Triple(StudioText.t("Best 1RM · est."), weight(it.value), it)) }
    }
    if (bests.isEmpty()) return
    Spacer(Modifier.height(ForgeMetrics.space4))
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
        ReportHeading(StudioText.t("Your bests"))
        e.daysSinceHeaviest?.takeIf { it >= 28 }?.let {
            ReportNote(if (it >= 56) StudioText.t("top set unbeaten for %lld weeks", it / 7) else StudioText.t("top set unbeaten for %lld days", it))
        }
    }
    Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        bests.forEach { (label, value, record) ->
            ForgeCard(Modifier.widthIn(min = 112.dp).clickable { onOpen(record.workoutId) }, contentPadding = ForgeMetrics.space3) {
                ReportNote(label)
                Text(value, style = Forge.type.headline, color = Forge.colors.text)
                ReportNote(mediumDate(record.day))
            }
        }
    }
}

/** Why there is no line for this movement. */
internal fun strengthNoLine(e: CoreTrainingReports.Exercise): String =
    if (e.points.isEmpty()) StudioText.t("Not enough sessions of this exercise yet to show a trend.")
    else StudioText.t("This movement carries no number to plot: it has no one-rep-max estimate, and no weight to compute a volume load from. Sets and reps for it are in the sessions below.")

// MARK: - The chosen span

/** The span's figures in threes and its latest records (iOS `selectedRangeOverview`). */
@Composable
internal fun StrengthSpanCard(o: CoreTrainingReports.StrengthOverview, units: UnitSystem, onOpen: (String) -> Unit) {
    val whole = NumberFormat.getIntegerInstance()
    val facts = listOf(
        StudioText.t("Sessions") to whole.format(o.sessions),
        StudioText.t("Per week") to figure(o.sessionsPerWeek, 1),
        StudioText.t("Working sets") to whole.format(o.workingSets),
        StudioText.t("Duration") to if (o.durationSeconds > 0) strengthDuration(o.durationSeconds) else "—",
        StudioText.t("Volume") to strengthWeight(o.volumeKg, units),
        StudioText.t("RPE coverage") to if (o.workingSets > 0) NumberFormat.getPercentInstance().format(o.ratedSets.toDouble() / o.workingSets) else "—",
        StudioText.t("Average RPE") to (o.averageRPE?.let { figure(it, 1) } ?: "—"),
        StudioText.t("Active weeks") to if (o.observedWeeks > 0) "${whole.format(o.activeWeeks)} / ${whole.format(o.observedWeeks)}" else "—",
        StudioText.t("Longest streak") to if (o.longestStreak > 0) StudioText.t("%lld weeks", o.longestStreak) else "—",
    )
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            facts.chunked(if (isLargeText()) 1 else 3).forEach { row ->
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                    row.forEach { (label, value) ->
                        Column(Modifier.weight(1f).semantics(mergeDescendants = true) { }) {
                            Text(value, style = Forge.type.headline, color = Forge.colors.text)
                            ReportNote(label)
                        }
                    }
                }
            }
            StrengthRule()
            if (o.records.isEmpty()) ReportNote(StudioText.t("Personal records appear after comparable weight-and-repetition sets are logged."))
            else {
                ReportHeading(StudioText.t("Recent personal records"))
                o.records.take(4).forEach { record ->
                    Row(Modifier.fillMaxWidth().clickable { onOpen(record.workoutId) }.padding(vertical = ForgeMetrics.space1),
                        verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text(record.exerciseTitle, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
                            ReportNote(sessionDate(record.timestamp))
                        }
                        Spacer(Modifier.width(ForgeMetrics.space2))
                        Text(StudioText.t("%@ e1RM", strengthWeight(record.estimatedOneRepMaxKg, units)), style = Forge.type.subhead, color = Forge.colors.text)
                    }
                }
            }
            if (o.sessions > 0 && o.durationSessions < o.sessions) ReportNote(
                StudioText.t("Duration is available for %lld of %lld sessions.", o.durationSessions, o.sessions))
            if (o.averageRPE != null && o.ratedSets < o.workingSets) ReportNote(
                StudioText.t("Average RPE uses only the %lld of %lld working sets that carry a rating.", o.ratedSets, o.workingSets))
        }
    }
}

private fun strengthDuration(seconds: Int): String {
    val minutes = (seconds / 60.0).roundToInt()
    return if (minutes < 60) StudioText.t("%lld min", minutes) else StudioText.t("%lld h %lld min", minutes / 60, minutes % 60)
}

// MARK: - Nothing yet, and how it works

/** The page without a strength session in the range (iOS `emptyState`): with Hevy connected they only have to arrive. */
@Composable
internal fun StrengthNothingYet(hasHevy: Boolean, days: Int) = ForgeCard(Modifier.fillMaxWidth()) {
    if (hasHevy) {
        ReportHeading(StudioText.t("No strength sessions in the last %lld days.", days))
        ReportNote(StudioText.t("Hevy is connected. Sessions appear here after the next sync."))
    } else {
        ReportHeading(StudioText.t("Add a strength workout to see your training here."))
        ReportNote(StudioText.t("Connect Hevy or import a supported file. Forge then shows sets, weights, effort and muscle load together."))
    }
}

/** One quiet line about the Hevy account above the page (iOS `syncStatusBar`); it leads to the account. */
@Composable
internal fun HevySyncLine(runs: Boolean, onOpen: () -> Unit) {
    val text = if (runs) StudioText.t("Hevy sync active") else StudioText.t("Hevy sync needs attention")
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = androidx.compose.ui.semantics.Role.Button, onClick = onOpen),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        androidx.compose.foundation.layout.Box(Modifier.size(7.dp).background(
            if (runs) com.noop.ui.Palette.statusPositive else com.noop.ui.Palette.statusWarning, androidx.compose.foundation.shape.CircleShape))
        Text(text, style = Forge.type.footnote, color = Forge.sceneInk.secondary)
        Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, contentDescription = null,
             tint = Forge.sceneInk.secondary, modifier = Modifier.size(16.dp))
    }
}

/** Where each figure of the page comes from (iOS `explainers`). */
@Composable
internal fun StrengthExplainers() {
    var open by remember { mutableStateOf<String?>(null) }
    val items = listOf(
        ExplainerItem("load", Icons.Rounded.Functions, StudioText.t("Strength load"), StudioText.t("Why hard sets count more than easy sets")),
        ExplainerItem("bodyweight", Icons.Rounded.Accessibility, StudioText.t("Bodyweight volume"), StudioText.t("How pull-ups and push-ups are counted")),
        ExplainerItem("effort", Icons.Rounded.Favorite, StudioText.t("Effort"), StudioText.t("Why heart-rate load stays separate")),
        ExplainerItem("charge", Icons.Rounded.BatteryFull, StudioText.t("Charge"), StudioText.t("How recovery connects strength and cardio")),
        ExplainerItem("weeks", Icons.Rounded.CalendarMonth, StudioText.t("Active weeks"), StudioText.t("Which weeks are included")),
    )
    ExplainerRows(items) { open = it.id }
    val shown = items.firstOrNull { it.id == open } ?: return
    ExplainerSheet(shown.title, strengthExplanation(shown.id), onDismiss = { open = null }) { }
}

internal fun strengthExplanation(topic: String): String = when (topic) {
    "load" -> StudioText.t("Strength load compares the last seven days with your own recent lifting. +18% means the current week was about one fifth higher than usual; it is a comparison, not a score.\n\nThe total uses working sets and gives more weight to sets performed closer to failure. This avoids treating ten easy sets as equal to ten hard sets.\n\nVolume in kilograms remains visible as a separate statistic. It is not used as load because high-repetition training can produce more tonnage without being the harder session.\n\nHigher or lower is not automatically good or bad. Read the load beside your progress and Charge.")
    "bodyweight" -> StudioText.t("Bodyweight exercises often have no weight in the workout log. Forge estimates their volume from your nearest recorded weigh-in.\n\nIt is shown separately from barbell volume and is never added to it. If no suitable weigh-in exists, the affected sets are shown as unpriced instead of being guessed.")
    "effort" -> StudioText.t("Effort is measured from your heart rate and time. A strength session you rate afterwards adds to it, more for a harder rating and a longer session. Sets and kilograms are not added on top.\n\nStrength and cardio stay separate because they have no reliable shared unit. Charge provides the recovery context both loads share.")
    "charge" -> StudioText.t("This is your average Charge for the selected week—the same value used elsewhere in Forge.\n\nRead it beside strength and cardio load. High training load with steady Charge tells a different story from high load with falling Charge.")
    "muscles" -> StudioText.t("The bar shows this week's working sets for one muscle group. The shaded band shows the middle half of your last eight active training weeks.\n\nThe band is your personal reference, not a target. Weeks without strength training are left out, so a holiday does not make your return look unusually high.\n\nThe symbol at the end says whether this muscle group is below, near, above or well above its usual range.")
    "balance" -> StudioText.t("Each bar divides this week's working sets into two groups: push and pull, upper and lower body, or quads and posterior chain. A set counts once, under its exercise's primary muscle.\n\nThe hatched area is your usual split over the last eight active training weeks. It is a personal reference, not a required ratio.")
    else -> StudioText.t("An active week is a calendar week with at least one strength session. Your chosen first day of the week comes from Settings › Training.")
}
