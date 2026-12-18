package com.noop.ui.forge

import com.noop.core.CoreRead

// The year letter on demand (wave 2, the long view), shared by Trends' "Your year" row and the inbox.

/** `YearReview.soFarMinimumDays`: the days a year needs before a letter about it is written. */
internal const val YEAR_SO_FAR_MINIMUM_DAYS = 14

/**
 * The year letter a wearer asked for (`longview.yearLetter`, the iPhone's `YearLetterDelivery.onDemand`): posted to
 * the inbox as read and its id returned, null while the year holds too few days. Blocking.
 */
internal fun openYearLetter(context: android.content.Context): String? {
    CoreRead.open(context)
    val dismissed = kotlinx.coroutines.runBlocking { dismissedTrainingWorkouts(context) }
    val letter = com.noop.core.CoreLongView.yearLetter(annual = false, dismissedWorkouts = dismissed) ?: return null
    val store = com.noop.ui.UpdateStore.from(context)
    val posted = store.postMessage(letter.kind, letter.numbers, letter.id) ?: return null
    store.markMessageRead(posted.id)
    return posted.id
}
