package com.noop.ui.forge

import org.json.JSONArray
import org.json.JSONObject

/**
 * What the theme editor lets the wearer change, read from a theme and written back into its file (iOS `ThemeDraft`).
 * Everything else in the file stays as it was: [apply] writes only the keys of a value that changed. Switching light
 * or dark drops the groups tuned for the old appearance. Colours are `#RRGGBB` or `#RRGGBBAA` for the one appearance
 * the theme draws in ([dark]).
 *
 * This is more than field mapping: a changed card colour derives the card's gradient ends and inset, a data colour
 * its ink, an accent the readable ink on it, and the corners and margins move in proportion. iOS keeps that in its
 * app target (`ThemeDraft.apply`, `ThemeContrast`), not in the core, so the bridge has nothing to call; this file
 * follows it rule for rule until it moves into the core (an Android follow-up), and the core's `theme.validate` still
 * checks every file it writes.
 *
 * Analysis migration required: no. Themes change how the app looks, never a stored value.
 */
internal data class ThemeDraft(
    val name: String, val dark: Boolean, val accent: String?, val canvas: String, val surface: String,
    val primaryText: String, val secondaryText: String, val tertiaryText: String,
    val charge: String, val effort: String, val rest: String,
    val titleFamily: String, val figureFamily: String, val textFamily: String,
    val cornerRadius: Float, val pageMargin: Float, val uppercaseLabels: Boolean,
    val glowOn: Boolean, val glowColor: String,
    /** The source's appearance when it follows the system; the draft then starts from the phone's. */
    val sourceScheme: ThemeScheme,
) {
    companion object {
        fun of(theme: Theme, prefersDark: Boolean): ThemeDraft {
            val dark = when (theme.scheme) {
                ThemeScheme.DARK -> true
                ThemeScheme.LIGHT -> false
                ThemeScheme.SYSTEM -> prefersDark
            }
            fun pick(c: ForgeColor) = ThemeFileCodec.hex(if (dark) c.dark else c.light)
            val c = theme.colors
            val accent = c.accent?.let(::pick)
            return ThemeDraft(
                name = theme.name, dark = dark, accent = accent, canvas = pick(c.canvas), surface = pick(c.surface),
                primaryText = pick(c.primaryText), secondaryText = pick(c.secondaryText), tertiaryText = pick(c.tertiaryText),
                charge = pick(theme.palette?.chargeLine ?: c.charge), effort = pick(theme.palette?.effortLine ?: c.effort),
                rest = pick(theme.palette?.restLine ?: c.rest),
                titleFamily = theme.fonts.title.family, figureFamily = theme.fonts.figure.family, textFamily = theme.fonts.body.family,
                cornerRadius = theme.radii.card, pageMargin = theme.spacing.gutter,
                uppercaseLabels = (theme.sectionLabel ?: ThemeSectionLabel.STANDARD).uppercase,
                glowOn = theme.pageGlow != null, glowColor = theme.pageGlow?.let { pick(it.color) } ?: accent ?: pick(c.rest),
                sourceScheme = theme.scheme,
            )
        }

        /** Lets go of the groups tuned for the appearance the theme had before the editor switched it. */
        fun dropAppearanceGroups(json: JSONObject) {
            listOf("tabBar", "chrome", "washes", "scene").forEach { json.remove(it) }
            json.optJSONObject("palette")?.remove("areas")
            val card = ThemeCatalog.colorful.card
            json.put("card", JSONObject().put("borderWidth", card.borderWidth.toDouble()).put("borderOpacity", card.borderOpacity.toDouble())
                .put("shadow", card.shadow).put("topHighlight", card.topHighlight)
                .put("glass", card.glass?.let { JSONObject().put("top", it.top.toDouble()).put("bottom", it.bottom.toDouble()) } ?: JSONObject.NULL))
            json.optJSONObject("ring")?.put("trackOpacity", JSONObject.NULL)
        }

        /** [value] with every colour equal to [old] (opaque part, case ignored) replaced by [new]. */
        fun replacingColour(old: String, new: String, value: Any?): Any? = when (value) {
            is String -> if (value.take(7).uppercase() == old.take(7).uppercase()) new else value
            is JSONObject -> JSONObject().also { o -> value.keys().forEach { k -> o.put(k, replacingColour(old, new, value.opt(k))) } }
            is JSONArray -> JSONArray().also { a -> for (i in 0 until value.length()) a.put(replacingColour(old, new, value.opt(i))) }
            else -> value
        }

        /** A number as a theme file writes it: two places at most. */
        fun rounded(v: Double): Double = Math.round(v * 100) / 100.0
    }

    /** Writes every value that differs from [original] into [json], a theme file's object, and leaves the rest. */
    fun apply(json: JSONObject, original: ThemeDraft) {
        if (name != original.name) json.put("name", name.trim())
        val coloursChanged = accent != original.accent || canvas != original.canvas || surface != original.surface ||
            primaryText != original.primaryText || secondaryText != original.secondaryText ||
            tertiaryText != original.tertiaryText || charge != original.charge || effort != original.effort || rest != original.rest
        // A theme that followed the system takes one appearance once its colours are set for one.
        val schemeWritten = dark != original.dark || (sourceScheme == ThemeScheme.SYSTEM && coloursChanged)
        if (schemeWritten) json.put("scheme", if (dark) "dark" else "light")
        if (dark != original.dark) dropAppearanceGroups(json)
        fun changed(new: String, old: String) = schemeWritten || new != old

        val colors = json.optJSONObject("colors") ?: JSONObject()
        if (schemeWritten || accent != original.accent) {
            if (accent != null) {
                colors.put("accent", accent)
                val on = ThemeContrast.readableInk(accent)
                colors.put("onAccent", on)
                json.optJSONObject("chrome")?.let { if (it.has("onAccentFixed")) it.put("onAccentFixed", on) }
            } else {
                colors.put("accent", JSONObject.NULL)
                colors.put("onAccent", JSONObject.NULL)
            }
        }
        if (changed(canvas, original.canvas)) {
            colors.put("canvas", canvas)
            // A scene drawn in the canvas colour (a flat sky) follows the new canvas.
            if (json.has("scene")) json.put("scene", replacingColour(original.canvas, canvas, json.opt("scene")))
        }
        if (changed(surface, original.surface)) {
            colors.put("surface", surface)
            colors.put("surfaceTop", ThemeContrast.mix(surface, if (dark) "#FFFFFF" else surface, 0.02))
            colors.put("surfaceBottom", ThemeContrast.mix(surface, "#000000", if (dark) 0.02 else 0.015))
            colors.put("inset", ThemeContrast.mix(surface, primaryText, 0.06))
        }
        if (changed(primaryText, original.primaryText)) colors.put("primaryText", primaryText)
        if (changed(secondaryText, original.secondaryText)) colors.put("secondaryText", secondaryText)
        if (changed(tertiaryText, original.tertiaryText)) colors.put("tertiaryText", tertiaryText)

        val palette = json.optJSONObject("palette")
        fun writeData(value: String, colour: String, ink: String, paletteKey: String, ring: String?) {
            colors.put(colour, value)
            // Words in the data colour on a card: the colour moved toward the text, so it stays readable.
            colors.put(ink, ThemeContrast.mix(value, if (dark) "#FFFFFF" else "#000000", 0.3))
            if (palette?.has(paletteKey) == true) palette.put(paletteKey, value)
            if (ring != null && palette?.has(ring) == true) palette.put(ring, value)
        }
        if (changed(charge, original.charge)) writeData(charge, "charge", "chargeInk", "chargeLine", null)
        if (changed(effort, original.effort)) writeData(effort, "effort", "effortInk", "effortLine", "ringEffort")
        if (changed(rest, original.rest)) writeData(rest, "rest", "restInk", "restLine", "ringRest")
        json.put("colors", colors)

        val fonts = json.optJSONObject("fonts") ?: JSONObject()
        fun setFamily(family: String, roles: List<String>) {
            for (role in roles) {
                val entry = fonts.optJSONObject(role) ?: JSONObject().put("weight", "regular")
                fonts.put(role, entry.put("family", family))
            }
        }
        if (titleFamily != original.titleFamily) setFamily(titleFamily, listOf("title", "section"))
        if (figureFamily != original.figureFamily) setFamily(figureFamily, listOf("figure"))
        if (textFamily != original.textFamily) setFamily(textFamily, listOf("headline", "body", "label", "caption"))
        json.put("fonts", fonts)

        val radii = json.optJSONObject("radii")
        if (cornerRadius != original.cornerRadius && radii != null) {
            val limit = ThemeLimits.radius
            if (original.cornerRadius > 0) {
                val factor = cornerRadius.toDouble() / original.cornerRadius
                radii.keys().asSequence().toList().forEach { k ->
                    (radii.opt(k) as? Number)?.let {
                        radii.put(k, rounded((it.toDouble() * factor).coerceIn(limit.start.toDouble(), limit.endInclusive.toDouble())))
                    }
                }
            }
            radii.put("card", rounded(cornerRadius.toDouble()))
        }

        val spacing = json.optJSONObject("spacing")
        if (pageMargin != original.pageMargin && spacing != null) {
            val limit = ThemeLimits.spacing
            val step = (pageMargin - original.pageMargin).toDouble()
            for (k in listOf("gutterToday", "gutterDetail")) {
                (spacing.opt(k) as? Number)?.let {
                    spacing.put(k, rounded((it.toDouble() + step).coerceIn(limit.start.toDouble(), limit.endInclusive.toDouble())))
                }
            }
            spacing.put("gutter", rounded(pageMargin.toDouble()))
        }

        if (uppercaseLabels != original.uppercaseLabels) {
            json.put("sectionLabel", (json.optJSONObject("sectionLabel") ?: JSONObject()).put("uppercase", uppercaseLabels))
        }

        if (glowOn != original.glowOn || glowColor != original.glowColor) {
            if (glowOn) {
                val glow = json.optJSONObject("pageGlow") ?: JSONObject().put("height", 0.5).put("opacity", 0.35)
                if (glowColor != original.glowColor || !glow.has("color")) {
                    glow.put("color", glowColor)
                    // One colour for every page: a tab's own glow colour would hide the one just chosen.
                    glow.remove("tabs")
                }
                json.put("pageGlow", glow)
            } else {
                json.remove("pageGlow")
            }
        }
    }
}

