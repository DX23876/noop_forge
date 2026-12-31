package com.noop.ui.forge

import android.content.Context
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Person
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import com.noop.ui.BottomBarStyleStore
import com.noop.ui.NoopPrefs

/**
 * The one tab of the wearer's choice, as iOS's `AppTabs`: Today, Training, Sleep and Health always stand in the bar,
 * Nutrition's place can go to another main page. The page that gave way stays a page: every way to it asks here whether
 * it is the tab or not, so a widget, a notification or the search never lands on a tab that is not shown.
 *
 * The few rules stand here a second time because the bar draws before the core is loaded; `Tools/test_free_tab.py` keeps
 * the two lists alike.
 * Analysis migration required: no.
 */
internal object FreeTab {
    /** Same key and words as iOS, so a backup carries the choice across. */
    const val KEY = "tabs.choice"

    /** The pages that hold their own as a tab, by the shared table's id, Nutrition first, which stays the default. */
    val offered: Map<String, ForgeTab> = linkedMapOf(
        "food" to ForgeTab.Nutrition, "trends" to ForgeTab.Trends, "coach" to ForgeTab.Coach, "goals" to ForgeTab.Goals,
        "journal" to ForgeTab.Journal, "weight" to ForgeTab.Weight)

    /** The same page without its tab. The coach has none: it opens as a sheet over the open tab. */
    private val pages: Map<ForgeTab, MoreDest> = mapOf(
        ForgeTab.Nutrition to MoreDest.Food, ForgeTab.Trends to MoreDest.Trends, ForgeTab.Goals to MoreDest.Goals,
        ForgeTab.Journal to MoreDest.Journal, ForgeTab.Weight to MoreDest.Weight)

    /** The tab in the free place for the [stored] word. An unknown word and the coach while it is off leave Nutrition. */
    fun chosen(stored: String?, coachOn: Boolean): ForgeTab =
        offered[stored]?.takeIf { it != ForgeTab.Coach || coachOn } ?: ForgeTab.Nutrition

    /** What can be chosen now: the coach only while it is on. */
    fun choices(coachOn: Boolean): List<ForgeTab> = offered.values.filter { it != ForgeTab.Coach || coachOn }

    /** The page a way to [tab] opens while the bar does not show it; null for a tab that is none of the choices. */
    fun pageOf(tab: ForgeTab): MoreDest? = pages[tab]

    private var raw by mutableStateOf<String?>(null)

    /** Counts the times the coach was asked for while its tab was open, so a question handed over is taken there too. */
    var coachAsked by mutableIntStateOf(0)

    /** The tab in the free place now; observed, so the bar follows a choice at once. */
    val current: ForgeTab get() = chosen(raw, BottomBarStyleStore.coachEnabled)

    /** Whether [tab] stands in the bar's free place. */
    fun shows(tab: ForgeTab): Boolean = ForgeDesign.preview && current == tab

    fun load(context: Context) { raw = NoopPrefs.of(context).getString(KEY, null) }

    fun set(context: Context, tab: ForgeTab) {
        val word = offered.entries.first { it.value == tab }.key
        NoopPrefs.of(context).edit().putString(KEY, word).apply()
        raw = word
    }

    fun clear(context: Context) {
        NoopPrefs.of(context).edit().remove(KEY).apply()
        raw = null
    }
}

/** The bar's two habits, both off until the wearer turns them on (iOS `noop.bottomBarAutoHide`, `noop.tabSwipe`). */
internal object TabBarHabits {
    private const val HIDE_KEY = "noop.bottomBarAutoHide"
    private const val SWIPE_KEY = "noop.tabSwipe"
    /** iOS `GoalsWeekAccessory.enabledKey`. */
    private const val GOALS_WEEK_KEY = "goals.weekAccessory"

    /** The bar shrinks to the open tab's symbol while a page scrolls down. */
    var hides by mutableStateOf(false)
        private set

    /** A sideways swipe that nothing on the page takes opens the next tab. */
    var swipes by mutableStateOf(false)
        private set

    /** The week's goals stand in a row above the bar ([GoalsWeekRow]). */
    var goalsWeek by mutableStateOf(false)
        private set

    fun load(context: Context) {
        val prefs = NoopPrefs.of(context)
        goalsWeek = prefs.getBoolean(GOALS_WEEK_KEY, false)
        hides = prefs.getBoolean(HIDE_KEY, false)
        swipes = prefs.getBoolean(SWIPE_KEY, false)
    }

    fun setHides(context: Context, on: Boolean) {
        NoopPrefs.of(context).edit().putBoolean(HIDE_KEY, on).apply()
        hides = on
    }

    fun setGoalsWeek(context: Context, on: Boolean) {
        NoopPrefs.of(context).edit().putBoolean(GOALS_WEEK_KEY, on).apply()
        goalsWeek = on
    }

    fun setSwipes(context: Context, on: Boolean) {
        NoopPrefs.of(context).edit().putBoolean(SWIPE_KEY, on).apply()
        swipes = on
    }
}

