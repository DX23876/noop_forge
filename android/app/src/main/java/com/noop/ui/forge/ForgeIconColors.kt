package com.noop.ui.forge

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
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
 * the identity icons of More, its categories and the device row sit on a coloured tile with a white symbol; off,
 * the symbol stands alone in the app's accent, as iOS's `appleInspiredMenuIcon` draws it without colours. Charts,
 * warnings and the Settings index keep their own colours either way, as on iOS.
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

/** iOS `appleInspiredMenuIcon`: a tile of [size] (corner 0.28 of it) with the white symbol at half the size, or with
 *  the switch off the symbol alone in the accent. */
@Composable
internal fun ForgeMenuIcon(icon: ImageVector, tint: Color, size: Dp) {
    if (ForgeIconColors.enabled) {
        Box(Modifier.size(size).background(tint, RoundedCornerShape(size * 0.28f)), contentAlignment = Alignment.Center) {
            Icon(icon, contentDescription = null, tint = Color.White, modifier = Modifier.size(size * 0.5f))
        }
    } else {
        Box(Modifier.size(size), contentAlignment = Alignment.Center) {
            Icon(icon, contentDescription = null, tint = Forge.colors.accent, modifier = Modifier.size(size * 0.5f))
        }
    }
}
