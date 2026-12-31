package com.noop.ui.forge

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.noop.ui.legibleText
import com.noop.core.CoreTrainingSession
import com.noop.core.StudioText
import com.noop.ui.UnitFormatter
import com.noop.ui.UnitSystem
import com.noop.ui.durationText
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.debounce
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.text.NumberFormat
import java.util.Locale
import kotlin.math.abs
import kotlin.math.roundToInt

/** The head of the page after a workout (iOS `WorkoutDoneHero`): the wearer's moment as a photo, what it brought and its figures. */
@Composable
internal fun ForgeDoneHero(s: CoreTrainingSession.Output, mass: UnitSystem, distance: UnitSystem) {
    val figures = s.summary?.let { sum ->
        listOfNotNull(
            s.durationS?.let { durationText(maxOf(60.0, it) / 60) to StudioText.t("Active") },
            whole(sum.workingSets) to StudioText.t("Work sets"),
            sum.volumeKg.takeIf { it > 0 }?.let { strengthWeight(it, mass) to StudioText.t("Volume") })
    } ?: listOfNotNull(
        s.durationS?.let { sessionDuration(it) to StudioText.t("Active time") },
        s.distanceM?.let { UnitFormatter.distanceFromMeters(it, distance) to StudioText.t("Distance") },
        s.distanceM?.let { meters -> s.durationS?.takeIf { it > 0 && meters > 0 }?.let { seconds ->
            (if (s.showsSpeed) UnitFormatter.speedFromKilometersPerHour(meters / seconds * 3.6, distance) ?: "—"
             else UnitFormatter.paceFromSecPerKm(1000 * seconds / meters, distance)) to StudioText.t("Workout average")
        } },
        s.avgHr?.let { "$it bpm" to StudioText.t("Average heart rate") })
    com.noop.ui.forge.studio.StudioPhotoHeader(
        s.photo.orEmpty(), if (s.summary != null) StudioText.t("Workout complete") else s.title,
        Modifier.clip(RoundedCornerShape(ForgeMetrics.cardRadius)), eyebrow = s.takeaway, figures = figures, height = 340.dp, alignment = Alignment.TopCenter)
}

/** The session's headline figures in one card, three abreast: what was lifted first, then time and heart (iOS `forgeStats`). */
@Composable
internal fun StrengthStatsCard(s: CoreTrainingSession.Output, summary: CoreTrainingSession.Summary, mass: UnitSystem, underHero: Boolean = false) {
    val stats = listOfNotNull(
        if (underHero) null else whole(summary.workingSets) to StudioText.t("working sets"),
        // One exercise is named in the list below, and a volume of nothing says nothing (iOS `sessionFacts`).
        summary.exerciseCount.takeIf { it > 1 }?.let { whole(it) to StudioText.t("exercises") },
        if (underHero || summary.volumeKg <= 0) null else strengthWeight(summary.volumeKg, mass) to StudioText.t("volume"),
        s.durationS?.takeIf { it > 0 && !underHero }?.let { durationText(it / 60) to StudioText.t("time") },
        s.avgHr?.let { whole(it) to StudioText.t("avg heart") },
        s.energyKcal?.let { whole(it.roundToInt()) to StudioText.t("kcal") },
        summary.meanRPE?.let { oneDigit(it) to StudioText.t("mean RPE") },
    )
    if (stats.isEmpty() && summary.volumeSets >= summary.workingSets) return
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space4)) {
            stats.chunked(3).forEach { line ->
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                    line.forEach { (value, label) ->
                        Column(Modifier.weight(1f).semantics(mergeDescendants = true) { }) {
                            Text(value, style = Forge.type.headline, color = Forge.colors.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text(label, style = Forge.type.caption, color = Forge.colors.textSecondary)
                        }
                    }
                    repeat(3 - line.size) { Spacer(Modifier.weight(1f)) }
                }
            }
            if (summary.volumeSets < summary.workingSets) Text(
                StudioText.t("Volume counts %lld of %lld sets; the others carry no weight.", summary.volumeSets, summary.workingSets),
                style = Forge.type.caption, color = Forge.colors.textSecondary)
        }
    }
}

