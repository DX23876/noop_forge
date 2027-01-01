package com.noop.ui.forge

import org.json.JSONArray
import org.json.JSONObject

/**
 * A theme file's JSON (`Packages/StrandDesign/Themes/SCHEMA.md`) to the [Theme] the screens draw, and back: the Android
 * side of iOS's `ThemeFile.decode` and `UserThemeStore.encodedObject`. Field mapping only. Whether a file is a theme
 * at all, its ranges, contrast and fonts are the core's check (`theme.validate`, [UserThemeStore]); [decode] reads the
 * canonical file that check writes (every colour as `{light, dark}`, every default filled), holds numbers inside
 * [ThemeLimits] as iOS's `Theme.clamped()` does, and answers null for anything else.
 *
 * Analysis migration required: no. Themes change how the app looks, never a stored value.
 */
internal object ThemeFileCodec {
    private val weights = mapOf(
        "ultraLight" to ThemeFontWeight.ULTRA_LIGHT, "thin" to ThemeFontWeight.THIN, "light" to ThemeFontWeight.LIGHT,
        "regular" to ThemeFontWeight.REGULAR, "medium" to ThemeFontWeight.MEDIUM, "semibold" to ThemeFontWeight.SEMIBOLD,
        "bold" to ThemeFontWeight.BOLD, "heavy" to ThemeFontWeight.HEAVY, "black" to ThemeFontWeight.BLACK,
    )
    private val weightNames = weights.entries.associate { (k, v) -> v to k }

    // MARK: Decode

    fun decode(text: String): Theme? = runCatching { decode(JSONObject(text)) }.getOrNull()

    fun decode(o: JSONObject): Theme? = runCatching { decodeOrThrow(o) }.getOrNull()

