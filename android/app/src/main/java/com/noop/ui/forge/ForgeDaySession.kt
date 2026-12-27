package com.noop.ui.forge

import androidx.compose.runtime.Composable
import com.noop.ui.AppViewModel

/**
 * The session of a day without a plan (`CoreDaySession`). Package W2.
 *
 * Empty until its package fills it: `PageReady` in the core keeps it out of the lists and the search until then.
 * Analysis migration required: no.
 */
@Suppress("UNUSED_PARAMETER")
@Composable
internal fun ForgeDaySessionPage(viewModel: AppViewModel, onBack: () -> Unit, onOpen: (MoreDest) -> Unit) {
    ForgePlainPage(MoreDest.DaySession.pageTitle(), onBack) {
    }
}
