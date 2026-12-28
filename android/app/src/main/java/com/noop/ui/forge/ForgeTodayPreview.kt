package com.noop.ui.forge

import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.CoreTodayHeader
import com.noop.core.StudioText
import com.noop.data.DailyMetric
import com.noop.ui.TodayScores

/** A whole page three to a row on a phone (iOS `TodayPreviewTile.standardHeight`). */
internal val TODAY_TILE_HEIGHT = 170.dp

/**
 * What a preview of Today shows (iOS `TodayPreviewFacts`): the wearer's own figures as Today last read them, sample
 * figures for a wearer who has none yet. Nothing is read for it.
 */
internal data class TodayPreviewFacts(val charge: Double?, val effort: Double?, val rest: Double?, val ownCharge: Double?,
                                      val hrv: List<Double>, val restingHr: List<Double>, val words: CoreTodayHeader) {
    companion object {
        /** The days Today holds, kept by the page itself. */
        @Volatile var days: List<DailyMetric> = emptyList()

        private fun sampleWords() = CoreTodayHeader(
            listOf(StudioText.t("You slept %@, %@ longer than usual.", durationWords(462), durationWords(9))),
            CoreTodayHeader.Usual(48.0, 76.0), CoreTodayHeader.Usual(30.0, 62.0), CoreTodayHeader.Usual(70.0, 88.0))

        fun current(context: Context): TodayPreviewFacts {
            val today = com.noop.ui.logicalDayNow()
            val week = days.filter { it.day <= today.toString() }.sortedBy { it.day }.takeLast(7)
            val hrv = week.mapNotNull { it.avgHrv }.ifEmpty { listOf(52.0, 55.0, 53.0, 58.0, 57.0, 60.0, 62.0) }
            val rhr = week.mapNotNull { it.restingHr?.toDouble() }.ifEmpty { listOf(58.0, 57.0, 58.0, 56.0, 55.0, 55.0, 54.0) }
            val read = TodayScores.lastKnown(context, today)
            if (read == null || (read.charge == null && read.rest == null)) {
                return TodayPreviewFacts(72.0, 46.0, 84.0, 72.0, hrv, rhr, sampleWords())
            }
            return TodayPreviewFacts(read.charge, read.effort, read.rest, read.ownCharge, hrv, rhr,
                                     CoreTodayHeader.lastKnown(context, today.toString()) ?: sampleWords())
        }
    }
}

/**
 * A small Today in the app's own look, for the tiles of a choice (iOS `TodayPreviewTile`). Drawn once into a layer of its
 * own, which scrolling moves without drawing the page again. [place] is the tile's place in its choice: the pages are
 * composed one after another, so the settings page itself opens at once.
 */
@Composable
internal fun TodayPreviewTile(place: Int, modifier: Modifier = Modifier, theme: Theme = ForgeColorProfile.current.theme,
                              dark: Boolean? = null, header: ThemeHeaderScores? = null, height: Dp = TODAY_TILE_HEIGHT,
                              pageHeight: Dp = 700.dp, facts: TodayPreviewFacts? = null) {
    val context = LocalContext.current
    val shown = facts ?: remember { TodayPreviewFacts.current(context) }
    val isDark = dark ?: previewIsDark(theme, Forge.colors.dark)
    var drawn by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        repeat(2 + place * 2) { withFrameNanos {} }
        drawn = true
    }
    val shape = RoundedCornerShape(ForgeMetrics.innerRadius)
    Box(modifier.size(390.dp * (height / pageHeight), height).clearAndSetSemantics {}
            .graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }) {
        if (drawn) {
            ThemeDraftPreview(theme, isDark, height = height,
                              rings = theme.ring.copy(style = ScoreRingStyle.resolve(ScoreRingStyle.choice, theme.ring.style)),
                              header = header ?: TodayHeaderPref.kind(context, (theme.header ?: ThemeHeader()).scores),
                              facts = shown, pageHeight = pageHeight)
        } else {
            Box(Modifier.size(390.dp * (height / pageHeight), height).clip(shape).background(themeColor(theme.colors.canvas, isDark))
                    .border(ForgeMetrics.hairline, Forge.colors.border, shape))
        }
    }
}