    private fun decodeOrThrow(o: JSONObject): Theme {
        val id = o.getString("id")
        val c = o.getJSONObject("colors")
        val colors = ThemeColors(
            canvas = c.pair("canvas"), surface = c.pair("surface"), surfaceTop = c.pair("surfaceTop"),
            surfaceBottom = c.pair("surfaceBottom"), inset = c.pair("inset"), border = c.pair("border"),
            borderHighlight = c.pair("borderHighlight"), divider = c.pair("divider"),
            accent = c.optPair("accent"), onAccent = c.optPair("onAccent"),
            primaryText = c.pair("primaryText"), secondaryText = c.pair("secondaryText"), tertiaryText = c.pair("tertiaryText"),
            charge = c.pair("charge"), effort = c.pair("effort"), rest = c.pair("rest"),
            chargeInk = c.pair("chargeInk"), effortInk = c.pair("effortInk"), restInk = c.pair("restInk"),
        )
        val f = o.getJSONObject("fonts")
        fun role(key: String): ThemeFontRole = f.getJSONObject(key).let {
            ThemeFontRole(it.getString("family"), weights[it.getString("weight")] ?: error("weight"))
        }
        val fonts = ThemeFontSet(role("figure"), role("title"), role("section"), role("headline"), role("body"),
                                 role("label"), role("caption"), role("editorial"))
        val r = o.getJSONObject("radii")
        fun radius(key: String, default: Float): Float = r.num(key, default).coerceIn(ThemeLimits.radius)
        val radii = ThemeRadii(
            card = radius("card", Float.NaN), inner = radius("inner", Float.NaN), control = radius("control", Float.NaN),
            button = radius("button", Float.NaN), panel = radius("panel", Float.NaN),
            xs = radius("xs", ThemeDefaults.RADIUS_XS), s = radius("s", ThemeDefaults.RADIUS_S), m = radius("m", ThemeDefaults.RADIUS_M),
            l = radius("l", ThemeDefaults.RADIUS_L), tile = radius("tile", ThemeDefaults.RADIUS_TILE),
            sheet = radius("sheet", ThemeDefaults.RADIUS_SHEET), xl = radius("xl", ThemeDefaults.RADIUS_XL),
            feature = radius("feature", ThemeDefaults.RADIUS_FEATURE), xxl = radius("xxl", ThemeDefaults.RADIUS_XXL),
        )
        val sp = o.getJSONObject("spacing")
        fun space(key: String, default: Float): Float = sp.num(key, default).coerceIn(ThemeLimits.spacing)
        val spacing = ThemeSpacing(
            gutter = space("gutter", Float.NaN), cardPadding = space("cardPadding", Float.NaN), cardGap = space("cardGap", Float.NaN),
            gutterToday = space("gutterToday", ThemeDefaults.SPACING_GUTTER_TODAY),
            gutterDetail = space("gutterDetail", ThemeDefaults.SPACING_GUTTER_DETAIL),
            cardGapTab = space("cardGapTab", ThemeDefaults.SPACING_CARD_GAP_TAB),
            cardGapDetail = space("cardGapDetail", ThemeDefaults.SPACING_CARD_GAP_DETAIL),
        )
        val cd = o.getJSONObject("card")
        val glass = cd.optJSONObject("glass")?.let {
            ThemeGlass(it.num("top", Float.NaN).coerceIn(ThemeLimits.opacity), it.num("bottom", Float.NaN).coerceIn(ThemeLimits.opacity))
        }
        val card = ThemeCardStyle(cd.num("borderWidth", Float.NaN).coerceIn(ThemeLimits.borderWidth),
                                  cd.num("borderOpacity", Float.NaN).coerceIn(ThemeLimits.opacity),
                                  cd.getBoolean("shadow"), cd.getBoolean("topHighlight"), glass)
        val rg = o.getJSONObject("ring")
        val ring = ThemeRingStyle(rg.optNum("trackOpacity")?.coerceIn(ThemeLimits.opacity),
                                  if (rg.getString("cap") == "butt") ThemeRingCap.BUTT else ThemeRingCap.ROUND,
                                  rg.num("thickness", 1f).coerceIn(ThemeLimits.ringThickness),
                                  ScoreRingStyle.ofRaw(rg.optText("style")),
                                  own = rg.opt("own") as? Boolean,
                                  kept = rg.optJSONObject("kept")?.let { ThemeKeptRings(it.pair("charge"), it.pair("effort"), it.pair("rest")) })
        val washes = o.optJSONObject("washes")?.let { w ->
            ThemeWashes(w.pair("today"), w.pair("training"), w.pair("sleep"), w.pair("health"), w.pair("nutrition"), w.pair("energy"))
        }
        val scene = o.optJSONObject("scene")?.let { s ->
            ThemeScene(
                sky = s.optJSONArray("sky")?.let { a ->
                    (0 until a.length()).map { i ->
                        a.getJSONObject(i).let { k ->
                            ThemeSkyKeyframe(k.getDouble("hour"), k.pair("top"), k.pair("middle"), k.pair("horizon"))
                        }
                    }
                },
                settle = s.optPair("settle"), atmosphereGlow = s.optPair("atmosphereGlow"),
                atmosphereFoot = s.optPair("atmosphereFoot"),
                daySky = s.optBool("daySky"), atmosphere = s.optBool("atmosphere"),
            )
        }
        val chrome = o.optJSONObject("chrome")?.let { h ->
            ThemeChrome(
                shadowTint = h.optPair("shadowTint"), cardHighlight = h.optPair("cardHighlight"),
                switchThumb = h.optPair("switchThumb"), segmentThumb = h.optPair("segmentThumb"),
                tabBarBorder = h.optPair("tabBarBorder"), tileGloss = h.optPair("tileGloss"), tileEdge = h.optPair("tileEdge"),
                ringHighlight = h.optPair("ringHighlight"), onAccentFixed = h.optPair("onAccentFixed"),
                tabToday = h.optPair("tabToday"), tabSleep = h.optPair("tabSleep"), tabHealth = h.optPair("tabHealth"), tabOther = h.optPair("tabOther"),
            )
        }
        val palette = o.optJSONObject("palette")?.let { p ->
            fun area(key: String) = p.optJSONObject("areas")?.optJSONObject(key)?.let {
                ThemeAreaColor(it.optPair("accent"), it.optPair("ink"), it.optPair("on"))
            }
            ThemePalette(
                chargeLine = p.optPair("chargeLine"), effortLine = p.optPair("effortLine"), restLine = p.optPair("restLine"),
                ringEffort = p.optPair("ringEffort"), ringRest = p.optPair("ringRest"),
                chargeDepleted = p.optPair("chargeDepleted"), chargeLow = p.optPair("chargeLow"),
                chargeModerate = p.optPair("chargeModerate"), chargePrimed = p.optPair("chargePrimed"),
                chargePeak = p.optPair("chargePeak"), metricCyan = p.optPair("metricCyan"),
                metricPurple = p.optPair("metricPurple"), metricAmber = p.optPair("metricAmber"), metricRose = p.optPair("metricRose"),
                areas = p.optJSONObject("areas")?.let {
                    ThemeAreas(area("weight"), area("training"), area("nutrition"), area("stress"), area("energy"),
                               area("insights"), area("cycle"), area("health"))
                },
                status = p.optJSONObject("status")?.let { ThemeStatusColors(it.optPair("warning"), it.optPair("alert"), it.optPair("good")) },
                chartRange = p.optPair("chartRange"), accentFill = p.optPair("accentFill"),
            )
        }
        val controls = o.optJSONObject("controls")?.let { k ->
            ThemeControls(
                buttons = if (k.optString("buttons") == "filledPill") ThemeButtonFill.FILLED_PILL else ThemeButtonFill.TINTED,
                icons = when (k.optString("icons")) {
                    "plain" -> ThemeIconStyle.PLAIN
                    "colored" -> ThemeIconStyle.COLORED
                    else -> ThemeIconStyle.TILE
                },
                lines = if (k.optString("lines") == "measure") ThemeLineColor.MEASURE else ThemeLineColor.PAGE,
                cards = when (k.optString("cards")) {
                    "tinted" -> ThemeCardTint.TINTED
                    "open" -> ThemeCardTint.OPEN
                    else -> ThemeCardTint.SURFACE
                },
            )
        }
        val sectionLabel = o.optJSONObject("sectionLabel")?.let { l ->
            ThemeSectionLabel(
                uppercase = l.optBoolean("uppercase", ThemeDefaults.SECTION_UPPERCASE),
                tracking = l.num("tracking", ThemeDefaults.SECTION_TRACKING).coerceIn(ThemeLimits.tracking),
                style = l.optString("style", ThemeDefaults.SECTION_STYLE),
                role = l.optString("role", ThemeDefaults.SECTION_ROLE),
                tone = l.optString("tone", ThemeDefaults.SECTION_TONE),
            )
        }
        val pageGlow = o.optJSONObject("pageGlow")?.let { g ->
            val t = g.optJSONObject("tabs") ?: JSONObject()
            ThemePageGlow(
                color = g.pair("color"), height = g.num("height", Float.NaN).coerceIn(ThemeLimits.glowHeight),
                opacity = g.num("opacity", Float.NaN).coerceIn(ThemeLimits.opacity),
                tabs = ThemePageGlowTabs(t.optPair("today"), t.optPair("training"), t.optPair("sleep"),
                                         t.optPair("health"), t.optPair("nutrition")),
            )
        }
        val tabBar = o.optJSONObject("tabBar")?.let { b ->
            ThemeTabBar(
                fillOpacity = b.optNum("fillOpacity")?.coerceIn(ThemeLimits.opacity),
                strokeOpacity = b.optNum("strokeOpacity")?.coerceIn(ThemeLimits.opacity),
                contentFade = b.num("contentFade", ThemeDefaults.TAB_BAR_CONTENT_FADE).coerceIn(ThemeLimits.contentFade),
                tint = if (b.optString("tint") == "areas") ThemeTabTint.AREAS else ThemeTabTint.ACCENT,
            )
        }
        val fallbacks = o.optJSONObject("scriptFallbacks")?.let { s ->
            ThemeFontScripts.all.filter { s.has(it) }.associateWith { s.getString(it) }
        } ?: emptyMap()
        val typography = o.optJSONObject("typography")?.let { y ->
            ThemeTypography(
                headerTitleScale = y.num("headerTitleScale", ThemeDefaults.TYPOGRAPHY_HEADER_TITLE_SCALE).coerceIn(ThemeLimits.titleScale),
                unitScale = y.optNum("unitScale")?.coerceIn(ThemeLimits.unitScale),
                unitWeight = y.optText("unitWeight"), unitTone = y.optText("unitTone"),
                figureWeightStep = y.optInt("figureWeightStep", ThemeDefaults.TYPOGRAPHY_FIGURE_WEIGHT_STEP),
                figureScale = y.num("figureScale", ThemeDefaults.TYPOGRAPHY_FIGURE_SCALE).coerceIn(ThemeLimits.figureScale),
            )
        }
        val charts = o.optJSONObject("charts")?.let { k ->
            val d = ThemeCharts.STANDARD
            ThemeCharts(
                line = themeRaw<ThemeLineInk>(k.optText("line")) ?: d.line, lineWidth = k.num("lineWidth", d.lineWidth).coerceIn(ThemeLimits.chartLineWidth),
                endPoint = k.optBool("endPoint") ?: d.endPoint, gridWidth = k.num("gridWidth", d.gridWidth).coerceIn(ThemeLimits.chartGridWidth),
                rangeOpacity = k.num("rangeOpacity", d.rangeOpacity).coerceIn(ThemeLimits.chartRangeOpacity),
                pastOpacity = k.num("pastOpacity", d.pastOpacity).coerceIn(ThemeLimits.chartPastOpacity),
                barRadius = k.optNum("barRadius")?.coerceIn(ThemeLimits.chartBarRadius),
                estimated = themeRaw<ThemeEstimateMark>(k.optText("estimated")) ?: d.estimated,
            )
        }
        val sleepStages = o.optJSONObject("sleepStages")?.let { k ->
            ThemeSleepStages(
                colors = k.optJSONObject("colors")?.let { ThemeStageColors(it.pair("awake"), it.pair("rem"), it.pair("light"), it.pair("deep")) },
                mark = themeRaw<ThemeStageMark>(k.optText("mark")) ?: ThemeDefaults.STAGE_MARK,
            )
        }
        val rating = o.optJSONObject("rating")?.let {
            ThemeRating(it.pair("veryLow"), it.pair("low"), it.pair("middle"), it.pair("high"), it.pair("veryHigh"))
        }
        val header = o.optJSONObject("header")?.let { k ->
            val d = ThemeHeader.STANDARD
            ThemeHeader(surface = themeRaw<ThemeHeaderSurface>(k.optText("surface")) ?: d.surface,
                        figureWeight = k.optText("figureWeight")?.let { weights[it] ?: error("weight") },
                        figureWidth = themeRaw<ThemeFigureWidth>(k.optText("figureWidth")) ?: d.figureWidth,
                        scores = themeRaw<ThemeHeaderScores>(k.optText("scores")) ?: d.scores)
        }
        val night = o.optJSONObject("night")?.let { ThemeNight(themeRaw<ThemeNightTop>(it.optText("top")) ?: ThemeDefaults.NIGHT_TOP) }
        fun optTone(k: JSONObject, key: String) = if (k.isNull(key)) null else k.pair(key)
        val pulse = o.optJSONObject("pulse")?.let { ThemePulse(optTone(it, "calm"), optTone(it, "hot"), optTone(it, "peak")) }
        val burn = o.optJSONObject("burn")?.let {
            ThemeBurn(optTone(it, "resting"), optTone(it, "everyday"), optTone(it, "active"), optTone(it, "movement"), optTone(it, "training"))
        }
        val age = o.optJSONObject("age")?.let { ThemeAge(optTone(it, "young"), optTone(it, "youngDeep"), optTone(it, "old")) }
        val intake = o.optJSONObject("intake")?.let { ThemeIntake(optTone(it, "food"), optTone(it, "protein"), optTone(it, "carbs"), optTone(it, "fat")) }
        val trail = o.optJSONObject("trail")?.let { k ->
            val d = ThemeTrail.STANDARD
            ThemeTrail(style = themeRaw<ThemeTrailStyle>(k.optText("style")) ?: d.style,
                       width = k.num("width", d.width).coerceIn(ThemeLimits.trailWidth), glow = k.num("glow", d.glow).coerceIn(ThemeLimits.opacity),
                       asleep = optTone(k, "asleep"))
        }
        val standard = ThemeCatalog.colorful.colors
        val dataDefault = colors.charge == standard.charge && colors.effort == standard.effort && colors.rest == standard.rest &&
            colors.chargeInk == standard.chargeInk && colors.effortInk == standard.effortInk && colors.restInk == standard.restInk
        return Theme(
            id = id, name = o.getString("name"),
            scheme = when (o.getString("scheme")) {
                "light" -> ThemeScheme.LIGHT
                "dark" -> ThemeScheme.DARK
                else -> ThemeScheme.SYSTEM
            },
            colors = colors, fonts = fonts, radii = radii, spacing = spacing, card = card, ring = ring, washes = washes,
            scene = scene, chrome = chrome, pageGlow = pageGlow, tabBar = tabBar, palette = palette, controls = controls,
            sectionLabel = sectionLabel, scriptFallbacks = fallbacks, typography = typography,
            widgetSet = o.optText("widgetSet"), charts = charts, sleepStages = sleepStages, rating = rating, header = header,
            night = night, pulse = pulse, burn = burn, age = age, intake = intake, trail = trail, background = o.optText("background"), dataColorsAreDefault = dataDefault,
        )
    }

