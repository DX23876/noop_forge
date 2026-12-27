package com.noop.ui.forge

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.noop.R
import com.noop.ui.AppViewModel

/**
 * "Your vitals", as iOS's `ForgeVitalBandsPage`: each vital on its own band against the wearer's usual. The bands stood
 * on the heart area page until the navigation round of 2026-12-17 removed the area pages; the iPhone got this page then,
 * Android did not. The vitals are the Health tab's own ([latestVitals]), so a dot in the band here is a tile in range
 * there. Analysis migration required: no.
 */
@Composable
internal fun ForgeVitalsPage(viewModel: AppViewModel, onBack: () -> Unit) {
    val days by viewModel.recentDays.collectAsStateWithLifecycle()
    val daysRead by viewModel.recentDaysRead.collectAsStateWithLifecycle()
    val vitals = com.noop.ui.rememberLatestVitals(viewModel)
    SettingsColumn {
        PageTitle(stringResource(R.string.forge_hh_your_vitals), onBack)
        // Loading is not empty (W2-7): "No readings yet" only once the days were read.
        if (daysRead) ForgeVitalBandsSection(vitals, rememberRecalculating()) else VitalsLoading()
    }
}

/** Three bands' shapes while the days are read, spoken once as loading. */
@Composable
private fun VitalsLoading() {
    val loading = com.noop.core.StudioText.t("Reading your vitals…")
    ForgeCard(Modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = loading }, contentPadding = 16.dp) {
        Column(verticalArrangement = Arrangement.spacedBy(28.dp)) {
            repeat(3) {
                Column(Modifier.padding(vertical = ForgeMetrics.space1), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    ForgeLoadingBar(110.dp, 12.dp)
                    ForgeLoadingBar(72.dp, 24.dp)
                    ForgeLoadingBar(240.dp, 8.dp)
                }
            }
        }
    }
}
