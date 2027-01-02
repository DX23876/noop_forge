package com.noop.ui.forge

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.noop.core.CoreTile
import com.noop.R
import com.noop.ui.KeyMetric
import com.noop.ui.StressBand

/**
 * Fork (DX23876), Forge parity 2026-11: a Today tile drawn as iOS's `TodayMetricTile` in the new design draws it: the
 * tinted icon plate and the name on one line that shrinks rather than wraps, the figure at regular weight with its unit,
 * the change as a caption beside the figure (on the caption line in three columns), the quiet caption, and the trend's space
 * kept even without a trend, so every tile of a row has the same layout. The surface fills the whole slot, so a row
 * of tiles is as tall as its tallest. Analysis migration required: no.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun ForgeTodayTile(icon: ImageVector, tint: Color, label: String, value: String?, unit: String, caption: String?,
                            noData: String, dense: Boolean, modifier: Modifier = Modifier, delta: String? = null,
                            deltaTone: String? = null, trend: List<Double>? = null,
                            overlay: (@Composable () -> Unit)? = null,
                            /**
                             * Drawn where the sparkline would be, for a tile that brings its own chart: the
                             * row-wide form draws a dated one, and a bare curve cannot say when it was.
                             */
                            below: (@Composable () -> Unit)? = null,
                            /**
                             * A taller curve than the tile's own, for the row-wide form (2026-11-18): the
                             * same series, given the room to be read rather than glanced at. Null keeps the
                             * tile's height.
                             */
                            sparkHeightOverride: androidx.compose.ui.unit.Dp? = null,
                            /** The small picture at the foot in the line's place: a goal bar, the day's burn, a session's zones. */
                            foot: ForgeTileFoot? = null,
                            /** The goal as the tile writes it ("8.000"): beside the figure, or in three columns under it. */
                            goalText: String? = null) {
    val colors = Forge.colors
    val goalWithUnit = goalText?.let { listOf(it, unit).filter { part -> part.isNotEmpty() }.joinToString(" ") }
    val shownUnit = if (dense || goalWithUnit == null) unit else "/ $goalWithUnit"
    // Loading is not empty (`ForgeLoadPhase`, W2-7): before the page's first read a tile without a value draws calm
    // bars where its figure and line will be, and "No data yet" waits until the read finished with nothing.
    val phase = ForgeLoadPhase.of(read = !LocalForgeLoading.current, hasValue = value != null)
    // iOS `largeFigure`: without its line the figure sits at the foot of the tile, set larger.
    val figureOnly = LocalNumbersOnly.current && below == null
    val sparkHeight = sparkHeightOverride ?: if (dense) 22.dp else 28.dp
    if (LocalTileAlone.current && !figureOnly && below == null && overlay == null) {
        val line = if (value == null) (if (phase == ForgeLoadPhase.Loading) null else caption ?: noData)
                   else listOfNotNull(goalWithUnit?.let { com.noop.core.StudioText.t("of %@", it) }, delta, caption)
                       .joinToString(" · ").ifEmpty { null }
        AloneTile(icon, tint, label, value, unit, line, trend, foot, phase == ForgeLoadPhase.Loading, modifier)
        return
    }
    Box(modifier.heightIn(min = ForgeTokens.NoopMetrics.tileHeight.dp)) {
        ForgeCard(Modifier.fillMaxWidth().fillMaxHeight(), radius = ForgeMetrics.groupedRadius, contentPadding = 0.dp, wash = tint) {
            Column(Modifier.fillMaxWidth().then(if (figureOnly || (foot != null && value != null)) Modifier.fillMaxHeight() else Modifier)
                       .padding(horizontal = if (dense) 12.dp else 14.dp, vertical = if (dense) 11.dp else 12.dp),
                   verticalArrangement = if (figureOnly) Arrangement.spacedBy(if (dense) 5.dp else 6.dp, Alignment.Top)
                                         else Arrangement.spacedBy(if (dense) 5.dp else 6.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    // The symbol alone in the measure's colour, no tinted disc (calm-chrome round, 2026-12-14, as iOS).
                    Box(Modifier.width(if (dense) 18.dp else 20.dp), contentAlignment = Alignment.Center) {
                        Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(if (dense) 15.dp else 17.dp))
                    }
                    Spacer(Modifier.width(if (dense) 6.dp else 8.dp))
                    ShrinkText(label, (if (dense) Forge.type.caption else Forge.type.footnote).copy(fontWeight = FontWeight.SemiBold),
                               colors.textSecondary, minScale = 0.72f, modifier = Modifier.weight(1f))
                }
                if (figureOnly) Spacer(Modifier.weight(1f))
                if (phase == ForgeLoadPhase.Loading) {
                    val loadingLabel = stringResource(R.string.forge_a_loading)
                    // The figure's slot at the figure's height, then the line's, so the tile keeps its neighbours' height.
                    val figure = if (figureOnly) (if (dense) 28.dp else 34.dp) else if (dense) 20.dp else 22.dp
                    Column(Modifier.semantics { contentDescription = loadingLabel },
                           verticalArrangement = Arrangement.spacedBy(if (dense) 5.dp else 6.dp)) {
                        ForgeLoadingBar(figure * 2.2f, figure * 0.78f, Modifier.padding(vertical = figure * 0.11f))
                        if (!figureOnly) ForgeLoadingBar(if (dense) 56.dp else 72.dp, if (dense) 9.dp else 10.dp)
                    }
                    if (below == null && !figureOnly && trend != null) Spacer(Modifier.height(sparkHeight))
                } else {
                    Row(verticalAlignment = Alignment.Bottom) {
                        // Calm round (2026-12-18, as iOS): smaller figures at regular weight.
                        val number = Forge.type.bodyNumber.copy(fontSize = (if (figureOnly) (if (dense) 28.sp else 34.sp)
                                                                          else if (dense) 20.sp else 22.sp) * forgeFigureScale,
                                                                fontWeight = FontWeight.Normal, color = colors.text)
                        // An empty tile keeps the figure's line, so it stays as tall as its neighbours.
                        if (value != null && !dense && goalWithUnit != null) {
                            Row(Modifier.weight(1f), verticalAlignment = Alignment.Bottom) {
                                // The goal is a figure of its own ("/ 8.000 steps"), so it is set small as a whole.
                                ForgeFigureText(value, number, colors.text, Modifier.weight(1f, fill = false), minScale = 0.58f)
                                Text(shownUnit, style = forgeUnitStyle(number.fontSize), color = colors.textSecondary,
                                     maxLines = 1, modifier = Modifier.padding(start = 2.dp, bottom = 2.dp))
                            }
                        } else {
                            ForgeFigureText(value ?: " ", number, colors.text, Modifier.weight(1f),
                                            if (value == null) "" else shownUnit, 0.58f)
                        }
                        if (delta != null && value != null && !dense) DeltaText(delta, Modifier.padding(bottom = 3.dp))
                    }
                    val line = if (value == null) caption ?: noData
                               else if (dense && goalWithUnit != null) com.noop.core.StudioText.t("of %@", goalWithUnit) else caption
                    if (dense && delta != null && value != null) {
                        // Side by side only where both fit whole, else the caption takes the line below (as the
                        // iPhone's): "usually 73.4" beside "from yesterday" squeezed the date into a narrow strip.
                        FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(5.dp),
                                verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            DeltaText(delta)
                            if (line != null) ShrinkText(line, Forge.type.footnote, colors.textSecondary, 0.7f, maxLines = 2)
                        }
                    } else if (line != null) {
                        // Two lines, as iOS's caption: a German line wraps in a small tile instead of being cut short.
                        ShrinkText(line, Forge.type.footnote, colors.textSecondary, 0.7f, Modifier.fillMaxWidth(), maxLines = 2)
                    }
                    if (below != null) below()
                    else if (foot != null && value != null && !figureOnly) {
                        // At the foot of the tile, however tall its row is, as the iPhone's.
                        Spacer(Modifier.weight(1f))
                        ForgeTileFootView(foot, tint, sparkHeight)
                    }
                    else if (figureOnly) Unit
                    // A thin line in the page's colour or, under a theme that colours its lines, the measure's.
                    else if (trend != null && trend.size > 1) KeyTileSpark(trend, forgeLineTint(ForgeTab.Today, tint), sparkHeight,
                                                                            lineWidth = 1.75.dp)
                    else if (trend != null) Spacer(Modifier.height(sparkHeight))
                }
            }
        }
        overlay?.invoke()
    }
}

