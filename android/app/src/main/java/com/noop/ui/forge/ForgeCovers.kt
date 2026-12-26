package com.noop.ui.forge

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import com.noop.widget.WidgetPage

/**
 * Fork (DX23876): everything the shell lays over its tabs, and the one way to close it ([close]), as iOS's
 * `RootTabView.afterClosingCovers`. A notification, a widget, a help topic or the search used to close the pages it
 * happened to know, so what it opened could lie under a page of the plus or the strap's battery. A new page over the tabs
 * keeps its state in here; `ForgeCoversTest` checks that [close] leaves none open.
 */
internal class ForgeCovers {
    /** The More page, with the search. */
    var more by mutableStateOf(false)
    /** The You page, with Settings behind its gear. */
    var settings by mutableStateOf(false)
    var coach by mutableStateOf(false)
    /** The strap's battery page, from the battery in a tab's header, and the strap's settings behind it. */
    var battery by mutableStateOf(false)
    var strap by mutableStateOf(false)
    /** "cycle", "jetLag" or "reports": pages a notification opens which stand on no list of More. */
    var tappedPage by mutableStateOf<String?>(null)
    private var tappedStack by mutableStateOf("")
    /** One of More's pages, opened by a notification or by a page itself. */
    val tapped = MoreNavigator({ tappedStack }, { tappedStack = it })

    private var loggedStack by mutableStateOf("")
    /** What the plus opened (`ForgeLogHost`). */
    val logged = MoreNavigator({ loggedStack }, { loggedStack = it })
    var pickingWorkout by mutableStateOf(false)
    var addingWorkout by mutableStateOf(false)
    /** The running workout's screen. Closing it leaves the workout running. */
    var liveWorkout by mutableStateOf(false)

    private var widgetStack by mutableStateOf("")
    /** What a widget opened (`ForgeWidgetPageHost`). */
    val widget = MoreNavigator({ widgetStack }, { widgetStack = it })
    var widgetPage by mutableStateOf<WidgetPage?>(null)

    /** Yesterday's journal page and a letter from the coach (`ForgeMorningJournalHost`). */
    var journal by mutableStateOf(false)
    var letter by mutableStateOf<String?>(null)

    /** Closes all of it, so the page asked for next is the one the wearer sees. */
    fun close() {
        restore(ForgeCovers().state())
        ForgeLogRequest.pending = false
        ForgeLogRequest.status = false
        // It lies over its own page, which may stay.
        LargeChartHolder.closeShown()
    }

    internal fun state(): List<Any> = listOf(more, settings, coach, battery, strap, tappedPage.orEmpty(), tappedStack, loggedStack,
        pickingWorkout, addingWorkout, liveWorkout, widgetStack, widgetPage?.name.orEmpty(), journal, letter.orEmpty())

    internal fun restore(from: List<Any>) {
        more = from[0] as Boolean
        settings = from[1] as Boolean
        coach = from[2] as Boolean
        battery = from[3] as Boolean
        strap = from[4] as Boolean
        tappedPage = (from[5] as String).ifEmpty { null }
        tappedStack = from[6] as String
        loggedStack = from[7] as String
        pickingWorkout = from[8] as Boolean
        addingWorkout = from[9] as Boolean
        liveWorkout = from[10] as Boolean
        widgetStack = from[11] as String
        widgetPage = WidgetPage.entries.firstOrNull { it.name == from[12] }
        journal = from[13] as Boolean
        letter = (from[14] as String).ifEmpty { null }
    }

    companion object {
        val Saver = listSaver<ForgeCovers, Any>(save = { it.state() }, restore = { saved ->
            // Kept by a version with other pages: nothing is open then.
            ForgeCovers().apply { if (saved.size == state().size) restore(saved) }
        })
    }
}

/** Kept across a rotation and a killed process, as each of these states was by itself. */
@Composable
internal fun rememberForgeCovers(): ForgeCovers = rememberSaveable(saver = ForgeCovers.Saver) { ForgeCovers() }

/** Closes every page of this stack. */
internal fun MoreNavigator.clear() { while (stack.isNotEmpty()) pop() }
