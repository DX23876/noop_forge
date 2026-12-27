package com.noop.ui.forge

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import com.noop.core.CoreAfterWorkout
import com.noop.core.CoreWorkoutNews
import com.noop.core.CoreYear
import kotlinx.coroutines.delay

/**
 * A best time or a medal the workout just saved brought, as one line on its closing page (iOS `MedalLine`). Nothing at all without
 * news, while the app asks whether the stop was forgotten, while celebrations are off, and with the badges switched off. Package W7.
 *
 * Analysis migration required: no.
 */
@Composable
internal fun MedalLine(startTs: Long) {
    if (!pageReady("medals")) return
    val context = LocalContext.current
    val open = LocalForgeOpenDest.current
    var news by remember(startTs) { mutableStateOf<CoreWorkoutNews?>(null) }
    LaunchedEffect(startTs) {
        // The way of a run is worked through right after it is saved, and its best times stand on that: once more a little later.
        for (wait in listOf(0L, 4_000L)) {
            delay(wait)
            news = CoreAfterWorkout.news(context, startTs) ?: continue
            return@LaunchedEffect
        }
    }
    val shown = news ?: return
    val photo = remember { if (CoreYear.enteredSex(context) == "male") "msg_medal_hook_m" else "msg_medal_hook_f" }
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        PictureRow(photo, shown.title, shown.detail) { open?.invoke(MoreDest.Achievements) }
    }
}