/** The area whose colour and glow a page takes as a tab (iOS `AppPages.ID.forgeTab`). */
internal val ForgeTab.area: ForgeTab get() = when {
    !ForgeDesign.preview -> this
    this == ForgeTab.Trends || this == ForgeTab.Weight -> ForgeTab.Health
    this == ForgeTab.Coach || this == ForgeTab.Goals || this == ForgeTab.Journal -> ForgeTab.Today
    else -> this
}

/** The way back of the page that is the free tab's root: its title then shows the tabs' buttons and no arrow ([PageTitle]). */
internal val LocalForgeTabRootBack = staticCompositionLocalOf<(() -> Unit)?> { null }

/** The page in the free place, other than Nutrition, as it stands everywhere else in the app. System back leads to Today. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun ForgeFreeTabPage(tab: ForgeTab, padding: PaddingValues, width: ForgeWidth, viewModel: AppViewModel) {
    val select by rememberUpdatedState(LocalForgeTabSelect.current)
    val openSettings = LocalForgeOpenSettings.current ?: LocalForgeOpenMore.current
    val root = remember { { select(ForgeTab.Today) } }
    val more = rememberMoreNavigator()
    BackHandler(onBack = root)
    CompositionLocalProvider(LocalForgeTabRootBack provides root) {
        when (tab) {
            ForgeTab.Trends -> ForgeTrendsScreen(padding, width, viewModel, onBack = root)
            // Its composer and lists end above the bar, whose inset [padding] already holds.
            ForgeTab.Coach -> Box(Modifier.padding(padding).consumeWindowInsets(WindowInsets.navigationBars)) {
                key(FreeTab.coachAsked) { ForgeCoachTabRoot(viewModel, onBack = root) }
            }
            else -> FreeTab.pageOf(tab)?.let { dest ->
                Box(Modifier.padding(padding).consumeWindowInsets(WindowInsets.navigationBars)) {
                    MoreDestination(dest, viewModel, onBack = root, onOpen = { more.push(MoreRoute.Dest(it)) })
                }
            }
        }
    }
    MoreOverlay(more, viewModel, onOpenSettings = { openSettings?.invoke() })
}

/** Search, plus and person, as every other tab's header carries them (iOS `ForgeFreeTabBar`). */
@Composable
internal fun ForgeFreeTabButtons() {
    val openYou = LocalForgeOpenSettings.current ?: LocalForgeOpenMore.current
    Row(verticalAlignment = Alignment.CenterVertically) {
        rememberOpenSearch()?.let { ForgeHeaderButton(Icons.Rounded.Search, stringResource(R.string.forge_more_search), onClick = it) }
        ForgeHeaderButton(Icons.Rounded.Add, stringResource(R.string.forge_log_add_entry), prominent = true) {
            com.noop.NoopTrace.plusSheetBegan()
            ForgeLogRequest.pending = true
        }
        ForgeHeaderButton(Icons.Rounded.Person, stringResource(R.string.forge_you_title),
                          Modifier.offset(x = (HEADER_TARGET - HEADER_CIRCLE) / 2),
                          hint = StudioText.t("Your strap, your data, goals and settings")) { openYou?.invoke() }
    }
}

/**
 * Settings › Today & Trends › Tab bar (iOS `FreeTabChoice`): which page stands between Training and Sleep, under the bar as
 * it then looks. Nutrition stays on the You page while another page has its place.
 */
@Composable
internal fun FreeTabChoice() {
    val context = LocalContext.current
    val chosen = FreeTab.current
    SettingsCard(title = StudioText.t("Tab bar"),
                 blurb = StudioText.t("The page between Training and Sleep is yours to choose. While another page stands there, you find Nutrition behind the person at the top right.")) {
        Column(Modifier.padding(vertical = ForgeMetrics.space1), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            ForgeTabBar(chosen, onSelect = null, Modifier.clearAndSetSemantics {})
            Text(StudioText.t("Between Training and Sleep"), style = Forge.type.body, color = Forge.colors.text)
            PictureTiles(FreeTab.choices(BottomBarStyleStore.coachEnabled), selected = { it == chosen }, tint = Forge.colors.accent,
                         label = { stringResource(it.labelRes) }, onSelect = { FreeTab.set(context, it) }, height = 34.dp,
                         columns = if (LocalDensity.current.fontScale > 1.5f) 2 else 3) { tab ->
                Icon(tab.glyph, contentDescription = null, modifier = Modifier.size(26.dp),
                     tint = if (tab == chosen) forgeTabTint(tab) else Forge.colors.textSecondary)
            }
            ToggleRow(StudioText.t("Hide tab bar"), StudioText.t("It shrinks while you scroll down."), TabBarHabits.hides) {
                TabBarHabits.setHides(context, it)
            }
            ToggleRow(StudioText.t("Swipe between tabs"), StudioText.t("A sideways swipe opens the next tab."), TabBarHabits.swipes) {
                TabBarHabits.setSwipes(context, it)
            }
        }
    }
}
