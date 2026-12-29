package com.noop.ui.forge

import android.content.Context
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.traversalIndex
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.CoreRead
import com.noop.core.CoreTodayHeader
import com.noop.core.StudioText
import com.noop.ui.NoopPrefs
import kotlin.math.roundToInt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** The wearer's own way to see the scores at the top of Today, kept in one place so Today follows a change at once. */
internal object TodayHeaderPref {
    private var stored by mutableStateOf<String?>(null)
    private var loaded = false

    /** The choice, else what the theme proposes. */
    fun kind(context: Context, proposed: ThemeHeaderScores = ThemeHeader.active.scores): ThemeHeaderScores {
        if (!loaded) { loaded = true; stored = NoopPrefs.of(context).getString(ThemeHeaderScores.KEY, null) }
        return ThemeHeaderScores.resolve(stored, proposed)
    }

    /** Null goes back to the theme's proposal. */
    fun set(context: Context, kind: ThemeHeaderScores?) {
        loaded = true
        stored = kind?.raw
        NoopPrefs.of(context).edit().apply {
            if (kind == null) remove(ThemeHeaderScores.KEY) else putString(ThemeHeaderScores.KEY, kind.raw)
        }.apply()
    }
}

/** The wearer's order of the three scores, kept in one place so Today follows a change at once ([TodayScoreOrder]). */
internal object TodayScoreOrderPref {
    private var stored by mutableStateOf<String?>(null)
    private var loaded = false

    fun order(context: Context): List<String> {
        if (!loaded) { loaded = true; stored = NoopPrefs.of(context).getString(TodayScoreOrder.KEY, null) }
        return TodayScoreOrder.resolve(stored)
    }

    /** Null goes back to the standard order. */
    fun set(context: Context, order: List<String>?) {
        loaded = true
        stored = order?.joinToString(",")
        NoopPrefs.of(context).edit().apply {
            if (order == null) remove(TodayScoreOrder.KEY) else putString(TodayScoreOrder.KEY, stored)
        }.apply()
    }
}

/** One score as every kind of the header shows it. [value] is on the stored 0 to 100 axis. */
internal data class HeroScore(
    val metric: CoreRead.Metric, val ring: OrganicMetric, val labelRes: Int, val value: Double?, val tint: Color,
    val format: (Double) -> String = WHOLE_NUMBER, val band: String? = null, val night: String? = null,
    val usual: CoreTodayHeader.Usual? = null,
)

/** The large ring's part of the row, and a small one's (iOS `ForgeTodayHero`). */
private const val LARGE_SHARE = 0.46f
private const val SMALL_SHARE = 0.27f

/**
 * Where the scores stand across the header in [order], as parts of the row, for a tip that points at one: Charge, Effort,
 * Rest. Null where they do not stand beside each other: a tip there would point at nothing.
 */
internal fun heroPlaces(kind: ThemeHeaderScores, order: List<String>): Triple<Float, Float, Float>? {
    val spots = when (kind) {
        ThemeHeaderScores.RINGS, ThemeHeaderScores.SENTENCE -> listOf(1f / 6, 0.5f, 5f / 6)
        // The first is the large one in the middle.
        ThemeHeaderScores.LARGE -> listOf(0.5f, SMALL_SHARE / 2, 1 - SMALL_SHARE / 2)
        ThemeHeaderScores.BARS, ThemeHeaderScores.FIGURES -> return null
    }
    return Triple(spots[order.indexOf("charge")], spots[order.indexOf("effort")], spots[order.indexOf("rest")])
}

/**
 * The three scores at the top of Today in the wearer's way, as iOS's `ForgeTodayHero`: three rings, one large ring
 * between two small ones, bars over the usual range, or last night as a sentence. Every kind shows all three figures and
 * each opens its own page. [all] are Charge, Effort and Rest, drawn in the wearer's order ([TodayScoreOrderPref]).
 */
