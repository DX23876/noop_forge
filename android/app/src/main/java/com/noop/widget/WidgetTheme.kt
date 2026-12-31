package com.noop.widget

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.res.Configuration
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.noop.ui.NoopPrefs
import com.noop.ui.forge.ForgeColor
import com.noop.ui.forge.ForgeColorProfile
import com.noop.ui.forge.ForgeDesign
import com.noop.ui.forge.ForgeTokens
import com.noop.ui.forge.Theme
import com.noop.ui.forge.ThemeCatalog
import com.noop.ui.forge.ThemeScheme
import kotlin.math.roundToInt

/**
 * The selected theme and whether a widget should draw dark, resolved the way every widget in this package resolves
 * them.
 *
 * [isDark] lived as four byte-identical copies, one per widget. It is extracted because a FIFTH reader arrived that
 * must not disagree with them: [RenderedGate] decides whether a push is worth sending, and the appearance is an input
 * the widgets read at composition rather than one the snapshot carries. A gate that resolved the theme even slightly
 * differently would decline a push the widgets needed, and the widget would sit in the wrong colours until something
 * unrelated moved.
 *
 * A theme made for one appearance forces it (Lumen dark, Ember light), as on the iPhone. Otherwise the in-app
 * override wins and "system" falls back to the configuration's night mode. Defaults to dark on any failure, matching
 * what the four copies did.
 *
 * The theme is the colour profile the app stores under [ForgeColorProfile.KEY], the same key as iOS, in the new design;
 * the default theme in the shipped one. Glance cannot draw custom fonts, so the widgets keep the system faces and take
 * the theme's colours and corner radii only ([WidgetPalette]).
 */
internal object WidgetTheme {

    private fun prefs(context: Context): SharedPreferences =
        context.getSharedPreferences(NoopPrefs.NAME, Context.MODE_PRIVATE)

    /** The application context the last resolve came through, for [palette] without one. */
    @Volatile private var app: Context? = null

    /** The theme the widgets draw with. */
    fun theme(context: Context): Theme = runCatching {
        if (app == null) app = context.applicationContext
        val p = prefs(context)
        if (!p.getBoolean(ForgeDesign.KEY, ForgeDesign.DEFAULT)) ThemeCatalog.colorful
        else ForgeColorProfile.resolve(p.getString(ForgeColorProfile.KEY, null)).theme
    }.getOrDefault(ThemeCatalog.colorful)

    fun isDark(context: Context): Boolean = runCatching {
        when (theme(context).scheme) {
            ThemeScheme.DARK -> true
            ThemeScheme.LIGHT -> false
            ThemeScheme.SYSTEM -> when (prefs(context).getString("theme.appearance", "system")) {
                "light" -> false
                "dark" -> true
                else -> (context.resources.configuration.uiMode and
                    Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
            }
        }
    }.getOrDefault(true)

    /** The colours and radii for one appearance of the selected theme. */
    fun palette(context: Context, dark: Boolean = isDark(context)): WidgetPalette = WidgetPalette(theme(context), dark)

    /**
     * The same, for a colour helper that is handed only the appearance. Every widget resolves [isDark] through a
     * context before it draws, so the context is known by then; the default theme before that.
     */
    fun palette(dark: Boolean): WidgetPalette = WidgetPalette(app?.let(::theme) ?: ThemeCatalog.colorful, dark)

    /** The keys whose change redraws every placed widget. */
    private val redrawKeys = setOf(ForgeColorProfile.KEY, ForgeDesign.KEY, "theme.appearance")

    /** Held here: the preferences keep only a weak reference to a listener. */
    private var listener: SharedPreferences.OnSharedPreferenceChangeListener? = null

    /**
     * Redraws every placed widget when the theme, the design switch or the appearance changes, so a new theme reaches
     * the home screen at once (iOS reloads every timeline for the same change). Once per process.
     */
    @Synchronized
    fun follow(context: Context) {
        if (listener != null) return
        val app = context.applicationContext
        val l = SharedPreferences.OnSharedPreferenceChangeListener { _, key -> if (key != null && key in redrawKeys) redrawAll(app) }
        listener = l
        prefs(app).registerOnSharedPreferenceChangeListener(l)
    }

    /** Asks every widget provider of this app that has a placed widget to draw again. */
    private fun redrawAll(app: Context) {
        runCatching {
            val manager = AppWidgetManager.getInstance(app)
            manager.getInstalledProvidersForPackage(app.packageName, null).forEach { info ->
                val ids = manager.getAppWidgetIds(info.provider)
                if (ids.isNotEmpty()) {
                    app.sendBroadcast(Intent(AppWidgetManager.ACTION_APPWIDGET_UPDATE).setComponent(info.provider)
                        .putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids))
                }
            }
        }
    }
}

/**
 * One appearance of the selected theme, as the widgets draw it: the iPhone widgets' `WidgetTheme` tokens. A colour
 * without a theme role (a macronutrient, a heart-rate zone, a stress band) stays at its call site.
 */
internal class WidgetPalette(val theme: Theme, val dark: Boolean) {
    private fun ForgeColor.c() = Color(if (this@WidgetPalette.dark) this.dark else this.light)
    private val colors = theme.colors

    /** The widget's own background, the theme's canvas (iOS `surfaceBase`). */
    val canvas: Color = colors.canvas.c()
    /** A tile inside a widget. */
    val surface: Color = colors.surface.c()
    /** A ring's track, a bar's empty part. */
    val inset: Color = colors.inset.c()
    val text: Color = colors.primaryText.c()
    val secondary: Color = colors.secondaryText.c()
    val tertiary: Color = colors.tertiaryText.c()
    /** The theme's accent; System Blue where the theme follows the wearer's choice, as the iPhone widgets draw it. */
    val accent: Color = (colors.accent ?: ForgeTokens.Color.systemBlue).c()
    val charge: Color = colors.charge.c()
    val effort: Color = colors.effort.c()
    val rest: Color = colors.rest.c()
    /** A goal that is met (iOS `statusPositive`). */
    val good: Color = (theme.palette?.status?.good ?: ForgeTokens.StrandPalette.statusPositive).c()

    /** The widget's outer corner, the theme's panel radius. */
    val panelRadius: Dp = theme.radii.panel.dp
    /** A tile inside a widget, the theme's card radius. */
    val cardRadius: Dp = theme.radii.card.dp
    /** A small block inside a tile, the theme's inner radius. */
    val innerRadius: Dp = theme.radii.inner.dp
}

/** Effort as the rest of the app writes it: on the wearer's chosen scale, without a percent sign. */
@androidx.compose.runtime.Composable
internal fun effortText(effort: Double?): String? {
    val scale = com.noop.ui.UnitPrefs.effortScale(androidx.glance.LocalContext.current)
    // The 0–21 readout is formatted from the exact score, as Today formats it (#114); 0–100 shows the whole number.
    return effort?.let {
        if (scale == com.noop.ui.EffortScale.WHOOP) com.noop.ui.UnitFormatter.effortDisplay(it, scale)
        else it.roundToInt().toString()
    }
}
