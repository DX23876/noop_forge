package com.noop.ui.forge

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.awaitHorizontalTouchSlopOrCancellation
import androidx.compose.foundation.gestures.horizontalDrag
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.ExpandLess
import androidx.compose.material.icons.rounded.ExpandMore
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import com.noop.core.CoreCharts
import com.noop.core.StudioText
import com.noop.ui.displayDatePattern
import com.noop.ui.logicalDayKeyNow
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.abs
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

// Analysis migration required: no. The one frame of every page about one value (iOS `MetricPage.swift`), in one order:
// the value with one plain sentence against the wearer's own usual, the span, the chart that can be read and turned
// back, what moved it, the numbers, and folded at the end what it means and how it is made. Rules and words come from
// the core (`CoreCharts`).

/** The value of a page, big, its moment and the sentence under it. A finger on the page's chart puts its reading here. */
@Composable
internal fun MetricHeadline(reader: ForgeChartReader, rest: Int?, sentence: String?, modifier: Modifier = Modifier,
                            reading: (Int) -> ChartReading?) {
    val said = listOfNotNull(rest?.let(reading)?.spoken, sentence).joinToString(". ")
    Column(modifier.fillMaxWidth().semantics(mergeDescendants = true) { contentDescription = said },
           verticalArrangement = Arrangement.spacedBy(4.dp)) {
        ForgeChartReadout(reader, rest, large = true, ink = Forge.sceneInk.text, quiet = Forge.sceneInk.secondary, reading = reading)
        sentence?.let { Text(it, style = Forge.type.body, color = Forge.sceneInk.text) }
    }
}

/**
 * The sentence for the newest of [readings] (oldest first; `CoreCharts.usual`), asked off the main thread and again when
 * its values change. [key] is the value's name in the core.
 */
@Composable
internal fun rememberUsual(readings: List<Pair<String, Double>>, key: String, band: ClosedFloatingPointRange<Double>? = null,
                           format: (Double) -> String): String? {
    val written by rememberUpdatedState(format)
    val today = logicalDayKeyNow()
    val sentence by produceState<String?>(null, readings, key, band, today) {
        val (day, latest) = readings.lastOrNull() ?: return@produceState
        value = withContext(Dispatchers.Default) { CoreCharts.usual(latest, day, readings, key, today, band, written) }
    }
    return sentence
}

/**
 * Day, week, four weeks and year, at one place and under one name on every page; the longer spans lie behind the year.
 * A span that [isEnabled] refuses, because there is no history for it yet, stands there dimmed.
 */
