package com.noop.ui.forge

import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.draw.shadow
import androidx.compose.material.icons.Icons
import com.noop.ui.Dumbbell
import androidx.compose.material.icons.rounded.GridView
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.Bedtime
import androidx.compose.material.icons.rounded.DirectionsRun
import androidx.compose.material.icons.rounded.WbSunny
import androidx.compose.material.icons.rounded.MoreHoriz
import androidx.compose.material.icons.rounded.ShowChart
import androidx.compose.material.icons.rounded.FavoriteBorder
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.material.icons.rounded.KingBed
import androidx.compose.material.icons.rounded.Restaurant
import androidx.compose.material.icons.rounded.Flag
import androidx.compose.material.icons.rounded.MonitorWeight
import androidx.compose.material.icons.automirrored.rounded.MenuBook
import com.noop.R

/**
 * The Forge app's top-level destinations, in the iOS tab bar's order, with
 * the backdrop each one draws on iOS.
 */
enum class ForgeTab(val labelRes: Int, val icon: ImageVector, val backdrop: ForgeBackdrop, private val newIcon: ImageVector = icon) {
    // Which of these the bar shows, and in which order, is [ForgeDesign.tabs]: the shipped set keeps Trends and More,
    // the new design (preview) has Health and the coach instead, as on iOS.
    Today(R.string.nav_today, Icons.Rounded.GridView, ForgeBackdrop.Scene, Icons.Rounded.WbSunny),
    Trends(R.string.nav_trends, Icons.Rounded.ShowChart, ForgeBackdrop.Sky),
    Training(R.string.forge_training, Icons.Rounded.Dumbbell, ForgeBackdrop.Canvas, Icons.Rounded.DirectionsRun),
    Sleep(R.string.nav_sleep, Icons.Rounded.KingBed, ForgeBackdrop.Night, Icons.Rounded.Bedtime),
    Health(R.string.nav_health, Icons.Rounded.FavoriteBorder, ForgeBackdrop.Canvas, Icons.Rounded.Favorite),
    /** The food log one tap away (owner, 2026-11-21), as iOS's Nutrition tab. */
    Nutrition(R.string.food_title, Icons.Rounded.Restaurant, ForgeBackdrop.Canvas),
    /** Pages that can take Nutrition's place in the bar ([FreeTab]), as Trends and the coach can. */
    Goals(R.string.forge_goals_more_title, Icons.Rounded.Flag, ForgeBackdrop.Sky),
    Journal(R.string.forge_more_journal, Icons.AutoMirrored.Rounded.MenuBook, ForgeBackdrop.Sky),
    Weight(R.string.wt_title, Icons.Rounded.MonitorWeight, ForgeBackdrop.Sky),
    More(R.string.nav_more, Icons.Rounded.MoreHoriz, ForgeBackdrop.Sky),
    /** The coach, a sheet over the open tab unless the wearer gave it Nutrition's place ([FreeTab]). */
    Coach(R.string.nav_coach, Icons.Rounded.AutoAwesome, ForgeBackdrop.Sky);

    /** The bar's glyph: the new design takes iOS's tab symbols (sun, runner, moon, heart). */
    val glyph: ImageVector get() = if (ForgeDesign.preview) newIcon else icon
}

/** How wide the window is, by the Compose window size class breakpoints (600 and 840 dp). */
enum class ForgeWidth { Compact, Medium, Expanded;
    companion object {
        fun of(width: Dp): ForgeWidth = when {
            width < 600.dp -> Compact
            width < 840.dp -> Medium
            else -> Expanded
        }
    }
}

/**
 * Fork (DX23876), Android plan E-3: the Forge app shell. A floating glass bar at the bottom on a compact window
 * (a phone), a navigation rail at the side from medium width on (an unfolded foldable, a tablet), each tab's
 * backdrop behind it and the content centred at [ForgeMetrics.maxContentWidth]. A screen gets the padding
 * that keeps its scrolling content clear of the bar and the system bars, and the window's width class.
 */
