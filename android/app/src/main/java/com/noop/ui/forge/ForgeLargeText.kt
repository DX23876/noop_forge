package com.noop.ui.forge

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/*
 * The app's one answer to large text (iOS `LargeText.swift`): one column instead of two, the value under its label instead of
 * beside it, no fixed widths and no cut lines. Every page asks [isLargeText].
 *
 * Analysis migration required: no.
 */

/** From this font scale on a page changes its layout. */
internal const val LARGE_TEXT = 1.5f

@Composable
internal fun isLargeText(): Boolean = LocalDensity.current.fontScale >= LARGE_TEXT

/** [leading] with the free width and [trailing] at the end of the row; with large text [trailing] under it, from [indent]. */
@Composable
internal fun LargeTextPair(modifier: Modifier = Modifier, gap: Dp = ForgeMetrics.space2, stackedGap: Dp = ForgeMetrics.space1, indent: Dp = 0.dp,
                           trailing: @Composable () -> Unit, leading: @Composable () -> Unit) {
    if (isLargeText()) Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(stackedGap)) {
        leading()
        Box(Modifier.padding(start = indent)) { trailing() }
    } else Row(modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(gap)) {
        Box(Modifier.weight(1f)) { leading() }
        trailing()
    }
}

/** Tiles beside each other at equal widths; under each other with large text. [content] hands each tile the modifier it gets. */
@Composable
internal fun LargeTextTiles(modifier: Modifier = Modifier, gap: Dp = ForgeMetrics.space3, alignment: Alignment.Vertical = Alignment.Top,
                            content: @Composable (Modifier) -> Unit) {
    if (isLargeText()) Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(gap)) { content(Modifier.fillMaxWidth()) }
    else Row(modifier.fillMaxWidth(), verticalAlignment = alignment, horizontalArrangement = Arrangement.spacedBy(gap)) { content(Modifier.weight(1f)) }
}

/** Short parts beside each other at their own widths; under each other with large text. */
@Composable
internal fun LargeTextRow(gap: Dp = ForgeMetrics.space2, stackedGap: Dp = 2.dp, content: @Composable () -> Unit) {
    if (isLargeText()) Column(verticalArrangement = Arrangement.spacedBy(stackedGap)) { content() }
    else Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(gap)) { content() }
}

/** This width for text of the usual size, wider by as much as captions grow with the phone's text size (iOS `@ScaledMetric`). */
@Composable
internal fun Dp.withText(): Dp = this * with(LocalDensity.current) { maxOf(1f, 12.sp.toDp() / 12.dp) }

/** Words inside a drawing of fixed size keep to it: they do not grow with the text. */
@Composable
internal fun FixedTextSize(content: @Composable () -> Unit) =
    CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, fontScale = 1f), content = content)