/** The body with the muscles the session worked, and their names, most first. */
@Composable
internal fun StrengthMusclesCard(muscles: Map<String, Double>) {
    ForgeCard(Modifier.fillMaxWidth()) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space4)) {
            MiniMusclePreview(muscles)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
                Text(StudioText.t("Muscles trained"), style = Forge.type.headline, color = Forge.colors.text)
                val names = muscles.entries.sortedByDescending { it.value }.take(5).map { muscleName(it.key) }
                Text(names.joinToString(" · "), style = Forge.type.subhead, color = Forge.colors.textSecondary)
            }
        }
    }
}

/** One movement with its muscles, its heaviest set and a line per set (iOS `exerciseBody`). */
@Composable
internal fun StrengthExerciseBlock(e: CoreTrainingSession.Exercise, mass: UnitSystem, distance: UnitSystem) {
    val bodyweight = e.kind in listOf("weightedBodyweight", "bodyweightReps", "assistedBodyweight")
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            Column(Modifier.weight(1f)) {
                Text(e.title, style = Forge.type.headline, color = Forge.colors.text)
                Text(muscleLine(e), style = Forge.type.caption, color = Forge.colors.textSecondary)
            }
            val top = e.topSetKg
            if (top != null || e.workingSets > 0) Column(Modifier.semantics(mergeDescendants = true) { }, horizontalAlignment = Alignment.End) {
                Text(if (top != null) signedWeight(top, e.kind, mass) else whole(e.workingSets) + "×",
                     style = Forge.type.bodyNumber, color = Forge.colors.text)
                Text(when {
                         top == null -> StudioText.t("sets")
                         bodyweight -> StudioText.t("top set, added")
                         else -> StudioText.t("top set")
                     }, style = Forge.type.caption, color = Forge.colors.textSecondary)
            }
        }
        var number = 0
        e.sets.forEach { set ->
            if (set.isWorking) number++
            SetRow(set, if (set.isWorking) whole(number) else "W", e.kind, mass, distance)
        }
        e.notes?.takeIf { it.isNotBlank() }?.let { Text(it, style = Forge.type.caption, color = Forge.colors.textSecondary) }
    }
}

@Composable
private fun muscleLine(e: CoreTrainingSession.Exercise): String {
    val primary = e.primary?.let { hevyMuscleName(it) }
        ?: return StudioText.t("Not in the exercise catalogue — its sets count, its muscles cannot")
    val also = e.secondary.map { hevyMuscleName(it) }
    return if (also.isEmpty()) primary else primary + " · " + StudioText.t("also %@", also.joinToString(", "))
}

/** A warm-up is dimmed and marked rather than hidden: the session shows it, the figures leave it out. */
@Composable
private fun SetRow(s: CoreTrainingSession.Set, number: String, kind: String, mass: UnitSystem, distance: UnitSystem) {
    val colors = Forge.colors
    Row(Modifier.fillMaxWidth().alpha(if (s.isWorking) 1f else 0.6f).semantics(mergeDescendants = true) { },
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        Box(Modifier.width(24.dp).background(colors.inset, RoundedCornerShape(ForgeMetrics.space1)).padding(vertical = 3.dp),
            contentAlignment = Alignment.Center) { Text(number, style = Forge.type.caption, color = colors.textSecondary) }
        Text(setText(s, kind, mass, distance), Modifier.weight(1f), style = Forge.type.subhead, color = colors.text)
        s.rpe?.let {
            Text(StudioText.t("RPE %@", oneDigit(it)), style = Forge.type.caption.copy(fontWeight = FontWeight.SemiBold), color = colors.effort)
        }
        if (s.isWorking) s.e1rmKg?.let {
            val shown = UnitFormatter.massValue(it, mass).roundToInt()
            val spoken = StudioText.t("estimated one-rep max %lld %@", shown, UnitFormatter.massUnit(mass))
            Text("≈" + whole(shown), Modifier.clearAndSetSemantics { contentDescription = spoken }, style = Forge.type.caption, color = colors.textSecondary)
        }
        when (s.type) {
            "dropset" -> Text(StudioText.t("drop"), style = Forge.type.caption, color = colors.trainingAccent.legibleText())
            "failure" -> Text(StudioText.t("to failure"), style = Forge.type.caption, color = colors.trainingAccent.legibleText())
            "rest_pause", "amrap" -> Text(setTypeName(s.type), style = Forge.type.caption, color = colors.trainingAccent.legibleText())
        }
    }
}