/**
 * Settings › Today & Trends › Top of Today (iOS `TodayHeaderChoice`): how the three scores stand, each choice shown as the
 * top of the wearer's own Today. Until something is chosen the theme's proposal holds, and a change of theme leaves a
 * choice alone.
 */
@Composable
internal fun TodayHeaderChoice() {
    val context = LocalContext.current
    val base = remember { TodayPreviewFacts.current(context) }
    val words = rememberTodayHeaderWords(ThemeHeaderScores.SENTENCE, base.ownCharge)
    val facts = words?.let { base.copy(words = it) } ?: base
    SettingsCard(title = StudioText.t("Top of Today"),
                 blurb = StudioText.t("Every way shows the same three scores. Tap one on Today to open its page.")) {
        Column(Modifier.padding(vertical = ForgeMetrics.space1), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            Text(StudioText.t("Scores"), style = Forge.type.body, color = Forge.colors.text)
            PictureTiles(ThemeHeaderScores.entries, selected = { it == TodayHeaderPref.kind(context) }, tint = Forge.colors.accent,
                         label = { StudioText.t(it.label) }, onSelect = { TodayHeaderPref.set(context, it) }, height = 146.dp,
                         columns = 2) { kind ->
                TodayPreviewTile(kind.ordinal, header = kind, height = 146.dp, pageHeight = 400.dp, facts = facts)
            }
            Text(StudioText.t("Order of the scores"), style = Forge.type.body, color = Forge.colors.text)
            Text(StudioText.t("With one large ring, the first score is the large one."), style = Forge.type.caption,
                 color = Forge.colors.textSecondary)
            val names = mapOf("charge" to stringResource(R.string.forge_charge), "effort" to stringResource(R.string.forge_effort),
                              "rest" to stringResource(R.string.forge_rest))
            PictureTiles(TodayScoreOrder.all, selected = { it == TodayScoreOrderPref.order(context) }, tint = Forge.colors.accent,
                         label = { order -> order.mapNotNull(names::get).joinToString(", ") },
                         onSelect = { TodayScoreOrderPref.set(context, it) }, height = 40.dp, columns = 2) { order ->
                TodayScoreOrderPicture(order, TodayHeaderPref.kind(context), facts.charge)
            }
        }
    }
}

/** The three scores as small rings where they will stand (iOS `TodayScoreOrderPicture`). */
@Composable
private fun TodayScoreOrderPicture(order: List<String>, kind: ThemeHeaderScores, charge: Double?) {
    val colors = Forge.colors
    @Composable fun ring(score: String, size: Dp) {
        val tint = when (score) { "charge" -> charge?.let { colors.chargeRing(it) } ?: colors.charge; "effort" -> colors.effort; else -> colors.rest }
        Box(Modifier.size(size).border(4.dp, tint, CircleShape))
    }
    Row(Modifier.fillMaxSize(), horizontalArrangement = Arrangement.spacedBy(12.dp, Alignment.CenterHorizontally),
        verticalAlignment = Alignment.CenterVertically) {
        if (kind == ThemeHeaderScores.LARGE) { ring(order[1], 18.dp); ring(order[0], 32.dp); ring(order[2], 18.dp) }
        else order.forEach { ring(it, 24.dp) }
    }
}

/** The kind's name, a key of the shared catalogue. */
private val ThemeHeaderScores.label: String get() = when (this) {
    ThemeHeaderScores.RINGS -> "Rings"
    ThemeHeaderScores.LARGE -> "One large"
    ThemeHeaderScores.BARS -> "Bars"
    ThemeHeaderScores.SENTENCE -> "Sentence"
    ThemeHeaderScores.FIGURES -> "Large figures"
}
