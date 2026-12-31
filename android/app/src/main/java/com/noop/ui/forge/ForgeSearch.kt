package com.noop.ui.forge

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.Cancel
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.ShowChart
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import com.noop.ui.rememberWatchActive

/** Opens the search page over the tabs; null in the shipped design, whose More tab holds the search. */
internal val LocalForgeOpenSearch = androidx.compose.runtime.compositionLocalOf<(() -> Unit)?> { null }

/** The magnifier's action in the new design. Null in the shipped design. */
@Composable
internal fun rememberOpenSearch(): (() -> Unit)? = LocalForgeOpenSearch.current

/**
 * The redesign's one search as a page of its own (iOS `ForgeSearchView`): metrics, screens, settings and the guide's
 * answers in one list, with the last searches kept on this phone.
 *
 * A layer of its own over the tabs, not a [ForgeOverlayPage]: the overlay host holds one page, and what a result opens
 * is an overlay page itself, so Back from it leads to the results.
 */
@Composable
internal fun ForgeSearchOverlay(viewModel: AppViewModel, onDismiss: () -> Unit) {
    val more = rememberMoreNavigator()
    var settings by rememberSaveable { mutableStateOf(false) }
    var settingsPage by rememberSaveable { mutableStateOf<ForgeSettingsPage?>(null) }
    var settingsSub by rememberSaveable { mutableStateOf<ForgeSettingsSub?>(null) }
    // Takes every touch, so nothing reaches the tab underneath.
    Box(Modifier.fillMaxSize().pointerInput(Unit) {
        awaitPointerEventScope { while (true) awaitPointerEvent().changes.forEach { it.consume() } }
    }) {
        ForgeSceneBackdrop(ForgeBackdrop.Sky) {
            BackHandler(onBack = onDismiss)
            SearchPage(onBack = onDismiss, onOpenSettingsPage = { page, sub -> settingsPage = page; settingsSub = sub }) { dest ->
                if (dest == MoreDest.Settings) settings = true else more.push(MoreRoute.Dest(dest))
            }
        }
    }
    MoreOverlay(more, viewModel, onOpenSettings = { settings = true })
    if (settings) ForgeOverlayPage(onDismiss = { settings = false }) { ForgeSettings(viewModel, onClose = { settings = false }) }
    settingsPage?.let { page ->
        ForgeOverlayPage(onDismiss = { settingsPage = null }) {
            ForgeSettings(viewModel, onClose = { settingsPage = null }, initialPage = page, initialSub = settingsSub)
        }
    }
}

@Composable
private fun SearchPage(onBack: () -> Unit, onOpenSettingsPage: (ForgeSettingsPage, ForgeSettingsSub?) -> Unit, onOpen: (MoreDest) -> Unit) {
    var query by rememberSaveable { mutableStateOf("") }
    val focus = LocalFocusManager.current
    val keyboard = LocalSoftwareKeyboardController.current
    // Opening a page from the search closes the keyboard first; otherwise it stayed up over the page it opened.
    fun dismissKeyboard() { keyboard?.hide(); focus.clearFocus() }
    val field = remember { FocusRequester() }
    // The cursor stands in the field when the page opens, once: not again after a turn of the phone.
    var focused by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(Unit) { if (!focused) { focused = true; runCatching { field.requestFocus() } } }
    val context = LocalContext.current
    SettingsColumn {
        PageTitle(StudioText.t("Search"), onBack)
        SearchField(query, Modifier.focusRequester(field), onSearch = { SearchRecents.remember(context, query); dismissKeyboard() }) { query = it }
        if (query.isNotBlank()) {
            SearchResultsList(query.trim(), ::dismissKeyboard, { dismissKeyboard(); onOpen(it) }, onOpenSettingsPage)
        } else if (!SearchRecentChips { query = it }) {
            SearchInvitation()
        }
    }
}

