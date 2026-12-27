package com.noop.ui.forge

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import com.noop.core.CoreYear
import com.noop.ui.NoopPageSurface

/**
 * The way from the year letter to the training of the same year, at the end of the letter (iOS `YearSportLetterLink`). Nothing while no
 * year has a page. The letter has no pages of its own to go on to, so the year opens over it.
 *
 * Analysis migration required: no.
 */
@Composable
internal fun YearSportLetterLink(year: Int?) {
    if (!pageReady("yearInSport")) return
    val context = LocalContext.current
    var door by remember { mutableStateOf<CoreYear.Door?>(null) }
    var open by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) { door = CoreYear.door(CoreYear.entry(context)) }
    door?.let { YearDoorPicture(it.photo, MoreDest.YearInSport.pageTitle(), null) { open = true } }
    if (open) NoopPageSurface(onDismissRequest = { open = false }) { YearInSportPages(year) { open = false } }
}
