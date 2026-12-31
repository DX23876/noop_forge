package com.noop.ui.forge

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowForward
import androidx.compose.material.icons.rounded.Alarm
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.BarChart
import androidx.compose.material.icons.rounded.BatteryChargingFull
import androidx.compose.material.icons.rounded.BatteryStd
import androidx.compose.material.icons.rounded.BedtimeOff
import androidx.compose.material.icons.rounded.Bolt
import androidx.compose.material.icons.rounded.BugReport
import androidx.compose.material.icons.rounded.CalendarMonth
import androidx.compose.material.icons.rounded.Checklist
import androidx.compose.material.icons.rounded.DirectionsRun
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.ExpandLess
import androidx.compose.material.icons.rounded.ExpandMore
import androidx.compose.material.icons.rounded.Favorite
import com.noop.ui.Dumbbell
import androidx.compose.material.icons.rounded.Flag
import androidx.compose.material.icons.rounded.GridView
import androidx.compose.material.icons.rounded.History
import androidx.compose.material.icons.rounded.Lightbulb
import androidx.compose.material.icons.rounded.LocalHospital
import androidx.compose.material.icons.rounded.MonitorWeight
import androidx.compose.material.icons.rounded.Notifications
import androidx.compose.material.icons.rounded.Palette
import androidx.compose.material.icons.rounded.RadioButtonChecked
import androidx.compose.material.icons.rounded.Replay
import androidx.compose.material.icons.rounded.Restaurant
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.SettingsInputAntenna
import androidx.compose.material.icons.rounded.Shield
import androidx.compose.material.icons.rounded.Storage
import androidx.compose.material.icons.rounded.TouchApp
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.core.CoreHelp
import com.noop.core.StudioText
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * Where a help topic's "Show me" asked to go (`HelpTarget` on iOS, the same keys). The shell closes what covers Today
 * and selects it; Today opens the place and clears this. One funnel for the guide page, the coach and the tips.
 */
object ForgeHelpRequest {
    var target by mutableStateOf<String?>(null)

    /** The page a message of Today's card names (`MessageKinds.Traits.page`), from the card and from the list: the same
     *  keys, and "help:" before one of the help's own (iOS `NavRouter.messagePage`). */
    fun open(page: String) { target = page.removePrefix("help:") }
}

/**
 * How it works (owner 2026-11-28, onboarding round 7), as iOS `ForgeHelpView`: the shared help source with a search
 * field. A list of questions: a tap opens an answer under its question with "Show me", which leads to the place. Texts and labels come from the core, so both apps say the same.
 */
