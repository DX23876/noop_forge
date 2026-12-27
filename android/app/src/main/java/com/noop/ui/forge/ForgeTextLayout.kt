package com.noop.ui.forge

import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/**
 * The text with a no-break space between a number and its percent sign ("about 10 % lighter"), so a line never breaks
 * between the two in any font or language (iOS `String.keepingPercentWithNumber`).
 */
internal fun String.keepingPercentWithNumber(): String = replace(Regex("(\\d) +%"), "$1\u00A0%")

/**
 * Two buttons in one row at equal widths while the wider one's single line fits half the row, otherwise one under the
 * other at the whole width (iOS `ForgeChipPairLayout`): a long title never wraps beside a one-line neighbour.
 */
@Composable
internal fun ForgeEqualPair(modifier: Modifier = Modifier, gap: Dp = 10.dp, content: @Composable () -> Unit) {
    Layout(content, modifier) { measurables, constraints ->
        val gapPx = gap.roundToPx()
        val count = measurables.size.coerceAtLeast(1)
        val width = constraints.maxWidth
        val cell = (width - gapPx * (count - 1)) / count
        val inRow = measurables.all { it.maxIntrinsicWidth(Constraints.Infinity) <= cell }
        val each = if (inRow) cell else width
        val placeables = measurables.map { it.measure(Constraints(minWidth = each, maxWidth = each)) }
        val height = if (inRow) placeables.maxOfOrNull { it.height } ?: 0
                     else placeables.sumOf { it.height } + gapPx * (placeables.size - 1).coerceAtLeast(0)
        layout(width, height) {
            var at = 0
            placeables.forEach { p ->
                if (inRow) p.placeRelative(at, 0) else p.placeRelative(0, at)
                at += (if (inRow) cell else p.height) + gapPx
            }
        }
    }
}

/**
 * Two pieces side by side while both fit on one line at their full width, the second at the end; otherwise the second
 * under the first at the whole width (iOS `ViewThatFits` over an `HStack` and a `VStack`). Neither piece is ever
 * squeezed into a narrow column, so no word and no "10 %" is broken in two, in any theme font or text size.
 */
@Composable
internal fun ForgeSideBySideOrStacked(
    modifier: Modifier = Modifier,
    gap: Dp = 12.dp,
    stackGap: Dp = 2.dp,
    content: @Composable () -> Unit,
) {
    Layout(content, modifier) { measurables, constraints ->
        val loose = constraints.copy(minWidth = 0, minHeight = 0)
        val gapPx = gap.roundToPx()
        val wide = measurables.sumOf { it.maxIntrinsicWidth(Constraints.Infinity) } + gapPx * (measurables.size - 1).coerceAtLeast(0)
        if (constraints.hasBoundedWidth && wide > constraints.maxWidth) {
            val placeables = measurables.map { it.measure(loose) }
            val stackPx = stackGap.roundToPx()
            val height = placeables.sumOf { it.height } + stackPx * (placeables.size - 1).coerceAtLeast(0)
            layout(constraints.maxWidth, height.coerceIn(constraints.minHeight, constraints.maxHeight)) {
                var y = 0
                placeables.forEach { it.placeRelative(0, y); y += it.height + stackPx }
            }
        } else {
            var left = if (constraints.hasBoundedWidth) constraints.maxWidth else wide
            val placeables = measurables.map { m ->
                m.measure(loose.copy(maxWidth = left.coerceAtLeast(0))).also { left -= it.width + gapPx }
            }
            val width = if (constraints.hasBoundedWidth) constraints.maxWidth else wide
            val height = placeables.maxOfOrNull { it.height } ?: 0
            layout(width, height.coerceIn(constraints.minHeight, constraints.maxHeight)) {
                var x = 0
                placeables.forEachIndexed { i, p ->
                    val y = Alignment.CenterVertically.align(p.height, height)
                    // The last piece sits at the end, as after a spacer.
                    val at = if (i == placeables.lastIndex && i > 0) width - p.width else x
                    p.placeRelative(at, y)
                    x += p.width + gapPx
                }
            }
        }
    }
}