/** What can be searched for, while nothing was searched yet (iOS `recentSection`'s other half). */
@Composable
private fun SearchInvitation() {
    Column(Modifier.fillMaxWidth().padding(top = ForgeMetrics.space6), horizontalAlignment = Alignment.CenterHorizontally,
           verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        ForgeCoachPicture(Icons.Rounded.Search, Icons.Rounded.AutoAwesome, Forge.colors.accent, Modifier.size(CoachPictureSize.large))
        Text(StudioText.t("Search for a value like resting heart rate, a page like Workouts or a setting like the alarm."),
             style = Forge.type.subhead, color = Forge.sceneInk.secondary, textAlign = TextAlign.Center)
    }
}

/** The last searches as chips, one tap searches again. Returns whether there are any. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun SearchRecentChips(onPick: (String) -> Unit): Boolean {
    val context = LocalContext.current
    var recents by remember { mutableStateOf(SearchRecents.load(context)) }
    if (recents.isEmpty()) return false
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        SectionHeader(stringResource(R.string.forge_search_recent), Modifier.weight(1f))
        TextButton(onClick = { SearchRecents.clear(context); recents = emptyList() }) {
            Text(stringResource(R.string.forge_search_clear), style = Forge.type.subhead, color = Forge.colors.accent)
        }
    }
    FlowRow(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        recents.forEach { r ->
            Text(r, style = Forge.type.subhead, color = Forge.colors.text,
                 modifier = Modifier.clip(CircleShape).background(Forge.colors.surfaceTop)
                     .clickable(role = Role.Button) { onPick(r) }.padding(horizontal = 14.dp, vertical = ForgeMetrics.space2))
        }
    }
    return true
}

/**
 * What [q] found: metrics first, then screens, settings and the guide's answers, as iOS's one search lists them. The core
 * matches them in the reader's language ([rememberSearchResults]).
 */
@Composable
internal fun SearchResultsList(q: String, dismissKeyboard: () -> Unit, open: (MoreDest) -> Unit,
                               onOpenSettingsPage: (ForgeSettingsPage, ForgeSettingsSub?) -> Unit) {
    val context = LocalContext.current
    // The one watch-active question, so the Settings results leave out what the hub leaves out.
    val found = rememberSearchResults(q, rememberWatchActive())
    if (found.isEmpty) {
        if (!found.settled) return
        Text(StudioText.t("Nothing found for “%@”. Try a shorter word or another one.", q), style = Forge.type.subhead,
             color = Forge.sceneInk.secondary, modifier = Modifier.padding(ForgeMetrics.space2))
        // Three places most people look for, and the guide, so a search never ends in nothing.
        SearchScreenRows(listOf(MoreDest.Weight, MoreDest.Alarms, MoreDest.Data, MoreDest.Help), open)
        return
    }
    if (found.metrics.isNotEmpty()) {
        SectionHeader(stringResource(R.string.forge_search_metrics))
        ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius, contentPadding = 0.dp) {
            found.metrics.forEachIndexed { i, (key, title, category) ->
                HubRow(Icons.Rounded.ShowChart, Forge.colors.charge, title, category) {
                    SearchRecents.remember(context, q)
                    com.noop.ui.ExploreLaunch.pendingKey = key
                    open(MoreDest.Explore)
                }
                if (i < found.metrics.lastIndex) HubDivider(MenuRowLabelInset)
            }
        }
    }
    val screens: @Composable () -> Unit = {
        if (found.screens.isNotEmpty()) {
            SectionHeader(stringResource(R.string.forge_search_screens))
            SearchScreenRows(found.screens) { SearchRecents.remember(context, q); open(it) }
        }
    }
    if (!found.settingsFirst) screens()
    if (found.settings.isNotEmpty()) {
        // Up to six settings, each by its own name with the page it stands on under it, since a tap opens that page.
        SectionHeader(stringResource(R.string.nav_settings))
        ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius, contentPadding = 0.dp) {
            found.settings.forEachIndexed { i, e ->
                HubRow(e.page.icon, e.page.tint(), e.title(context), stringResource(e.page.titleRes)) {
                    dismissKeyboard()
                    SearchRecents.remember(context, q)
                    onOpenSettingsPage(e.page, e.sub)
                }
                if (i < found.settings.lastIndex) HubDivider(MenuRowLabelInset)
            }
        }
    }
    if (found.settingsFirst) screens()
    if (found.help.isNotEmpty()) {
        SectionHeader(StudioText.t("Help"))
        ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius, contentPadding = 0.dp) {
            found.help.forEachIndexed { i, topic ->
                HelpRow(topic, helpHue(topic.symbol).symbol(), found.showMe) {
                    dismissKeyboard()
                    SearchRecents.remember(context, q)
                    ForgeHelpRequest.target = topic.target
                }
                if (i < found.help.lastIndex) HubDivider(MenuRowLabelInset)
            }
        }
    }
}

