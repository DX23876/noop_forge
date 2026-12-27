package com.noop.ui.forge

import androidx.compose.runtime.Composable
import com.noop.ui.AppViewModel

/**
 * What to eat in the next days (`CoreMealPlan`). Package W8.
 *
 * Empty until its package fills it: `PageReady` in the core keeps it out of the lists and the search until then.
 * Analysis migration required: no.
 */
@Suppress("UNUSED_PARAMETER")
@Composable
internal fun ForgeMealPlanPage(viewModel: AppViewModel, onBack: () -> Unit, onOpen: (MoreDest) -> Unit) {
    ForgePlainPage(MoreDest.MealPlan.pageTitle(), onBack) {
    }
}
