package com.noop.ingest

import android.content.Context
import com.noop.core.CoreFood
import com.noop.ui.NoopPrefs
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

/**
 * What follows a saved cart, after the page has it (iOS `ForgeFoodModel.finish`): the Health Connect records and, with
 * the coach on, its part. The model is asked up to twice per product, so no screen waits for it; it runs on when the
 * page that logged the cart is gone, and the food counters bring what it changed to whichever page is open.
 */
object FoodCartFollowUp {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    /** [fillGaps] is the wearer's choice to have missing vitamins and minerals estimated. */
    fun start(context: Context, logged: CoreFood.Logged, fillGaps: Boolean) {
        val app = context.applicationContext
        FoodHealthConnect.wrote(app, logged.entries)
        val cart = logged.cart ?: return
        if (logged.entries.isEmpty() || !NoopPrefs.coachEnabled(app)) return
        scope.launch {
            runCatching { CoreFood.completeCart(cart, fillGaps) }.getOrNull()
                ?.forEach { (new, old) -> FoodHealthConnect.replaced(app, old, new) }
        }
    }
}