    /** `#RRGGBB` or `#RRGGBBAA` as the ARGB a [ForgeColor] holds; null for anything else. */
    fun argb(hex: String): Long? {
        val digits = hex.removePrefix("#")
        if (digits.length != 6 && digits.length != 8) return null
        val value = digits.toLongOrNull(16) ?: return null
        return if (digits.length == 6) 0xFF000000L or value
        else ((value and 0xFF) shl 24) or (value ushr 8)
    }

    /** An ARGB as a theme file writes it: `#RRGGBB` when opaque, else `#RRGGBBAA`. */
    fun hex(argb: Long): String {
        val alpha = (argb ushr 24) and 0xFF
        val rgb = String.format(java.util.Locale.ROOT, "#%06X", argb and 0xFFFFFF) // theme-ok: a bit mask, not a colour
        return if (alpha == 0xFFL) rgb else rgb + String.format(java.util.Locale.ROOT, "%02X", alpha)
    }

    private fun Any.colour(): ForgeColor = when (this) {
        is String -> argb(this)?.let { ForgeColor(it, it) } ?: error("hex")
        is JSONObject -> ForgeColor(argb(getString("light")) ?: error("hex"), argb(getString("dark")) ?: error("hex"))
        else -> error("colour")
    }

    private fun JSONObject.pair(key: String): ForgeColor = get(key).colour()
    private fun JSONObject.optPair(key: String): ForgeColor? = opt(key)?.takeIf { it != JSONObject.NULL }?.colour()
    private fun JSONObject.num(key: String, default: Float): Float {
        val v = opt(key)
        val f = if (v is Number) v.toFloat() else default
        if (f.isNaN()) error("number $key")
        return f
    }
    private fun JSONObject.optNum(key: String): Float? = (opt(key) as? Number)?.toFloat()
    private fun JSONObject.optBool(key: String): Boolean? = opt(key) as? Boolean
    private fun JSONObject.optText(key: String): String? = opt(key) as? String