/** The tile that has a row to itself: one low line instead of a tall card whose right half is empty (iOS `ForgeTodayTile.row`). */
@Composable
private fun AloneTile(icon: ImageVector, tint: Color, label: String, value: String?, unit: String, line: String?,
                      trend: List<Double>?, foot: ForgeTileFoot?, loading: Boolean, modifier: Modifier) {
    val colors = Forge.colors
    ForgeCard(modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius, contentPadding = 0.dp, wash = tint) {
        Row(Modifier.fillMaxWidth().heightIn(min = 60.dp).padding(horizontal = ForgeMetrics.space4, vertical = ForgeMetrics.space3),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(17.dp))
            Column(Modifier.weight(1f)) {
                Text(label, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.text, maxLines = 1,
                     overflow = TextOverflow.Ellipsis)
                if (line != null) Text(line, style = Forge.type.footnote, color = colors.textSecondary)
            }
            if (value != null && foot != null) Box(Modifier.width(72.dp)) { ForgeTileFootView(foot, tint, 24.dp) }
            else if (value != null && trend != null && trend.size > 1) Box(Modifier.width(72.dp)) {
                KeyTileSpark(trend, forgeLineTint(ForgeTab.Today, tint), 24.dp, lineWidth = 1.75.dp)
            }
            if (loading) ForgeLoadingBar(48.dp, 18.dp)
            else if (value != null) Row(verticalAlignment = Alignment.Bottom) {
                Text(value, style = Forge.type.bodyNumber, color = colors.text, maxLines = 1)
                if (unit.isNotEmpty()) Text(unit, style = Forge.type.footnote, color = colors.textSecondary, maxLines = 1,
                                            modifier = Modifier.padding(start = 3.dp, bottom = 1.dp))
            }
        }
    }
}