@Composable
fun ForgeShell(screen: @Composable (tab: ForgeTab, padding: PaddingValues, width: ForgeWidth) -> Unit) {
    var chosen by rememberSaveable { mutableStateOf(ForgeTab.Today) }
    // A tab the other design does not have (Health, Trends, More, Coach) reads as Today when the switch flips.
    val shown = ForgeDesign.shownTabs
    val tab = if (chosen in shown) chosen else ForgeTab.Today
    // A jump to More (the battery, the devices) opens the More page in the new design, which has no More tab;
    // any other tab the bar does not show leaves the selection as it is instead of falling back to Today.
    val openMore = LocalForgeOpenMore.current
    // The coach has no tab in the new design: every "ask the coach" that selected it opens the coach sheet.
    val openCoach = LocalForgeOpenCoach.current
    val openDest = LocalForgeOpenDest.current
    // A tap on another tab to that tab's first frame (`NoopTrace`, W2-7): begun by the bar or rail, ended here.
    androidx.compose.runtime.LaunchedEffect(tab) {
        com.noop.NoopTrace.nextFrame()
        com.noop.NoopTrace.tabShown(tab.name)
    }
    val choose: (ForgeTab) -> Unit = { t ->
        if (t != chosen) com.noop.NoopTrace.tabSwitchBegan(t.name)
        chosen = t
    }
    val select: (ForgeTab) -> Unit = { t ->
        when {
            t in shown -> {
                if (t == ForgeTab.Coach) FreeTab.coachAsked++
                chosen = t
            }
            t == ForgeTab.More -> openMore?.invoke()
            t == ForgeTab.Coach -> openCoach?.invoke(null)
            // A main page that has no tab now opens as the page it is.
            else -> FreeTab.pageOf(t)?.let { openDest?.invoke(it) }
        }
    }
    // The week's goals above the bar, while the wearer has them there (Settings, Goals).
    var week by remember { mutableStateOf<List<com.noop.core.CoreGoals.Period>>(emptyList()) }
    if (TabBarHabits.goalsWeek && ForgeDesign.preview) GoalsWeekReader { week = it }
    val weekShown = TabBarHabits.goalsWeek && ForgeDesign.preview && week.isNotEmpty()
    // Each tab stands on the theme's place in its own way; a page opened over it has none and lies on the dark one.
    val place = remember(tab) { ForgePlaceState(tab) }
    // The open tab travels with its pages, so a pushed page's glow takes its tab's colour (iOS `\.forgeTab`).
    androidx.compose.runtime.CompositionLocalProvider(LocalForgeTabSelect provides select, LocalForgeTab provides tab, LocalForgePlace provides place) {
    // The new design keeps the picture for Today only, as iOS: Sleep sits on the plain canvas like Training and Health.
    ForgeSceneBackdrop(if (ForgeDesign.preview && tab == ForgeTab.Sleep) ForgeBackdrop.Canvas else tab.backdrop, place = place) {
        BoxWithConstraints(Modifier.fillMaxSize()) {
            val width = ForgeWidth.of(maxWidth)
            val compact = width == ForgeWidth.Compact
            // One place for the content in both layouts: with a branch for each, turning a phone to the rail built the
            // tab anew and closed every form and guided session open in it.
            Row(Modifier.fillMaxSize()) {
                if (!compact) ForgeRail(tab, onSelect = choose)
                // Off unless the wearer asked for them (Settings, Tab bar): the bar that shrinks on the way down, and a
                // sideways swipe to the next tab. Today turns its days with that swipe, so it keeps it, as on iOS.
                var small by remember(tab, TabBarHabits.hides) { mutableStateOf(false) }
                val scrolled = remember(tab, TabBarHabits.hides) {
                    object : NestedScrollConnection {
                        override fun onPostScroll(consumed: Offset, available: Offset, source: NestedScrollSource): Offset {
                            if (TabBarHabits.hides && kotlin.math.abs(consumed.y) > 1f) small = consumed.y < 0f
                            return Offset.Zero
                        }
                    }
                }
                val swipeShift = remember { mutableFloatStateOf(0f) }
                Box(Modifier.weight(1f).fillMaxHeight().nestedScroll(scrolled)
                        .pageSwipe(shown.indexOf(tab), shown.size, TabBarHabits.swipes && tab != ForgeTab.Today, swipeShift) {
                            shown.getOrNull(it)?.let(choose)
                        }) {
                    // The row's own height, which grows with the text size, so the page's end stays clear of it.
                    var weekHeight by remember { mutableStateOf(0) }
                    val weekClearance = if (weekShown) with(androidx.compose.ui.platform.LocalDensity.current) { weekHeight.toDp() } + ForgeMetrics.space2 else 0.dp
                    Content(tab, width, PaddingValues(bottom = weekClearance + if (compact) ForgeMetrics.tabBarClearance + 16.dp
                                                                               else ForgeMetrics.space4), screen)
                    // A theme's fade above the bar (`tabBar.contentFade`, Lumen): the page eases into the canvas
                    // over the fade and the canvas fills the bar's strip; nothing under every other theme.
                    if (compact) ForgeTabBarFade(TAB_BAR_STRIP, Modifier.align(Alignment.BottomCenter),
                                                 fades = tab != ForgeTab.Coach)
                    val place = Modifier.align(Alignment.BottomCenter).navigationBarsPadding()
                        .padding(horizontal = ForgeMetrics.screenPadding, vertical = 8.dp)
                    if (compact && small) SmallTabBar(tab, place) { small = false }
                    else Column(place, verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2), horizontalAlignment = Alignment.CenterHorizontally) {
                        if (weekShown) GoalsWeekRow(week, tabBarFill(), Modifier.onSizeChanged { weekHeight = it.height }) { select(ForgeTab.Goals) }
                        if (compact) ForgeTabBar(tab, onSelect = choose)
                    }
                }
            }
        }
    }
    }
}

