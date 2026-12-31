package com.noop.ui.forge

import androidx.compose.foundation.ScrollState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import com.noop.core.CoreTraining
import kotlinx.coroutines.delay

/**
 * The running workout goes on by itself, as on the iPhone (`NativeWorkoutLoggerView`). In the list the next exercise
 * comes to the top once one is done; the members of a superset stay put, since they alternate with every set. One
 * exercise at a time, the next one opens once the rest is over, or after a moment without one ([moveOn]).
 */
@Composable
internal fun LoggerMovesOn(draft: CoreTraining.Draft, layout: String, nextSet: String?, page: ScrollState,
                           tops: Map<String, Int>, rest: RunningRest?, timedSet: Boolean, asksEffort: Boolean,
                           moveOn: () -> Unit) {
    val next = nextSet?.let { id -> draft.exercises.firstOrNull { e -> e.sets.any { it.id == id } } }
    var last by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(next?.id, layout) {
        val from = last?.let { id -> draft.exercises.firstOrNull { it.id == id } }
        // The figures are read after the draft: nothing is known for a moment, which is no change of exercise.
        if (next == null) return@LaunchedEffect
        last = next.id
        if (layout != "list" || from == null || from.id == next.id) return@LaunchedEffect
        if (next.supersetId != null && next.supersetId == from.supersetId) return@LaunchedEffect
        tops[next.id]?.let { page.animateScrollTo(it) }
    }
    val done = draft.exercises.sumOf { e -> e.sets.count { it.done } }
    LaunchedEffect(layout, done, draft.activeIndex, draft.paused, timedSet, rest) {
        if (layout != "focus" || done == 0 || draft.paused || timedSet || rest?.pausedLeftMs != null) return@LaunchedEffect
        delay(rest?.let { (it.endsAtMs - System.currentTimeMillis()).coerceAtLeast(0) } ?: if (asksEffort) 4_000L else 800L)
        moveOn()
    }
    LaunchedEffect(draft.activeIndex) { if (layout == "focus" && last != null) page.animateScrollTo(0) }
}