    // MARK: Encode

    /** A theme written out as its canonical theme file (iOS `UserThemeStore.encodedObject`), [order] its picker place. */
    fun encode(theme: Theme, order: Int): JSONObject {
        fun pair(c: ForgeColor) = JSONObject().put("light", hex(c.light)).put("dark", hex(c.dark))
        fun opt(c: ForgeColor?): Any = c?.let(::pair) ?: JSONObject.NULL
        fun JSONObject.putPair(key: String, c: ForgeColor?): JSONObject = if (c == null) this else put(key, pair(c))
        val c = theme.colors
        val colors = JSONObject()
            .put("canvas", pair(c.canvas)).put("surface", pair(c.surface)).put("surfaceTop", pair(c.surfaceTop))
            .put("surfaceBottom", pair(c.surfaceBottom)).put("inset", pair(c.inset)).put("border", pair(c.border))
            .put("borderHighlight", pair(c.borderHighlight)).put("divider", pair(c.divider))
            .put("accent", opt(c.accent)).put("onAccent", opt(c.onAccent))
            .put("primaryText", pair(c.primaryText)).put("secondaryText", pair(c.secondaryText))
            .put("tertiaryText", pair(c.tertiaryText)).put("charge", pair(c.charge)).put("effort", pair(c.effort))
            .put("rest", pair(c.rest)).put("chargeInk", pair(c.chargeInk)).put("effortInk", pair(c.effortInk))
            .put("restInk", pair(c.restInk))
        val f = theme.fonts
        fun role(r: ThemeFontRole) = JSONObject().put("family", r.family).put("weight", weightNames.getValue(r.weight))
        val fonts = JSONObject().put("figure", role(f.figure)).put("title", role(f.title)).put("section", role(f.section))
            .put("headline", role(f.headline)).put("body", role(f.body)).put("label", role(f.label))
            .put("caption", role(f.caption)).put("editorial", role(f.editorial))
        val r = theme.radii
        val radii = JSONObject().put("card", n(r.card)).put("inner", n(r.inner)).put("control", n(r.control))
            .put("button", n(r.button)).put("panel", n(r.panel)).put("xs", n(r.xs)).put("s", n(r.s)).put("m", n(r.m))
            .put("l", n(r.l)).put("tile", n(r.tile)).put("sheet", n(r.sheet)).put("xl", n(r.xl))
            .put("feature", n(r.feature)).put("xxl", n(r.xxl))
        val s = theme.spacing
        val spacing = JSONObject().put("gutter", n(s.gutter)).put("cardPadding", n(s.cardPadding)).put("cardGap", n(s.cardGap))
            .put("gutterToday", n(s.gutterToday)).put("gutterDetail", n(s.gutterDetail))
            .put("cardGapTab", n(s.cardGapTab)).put("cardGapDetail", n(s.cardGapDetail))
        val card = JSONObject().put("borderWidth", n(theme.card.borderWidth)).put("borderOpacity", n(theme.card.borderOpacity))
            .put("shadow", theme.card.shadow).put("topHighlight", theme.card.topHighlight)
            .put("glass", theme.card.glass?.let { JSONObject().put("top", n(it.top)).put("bottom", n(it.bottom)) } ?: JSONObject.NULL)
        val ring = JSONObject().put("trackOpacity", theme.ring.trackOpacity?.let(::n) ?: JSONObject.NULL)
            .put("cap", if (theme.ring.cap == ThemeRingCap.BUTT) "butt" else "round").put("thickness", n(theme.ring.thickness))
        // Only a theme that brings its own kind of ring names one.
        theme.ring.style?.let { ring.put("style", it.raw) }
        theme.ring.own?.let { ring.put("own", it) }
        theme.ring.kept?.let { ring.put("kept", JSONObject().put("charge", pair(it.charge)).put("effort", pair(it.effort)).put("rest", pair(it.rest))) }
        val out = JSONObject().put("schema", 1).put("id", theme.id).put("name", theme.name).put("order", order)
            .put("scheme", when (theme.scheme) { ThemeScheme.LIGHT -> "light"; ThemeScheme.DARK -> "dark"; ThemeScheme.SYSTEM -> "system" })
            .put("colors", colors).put("fonts", fonts).put("radii", radii).put("spacing", spacing).put("card", card).put("ring", ring)
        theme.washes?.let { w ->
            out.put("washes", JSONObject().put("today", pair(w.today)).put("training", pair(w.training)).put("sleep", pair(w.sleep))
                .put("health", pair(w.health)).put("nutrition", pair(w.nutrition)).put("energy", pair(w.energy)))
        }
        theme.scene?.let { sc ->
            val o = JSONObject()
            sc.sky?.let { sky ->
                o.put("sky", JSONArray(sky.map { k ->
                    JSONObject().put("hour", n(k.hour.toFloat())).put("top", pair(k.top)).put("middle", pair(k.middle))
                        .put("horizon", pair(k.horizon))
                }))
            }
            o.putPair("settle", sc.settle).putPair("atmosphereGlow", sc.atmosphereGlow).putPair("atmosphereFoot", sc.atmosphereFoot)
            sc.daySky?.let { o.put("daySky", it) }
            sc.atmosphere?.let { o.put("atmosphere", it) }
            out.put("scene", o)
        }
        theme.chrome?.let { h ->
            out.put("chrome", JSONObject().putPair("shadowTint", h.shadowTint).putPair("cardHighlight", h.cardHighlight)
                .putPair("switchThumb", h.switchThumb).putPair("segmentThumb", h.segmentThumb)
                .putPair("tabBarBorder", h.tabBarBorder).putPair("tileGloss", h.tileGloss).putPair("tileEdge", h.tileEdge)
                .putPair("ringHighlight", h.ringHighlight).putPair("onAccentFixed", h.onAccentFixed)
                .putPair("tabToday", h.tabToday).putPair("tabSleep", h.tabSleep).putPair("tabHealth", h.tabHealth).putPair("tabOther", h.tabOther))
        }
        theme.palette?.let { p ->
            val o = JSONObject().putPair("chargeLine", p.chargeLine).putPair("effortLine", p.effortLine)
                .putPair("restLine", p.restLine).putPair("ringEffort", p.ringEffort).putPair("ringRest", p.ringRest)
                .putPair("chargeDepleted", p.chargeDepleted).putPair("chargeLow", p.chargeLow)
                .putPair("chargeModerate", p.chargeModerate).putPair("chargePrimed", p.chargePrimed)
                .putPair("chargePeak", p.chargePeak).putPair("metricCyan", p.metricCyan).putPair("metricPurple", p.metricPurple)
                .putPair("metricAmber", p.metricAmber).putPair("metricRose", p.metricRose)
            p.areas?.let { a ->
                val areas = JSONObject()
                listOf("weight" to a.weight, "training" to a.training, "nutrition" to a.nutrition, "stress" to a.stress,
                       "energy" to a.energy, "insights" to a.insights, "cycle" to a.cycle, "health" to a.health)
                    .forEach { (k, v) -> v?.let { areas.put(k, JSONObject().putPair("accent", it.accent).putPair("ink", it.ink).putPair("on", it.on)) } }
                o.put("areas", areas)
            }
            p.status?.let { o.put("status", JSONObject().putPair("warning", it.warning).putPair("alert", it.alert).putPair("good", it.good)) }
            o.putPair("chartRange", p.chartRange)
            o.putPair("accentFill", p.accentFill)
            out.put("palette", o)
        }
        theme.controls?.let {
            out.put("controls", JSONObject().put("buttons", if (it.buttons == ThemeButtonFill.FILLED_PILL) "filledPill" else "tinted")
                .put("icons", it.icons.name.lowercase())
                .put("lines", it.lines.name.lowercase()).put("cards", it.cards.name.lowercase()))
        }
        theme.sectionLabel?.let {
            out.put("sectionLabel", JSONObject().put("uppercase", it.uppercase).put("tracking", n(it.tracking))
                .put("style", it.style).put("role", it.role).put("tone", it.tone))
        }
        theme.pageGlow?.let { g ->
            val tabs = JSONObject().putPair("today", g.tabs.today).putPair("training", g.tabs.training).putPair("sleep", g.tabs.sleep)
                .putPair("health", g.tabs.health).putPair("nutrition", g.tabs.nutrition)
            out.put("pageGlow", JSONObject().put("color", pair(g.color)).put("height", n(g.height)).put("opacity", n(g.opacity))
                .put("tabs", tabs))
        }
        theme.tabBar?.let { b ->
            out.put("tabBar", JSONObject().put("fillOpacity", b.fillOpacity?.let(::n) ?: JSONObject.NULL)
                .put("strokeOpacity", b.strokeOpacity?.let(::n) ?: JSONObject.NULL).put("contentFade", n(b.contentFade))
                .put("tint", if (b.tint == ThemeTabTint.AREAS) "areas" else "accent"))
        }
        if (theme.scriptFallbacks.isNotEmpty()) {
            out.put("scriptFallbacks", JSONObject().also { o -> theme.scriptFallbacks.forEach { (k, v) -> o.put(k, v) } })
        }
        theme.typography?.let { y ->
            out.put("typography", JSONObject().put("headerTitleScale", n(y.headerTitleScale))
                .put("unitScale", y.unitScale?.let(::n) ?: JSONObject.NULL).put("unitWeight", y.unitWeight ?: JSONObject.NULL)
                .put("unitTone", y.unitTone ?: JSONObject.NULL).put("figureWeightStep", y.figureWeightStep)
                .put("figureScale", n(y.figureScale)))
        }
        theme.widgetSet?.let { out.put("widgetSet", it) }
        theme.charts?.let { k ->
            out.put("charts", JSONObject().put("line", k.line.raw).put("lineWidth", n(k.lineWidth)).put("endPoint", k.endPoint)
                .put("gridWidth", n(k.gridWidth)).put("rangeOpacity", n(k.rangeOpacity)).put("pastOpacity", n(k.pastOpacity))
                .put("barRadius", k.barRadius?.let(::n) ?: JSONObject.NULL).put("estimated", k.estimated.raw))
        }
        theme.sleepStages?.let { k ->
            val stages = k.colors?.let {
                JSONObject().put("awake", pair(it.awake)).put("rem", pair(it.rem)).put("light", pair(it.light)).put("deep", pair(it.deep))
            }
            out.put("sleepStages", JSONObject().put("colors", stages ?: JSONObject.NULL).put("mark", k.mark.raw))
        }
        theme.rating?.let { k ->
            out.put("rating", JSONObject().put("veryLow", pair(k.veryLow)).put("low", pair(k.low)).put("middle", pair(k.middle))
                .put("high", pair(k.high)).put("veryHigh", pair(k.veryHigh)))
        }
        theme.header?.let { k ->
            out.put("header", JSONObject().put("surface", k.surface.raw).put("figureWidth", k.figureWidth.raw).put("scores", k.scores.raw)
                .put("figureWeight", k.figureWeight?.let(weightNames::getValue) ?: JSONObject.NULL))
        }
        theme.night?.let { out.put("night", JSONObject().put("top", it.top.raw)) }
        fun tone(c: ForgeColor?): Any = c?.let(::pair) ?: JSONObject.NULL
        theme.pulse?.let { out.put("pulse", JSONObject().put("calm", tone(it.calm)).put("hot", tone(it.hot)).put("peak", tone(it.peak))) }
        theme.burn?.let {
            out.put("burn", JSONObject().put("resting", tone(it.resting)).put("everyday", tone(it.everyday)).put("active", tone(it.active))
                .put("movement", tone(it.movement)).put("training", tone(it.training)))
        }
        theme.age?.let {
            out.put("age", JSONObject().put("young", tone(it.young)).put("youngDeep", tone(it.youngDeep)).put("old", tone(it.old)))
        }
        theme.intake?.let {
            out.put("intake", JSONObject().put("food", tone(it.food)).put("protein", tone(it.protein)).put("carbs", tone(it.carbs)).put("fat", tone(it.fat)))
        }
        theme.trail?.let { k ->
            out.put("trail", JSONObject().put("style", k.style.raw).put("width", n(k.width)).put("glow", n(k.glow))
                .put("asleep", tone(k.asleep)))
        }
        theme.background?.let { out.put("background", it) }
        return out
    }

    /** A float as the file writes it: whole numbers as integers, others in their shortest decimal spelling. */
    private fun n(v: Float): Number {
        val d = v.toString().toDouble()
        return if (d == Math.floor(d) && !d.isInfinite() && kotlin.math.abs(d) < 1e9) d.toLong() else d
    }
}