@Composable
internal fun ForgeTodayHero(kind: ThemeHeaderScores, all: List<HeroScore>, words: CoreTodayHeader?, loading: Boolean,
                            onHold: (() -> Unit)?, onOpen: (CoreRead.Metric) -> Unit) {
    val byName = TodayScoreOrder.standard.zip(all).toMap()
    val scores = TodayScoreOrderPref.order(LocalContext.current).mapNotNull(byName::get)
    val (first, second, third) = scores
    when (kind) {
        ThemeHeaderScores.RINGS -> BoxWithConstraints(Modifier.fillMaxWidth()) {
            val diameter = HeroRingLayout.todayDiameter(maxWidth)
            Row(Modifier.fillMaxWidth()) {
                for (s in scores) HeroRing(s, diameter, Modifier.weight(1f), loading, onHold, onOpen)
            }
        }
        ThemeHeaderScores.LARGE -> BoxWithConstraints(Modifier.fillMaxWidth()) {
            val big = (maxWidth * LARGE_SHARE).coerceAtMost(200.dp)
            val small = (maxWidth * SMALL_SHARE).coerceAtMost(112.dp)
            val side = Modifier.width(maxWidth * SMALL_SHARE)
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Bottom) {
                HeroRing(second, small, side, loading, onHold, onOpen)
                // Read first, though it stands in the middle.
                HeroRing(first, big, Modifier.weight(1f).semantics { traversalIndex = -1f }, loading, onHold, onOpen)
                HeroRing(third, small, side, loading, onHold, onOpen)
            }
        }
        ThemeHeaderScores.BARS -> Column(Modifier.fillMaxWidth().padding(horizontal = 10.dp),
                                         verticalArrangement = Arrangement.spacedBy(14.dp)) {
            for (s in scores) HeroBar(s, loading, onHold, onOpen)
        }
        ThemeHeaderScores.FIGURES -> Row(Modifier.fillMaxWidth().padding(horizontal = 6.dp),
                                         horizontalArrangement = Arrangement.spacedBy(24.dp)) {
            HeroLargeFigure(first, 96f, Modifier.weight(1f).semantics { traversalIndex = -1f }, loading, onHold, onOpen)
            Column(Modifier.width(130.dp), verticalArrangement = Arrangement.spacedBy(18.dp)) {
                HeroLargeFigure(second, 34f, Modifier.fillMaxWidth(), loading, onHold, onOpen)
                HeroLargeFigure(third, 34f, Modifier.fillMaxWidth(), loading, onHold, onOpen)
            }
        }
        ThemeHeaderScores.SENTENCE -> Column(Modifier.fillMaxWidth()) {
            Text(words?.sentences?.joinToString(" ").orEmpty(), minLines = 2,
                 style = Forge.type.title2.copy(fontWeight = FontWeight.Medium), color = Forge.colors.text,
                 modifier = Modifier.fillMaxWidth().clickable(role = Role.Button) { onOpen(CoreRead.Metric.Rest) }
                     .padding(horizontal = 10.dp, vertical = 4.dp))
            Spacer(Modifier.height(12.dp))
            if (LocalDensity.current.fontScale >= 1.6f) {
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    for (s in scores) HeroFigure(s, Modifier.fillMaxWidth(), loading, onHold, onOpen)
                }
            } else {
                Row(Modifier.fillMaxWidth()) {
                    for (s in scores) HeroFigure(s, Modifier.weight(1f), loading, onHold, onOpen)
                }
            }
        }
    }
}

@Composable
private fun HeroRing(s: HeroScore, diameter: Dp, modifier: Modifier, loading: Boolean, onHold: (() -> Unit)?,
                     onOpen: (CoreRead.Metric) -> Unit) =
    ScoreSlot(s.labelRes, s.value, s.tint, diameter, s.ring, modifier, format = s.format, onHold = onHold, band = s.band,
              night = s.night, loading = loading) { onOpen(s.metric) }

/** A score as a line with its figure, a bar, and the usual range as a thin line under the bar. */
@Composable
private fun HeroBar(s: HeroScore, loading: Boolean, onHold: (() -> Unit)?, onOpen: (CoreRead.Metric) -> Unit) {
    val usual = s.usual?.let { StudioText.t("usually %@ to %@", s.format(it.low), s.format(it.high)) }
    Column(Modifier.fillMaxWidth().heroTap(s, loading, usual, onHold, onOpen), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(verticalAlignment = Alignment.Bottom) {
            HeroName(s, Modifier.weight(1f), TextAlign.Start)
            Text(s.value?.let(s.format) ?: "–", style = forgeFigureStyle(24f), color = Forge.colors.text)
        }
        ForgeUsualBar(s.value, s.usual, s.tint)
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(s.band.orEmpty().takeIf { s.value != null }.orEmpty(), style = Forge.type.caption, color = Forge.secondaryOnPicture,
                 modifier = Modifier.weight(1f))
            usual?.let { Text(it, style = Forge.type.caption, color = Forge.secondaryOnPicture, textAlign = TextAlign.End) }
        }
    }
}

/** A score from 0 to 100 as a bar, with the wearer's usual range as a line beneath it. */
@Composable
internal fun ForgeUsualBar(value: Double?, usual: CoreTodayHeader.Usual?, tint: Color) {
    val track = Forge.colors.text.copy(alpha = 0.12f)
    val line = Forge.secondaryOnPicture
    Canvas(Modifier.fillMaxWidth().height(16.dp)) {
        val bar = 10.dp.toPx()
        val round = CornerRadius(bar / 2)
        drawRoundRect(track, size = Size(size.width, bar), cornerRadius = round)
        value?.let {
            drawRoundRect(tint, size = Size((size.width * (it / 100).coerceIn(0.0, 1.0)).toFloat().coerceAtLeast(bar), bar),
                          cornerRadius = round)
        }
        usual?.let {
            val thin = 3.dp.toPx()
            drawRoundRect(line, topLeft = Offset((size.width * it.low / 100).toFloat(), size.height - thin),
                          size = Size((size.width * (it.high - it.low) / 100).toFloat().coerceAtLeast(6.dp.toPx()), thin),
                          cornerRadius = CornerRadius(thin / 2))
        }
    }
}

