package com.noop.ui.forge

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.unit.Dp

/**
 * Fork (DX23876), 2026-11-30: "Coloured icons", iOS `AppleInspiredColorsPrefs` under the same key. On (the default),
 * every menu symbol is drawn plain in its [ForgeMenuHues] hue (no tile since 2026-12-18); off, every menu symbol is
 * the secondary text colour. Charts, warnings and meaning colours keep their own colours either way, as on iOS.
 */
object ForgeIconColors {
    const val KEY = "noop.moreRowAppleHealthColors"

    var enabled by mutableStateOf(true)
        private set

    fun load(context: android.content.Context) {
        enabled = com.noop.ui.NoopPrefs.of(context).getBoolean(KEY, true)
    }

    fun set(context: android.content.Context, on: Boolean) {
        com.noop.ui.NoopPrefs.of(context).edit().putBoolean(KEY, on).apply()
        enabled = on
    }
}

/**
 * iOS `appleInspiredMenuIcon` under the menu-colour rule of 2026-12-18 ([ForgeMenuHues]): the symbol plain in a box of
 * [size], no tile, in [tint] with "Coloured icons" on, in the secondary text colour with it off.
 */
@Composable
internal fun ForgeMenuIcon(icon: ImageVector, tint: Color, size: Dp) {
    Box(Modifier.size(size), contentAlignment = Alignment.Center) {
        Icon(icon, contentDescription = null,
             tint = if (ForgeIconColors.enabled) tint else Forge.colors.textSecondary,
             modifier = Modifier.size(size * 0.6f))
    }
}
