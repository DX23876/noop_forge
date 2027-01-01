package com.noop.ui.forge

import com.noop.core.SwiftCore
import org.json.JSONObject

/**
 * What the theme editor lets the wearer change, read from a theme and written back into its file (iOS `ThemeDraft`).
 * Reading is field mapping only ([of]); the write-back rules are the core's (`ThemeDraftRules.apply` in StrandCore,
 * the JNI op `theme.draft.apply`), the same ones iOS runs: only the keys of a value that changed are written, and
 * switching light or dark drops the groups tuned for the old appearance. Colours are `#RRGGBB` or `#RRGGBBAA` for the
 * one appearance the theme draws in ([dark]).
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
    /**
     * The card preset ([CARD_PRESETS], the core's `ThemeCardPreset`), null while the theme's own card matches none and
     * no preset was picked.
     */
    val cardStyle: String? = null,
    /** The kind of score ring the theme brings (`ring.style`), null while it names none and none was picked. */
    val ringStyle: ScoreRingStyle? = null,
    /** The score rings' thickness (`ring.thickness`), a factor on every kind's own line. */
    val ringThickness: Float = 1f,
    /** How the charts' lines are drawn: their colour, thickness, the newest reading's dot and the grid. */
    val chartLine: ThemeLineInk = ThemeCharts.STANDARD.line,
    val chartLineWidth: Float = ThemeCharts.STANDARD.lineWidth,
    val chartDot: Boolean = ThemeCharts.STANDARD.endPoint,
    val chartGrid: Boolean = ThemeCharts.STANDARD.gridWidth > 0f,
    /** What tells the sleep stages apart beside their colour. */
    val stageMark: ThemeStageMark = ThemeSleepStages.STANDARD.mark,
    /** The rings' own colours, null while they take the scores' ([ringsAreOwn]): all three or none. */
    val ringCharge: String? = null, val ringEffort: String? = null, val ringRest: String? = null,
    /**
     * The rings' own colours (Recovery, Strain, Sleep) while they are switched off; null while they are on or were
     * never other than the scores'.
     */
    val keptRings: List<String>? = null,
) {
    val ringsAreOwn: Boolean get() = ringCharge != null

    /**
     * These values with rings of their own colours, the ones they had before or else the scores', or with the scores'
     * again and the rings' own kept for the next time (iOS `setOwnRings`).
     */
    fun withOwnRings(on: Boolean): ThemeDraft {
        if (on == ringsAreOwn) return this
        val scores = listOf(charge, effort, rest)
        if (!on) {
            val own = listOf(ringCharge ?: charge, ringEffort ?: effort, ringRest ?: rest)
            return copy(ringCharge = null, ringEffort = null, ringRest = null, keptRings = own.takeIf { it != scores })
        }
        val own = keptRings ?: scores
        return copy(ringCharge = own[0], ringEffort = own[1], ringRest = own[2], keptRings = null)
    }

    /**
     * These colours with everything that belongs to no appearance taken from [other], the theme's other one: name,
     * fonts, shapes, the kind of rings and charts (iOS `takeShared`).
     */
    fun withShared(other: ThemeDraft): ThemeDraft = other.withColours(this).copy(dark = dark)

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
            val charts = theme.charts ?: ThemeCharts.STANDARD
            val charge = pick(theme.palette?.chargeLine ?: c.charge)
            val effort = pick(theme.palette?.effortLine ?: c.effort)
            val rest = pick(theme.palette?.restLine ?: c.rest)
            val rings = Triple(theme.palette?.chargePrimed?.let(::pick) ?: charge, theme.palette?.ringEffort?.let(::pick) ?: effort,
                               theme.palette?.ringRest?.let(::pick) ?: rest)
            val own = ownRings(theme, dark)
            val kept = theme.ring.kept?.let { listOf(pick(it.charge), pick(it.effort), pick(it.rest)) }
            return ThemeDraft(
                name = theme.name, dark = dark, accent = accent, canvas = pick(c.canvas), surface = pick(c.surface),
                primaryText = pick(c.primaryText), secondaryText = pick(c.secondaryText), tertiaryText = pick(c.tertiaryText),
                charge = charge, effort = effort, rest = rest,
                ringCharge = rings.first.takeIf { own }, ringEffort = rings.second.takeIf { own }, ringRest = rings.third.takeIf { own },
                keptRings = kept.takeIf { !own && it != listOf(charge, effort, rest) },
                titleFamily = theme.fonts.title.family, figureFamily = theme.fonts.figure.family, textFamily = theme.fonts.body.family,
                cornerRadius = theme.radii.card, pageMargin = theme.spacing.gutter,
                uppercaseLabels = (theme.sectionLabel ?: ThemeSectionLabel.STANDARD).uppercase,
                glowOn = theme.pageGlow != null, glowColor = theme.pageGlow?.let { pick(it.color) } ?: accent ?: pick(c.rest),
                sourceScheme = theme.scheme, cardStyle = cardPreset(theme.card),
                ringStyle = theme.ring.style, ringThickness = theme.ring.thickness,
                chartLine = charts.line, chartLineWidth = charts.lineWidth, chartDot = charts.endPoint, chartGrid = charts.gridWidth > 0f,
                stageMark = (theme.sleepStages ?: ThemeSleepStages.STANDARD).mark,
            )
        }

        /**
         * Whether the rings have colours of their own, in every appearance the theme has or in none, by the core's
         * `ThemeDraftRules.ringsAreOwn`.
         */
        private fun ownRings(theme: Theme, dark: Boolean): Boolean {
            theme.ring.own?.let { return it }
            if (!SwiftCore.available) return false
            val p = theme.palette
            val c = theme.colors
            val sides = (if (theme.scheme == ThemeScheme.SYSTEM) listOf(true, false) else listOf(dark)).map { side ->
                fun hex(color: ForgeColor?): Any = color?.let { ThemeFileCodec.hex(if (side) it.dark else it.light) } ?: JSONObject.NULL
                JSONObject().put("charge", hex(p?.chargeLine ?: c.charge)).put("effort", hex(p?.effortLine ?: c.effort))
                    .put("rest", hex(p?.restLine ?: c.rest)).put("chargeModerate", hex(p?.chargeModerate))
                    .put("chargePrimed", hex(p?.chargePrimed)).put("chargePeak", hex(p?.chargePeak))
                    .put("ringEffort", hex(p?.ringEffort)).put("ringRest", hex(p?.ringRest))
            }
            return SwiftCore.call("theme.rings.own", JSONObject().put("sides", org.json.JSONArray(sides)).toString())
                ?.let { runCatching { JSONObject(it) }.getOrNull() }?.optBoolean("own") == true
        }

        /**
         * Writes both appearances of a theme that follows the phone into [json], each into its own side (the core's
         * `ThemeDraftRules.applySides`); each pair is a draft and what it was.
         */
        fun applySides(json: JSONObject, sides: List<Pair<ThemeDraft, ThemeDraft>>) {
            val list = org.json.JSONArray(sides.map { JSONObject().put("draft", it.first.wire()).put("original", it.second.wire()) })
            rewrite(json, JSONObject().put("sides", list))
        }

        private fun rewrite(json: JSONObject, args: JSONObject) {
            if (!SwiftCore.available) return
            val answer = SwiftCore.call("theme.draft.apply", args.put("json", json.toString()).toString())
                ?.let { runCatching { JSONObject(it) }.getOrNull() }
            val out = (answer?.opt("json") as? String)?.let { runCatching { JSONObject(it) }.getOrNull() } ?: return
            json.keys().asSequence().toList().forEach { json.remove(it) }
            out.keys().forEach { json.put(it, out.get(it)) }
        }

        /** The card presets the editor offers, in the core's order (`ThemeCardPreset`). */
        val CARD_PRESETS = listOf("flat", "outlined", "glass")

        /** Which preset [card] is, by the core's `ThemeCardPreset.matching` (`theme.card.preset`); null for none. */
        private fun cardPreset(card: ThemeCardStyle): String? {
            if (!SwiftCore.available) return null
            val glass = card.glass?.let { JSONObject().put("top", it.top.toDouble()).put("bottom", it.bottom.toDouble()) }
            val args = JSONObject().put("borderWidth", card.borderWidth.toDouble()).put("borderOpacity", card.borderOpacity.toDouble())
                .put("shadow", card.shadow).put("topHighlight", card.topHighlight).put("glass", glass ?: JSONObject.NULL)
            val answer = SwiftCore.call("theme.card.preset", args.toString())?.let { runCatching { JSONObject(it) }.getOrNull() }
            return answer?.takeIf { it.has("preset") && !it.isNull("preset") }?.optString("preset")?.takeIf { it in CARD_PRESETS }
        }
    }

    /**
     * These values with every colour taken from [original], the editor's reset (the core's
     * `ThemeDraftValues.withColours`, field for field): accent, canvas, card, the three text colours, the three score
     * colours, the rings' own and the glow's colour. Nothing else changes.
     */
    fun withColours(original: ThemeDraft): ThemeDraft = copy(
        accent = original.accent, canvas = original.canvas, surface = original.surface, primaryText = original.primaryText,
        secondaryText = original.secondaryText, tertiaryText = original.tertiaryText, charge = original.charge,
        effort = original.effort, rest = original.rest, glowColor = original.glowColor,
        ringCharge = original.ringCharge, ringEffort = original.ringEffort, ringRest = original.ringRest,
        keptRings = original.keptRings,
    )

    /** Whether any colour differs from [original]'s, so the reset has something to do. */
    fun coloursDiffer(original: ThemeDraft): Boolean = withColours(original) != this

    /**
     * Writes every value that differs from [original] into [json], a theme file's object, and leaves the rest (the
     * core's `ThemeDraftRules`). Leaves [json] as it was when the core cannot be reached; the save then fails in the
     * core's check (`UserThemeStore.check`) and says so, so nothing is written half-done. [fixesAppearance] holds a
     * theme that followed the phone in this draft's appearance.
     */
    fun apply(json: JSONObject, original: ThemeDraft, fixesAppearance: Boolean = false) =
        rewrite(json, JSONObject().put("draft", wire(fixesAppearance)).put("original", original.wire()))

    /** These values as the core reads them (`ThemeDraftValues`). */
    internal fun wire(fixesAppearance: Boolean = false): JSONObject = JSONObject()
        .put("name", name).put("dark", dark).put("accent", accent ?: JSONObject.NULL)
        .put("canvas", canvas).put("surface", surface).put("primaryText", primaryText)
        .put("secondaryText", secondaryText).put("tertiaryText", tertiaryText)
        .put("charge", charge).put("effort", effort).put("rest", rest)
        .put("titleFamily", titleFamily).put("figureFamily", figureFamily).put("textFamily", textFamily)
        .put("cornerRadius", cornerRadius.toDouble()).put("pageMargin", pageMargin.toDouble())
        .put("uppercaseLabels", uppercaseLabels).put("glowOn", glowOn).put("glowColor", glowColor)
        .put("sourceScheme", sourceScheme.name.lowercase(java.util.Locale.ROOT))
        .put("cardStyle", cardStyle ?: JSONObject.NULL)
        .put("ringStyle", ringStyle?.raw ?: JSONObject.NULL)
        // Over the float's shortest spelling, so 1.2 reaches the file as 1.2 and not as 1.2000000476837158.
        .put("ringThickness", ringThickness.toString().toDouble())
        .put("chartLine", chartLine.raw).put("chartLineWidth", chartLineWidth.toString().toDouble())
        .put("chartDot", chartDot).put("chartGrid", chartGrid).put("stageMark", stageMark.raw)
        .put("ringCharge", ringCharge ?: JSONObject.NULL).put("ringEffort", ringEffort ?: JSONObject.NULL)
        .put("ringRest", ringRest ?: JSONObject.NULL)
        .put("keptRings", keptRings?.let { org.json.JSONArray(it) } ?: JSONObject.NULL).put("fixesAppearance", fixesAppearance)
}

/**
 * The editor's live contrast hint (iOS `ThemeContrast`): WCAG relative luminance, a translucent colour laid over the
 * fill first. Only the hint reads it; every colour the editor writes and every warning a saved file gets come from
 * the core (`ThemeColours`, `ThemeDocument`).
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
        fun linear(v: Double) = if (v <= 0.04045) v / 12.92 else Math.pow((v + 0.055) / 1.055, 2.4)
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
}