/** Switches the shell's tab from inside a screen, as iOS's `NavRouter` does (the morning card's "Fix it" opens Sleep). */
val LocalForgeTabSelect = androidx.compose.runtime.staticCompositionLocalOf<(ForgeTab) -> Unit> { {} }

@Composable
private fun Content(tab: ForgeTab, width: ForgeWidth, extra: PaddingValues,
                    screen: @Composable (ForgeTab, PaddingValues, ForgeWidth) -> Unit) {
    Box(Modifier.fillMaxSize().statusBarsPadding(), contentAlignment = Alignment.TopCenter) {
        Box(Modifier.widthIn(max = ForgeMetrics.maxContentWidth).fillMaxHeight()) {
            screen(tab, extra, width)
        }
    }
}

/** The bar's own height with its padding (58 + 2 × 6 inside, 2 × 8 around): the strip [ForgeTabBarFade] fills. */
private val TAB_BAR_STRIP = 86.dp

/** The floating bar; without [onSelect] it is the picture the choice of a tab stands under (`FreeTabChoice`). */
@Composable
internal fun ForgeTabBar(current: ForgeTab, onSelect: ((ForgeTab) -> Unit)?, modifier: Modifier = Modifier) {
    // Opaque with a hairline and a soft shadow: Android cannot blur the scrolling content behind the bar as iOS glass does,
    // and a see-through or outline-less bar fused with the white cards scrolling under it.
    // A real shadow, so the bar stays apart from the white cards that scroll under it (as iOS's glass bar does).
    val tabs = ForgeDesign.shownTabs
    // The theme's bar (iOS `ForgeTabBarAppearance`, `ThemeTabBar`): a fill of the canvas at `fillOpacity` and the
    // hairline at `strokeOpacity` when it sets them; the surface and 0.10 otherwise, the bar as it always was.
    val bar = ForgeMetrics.tabBar
    val colors = Forge.colors
    val fill = tabBarFill()
    val stroke = bar.strokeOpacity ?: 0.10f
    Row(modifier.widthIn(max = 480.dp).fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
    ForgeCard(Modifier.weight(1f)
                  .shadow(18.dp, RoundedCornerShape(32.dp),
                          ambientColor = Color.Black.copy(alpha = 0.16f),  // theme-ok: drop shadow
                          spotColor = Color.Black.copy(alpha = 0.26f))  // theme-ok: drop shadow
                  .border(BorderStroke(0.5.dp, colors.tabBarBorder.let { it.copy(alpha = it.alpha * stroke) }),
                          RoundedCornerShape(32.dp)), radius = 32.dp,
              fill = fill, contentPadding = 6.dp) {
        Row(Modifier.fillMaxWidth().height(58.dp), horizontalArrangement = Arrangement.SpaceEvenly,
            verticalAlignment = Alignment.CenterVertically) {
            tabs.forEach { t -> TabItem(t, t == current, Modifier.weight(1f), onSelect?.let { select -> { select(t) } }) }
        }
    }
    }
}

