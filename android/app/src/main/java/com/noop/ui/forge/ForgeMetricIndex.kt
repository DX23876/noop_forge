package com.noop.ui.forge

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.CompareArrows
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.KeyboardArrowRight
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.CoreMetricExplorer
import com.noop.core.CoreRead
import com.noop.core.CoreShadow
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import com.noop.ui.LazyScreenScaffold
import com.noop.ui.NoopPrefs
import com.noop.ui.legibleText
import com.noop.ui.prettyExploreDate
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext

/** Where the page keeps its two remembered choices, under the iPhone's own keys. */
private const val WITH_DATA_KEY = "explore.availabilityFilter"
private const val COLLAPSED_KEY = "explore.collapsedCategories"

/** The catalogue key's page: the vital page that knows the measure, or null where the generic one shows it. */
private fun CoreMetricExplorer.Row.vitalKey(): String? =
    if (source == "xiaomi-band" || source == "noop-weight") null else vitalPageKey(key)

/**
 * "All metrics" (iOS `MetricExplorerView`): Deep Timeline, the search with its filters, then the catalogue by category
 * with each measure's latest reading. A row opens the measure's own page.
 */
@Composable
internal fun ForgeMetricIndex(viewModel: AppViewModel, onCompare: (() -> Unit)?,
                              onAskCoach: ((title: String, summary: String) -> Unit)?) {
    val context = LocalContext.current
    val prefs = remember { NoopPrefs.of(context) }
    var deepTimeline by remember { mutableStateOf(false) }
    if (deepTimeline) {
        com.noop.ui.FullDayChartScreen(vm = viewModel, onBack = { deepTimeline = false })
        return
    }
    var query by rememberSaveable { mutableStateOf("") }
    var source by rememberSaveable { mutableStateOf("all") }
    var withData by remember { mutableStateOf(prefs.getString(WITH_DATA_KEY, null) == "withData") }
    var collapsed by remember {
        mutableStateOf(prefs.getString(COLLAPSED_KEY, "").orEmpty().split(",").filter { it.isNotBlank() }.toSet())
    }
    var opened by remember { mutableStateOf<CoreMetricExplorer.Row?>(null) }
    val revision by CoreShadow.dataRevision.collectAsState()
    var page by remember { mutableStateOf<CoreMetricExplorer.Page?>(null) }
    LaunchedEffect(query, source, withData, revision) {
        // Typing asks once it pauses; the list on screen stays until the next one is there.
        if (page != null) delay(150)
        page = withContext(Dispatchers.IO) {
            CoreRead.open(context)
            CoreMetricExplorer.page(context, query, source, withData)
        } ?: page
    }
    val searching = query.isNotBlank()

    LazyScreenScaffold(title = stringResource(R.string.nav_explore)) {
        item(key = "timeline") { com.noop.ui.DeepTimelineEntry(onClick = { deepTimeline = true }) }
        item(key = "filters") {
            Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                SearchField(query, placeholder = StudioText.t("Search metrics")) { query = it }
                Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                    horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                    page?.filters.orEmpty().forEach { filter ->
                        PlanChip(filter.label, on = source == filter.id) { source = filter.id }
                    }
                    page?.withDataLabel?.let { label ->
                        PlanChip(label, on = withData) {
                            withData = !withData
                            prefs.edit().putString(WITH_DATA_KEY, if (withData) "withData" else "all").apply()
                        }
                    }
                }
            }
        }
        val categories = page?.categories
        if (categories == null) {
            item(key = "loading") { ForgePageLoading() }
        } else if (categories.isEmpty()) {
            item(key = "none") {
                Text(StudioText.t("No matching metrics"), style = Forge.type.subhead, color = Forge.sceneInk.secondary)
            }
        }
        categories.orEmpty().forEach { category ->
            item(key = "category-${category.id}") {
                // A search opens every category it has results in without touching what is folded.
                val expanded = searching || category.id !in collapsed
                Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                    CategoryHead(category.name, expanded, enabled = !searching) {
                        collapsed = if (category.id in collapsed) collapsed - category.id else collapsed + category.id
                        prefs.edit().putString(COLLAPSED_KEY, collapsed.joinToString(",")).apply()
                    }
                    if (expanded) MeasureRows(category.rows) { opened = it }
                }
            }
        }
        if (onCompare != null) item(key = "compare") { CompareLink(onCompare) }
    }

    opened?.let { row ->
        val coachOn = NoopPrefs.coachEnabled(context) && com.noop.ai.AiKeyStore.readConsent(context)
        val mayAsk by produceState(false, coachOn) {
            value = coachOn && withContext(Dispatchers.IO) { com.noop.core.CoreCoach.cardAllowed() }
        }
        val ask: ((String, String) -> Unit)? = if (!mayAsk || onAskCoach == null) null else { title, summary ->
            opened = null
            onAskCoach(title, summary)
        }
        ForgeOverlayPage(onDismiss = { opened = null }) {
            ForgeSceneBackdrop(ForgeBackdrop.Sky) {
                Hosted(null, onBack = { opened = null }) {
                    val vital = row.vitalKey()
                    com.noop.ui.VitalDetailScreen(viewModel, vital ?: row.key, ask, entry = if (vital == null) row else null)
                }
            }
        }
    }
}

/** A category's name, which folds its card. */
@Composable
private fun CategoryHead(name: String, expanded: Boolean, enabled: Boolean, onToggle: () -> Unit) {
    val state = StudioText.t(if (expanded) "Expanded" else "Collapsed")
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp)
            .clickable(enabled = enabled, role = Role.Button, onClick = onToggle)
            .semantics { heading(); stateDescription = state },
        verticalAlignment = Alignment.CenterVertically) {
        Text(name, style = Forge.type.title2, color = Forge.sceneInk.text, modifier = Modifier.weight(1f))
        Icon(if (expanded) Icons.Rounded.KeyboardArrowDown else Icons.Rounded.KeyboardArrowRight, contentDescription = null,
             tint = Forge.sceneInk.secondary, modifier = Modifier.size(20.dp))
    }
}

/** One category's measures: where each comes from, when it was last read and how much stands behind it. */
@Composable
private fun MeasureRows(rows: List<CoreMetricExplorer.Row>, onOpen: (CoreMetricExplorer.Row) -> Unit) {
    ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius, contentPadding = 0.dp) {
        rows.forEachIndexed { i, row ->
            val origin = row.day?.let { "${row.sources} · ${prettyExploreDate(it)}" } ?: row.sources
            HubRow(measureIcon(row.key), com.noop.ui.explorerTint(row.category), row.title,
                   listOfNotNull(origin, row.basis).joinToString("\n"), row.latest) { onOpen(row) }
            if (i < rows.lastIndex) HubDivider(MenuRowLabelInset)
        }
    }
}

@Composable
private fun CompareLink(onClick: () -> Unit) {
    val ink = Forge.colors.accent.legibleText()
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).clip(CircleShape).background(Forge.colors.inset)
            .clickable(role = Role.Button, onClick = onClick).padding(horizontal = ForgeMetrics.space4),
        horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2, Alignment.CenterHorizontally),
        verticalAlignment = Alignment.CenterVertically) {
        Icon(Icons.Rounded.CompareArrows, contentDescription = null, tint = ink, modifier = Modifier.size(18.dp))
        Text(StudioText.t("Compare metrics"), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = ink)
    }
}