/**
 * The change as a quiet caption in the secondary text colour, no tinted capsule (calm round, 2026-12-18, as iOS). The
 * tone stays in the call for the screens that still colour it; the tile no longer does.
 */
@Composable
private fun DeltaText(text: String, modifier: Modifier = Modifier) {
    ShrinkText(text, Forge.type.caption, Forge.colors.textSecondary, 0.8f, modifier)
}

/**
 * [maxLines] lines (one by default) that shrink down to [minScale] of their size before they are cut, as SwiftUI's
 * `lineLimit` with `minimumScaleFactor`.
 */
@Composable
internal fun ShrinkText(text: String, style: TextStyle, color: Color, minScale: Float, modifier: Modifier = Modifier,
                       maxLines: Int = 1) {
    var scale by remember(text, style) { mutableFloatStateOf(1f) }
    Text(text, style = style.copy(fontSize = style.fontSize * scale), color = color, maxLines = maxLines,
         softWrap = maxLines > 1, overflow = TextOverflow.Ellipsis,
         modifier = modifier, onTextLayout = { if (it.hasVisualOverflow && scale > minScale) scale = maxOf(minScale, scale * 0.92f) })
}

/**
 * A clock or count inside a ring, as large as [style] says and smaller only where [width] has no room for it. Measured with every digit
 * as the widest one, so the size stays still while the clock runs and no digit is ever cut.
 */
@Composable
internal fun FittedFigure(text: String, style: TextStyle, color: Color, width: androidx.compose.ui.unit.Dp) {
    val measurer = androidx.compose.ui.text.rememberTextMeasurer()
    val density = androidx.compose.ui.platform.LocalDensity.current
    val widest = text.map { if (it.isDigit()) '8' else it }.joinToString("")
    val scale = remember(widest, style, width, density) {
        val needed = measurer.measure(widest, style, softWrap = false, maxLines = 1).size.width
        with(density) { fittedScale(needed.toFloat(), width.toPx()) }
    }
    Text(text, style = style.copy(fontSize = style.fontSize * scale), color = color, maxLines = 1, softWrap = false)
}

/** How much a line of [needed] width has to shrink for [room]; a little less than that, for what rounding adds. */
internal fun fittedScale(needed: Float, room: Float): Float = if (needed <= room) 1f else room / needed * 0.98f

/** The shared catalog key a Today measure goes by (`MeasureTileReading`). */
internal fun KeyMetric.catalogKey(): String = when (this) {
    KeyMetric.CHARGE -> "recovery"
    KeyMetric.EFFORT -> "strain"
    KeyMetric.REST -> "sleep_performance"
    KeyMetric.RESTING_HR -> "rhr"
    KeyMetric.BLOOD_OXYGEN -> "spo2"
    KeyMetric.RESPIRATORY -> "resp_rate"
    KeyMetric.SKIN_TEMP -> "skin_temp"
    // The day's whole burn; the active part is a measure of its own ("active_kcal").
    KeyMetric.CALORIES -> "energy_kcal"
    else -> raw
}

/**
 * Stress as the word a tile shows, from the ONE band the Stress screen itself reads ([StressBand.forScore]).
 *
 * "2,2" alone said nothing without the scale beside it, so every surface prints the word. The thresholds are
 * the screen's, not a second copy beside them: a tile and the page it opens must not be able to call one
 * afternoon Medium and High.
 */
@Composable
internal fun stressWord(score: Double): String = stringResource(when (StressBand.forScore(score)) {
    StressBand.Low -> R.string.forge_vt_low
    StressBand.Medium -> R.string.forge_vt_medium
    StressBand.High -> R.string.forge_vt_high
})

/** The change and its tone for a tile's values, from the shared core. Null while it loads or without a week. */
@Composable
internal fun rememberTileDelta(key: String, values: List<Double>?): CoreTile.Delta? {
    val v = values.orEmpty()
    val state = androidx.compose.runtime.produceState<CoreTile.Delta?>(null, key, v) {
        value = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { runCatching { CoreTile.delta(key, v) }.getOrNull() }
    }
    return state.value
}
