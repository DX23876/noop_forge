package com.noop.ui.forge

import androidx.compose.runtime.Composable
import com.noop.ui.AppViewModel

/**
 * Forgecore: what is left for today (`CoreEnergyBattery`). Package W12.
 *
 * Empty until its package fills it: `PageReady` in the core keeps it out of the lists and the search until then.
 * Analysis migration required: no.
 */
@Suppress("UNUSED_PARAMETER")
@Composable
internal fun ForgeDayBatteryPage(viewModel: AppViewModel, onBack: () -> Unit, onOpen: (MoreDest) -> Unit) {
    ForgePlainPage(MoreDest.Forgecore.pageTitle(), onBack) {
    }
}