@Composable
private fun setText(s: CoreTrainingSession.Set, kind: String, mass: UnitSystem, distance: UnitSystem): String {
    val parts = mutableListOf<String>()
    val weight = s.weightKg?.takeIf { abs(it) > 0 }
    if (weight != null) parts += signedWeight(weight, kind, mass)
    else s.bodyweightLoadKg?.let { parts += strengthWeight(it, mass) + " " + StudioText.t("bodyweight") }
    if (s.leftReps != null || s.rightReps != null) {
        s.leftReps?.let { parts += "× " + whole(it) + " " + androidx.compose.ui.res.stringResource(com.noop.R.string.forge_library_left) }
        s.rightReps?.let { parts += "× " + whole(it) + " " + androidx.compose.ui.res.stringResource(com.noop.R.string.forge_library_right) }
    } else s.reps?.let { parts += "× " + whole(it) }
    s.durationS?.takeIf { it > 0 }?.let { parts += if (it >= 60) durationText(it / 60) else StudioText.t("%lld s", it.roundToInt()) }
    s.distanceM?.takeIf { it > 0 }?.let { parts += UnitFormatter.distanceFromMeters(it, distance) }
    return if (parts.isEmpty()) StudioText.t("logged") else parts.joinToString(" ")
}

/** A bodyweight movement's weight is the plate hung on or the help taken off, and says which. */
private fun signedWeight(kg: Double, kind: String, mass: UnitSystem): String = when (kind) {
    "assistedBodyweight" -> "−"
    "weightedBodyweight", "bodyweightReps" -> "+"
    else -> ""
} + strengthWeight(abs(kg), mass)

private fun whole(value: Int): String = NumberFormat.getIntegerInstance(Locale.getDefault()).format(value)

private fun oneDigit(value: Double): String = NumberFormat.getNumberInstance(Locale.getDefault()).apply {
    minimumFractionDigits = 1; maximumFractionDigits = 1
}.format(value)

/** The name of a session logged here, changed once the wearer knows what it turned out to be (iOS `titleCard`). */
@OptIn(kotlinx.coroutines.FlowPreview::class)
@Composable
internal fun StrengthTitleCard(s: CoreTrainingSession.Output, onRenamed: (String) -> Unit) {
    val context = LocalContext.current
    var title by rememberSaveable(s.id) { mutableStateOf(s.title) }
    var saved by remember(s.id) { mutableStateOf(s.title) }
    // Every key would write the whole session again: it is stored once the typing rests, and when the page goes.
    LaunchedEffect(s.id) {
        snapshotFlow { title }.debounce(600).collect { typed ->
            if (typed == saved) return@collect
            if (withContext(Dispatchers.IO) { CoreTrainingSession.rename(s.id, s.startTs, typed) }) {
                saved = typed; onRenamed(typed)
            } else sayNotSaved(context)
        }
    }
    DisposableEffect(s.id) {
        onDispose {
            val typed = title
            if (typed != saved) CoroutineScope(Dispatchers.IO).launch { CoreTrainingSession.rename(s.id, s.startTs, typed) }
        }
    }
    ForgeCard(Modifier.fillMaxWidth()) {
        OutlinedTextField(title, { title = it }, Modifier.fillMaxWidth(), singleLine = true,
                          label = { Text(StudioText.t("Workout title")) }, placeholder = { Text(StudioText.t("Workout title (optional)")) })
    }
}

/** What the figures of a session logged here rest on (iOS `provenance`). */
@Composable
internal fun StrengthSourceCard(s: CoreTrainingSession.Output) {
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
            Text(StudioText.t("Data source"), style = Forge.type.headline, color = Forge.colors.text)
            Text(when (s.pulseSource) {
                "apple_watch" -> StudioText.t("Sets logged in Forge · heart rate from Apple Watch")
                "noop_band" -> StudioText.t("Sets logged in Forge · heart rate from Forge band")
                "external_tracker" -> StudioText.t("Sets logged in Forge · heart rate from selected tracker")
                else -> StudioText.t("Sets logged in Forge · no heart-rate tracker selected")
            }, style = Forge.type.subhead, color = Forge.colors.textSecondary)
            s.pulseCoverage?.let {
                Text(StudioText.t("Heart-rate coverage: %lld%%", (it * 100).roundToInt()), style = Forge.type.caption, color = Forge.colors.textSecondary)
            }
        }
    }
}
