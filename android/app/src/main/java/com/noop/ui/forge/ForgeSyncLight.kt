package com.noop.ui.forge

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.unit.dp
import com.noop.ui.AppViewModel
import com.noop.ui.rememberPoseStill

/**
 * A soft light along the top of the screen while the strap's history is being fetched, on every tab (owner, 2026-12-30),
 * the twin of iOS's `ForgeSyncLight`. Its colours are the theme's: the accent with sleep's and recovery's. It drifts
 * slowly; with reduced motion or battery saver it stands still. The strap's page has the sync in words.
 */
@Composable
internal fun ForgeSyncLight(viewModel: AppViewModel) {
    val syncing = rememberDebouncedSyncing(rememberLive(viewModel) { it.backfilling } || ForgeDemoStart.syncing)
    val shown by animateFloatAsState(if (syncing) 1f else 0f, tween(if (syncing) 800 else 1_600))
    if (!syncing && shown == 0f) return
    // Behind a sheet, which is its own window, it stands still.
    val drift by if (rememberPoseStill() || !LocalWindowInfo.current.isWindowFocused) remember { mutableFloatStateOf(0f) }
                 else rememberInfiniteTransition().animateFloat(0f, 1f, infiniteRepeatable(tween(9_000, easing = LinearEasing)))
    val c = Forge.colors
    val colors = listOf(c.accent, c.rest, c.charge, c.accent, c.rest, c.charge, c.accent)
    Box(Modifier.fillMaxWidth().height(132.dp)
            // Its own layer, so the falloff cuts the light and not the page under it.
            .graphicsLayer { alpha = shown; compositingStrategy = CompositingStrategy.Offscreen }
            .drawBehind {
                // Twice as wide as the screen, so half of it can drift past without an edge.
                val left = -size.width * drift
                drawRect(Brush.linearGradient(colors, Offset(left, 0f), Offset(left + 2 * size.width, 0f)))
                drawRect(Brush.verticalGradient(0f to Color.Black.copy(alpha = 0.62f), 0.45f to Color.Black.copy(alpha = 0.3f), 1f to Color.Transparent),  // theme-ok: the light's falloff
                         blendMode = BlendMode.DstIn)
            })
}