@Composable
internal fun ForgeHelpPage(viewModel: com.noop.ui.AppViewModel, title: String, onBack: () -> Unit) {
    // The connection help lies over this page, wherever this page was opened from.
    var strapHelp by rememberSaveable { mutableStateOf(false) }
    if (strapHelp) {
        ForgeStrapHelpPage(viewModel, onBack = { strapHelp = false }, onOpen = {})
        return
    }
    var reporting by rememberSaveable { mutableStateOf(false) }
    var report by rememberSaveable { mutableStateOf("") }
    if (reporting) {
        ProblemReportPage(viewModel, report, onDraft = { report = it }, picture = null, onBack = { reporting = false })
        return
    }
    var query by rememberSaveable { mutableStateOf("") }
    var read by remember { mutableStateOf(false) }
    val page by produceState(CoreHelp.Page(emptyList(), emptyMap()), query) {
        value = withContext(Dispatchers.IO) { CoreHelp.topics(query) }
        read = true
    }
    val colors = Forge.colors
    val context = androidx.compose.ui.platform.LocalContext.current
    SettingsColumn {
        PageTitle(title, onBack)
        Text(StudioText.t("Short answers to where things are and how they work."),
             style = Forge.type.subhead, color = colors.textSecondary)
        OutlinedTextField(
            value = query, onValueChange = { query = it }, singleLine = true,
            placeholder = { Text(StudioText.t("Search the guide")) },
            leadingIcon = { Icon(Icons.Rounded.Search, contentDescription = null) },
            shape = RoundedCornerShape(ForgeMetrics.groupedRadius),
            colors = OutlinedTextFieldDefaults.colors(
                focusedContainerColor = colors.surface, unfocusedContainerColor = colors.surface,
                focusedBorderColor = Color.Transparent, unfocusedBorderColor = Color.Transparent,
                focusedTextColor = colors.text, unfocusedTextColor = colors.text,
            ),
            modifier = Modifier.fillMaxWidth(),
        )
        // The controls' words are `CoreHelp.labels` through the catalogue, which answers at once: read with the topics,
        // the button stood there empty until they came.
        var tipsOn by rememberSaveable { mutableStateOf(true) }
        val pageScope = androidx.compose.runtime.rememberCoroutineScope()
        androidx.compose.runtime.LaunchedEffect(Unit) { tipsOn = withContext(Dispatchers.IO) { com.noop.core.CoreHelpTour.tipsEnabled() } }
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            androidx.compose.material3.OutlinedButton(onClick = {
                pageScope.launch { withContext(Dispatchers.IO) { com.noop.core.CoreHelpTour.start() }; ForgeHelpRequest.target = "today" }
            }) { Text(StudioText.t("Start the tour")) }
            Spacer(Modifier.weight(1f))
            Text(StudioText.t("Tips"), style = Forge.type.body, color = colors.text)
            Spacer(Modifier.width(ForgeMetrics.space2))
            androidx.compose.material3.Switch(checked = tipsOn, onCheckedChange = { on ->
                tipsOn = on
                pageScope.launch(Dispatchers.IO) { com.noop.core.CoreHelpTour.tipsEnabled(on) }
            })
        }
        ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius, contentPadding = 0.dp) {
            HubRow(Icons.Rounded.Checklist, MenuHue.blue.symbol(), StudioText.t("Connection help"),
                   StudioText.t("Step by step when your strap does not connect.")) { strapHelp = true }
            HubDivider(MenuRowLabelInset)
            HubRow(Icons.Rounded.BugReport, MenuHue.red.symbol(), StudioText.t("Report a problem"),
                   StudioText.t("With a picture and your log, if you want. Or shake your phone.")) { reporting = true }
            HubDivider(MenuRowLabelInset)
            HubRow(Icons.Rounded.Replay, MenuHue.green.symbol(), StudioText.t("Set up again"),
                   StudioText.t("Goal, training, look and figure, page by page.")) {
                ForgeHelpRequest.target = "today"
                SetupAgain.set(context, true)
            }
        }
        if (!read) ForgePageLoading(cards = 3)
        else if (page.sections.isEmpty() && query.isNotBlank()) {
            Text(page.labels["empty"].orEmpty(), style = Forge.type.body, color = colors.textSecondary)
        }
        // The one answer that stands open; a search that found few shows them all.
        var open by rememberSaveable { mutableStateOf<String?>(null) }
        val few = query.isNotBlank() && page.sections.sumOf { it.topics.size } <= 3
        page.sections.forEach { section ->
            SectionHeader(section.title)
            ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius, contentPadding = 0.dp) {
                section.topics.forEachIndexed { i, topic ->
                    HelpRow(topic, helpHue(topic.symbol).symbol(), page.labels["showMe"].orEmpty(), isOpen = few || open == topic.id,
                            onToggle = { open = if (open == topic.id) null else topic.id }) {
                        ForgeHelpRequest.target = topic.target
                    }
                    if (i < section.topics.lastIndex) HubDivider(MenuRowLabelInset)
                }
            }
        }
    }
}

/** One topic: its symbol and title; open, its text and "Show me". Without [onToggle] (the search) it always stands open. */
@Composable
internal fun HelpRow(topic: CoreHelp.Topic, tint: Color, showMe: String, isOpen: Boolean = true, onToggle: (() -> Unit)? = null,
                     onShow: () -> Unit) {
    val colors = Forge.colors
    Column(Modifier.fillMaxWidth()) {
        val said = StudioText.t(if (isOpen) "Expanded" else "Closed")
        Row(Modifier.fillMaxWidth()
                .then(if (onToggle == null) Modifier else Modifier.clickable(role = Role.Button, onClick = onToggle)
                    .semantics { stateDescription = said })
                .heightIn(min = 52.dp).padding(horizontal = ForgeMetrics.space4, vertical = ForgeMetrics.space2),
            verticalAlignment = Alignment.CenterVertically) {
            ForgeMenuIcon(helpIcon(topic.symbol), tint, SettingsGlyphSize)
            Spacer(Modifier.width(ForgeMetrics.space3))
            Text(topic.title, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = colors.text,
                 modifier = Modifier.weight(1f))
            if (onToggle != null) Icon(if (isOpen) Icons.Rounded.ExpandLess else Icons.Rounded.ExpandMore, contentDescription = null,
                                       tint = colors.textTertiary, modifier = Modifier.size(20.dp))
        }
        if (isOpen) Column(Modifier.fillMaxWidth().padding(start = MenuRowLabelInset, end = ForgeMetrics.space4,
                                                          bottom = if (topic.target.isEmpty()) ForgeMetrics.space3 else ForgeMetrics.space1),
                           verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
            Text(topic.body, style = Forge.type.subhead, color = colors.textSecondary)
            if (topic.target.isNotEmpty()) {
                Row(Modifier.clickable(role = Role.Button, onClick = onShow).heightIn(min = 48.dp),
                    horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space1),
                    verticalAlignment = Alignment.CenterVertically) {
                    Text(showMe, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.accent)
                    Icon(Icons.AutoMirrored.Rounded.ArrowForward, contentDescription = null, tint = colors.accent,
                         modifier = Modifier.size(16.dp))
                }
            }
        }
    }
}

