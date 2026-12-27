package com.noop.ui.forge

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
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
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.noop.core.CoreYear
import com.noop.core.StudioText

/** The app name at the foot of a year card. A name, never translated. */
private const val BRAND_NAME = "NOOP Forge"

/** From this text size on the words over a photo take its whole width, as at iOS's accessibility sizes. */
internal const val LARGE_TEXT = 1.5f

/** The width words over a photo keep to: its quiet left side, or all of it with very large text. */
@Composable
internal fun Modifier.overPhoto(width: Dp): Modifier =
    if (LocalDensity.current.fontScale >= LARGE_TEXT) fillMaxWidth() else widthIn(max = width)

/** One card of the year (iOS `YearSportCardView`): the photo with its figure in the quiet half, under it the drawing. */
@Composable
internal fun YearCardView(card: CoreYear.Card, modifier: Modifier = Modifier) {
    var all by remember(card.id) { mutableStateOf(false) }
    val drawn = card.chart != null || card.grid.isNotEmpty() || card.rows.isNotEmpty()
    ForgeCard(modifier.fillMaxWidth(), contentPadding = 0.dp) {
        Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(ForgeMetrics.cardRadius))) {
            YearPhoto(card.photo, Modifier.fillMaxWidth()) {
                Column(Modifier.heightIn(min = 250.dp).padding(20.dp).overPhoto(230.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    val ink = Forge.colors.onDark
                    val quiet = Forge.colors.onDarkSecondary
                    Text(card.title, Modifier.semantics { heading() }, style = Forge.type.headline, color = ink)
                    card.value?.let { ForgeFigureText(it, forgeFigureStyle(40f), ink, minScale = 0.5f, unitColor = quiet) }
                    card.aside?.let { Text(it, style = Forge.type.headline, color = ink) }
                    card.figures.forEach { figure ->
                        Column(Modifier.semantics(mergeDescendants = true) {}) {
                            ForgeFigureText(figure.value, forgeFigureStyle(28f), ink, unitColor = quiet)
                            Text(figure.label, style = Forge.type.footnote, color = quiet)
                        }
                    }
                    card.line?.let { Text(it, style = Forge.type.body, color = ink) }
                    card.before?.let { Text(listOf(it.label, it.value).joinToString(": "), style = Forge.type.footnote, color = quiet) }
                }
            }
            if (drawn) Column(Modifier.fillMaxWidth().padding(ForgeMetrics.cardPadding), verticalArrangement = Arrangement.spacedBy(16.dp)) {
                YearDrawing(card, yearInk(), limit = if (all) Int.MAX_VALUE else 5)
                if (card.rows.size > 5) ForgeTextAction(if (all) StudioText.t("Show less") else StudioText.t("Show all %lld", card.rows.size)) { all = !all }
            }
        }
    }
}

/** A card as a picture to share (iOS `YearSportPicture`), always dark. Built from the shared year only, so what may not leave the phone is not in it. */
@Composable
internal fun YearPicture(deck: CoreYear.Deck, card: CoreYear.Card, format: ForgePictureFormat) {
    val ink = yearPictureInk()
    val tall = format == ForgePictureFormat.tall
    // Only the first few rows fit; a drawing stands on the tall picture alone.
    val drawn = tall && (card.chart != null || card.grid.isNotEmpty() || card.rows.isNotEmpty())
    val low = tall && !drawn
    Column(Modifier.fillMaxSize().background(Color.Black)) { // theme-ok: a shared picture is always dark
        YearPhoto(card.photo, Modifier.fillMaxWidth().weight(1f), fromBelow = low) {
            Column(Modifier.align(if (low) Alignment.BottomStart else Alignment.TopStart).padding(20.dp)
                       .then(if (card.figures.isEmpty()) Modifier.widthIn(max = 220.dp) else Modifier.fillMaxWidth()),
                   verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(card.title, style = Forge.type.headline, color = ink.text)
                card.value?.let { ForgeFigureText(it, forgeFigureStyle(44f), ink.text, minScale = 0.4f, unitColor = ink.quiet) }
                card.aside?.let { Text(it, style = Forge.type.headline, color = ink.text) }
                card.figures.chunked(2).forEach { pair ->
                    Row(Modifier.fillMaxWidth().padding(top = 4.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        pair.forEach { f ->
                            Column(Modifier.weight(1f)) {
                                ForgeFigureText(f.value, forgeFigureStyle(28f), ink.text, minScale = 0.5f, unitColor = ink.quiet)
                                Text(f.label, style = Forge.type.footnote, color = ink.quiet, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            }
                        }
                        if (pair.size == 1) Box(Modifier.weight(1f))
                    }
                }
                card.line?.let { Text(it, style = Forge.type.subhead, color = ink.text, maxLines = 3, overflow = TextOverflow.Ellipsis) }
            }
        }
        if (drawn) Column(Modifier.fillMaxWidth().padding(20.dp)) { YearDrawing(card, ink, limit = 3, height = 116.dp) }
        Row(Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 12.dp), horizontalArrangement = Arrangement.SpaceBetween) {
            val foot = Forge.type.caption.copy(fontWeight = FontWeight.Medium)
            Text(if (card.id == "cover") "" else deck.title, style = foot, color = ink.quiet)
            Text(BRAND_NAME, style = foot, color = ink.quiet)
        }
    }
}