@Composable
internal fun MetricSpanSwitch(span: String, modifier: Modifier = Modifier, hasDay: Boolean = false, isEnabled: (String) -> Boolean = { true },
                              onSelect: (String) -> Unit) {
    val spans = remember { CoreCharts.spans() }
    val main = remember(hasDay) { if (hasDay) listOf(spans.day) + spans.main else spans.main }
    val chosen = spans.of(span)
    var open by remember { mutableStateOf(false) }
    Row(modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        ForgeSegmented(main.map { it.name }, main.indexOfFirst { it.id == chosen.lit }, Modifier.weight(1f),
                       isEnabled = { isEnabled(main[it].id) }) { onSelect(main[it].id) }
        Box {
            // A span from the menu is the chosen one, so the menu wears the mark the switch gives its own choice.
            val lit = chosen.lit == null
            val tinted = forgeSelection
            val ink = if (!lit) Forge.colors.textSecondary else tinted?.ink ?: Forge.colors.text
            Row(Modifier.heightIn(min = 48.dp).clickable(role = Role.Button, onClickLabel = StudioText.t("More spans")) { open = true }
                    .padding(start = 4.dp),
                verticalAlignment = Alignment.CenterVertically) {
                ForgeControlTextSize {
                Row(Modifier.height(32.dp)
                        .then(if (lit) Modifier.background(tinted?.fill ?: Forge.colors.inset, RoundedCornerShape(ForgeMetrics.segmentRadius)) else Modifier)
                        .padding(horizontal = 8.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    if (lit) Text(chosen.name, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = ink, maxLines = 1)
                    Icon(Icons.Rounded.ExpandMore, StudioText.t("More spans"), Modifier.size(20.dp), tint = ink)
                }
                }
            }
            DropdownMenu(open, { open = false }) {
                for (one in spans.more) {
                    DropdownMenuItem(text = { Text(one.name) }, enabled = isEnabled(one.id), onClick = { open = false; onSelect(one.id) },
                                     trailingIcon = { if (one.id == chosen.id) Icon(Icons.Rounded.Check, contentDescription = null) })
                }
            }
        }
    }
}

/** The shown stretch in words between two arrows, back to the time before and on again, and [large] beside it. */
@Composable
internal fun MetricTimeBar(window: CoreCharts.Window, back: Int, onBack: (Int) -> Unit, modifier: Modifier = Modifier,
                           large: @Composable () -> Unit = {}) {
    val from = window.from
    val to = window.to
    Row(modifier.fillMaxWidth().heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically) {
        // The arrows and the words take all but the large button: beside an equal weight for the empty room the words had
        // half the row and were cut ("30 Nov to 27 ...").
        Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically) {
            if (from != null && to != null) {
                TimeArrow(Icons.AutoMirrored.Rounded.KeyboardArrowLeft, StudioText.t("The time before"), window.hasEarlier) { onBack(back + 1) }
                Text(metricWindowWords(from, to), style = Forge.type.subhead, color = Forge.colors.textSecondary, maxLines = 2,
                     overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
                TimeArrow(Icons.AutoMirrored.Rounded.KeyboardArrowRight, StudioText.t("The time after"), back > 0) { onBack(back - 1) }
            }
        }
        large()
    }
}

@Composable
private fun TimeArrow(icon: ImageVector, label: String, enabled: Boolean, onClick: () -> Unit) {
    val view = LocalView.current
    Box(Modifier.size(48.dp).clickable(enabled = enabled, role = Role.Button) { ForgeHaptic.SELECTION.play(view); onClick() },
        contentAlignment = Alignment.Center) {
        Icon(icon, label, tint = if (enabled) Forge.colors.text else Forge.colors.textTertiary.copy(alpha = 0.5f))
    }
}

/** "1 to 28 Dec" or "Dec 1 to Dec 28", in the reader's own order, with the year once it is not this one. */
internal fun metricWindowWords(from: String, to: String, today: LocalDate = LocalDate.now(), locale: Locale = Locale.getDefault()): String {
    val a = runCatching { LocalDate.parse(from) }.getOrNull() ?: return from
    val b = runCatching { LocalDate.parse(to) }.getOrNull() ?: return to
    val thisYear = a.year == today.year && b.year == today.year
    val pattern = displayDatePattern(if (thisYear) "dMMM" else "dMMMy", locale)
    val day = DateTimeFormatter.ofPattern(pattern, locale)
    if (a == b) return b.format(day)
    // Only where the day stands first can the month be said once.
    val first = if (thisYear && a.month == b.month && pattern.startsWith("d")) a.format(DateTimeFormatter.ofPattern("d", locale)) else a.format(day)
    return StudioText.t("%@ to %@", first, b.format(day))
}

/**
 * Turns a chart back and on by a quick sideways swipe over it. Holding reads instead (`forgeChartReading`), and the
 * page's own swipe between days or tabs leaves the chart's ground to it, since the drag is taken here.
 */
@Composable
internal fun Modifier.metricTurns(back: Int, hasEarlier: Boolean, onBack: (Int) -> Unit): Modifier {
    if (back == 0 && !hasEarlier) return this
    val view = LocalView.current
    val now by rememberUpdatedState(back)
    val turn by rememberUpdatedState(onBack)
    val leftToRight = LocalLayoutDirection.current == LayoutDirection.Ltr
    return pointerInput(hasEarlier, leftToRight) {
        awaitEachGesture {
            val down = awaitFirstDown(requireUnconsumed = false)
            var moved = 0f
            val start = awaitHorizontalTouchSlopOrCancellation(down.id) { change, over -> change.consume(); moved = over } ?: return@awaitEachGesture
            val whole = horizontalDrag(start.id) { change -> moved += change.position.x - change.previousPosition.x; change.consume() }
            if (!whole || abs(moved) < 24.dp.toPx()) return@awaitEachGesture
            val next = if ((moved > 0) == leftToRight) now + 1 else now - 1
            if (next < 0 || (next > now && !hasEarlier)) return@awaitEachGesture
            ForgeHaptic.SELECTION.play(view)
            turn(next)
        }
    }
}

/** The end of every page about one value: what it means and how it is made, folded. */
@Composable
internal fun MetricMeaning(key: String, modifier: Modifier = Modifier, more: (@Composable () -> Unit)? = null) {
    val words = remember(key) { CoreCharts.meaning(key) }
    if (words == null && more == null) return
    var open by remember { mutableStateOf(false) }
    ForgeCard(modifier.fillMaxWidth()) {
        Column {
            val said = StudioText.t(if (open) "Expanded" else "Folded")
            Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Button) { open = !open }
                    .semantics { heading(); stateDescription = said },
                verticalAlignment = Alignment.CenterVertically) {
                Text(StudioText.t("What it means and how it is made"), style = Forge.type.headline, color = Forge.colors.text,
                     modifier = Modifier.weight(1f))
                Icon(if (open) Icons.Rounded.ExpandLess else Icons.Rounded.ExpandMore, contentDescription = null, tint = Forge.colors.textSecondary)
            }
            if (open) Column(Modifier.padding(top = 8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                words?.let { (means, made) ->
                    Text(means, style = Forge.type.body, color = Forge.colors.textSecondary)
                    Text(made, style = Forge.type.body, color = Forge.colors.textSecondary)
                }
                more?.invoke()
            }
        }
    }
}

/** What stands where a value or a chart is not there yet: what is missing and what one can do about it. */
@Composable
internal fun MetricMissing(missing: CoreCharts.Missing, modifier: Modifier = Modifier) {
    Column(modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(missing.text, style = Forge.type.headline, color = Forge.colors.text)
        missing.hint?.let { Text(it, style = Forge.type.body, color = Forge.colors.textSecondary) }
    }
}

/** Which span a page shows and how far back it is turned, for as long as the page is open. */
@Stable
internal class MetricSpanState(initial: String) {
    var span by mutableStateOf(initial)
        private set
    var back by mutableStateOf(0)

    fun choose(new: String) {
        span = new
        back = 0
    }
}

@Composable
internal fun rememberMetricSpan(initial: String = "fourWeeks"): MetricSpanState = remember { MetricSpanState(initial) }

/** The days [state] shows of [points] (oldest first), counted back from the newest reading. */
@Composable
internal fun rememberMetricWindow(state: MetricSpanState, points: List<Pair<String, Double>>): CoreCharts.Window {
    val oldest = points.firstOrNull()?.first
    val newest = points.lastOrNull()?.first
    return remember(state.span, state.back, oldest, newest) {
        if (newest == null) CoreCharts.Window(null, null, false) else CoreCharts.window(state.span, newest, oldest, state.back)
    }
}
