package com.noop.ui.forge

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/**
 * Fork (DX23876), 2026-11-30: iOS's `CoachPicture`, the coach cards' and empty pages' picture: a symbol large on a
 * disc in a given colour with one small motif on a badge at the upper right. No halo, no coloured shadow and no
 * floating (owner, 2026-12-26: only the score rings glow). Drawn, not a file, so it follows light and dark and every
 * size. Decorative, so it says nothing to a screen reader.
 */
@Composable
internal fun ForgeCoachPicture(main: ImageVector, accent: ImageVector, tint: Color, modifier: Modifier = Modifier) {
    val surface = Forge.colors.surface
    BoxWithConstraints(modifier.clearAndSetSemantics { }, contentAlignment = Alignment.Center) {
        val side: Dp = if (maxWidth < maxHeight) maxWidth else maxHeight
        Box(Modifier.size(side * 0.78f).background(tint, CircleShape), contentAlignment = Alignment.Center) {
            Icon(main, null, tint = Color.White, modifier = Modifier.size(side * 0.36f))
        }
        Box(Modifier.offset(x = side * 0.33f, y = -side * 0.30f)
            .background(surface, CircleShape).padding(side * 0.06f)) {
            Icon(accent, null, tint = tint, modifier = Modifier.size(side * 0.15f))
        }
    }
}

/** The three sizes a coach picture comes in (iOS `CoachPictureSize`). */
internal object CoachPictureSize {
    /** Tiles, routines, devices. */
    val small = 56.dp
    /** Page heads and banners. */
    val medium = 72.dp
    /** Coach cards and empty states. */
    val large = 96.dp
}