/** Pages with the place they stand at under their name (iOS `screenRows`). */
@Composable
private fun SearchScreenRows(dests: List<MoreDest>, onOpen: (MoreDest) -> Unit) {
    val table = rememberAppPages()
    ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius, contentPadding = 0.dp) {
        dests.forEachIndexed { i, d ->
            HubRow(d.icon, destTint(d), d.pageTitle(), d.page?.let { table?.search?.get(it)?.place }.orEmpty()) { onOpen(d) }
            if (i < dests.lastIndex) HubDivider(MenuRowLabelInset)
        }
    }
}

@Composable
internal fun SearchField(query: String, modifier: Modifier = Modifier, onSearch: () -> Unit = {},
                         placeholder: String = StudioText.t("Values, pages, settings"), onChange: (String) -> Unit) {
    val colors = Forge.colors
    OutlinedTextField(
        value = query, onValueChange = onChange, singleLine = true,
        placeholder = { Text(placeholder) },
        leadingIcon = { Icon(Icons.Rounded.Search, contentDescription = null) },
        trailingIcon = if (query.isEmpty()) null else ({
            val clear = StudioText.t("Clear search")
            IconButton(onClick = { onChange("") }) { Icon(Icons.Rounded.Cancel, contentDescription = clear, tint = colors.textTertiary) }
        }),
        keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(imeAction = androidx.compose.ui.text.input.ImeAction.Search),
        keyboardActions = androidx.compose.foundation.text.KeyboardActions(onSearch = { onSearch() }),
        shape = RoundedCornerShape(ForgeMetrics.groupedRadius),
        colors = OutlinedTextFieldDefaults.colors(
            focusedContainerColor = colors.surface, unfocusedContainerColor = colors.surface,
            focusedBorderColor = Color.Transparent, unfocusedBorderColor = Color.Transparent,
            focusedTextColor = colors.text, unfocusedTextColor = colors.text,
        ),
        modifier = modifier.fillMaxWidth(),
    )
}

/** The last eight searches, newest first, kept on this phone as iOS keeps `forge.search.recent`. */
internal object SearchRecents {
    private const val KEY = "forge.search.recent"
    private fun prefs(context: android.content.Context) =
        context.getSharedPreferences(com.noop.ui.NoopPrefs.NAME, android.content.Context.MODE_PRIVATE)
    fun load(context: android.content.Context): List<String> =
        prefs(context).getString(KEY, "").orEmpty().split("|").filter { it.isNotBlank() }
    fun remember(context: android.content.Context, term: String) {
        val t = term.trim().takeIf { it.isNotEmpty() } ?: return
        val list = (listOf(t) + load(context).filterNot { it.equals(t, ignoreCase = true) }).take(8)
        prefs(context).edit().putString(KEY, list.joinToString("|")).apply()
    }
    fun clear(context: android.content.Context) { prefs(context).edit().remove(KEY).apply() }
}
