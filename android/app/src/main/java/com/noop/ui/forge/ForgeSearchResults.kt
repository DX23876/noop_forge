package com.noop.ui.forge

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import com.noop.core.CoreSearch
import com.noop.ui.exploreMetrics
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** What the one search found for [query], in the order iOS lists it: metrics, screens, settings. */
internal class SearchResults(val query: String, val metrics: List<Triple<String, String, String>>, val screens: List<MoreDest>,
                             val settings: List<SettingsSearchEntry>,
                             /** False while the core has not answered yet, so the page does not claim that nothing was found. */
                             val settled: Boolean) {
    val isEmpty: Boolean get() = metrics.isEmpty() && screens.isEmpty() && settings.isEmpty()
}

/**
 * The search's results for [query]. The core matches the rows, in the reader's language ([CoreSearch]); until it answers,
 * and in a build without it, a row is found by the typed letters alone.
 */
@Composable
internal fun rememberSearchResults(query: String, watchActive: Boolean): SearchResults {
    val context = LocalContext.current
    val metrics = remember { exploreMetrics() }
    val screens = remember(query) { MoreDest.entries.filter { it.shown(context) } }
    val table = rememberAppPages()
    val settings = remember(watchActive) { SETTINGS_SEARCH_ENTRIES.filter { !(watchActive && it.strapOnly) } }
    val rows = remember(query, watchActive, table) {
        metrics.map { listOf(it.second, it.third) } + screens.map { d ->
            val page = table?.search?.get(d.page)
            listOf(context.getString(d.titleRes)) + d.keywords + (page?.let { listOf(it.title) + it.keywords } ?: emptyList())
        } +
            settings.map { listOf(context.getString(it.titleRes)) + it.keywords }
    }
    fun results(hit: (Int) -> Boolean, settled: Boolean): SearchResults {
        val firstSetting = metrics.size + screens.size
        return SearchResults(
            query, metrics.filterIndexed { i, _ -> hit(i) }.take(8),
            // A page called what was typed stands before one that only knows the word, as on the iPhone.
            screens.filterIndexed { i, _ -> hit(metrics.size + i) }
                .sortedByDescending { (table?.search?.get(it.page)?.title ?: context.getString(it.titleRes)).contains(query, ignoreCase = true) },
            settings.filterIndexed { i, _ -> hit(firstSetting + i) }.take(6), settled)
    }
    val plain = remember(query, rows) {
        results({ i -> rows[i].any { it.contains(query, ignoreCase = true) } }, settled = false)
    }
    val answered by produceState<SearchResults?>(null, query, rows) {
        val hits = withContext(Dispatchers.Default) { CoreSearch.hits(query, rows) }
        value = if (hits == null) SearchResults(query, plain.metrics, plain.screens, plain.settings, settled = true)
                else results({ it in hits }, settled = true)
    }
    return answered?.takeIf { it.query == query } ?: plain
}
