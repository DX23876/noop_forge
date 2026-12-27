package com.noop.ui.forge

import androidx.compose.runtime.Composable
import com.noop.ui.AppViewModel

/**
 * Reading a lab report, value by value (`CoreInput.lab`). Package W9.
 *
 * Empty until its package fills it: `PageReady` in the core keeps it out of the lists and the search until then.
 * Analysis migration required: no.
 */
@Suppress("UNUSED_PARAMETER")
@Composable
internal fun ForgeLabReportPage(viewModel: AppViewModel, onBack: () -> Unit, onOpen: (MoreDest) -> Unit) {
    ForgePlainPage(MoreDest.LabReport.pageTitle(), onBack) {
    }
}
