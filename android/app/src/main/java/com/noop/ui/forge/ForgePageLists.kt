package com.noop.ui.forge

import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.CoreBackupChecks
import com.noop.core.StudioText
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/*
 * Fork (DX23876), usability round 2026-12-26, as iOS's `ForgePageLists.swift`: the two pages that are a list of pages.
 * Their rows, names and order are the shared table's (`AppPages.list(.history)`, `AppPages.list(.data)`).
 */

/** Trends, the weekly report and every measure side by side. Before, these were six rows in Health's list. */
@Composable
internal fun ForgeHistoryPage(title: String, onBack: () -> Unit, onOpen: (MoreDest) -> Unit) {
    SettingsColumn {
        PageTitle(title, onBack)
        rememberAppPages()?.lists?.get("history")?.let { ForgeAllInGroups(it, onOpen = onOpen) }
    }
}

/**
 * One page for everything about the stored data. What stood in four places (Settings › Data & Backup, Settings › Devices
 * and data sources, You › Your data and the pages under them) opens from here; the old ways lead here.
 */
@Composable
internal fun ForgeDataPage(title: String, onBack: () -> Unit, onOpen: (MoreDest) -> Unit) {
    SettingsColumn {
        PageTitle(title, onBack)
        ForgeDataRows(onOpen)
    }
}

/** Opens one of the pages over the tabs, from a page that lies over them itself. Null outside the shell. Provided by `ForgeRoot`. */
internal val LocalForgeOpenDest = androidx.compose.runtime.staticCompositionLocalOf<((MoreDest) -> Unit)?> { null }

/** The live readings at the head of the heart rate page (iOS `ForgeLiveNowRow`): the day and this moment in one place. */
@Composable
internal fun ForgeLiveNowRow(viewModel: com.noop.ui.AppViewModel) {
    val open = LocalForgeOpenDest.current ?: return
    val bpm by viewModel.bpm.collectAsState()
    ForgeCard(contentPadding = 0.dp) {
        HealthLinkRow(MoreDest.Live.icon, MoreDest.Live.menuHue.symbol(), MoreDest.Live.pageTitle(),
                      bpm?.let { "$it " + stringResource(R.string.forge_unit_bpm) }) { open(MoreDest.Live) }
    }
}

/** The Data page's content: backups that keep failing are said first, then the rows and what the phone allows. */
@Composable
internal fun ForgeDataRows(onOpen: (MoreDest) -> Unit) {
    val failing by produceState(false) { value = withContext(Dispatchers.IO) { runCatching { CoreBackupChecks.failing() }.getOrDefault(false) } }
    if (failing) ForgeCard(contentPadding = ForgeMetrics.space3) {
        MarkedNote(StudioText.t("The last backups failed") + ". " + StudioText.t("Open Backup to see why."), warning = true)
    }
    rememberAppPages()?.lists?.get("data")?.let { ForgeAllInGroups(it, onOpen = onOpen) }
    ForgePermissionsGroup(onHealthConnect = { onOpen(MoreDest.HealthConnect) })
}