/** A free figure: its name, the figure, the usual range and its word. */
@Composable
private fun HeroLargeFigure(s: HeroScore, size: Float, modifier: Modifier, loading: Boolean, onHold: (() -> Unit)?,
                            onOpen: (CoreRead.Metric) -> Unit) {
    Column(modifier.heroTap(s, loading, null, onHold, onOpen), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        HeroName(s, Modifier, TextAlign.Start)
        Text(s.value?.let(s.format) ?: "–", style = forgeFigureStyle(size), color = Forge.colors.text, maxLines = 1)
        ForgeUsualBar(s.value, s.usual, s.tint)
        s.band?.takeIf { s.value != null }?.let { Text(it, style = Forge.type.caption, color = Forge.secondaryOnPicture) }
    }
}

/** A score under the sentence: its dot, its figure and its name. */
@Composable
private fun HeroFigure(s: HeroScore, modifier: Modifier, loading: Boolean, onHold: (() -> Unit)?,
                       onOpen: (CoreRead.Metric) -> Unit) {
    Column(modifier.heroTap(s, loading, null, onHold, onOpen), horizontalAlignment = Alignment.CenterHorizontally) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Box(Modifier.size(8.dp).background(s.tint, CircleShape))
            Text(s.value?.let(s.format) ?: "–", style = forgeFigureStyle(24f), color = Forge.colors.text)
        }
        HeroName(s, Modifier, TextAlign.Center)
    }
}

@Composable
private fun HeroName(s: HeroScore, modifier: Modifier, align: TextAlign) =
    Text(stringResource(s.labelRes) + " ›", style = Forge.type.subhead.copy(fontWeight = FontWeight.Medium),
         color = Forge.secondaryOnPicture, maxLines = 1, overflow = TextOverflow.Ellipsis, textAlign = align, modifier = modifier)

/** Tap opens the score's page, holding arranges Today; read aloud as one button with the figure and its word. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun Modifier.heroTap(s: HeroScore, loading: Boolean, more: String?, onHold: (() -> Unit)?,
                             onOpen: (CoreRead.Metric) -> Unit): Modifier {
    val label = stringResource(s.labelRes)
    val spoken = if (s.value == null) stringResource(R.string.forge_score_missing, label,
                                                     stringResource(if (loading) R.string.forge_a_loading else R.string.forge_no_data))
                 else listOfNotNull(stringResource(R.string.forge_score_spoken, label, s.value.roundToInt()), s.band, s.night)
                     .joinToString(", ")
    val tap = if (onHold == null) clickable(role = Role.Button) { onOpen(s.metric) }
              else combinedClickable(role = Role.Button, onClick = { onOpen(s.metric) }, onLongClick = onHold,
                                     onLongClickLabel = stringResource(R.string.forge_w_edit_today))
    return tap.semantics(mergeDescendants = true) { contentDescription = listOfNotNull(spoken, more).joinToString(", ") }
}

/** The usual ranges and the sentence, read only for a kind that shows them. */
@Composable
internal fun rememberTodayHeaderWords(kind: ThemeHeaderScores, ownCharge: Double?): CoreTodayHeader? {
    if (kind != ThemeHeaderScores.BARS && kind != ThemeHeaderScores.SENTENCE && kind != ThemeHeaderScores.FIGURES) return null
    val context = LocalContext.current
    val day = com.noop.ui.logicalDayNow().toString()
    val nightKey = lastNightKey()
    val night = rememberLastNight(nightKey)
    val revision by com.noop.core.CoreShadow.dataRevision.collectAsState()
    var words by remember(day) { mutableStateOf(CoreTodayHeader.lastKnown(context, day)) }
    LaunchedEffect(day, night, ownCharge, revision) {
        // "No night" only once the nights were read.
        while (!ForgeTabCache.isRead(nightKey)) kotlinx.coroutines.delay(100)
        val m = night?.minutes.orEmpty()
        val asleep = Math.round((m["deep"] ?: 0.0) + (m["light"] ?: 0.0) + (m["rem"] ?: 0.0)).toInt()
        val wake = night?.let {
            java.time.Instant.ofEpochSecond(it.endTs).atZone(java.time.ZoneId.systemDefault()).toLocalDate().toString()
        }
        withContext(Dispatchers.IO) {
            CoreRead.open(context)
            CoreTodayHeader.read(context, day, asleep.takeIf { it > 0 }, wake, ownCharge)
        }?.let { words = it }
    }
    return words
}
