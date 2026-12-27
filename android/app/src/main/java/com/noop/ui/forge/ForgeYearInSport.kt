package com.noop.ui.forge

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.noop.BuildConfig
import com.noop.core.CoreYear
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import kotlinx.coroutines.launch
import kotlin.math.abs

/**
 * The year in sport (`CoreYear`): one card at a time, each with its picture, and every card can leave the phone as a picture the
 * wearer has seen first. The iPhone draws the same cards (`ForgeYearInSportPage`). Package W7.
 *
 * Analysis migration required: no.
 */
@Suppress("UNUSED_PARAMETER")
@Composable
internal fun ForgeYearInSportPage(viewModel: AppViewModel, onBack: () -> Unit, onOpen: (MoreDest) -> Unit) = YearInSportPages(null, onBack)

/** The pages themselves, also over the year letter; [year] is the one asked for, null opens with the one that has something to show. */
@Composable
internal fun YearInSportPages(year: Int?, onBack: () -> Unit) {
    val context = LocalContext.current
    val demo = remember { demoYear(context) }
    var asked by rememberSaveable { mutableStateOf(year) }
    var deck by remember { mutableStateOf<CoreYear.Deck?>(null) }
    var failed by remember { mutableStateOf(false) }
    var attempt by remember { mutableIntStateOf(0) }
    var index by rememberSaveable { mutableIntStateOf(0) }
    var sharing by remember { mutableStateOf<Shared?>(null) }
    val data = rememberDataKey("workouts", "strength")
    val scroll = rememberScrollState()
    val scope = rememberCoroutineScope()
    val view = LocalView.current
    LaunchedEffect(asked, attempt, data) {
        if (demo == "loading") return@LaunchedEffect
        val read = if (demo == "failed") null else CoreYear.deck(CoreYear.read(context, if (demo == "empty") 2001 else asked))
        failed = read == null
        if (read == null) return@LaunchedEffect
        if (deck != null && read.year != deck?.year) index = 0
        if (deck == null && demo != null) index = read.cards.indexOfFirst { it.id == demo }.coerceAtLeast(0)
        index = index.coerceIn(0, (read.cards.size - 1).coerceAtLeast(0))
        deck = read
    }
    val shown = deck
    SettingsColumn(scroll) {
        // The year alone while its cards are there: the first of them carries the whole name, large, on its picture.
        PageTitle(shown?.let { if (it.empty == null) it.year.toString() else it.title } ?: MoreDest.YearInSport.pageTitle(), onBack)
        if (shown == null) {
            if (failed) ForgeCard(Modifier.fillMaxWidth()) { ForgeStateLine(ForgeShown.Failed { attempt++ }) } else ForgePageLoading(cards = 2)
            return@SettingsColumn
        }
        val years = if (shown.year in shown.years) shown.years else listOf(shown.year) + shown.years
        if (years.size > 1) YearChips(years, shown.year) { asked = it }
        val card = shown.cards.getOrNull(index)
        if (shown.empty != null) {
            ForgeCard(Modifier.fillMaxWidth()) { ForgeStateLine(ForgeShown.TooLittle(shown.empty, shown.have, shown.need)) }
        } else if (card != null) {
            val go: (Int) -> Unit = { step ->
                val next = index + step
                if (next in shown.cards.indices) {
                    ForgeHaptic.SELECTION.play(view)
                    index = next
                    scope.launch { scroll.animateScrollTo(0) }
                }
            }
            YearCardView(card, Modifier.pointerInput(shown, index) {
                var moved = 0f
                detectHorizontalDragGestures(onDragStart = { moved = 0f },
                                             onDragEnd = { if (abs(moved) > 60.dp.toPx()) go(if (moved < 0) 1 else -1) }) { _, by -> moved += by }
            })
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                StepButton(StudioText.t("Back"), index > 0, Modifier.weight(1f)) { go(-1) }
                Text(StudioText.t("%lld of %lld", index + 1, shown.cards.size), style = Forge.type.captionNumber, color = Forge.sceneInk.secondary)
                StepButton(StudioText.t("Next"), index < shown.cards.size - 1, Modifier.weight(1f)) { go(1) }
            }
            Box(Modifier.fillMaxWidth().heightIn(min = 50.dp).clip(RoundedCornerShape(ForgeMetrics.buttonRadius)).background(Forge.colors.trainingFill)
                    .clickable(role = Role.Button) {
                        scope.launch {
                            // The shared year is read anew: what may not leave the phone is taken out in the core, not here.
                            val plain = CoreYear.deck(CoreYear.read(context, shown.year, forSharing = true))
                            val whole = if (card.isHealth) CoreYear.deck(CoreYear.read(context, shown.year, forSharing = true, includeHealth = true)) else null
                            failed = plain == null
                            if (plain != null) sharing = Shared(card, plain, whole)
                        }
                    }.padding(horizontal = 16.dp, vertical = 12.dp), contentAlignment = Alignment.Center) {
                Text(StudioText.t("Share a picture"), style = Forge.type.headline, color = Forge.colors.onTrainingAccent, textAlign = TextAlign.Center)
            }
            shown.undecided?.let { Text(it, style = Forge.type.footnote, color = Forge.sceneInk.secondary) }
        }
        if (failed) ForgeCard(Modifier.fillMaxWidth()) { ForgeStateLine(ForgeShown.Failed { attempt++ }) }
    }
    sharing?.let { s ->
        ForgeShareSheet("forge-year-${s.plain.year}", onDismiss = { sharing = null }, title = s.plain.title, note = s.plain.shareNote,
                        options = if (s.whole == null) emptyList() else listOf(ForgePictureOption("health", s.plain.shareHealth, startsOn = false))) { on, format ->
            val from = s.whole?.takeIf { "health" in on } ?: s.plain
            // A card that may not leave the phone is not in the shared year: the cover stands in for it.
            (from.cards.firstOrNull { it.id == s.card.id } ?: from.cards.firstOrNull())?.let { YearPicture(from, it, format) }
        }
    }
}

private class Shared(val card: CoreYear.Card, val plain: CoreYear.Deck, val whole: CoreYear.Deck?)

@Composable
private fun YearChips(years: List<Int>, chosen: Int, onChoose: (Int) -> Unit) {
    if (years.size <= 4) return ForgeSegmented(years.map { "$it" }, years.indexOf(chosen), Modifier.fillMaxWidth()) { onChoose(years[it]) }
    Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState())) {
        ForgeSegmented(years.map { "$it" }, years.indexOf(chosen), Modifier.widthIn(min = (years.size * 72).dp)) { onChoose(years[it]) }
    }
}

@Composable
private fun StepButton(label: String, enabled: Boolean, modifier: Modifier, onClick: () -> Unit) {
    Box(modifier.heightIn(min = 48.dp).clip(RoundedCornerShape(ForgeMetrics.controlRadius)).background(Forge.colors.surface)
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick).padding(horizontal = 12.dp, vertical = 8.dp),
        contentAlignment = Alignment.Center) {
        Text(label, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = if (enabled) Forge.colors.text else Forge.colors.textTertiary)
    }
}

/** The state or the card a photo of the page shows, from the launching intent (`demo_year`, demo starts only; iOS `--demo-year`). */
internal fun demoYear(context: android.content.Context): String? {
    if (!BuildConfig.DEMO_ROUTES) return null
    var c: android.content.Context? = context
    while (c is android.content.ContextWrapper && c !is android.app.Activity) c = c.baseContext
    return (c as? android.app.Activity)?.intent?.getStringExtra("demo_year")
}
