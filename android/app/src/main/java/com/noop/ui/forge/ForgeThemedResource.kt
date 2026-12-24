package com.noop.ui.forge

import android.content.res.Configuration
import androidx.annotation.DrawableRes
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.painter.BitmapPainter
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.core.graphics.drawable.toBitmap

/**
 * A picture with a `drawable-night` variant, picked by the theme's appearance ([dark]) instead of the phone's: a theme
 * that forces dark on a light phone (or light on a dark one) gets the photo drawn for it, as an iPhone asset resolves
 * by the forced colour scheme. While both agree this is the plain [painterResource].
 */
@Composable
internal fun themedPainterResource(@DrawableRes id: Int, dark: Boolean): Painter {
    val configuration = LocalConfiguration.current
    val systemDark = (configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
    if (systemDark == dark) return painterResource(id)
    val context = LocalContext.current
    return remember(id, dark, configuration) {
        val night = Configuration(configuration).apply {
            uiMode = (uiMode and Configuration.UI_MODE_NIGHT_MASK.inv()) or
                (if (dark) Configuration.UI_MODE_NIGHT_YES else Configuration.UI_MODE_NIGHT_NO)
        }
        val drawable = context.createConfigurationContext(night).resources.getDrawable(id, null)
        BitmapPainter(drawable.toBitmap().asImageBitmap())
    }
}
