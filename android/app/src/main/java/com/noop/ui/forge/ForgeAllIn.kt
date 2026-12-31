package com.noop.ui.forge

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.foundation.layout.Row
import androidx.compose.ui.Alignment
import com.noop.R
import com.noop.core.CorePages
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/*
 * Fork (DX23876), navigation round 2026-12-17 (package F), as iOS's `ForgeNavigation.swift`: every function has one
 * home and one page. Each tab ends in an "All in <tab>" list naming everything it holds, one tap each, and every tab's
 * header carries the same controls (search, plus, coach, settings; the bell on Today only).
 * Analysis migration required: no.
 */

/** The page table both phones share ([CorePages]), read off the main thread; null until the core has answered. */
@Composable
internal fun rememberAppPages(): CorePages.Table? {
    val context = LocalContext.current
    // Read again when a page is entered, as the switches live in Settings.
    val switches = pageSwitches(context)
    val table by produceState(CorePages.cached(switches), switches) {
        if (value == null || CorePages.cached(switches) !== value) value = withContext(Dispatchers.Default) { CorePages.load(switches) }
    }
    return table
}

/** The tabs that end in a list, by the shared table's names (`AppPages.Tab`), with the list's title. */
internal enum class AllInTab(val titleRes: Int) {
    today(R.string.f_all_in_today), training(R.string.f_all_in_training), nutrition(R.string.f_all_in_nutrition),
    sleep(R.string.f_all_in_sleep), health(R.string.f_all_in_health),
}

/** What a tab does itself instead of opening a page: the actions among the shared rows (`AppPages.ID.isAction`). */
private val ACTION_ICONS: Map<String, ImageVector> = mapOf(
    "foodData" to Icons.Rounded.Settings, "addSleep" to Icons.Rounded.Add)

/**
 * The foot of a tab's start page, as iOS's `ForgeAllInFooter`: the tab's title, then its groups as quiet cards of rows.
 * Names, explaining lines, order and colours are the shared table's, so both phones show the same list; [onOpen] opens a
 * page the way this tab opens it, [actions] are the rows that are no page. It stands at the foot of the page, on the
 * canvas and not on the scene, so it takes the canvas ink: scene white was all but invisible under a light Today at night.
 */
@Composable
internal fun ForgeAllInFooter(tab: AllInTab, actions: Map<String, () -> Unit> = emptyMap(), without: Set<String> = emptySet(),
                              onOpen: (MoreDest) -> Unit) {
    val lists = rememberAppPages()?.lists?.get(tab.name) ?: return
    // [without] are the pages the tab opens higher up; a single group left needs no heading of its own (as iOS).
    val left = lists.map { group -> group to group.rows.filter { it.id !in without } }.filter { it.second.isNotEmpty() }
    if (left.isEmpty()) return
    val groups = left.map { (group, rows) -> CorePages.Group(group.title.takeIf { left.size > 1 }, rows) }
    Column(Modifier.fillMaxWidth().padding(top = ForgeMetrics.space3), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        Text(stringResource(tab.titleRes), style = Forge.type.headline.copy(fontWeight = FontWeight.Bold), color = Forge.colors.text,
             modifier = Modifier.semantics { heading() })
        ForgeAllInGroups(groups, actions, onOpen)
    }
}

/** The shared table's groups as plain cards of rows: a tab's foot, You, "History and comparison" and "Data" draw them. */
@Composable
internal fun ForgeAllInGroups(groups: List<CorePages.Group>, actions: Map<String, () -> Unit> = emptyMap(), onOpen: (MoreDest) -> Unit) {
    val colors = Forge.colors
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        groups.filter { it.rows.isNotEmpty() }.forEach { group ->
            group.title?.let {
                Text(it, style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = colors.textSecondary,
                     modifier = Modifier.padding(top = ForgeMetrics.space2, start = ForgeMetrics.space1))
            }
            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(ForgeMetrics.xlRadius)).background(forgeCardSurface(colors.surface))) {
                group.rows.forEach { row ->
                    val dest = MoreDest.entries.firstOrNull { it.page == row.id }
                    val open = actions[row.id] ?: dest?.let { d -> { onOpen(d) } }
                    val icon = ACTION_ICONS[row.id] ?: dest?.icon
                    if (open != null && icon != null) {
                        val hue = row.hue?.let(MenuHue::valueOf) ?: MenuTopic.valueOf(row.topic).hue
                        HealthLinkRow(icon, hue.symbol(), row.title, row.subtitle, onClick = open)
                    }
                }
            }
        }
    }
}