/** The bar's fill laid over the canvas, so it is opaque under every theme: a dark theme's surface is a thin veil of white,
 *  and the page's text stood between the labels (photo round 2026-12-27). */
@Composable
private fun tabBarFill(): Color {
    val canvas = Forge.colors.canvas.copy(alpha = 1f)
    return (ForgeMetrics.tabBar.fillOpacity?.let { canvas.copy(alpha = it) } ?: Forge.colors.surface).compositeOver(canvas)
}

/** The bar while a page scrolls down ([TabBarHabits.hides]): the open tab's symbol; a tap brings the whole bar back. */
@Composable
private fun SmallTabBar(current: ForgeTab, modifier: Modifier, onOpen: () -> Unit) {
    val colors = Forge.colors
    val bar = ForgeMetrics.tabBar
    val fill = tabBarFill()
    Row(modifier.widthIn(max = 480.dp).fillMaxWidth()) {
        Box(Modifier.size(56.dp)
                .shadow(18.dp, CircleShape,
                        ambientColor = Color.Black.copy(alpha = 0.16f),  // theme-ok: drop shadow
                        spotColor = Color.Black.copy(alpha = 0.26f))  // theme-ok: drop shadow
                .clip(CircleShape).background(fill)
                .border(BorderStroke(0.5.dp, colors.tabBarBorder.let { it.copy(alpha = it.alpha * (bar.strokeOpacity ?: 0.10f)) }), CircleShape)
                .clickable(role = Role.Tab, onClick = onOpen),
            contentAlignment = Alignment.Center) {
            Icon(current.glyph, contentDescription = stringResource(current.labelRes), tint = forgeTabTint(current),
                 modifier = Modifier.size(26.dp))
        }
    }
}