/**
 * Text contrast the way the theme check measures it (WCAG relative luminance, a translucent colour laid over the fill
 * first) and the small colour sums the editor needs (iOS `ThemeContrast`).
 */
internal object ThemeContrast {
    /** The readable minimum for text (WCAG AA for body text). */
    const val MINIMUM = 4.5

    private fun rgba(hex: String): DoubleArray {
        val argb = ThemeFileCodec.argb(hex) ?: 0xFF000000L
        return doubleArrayOf(((argb shr 16) and 0xFF) / 255.0, ((argb shr 8) and 0xFF) / 255.0, (argb and 0xFF) / 255.0,
                             ((argb shr 24) and 0xFF) / 255.0)
    }

    private fun luminance(r: Double, g: Double, b: Double): Double {
        fun linear(v: Double) = if (v <= 0.03928) v / 12.92 else Math.pow((v + 0.055) / 1.055, 2.4)
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    /** The contrast of [foreground] drawn over [background] (an opaque fill), 1 to 21. */
    fun ratio(foreground: String, background: String): Double {
        val bg = rgba(background)
        val fg = rgba(foreground)
        val a = fg[3]
        val l1 = luminance(fg[0] * a + bg[0] * (1 - a), fg[1] * a + bg[1] * (1 - a), fg[2] * a + bg[2] * (1 - a))
        val l2 = luminance(bg[0], bg[1], bg[2])
        return (maxOf(l1, l2) + 0.05) / (minOf(l1, l2) + 0.05)
    }

    /** White or near-black, whichever reads better on [fill]. */
    fun readableInk(fill: String): String = if (ratio("#FFFFFF", fill) >= ratio("#0A0A0A", fill)) "#FFFFFF" else "#0A0A0A"

    /** [base] with [amount] of [toward] laid over it, opaque. */
    fun mix(base: String, toward: String, amount: Double): String {
        val b = rgba(base)
        val o = rgba(toward)
        fun channel(i: Int) = Math.round((b[i] * (1 - amount) + o[i] * amount) * 255).toInt()
        return String.format(java.util.Locale.ROOT, "#%02X%02X%02X", channel(0), channel(1), channel(2))
    }
}