/**
 * A help topic's menu colour, by its symbol (`HelpTopic.symbol`): the topic it is about (ForgeMenuHues), with an
 * explicit hue where its section already carries that colour. Twenty-five topics and thirteen hues, so no hue repeats
 * inside a section, while the page as a whole repeats some.
 */
internal fun helpHue(symbol: String): MenuHue = when (symbol) {
    "square.grid.2x2" -> MenuTopic.device.hue
    "hand.tap" -> MenuHue.cyan                    // device blue is the tiles' in Today
    "circle.circle" -> MenuHue.orange             // the three scores have no topic of their own
    "lightbulb" -> MenuTopic.coach.hue
    "sparkle" -> MenuTopic.goals.hue              // Momentum
    "bell" -> MenuTopic.neutral.hue
    "cross.case" -> MenuTopic.heart.hue           // sick, injured or a break
    "square.and.pencil" -> MenuTopic.journal.hue
    "fork.knife" -> MenuTopic.food.hue
    "figure.stand" -> MenuTopic.body.hue
    "battery.75percent" -> MenuTopic.food.hue     // battery is food's in the table
    "antenna.radiowaves.left.and.right" -> MenuTopic.device.hue
    "exclamationmark.shield" -> MenuTopic.neutral.hue
    "calendar" -> MenuTopic.coach.hue             // the first days, while Forge learns your usual
    "bed.double" -> MenuTopic.sleep.hue
    "alarm" -> MenuHue.orange                     // sleep indigo is the night's in the same section
    "heart" -> MenuTopic.heart.hue
    "figure.run" -> MenuTopic.training.hue
    "dumbbell" -> MenuHue.mint                    // training orange is the workout's
    "arrow.down.circle" -> MenuTopic.water.hue
    "flag" -> MenuTopic.goals.hue
    "sparkles" -> MenuTopic.coach.hue
    "externaldrive" -> MenuTopic.water.hue
    "clock.arrow.circlepath" -> MenuHue.blue      // water teal is the backup's in the same section
    "circle.dotted.circle" -> MenuHue.mint        // the Core Battery's own teal family
    "chart.bar" -> MenuHue.pink                   // Training Load, beside the workout's orange
    "paintpalette" -> MenuHue.cyan
    else -> MenuTopic.neutral.hue
}

/** The topic's SF Symbol name (`HelpTopic.symbol`) as a Material icon. */
private fun helpIcon(symbol: String): ImageVector = when (symbol) {
    "square.grid.2x2" -> Icons.Rounded.GridView
    "hand.tap" -> Icons.Rounded.TouchApp
    "circle.circle" -> Icons.Rounded.RadioButtonChecked
    "lightbulb" -> Icons.Rounded.Lightbulb
    "sparkle" -> Icons.Rounded.Bolt
    "bell" -> Icons.Rounded.Notifications
    "cross.case" -> Icons.Rounded.LocalHospital
    "square.and.pencil" -> Icons.Rounded.Edit
    "fork.knife" -> Icons.Rounded.Restaurant
    "figure.stand" -> Icons.Rounded.MonitorWeight
    "battery.75percent" -> Icons.Rounded.BatteryStd
    "antenna.radiowaves.left.and.right" -> Icons.Rounded.SettingsInputAntenna
    "exclamationmark.shield" -> Icons.Rounded.Shield
    "calendar" -> Icons.Rounded.CalendarMonth
    "bed.double" -> Icons.Rounded.BedtimeOff
    "alarm" -> Icons.Rounded.Alarm
    "heart" -> Icons.Rounded.Favorite
    "figure.run" -> Icons.Rounded.DirectionsRun
    "dumbbell" -> Icons.Rounded.Dumbbell
    "arrow.down.circle" -> Icons.Rounded.Download
    "flag" -> Icons.Rounded.Flag
    "sparkles" -> Icons.Rounded.AutoAwesome
    "externaldrive" -> Icons.Rounded.Storage
    "clock.arrow.circlepath" -> Icons.Rounded.History
    "circle.dotted.circle" -> Icons.Rounded.BatteryChargingFull
    "chart.bar" -> Icons.Rounded.BarChart
    "paintpalette" -> Icons.Rounded.Palette
    else -> Icons.Rounded.BugReport
}