@Composable
private fun ForgeRail(current: ForgeTab, onSelect: (ForgeTab) -> Unit) {
    val colors = Forge.colors
    Column(
        Modifier.fillMaxHeight().windowInsetsPadding(WindowInsets.systemBars).padding(8.dp).width(88.dp)
            .background(colors.heroFill, RoundedCornerShape(ForgeMetrics.cardRadius))
            .border(BorderStroke(ForgeMetrics.hairline, colors.heroBorder), RoundedCornerShape(ForgeMetrics.cardRadius))
            .padding(vertical = 16.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        ForgeDesign.shownTabs
            .forEach { t -> TabItem(t, t == current, Modifier.fillMaxWidth()) { onSelect(t) } }
    }
}

/** The tab bar's colour for the open tab, as iOS's `ForgeColor.tabTint`: under a theme whose tab tint is `areas`
 *  (Colorful) each area its own, Training in its page's orange (calm-chrome round, 2026-12-14); others take the accent. */
@Composable
internal fun forgeTabTint(tab: ForgeTab): Color {
    val colors = Forge.colors
    if (ForgeColorProfile.current.theme.resolvedTabBar.tint != ThemeTabTint.AREAS) return colors.accent
    return when (tab.area) {
        ForgeTab.Today -> colors.tabToday
        ForgeTab.Training -> Forge.colors.trainingAccent
        ForgeTab.Sleep -> colors.tabSleep
        ForgeTab.Health -> colors.tabHealth
        ForgeTab.Nutrition -> colors.food
        else -> colors.tabOther
    }
}

/** A measure's trend line on a tile of [tab]: the page's one colour (owner, 2026-12-18), or [own] under a theme that
 *  colours its lines (iOS `ForgeColor.line`). */
@Composable
internal fun forgeLineTint(tab: ForgeTab, own: Color): Color =
    if (ForgeMetrics.controls.lines == ThemeLineColor.MEASURE) own else forgeTabTint(tab)

@Composable
private fun TabItem(tab: ForgeTab, selected: Boolean, modifier: Modifier, onClick: (() -> Unit)?) {
    val colors = Forge.colors
    // iOS's tab bar: the chosen tab sits in a quiet grey capsule around icon and label with both in the tint, the
    // others in the primary ink.
    val tint = if (selected) forgeTabTint(tab) else colors.text
    Column(
        modifier.padding(horizontal = 2.dp).clip(RoundedCornerShape(percent = 50))
            .background(if (selected) colors.text.copy(alpha = 0.07f) else Color.Transparent)
            .then(if (onClick != null) Modifier.clickable(role = Role.Tab, onClick = onClick) else Modifier).padding(vertical = 6.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Icon(tab.glyph, contentDescription = null, tint = tint, modifier = Modifier.size(26.dp))
        Spacer(Modifier.height(2.dp))
        TabLabel(stringResource(tab.labelRes), tint)
    }
}

/**
 * A tab's label kept clear of its capsule's rounded ends and shrunk a little when it is wider than the tab, as iOS's
 * tab bar does: at full size "Gesundheit" ran into both ends and lost its first and last letters (critique 2026-11-28).
 */
@Composable
private fun TabLabel(label: String, tint: Color) {
    // A tab bar's labels do not grow with the text size, as iOS's do not: five tabs have no room for it, and
    // "Gesundheit" read "Ges…".
    ForgeControlTextSize(1f) { TabLabelText(label, tint) }
}

/**
 * A control's text grows with the system text size only up to [max]: a row of fixed height and equal parts has no
 * room for more. iOS's tab bar and segmented controls do not grow with Dynamic Type either.
 */
@Composable
internal fun ForgeControlTextSize(max: Float = 1.15f, content: @Composable () -> Unit) {
    val density = androidx.compose.ui.platform.LocalDensity.current
    androidx.compose.runtime.CompositionLocalProvider(
        androidx.compose.ui.platform.LocalDensity provides
            androidx.compose.ui.unit.Density(density.density, density.fontScale.coerceAtMost(max)),
        content = content,
    )
}

@Composable
private fun TabLabelText(label: String, tint: Color) {
    Box(Modifier.fillMaxWidth().padding(horizontal = 6.dp), contentAlignment = Alignment.Center) {
        // A theme whose caption role is its own (Lumen's Instrument Sans) sets the label in that face and weight, as
        // iOS's bar labels; every other theme keeps the medium label.
        val themed = ForgeDesign.preview && ForgeColorProfile.current.theme.fonts.caption != ThemeCatalog.defaultFonts.caption
        ForgeFitText(label, if (themed) Forge.type.caption else Forge.type.caption.copy(fontWeight = FontWeight.Medium), tint)
    }
}

/**
 * One line of text that shrinks to [minScale] of its size before it is cut, as SwiftUI's
 * `.lineLimit(1).minimumScaleFactor(_:)`: the tab labels and the night's signal tiles use it on iOS.
 */
@Composable
internal fun ForgeFitText(text: String, style: androidx.compose.ui.text.TextStyle, color: Color,
                          modifier: Modifier = Modifier, minScale: Float = 0.8f) {
    val measurer = androidx.compose.ui.text.rememberTextMeasurer()
    androidx.compose.foundation.layout.BoxWithConstraints(modifier) {
        val room = constraints.maxWidth
        val needed = remember(text, style) { measurer.measure(text, style, maxLines = 1).size.width }
        // 3 % short of the exact ratio: text does not shrink in exact proportion (hinting, rounding), and at the exact
        // ratio "Gesundheit" came out a pixel too wide and was cut to "Gesundh…" (photo round 2026-12-24).
        val fitted = if (needed > room && needed > 0) style.copy(fontSize = style.fontSize * (room * 0.97f / needed).coerceAtLeast(minScale))
                     else style
        Text(text, style = fitted, color = color, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}
