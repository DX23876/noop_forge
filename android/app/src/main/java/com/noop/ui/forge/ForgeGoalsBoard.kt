package com.noop.ui.forge

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AddCircle
import androidx.compose.material.icons.rounded.Bedtime
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.DirectionsRun
import androidx.compose.material.icons.rounded.Eco
import androidx.compose.material.icons.rounded.Flag
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.KeyboardArrowUp
import androidx.compose.material.icons.rounded.SportsGymnastics
import androidx.compose.material.icons.rounded.Tune
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.CoreGoals
import com.noop.core.StudioText
import com.noop.ui.Dumbbell
import com.noop.ui.legibleText
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/*
 * Fork (DX23876): the goals page as a board, as iOS draws it (`GoalsBoard`, `PeriodGoalsListView`, the quick list of
 * `PeriodGoalSetupView`): quiet tiles for the week and the month, a page per period with every goal and its order, the
 * questions the page asks and the suggestions a tap adds. The words and rules come from the shared core (`GoalOffers`).
 */

/** The goals the wearer should look at first, each group in its own order (`attentionFirst`). */
internal fun attentionFirst(goals: List<CoreGoals.Period>): List<CoreGoals.Period> =
    goals.filter { needsAttention(it.state) } + goals.filterNot { needsAttention(it.state) }

private fun needsAttention(state: String) = state == "close" || state == "behind"

/** A section head: the title, a quiet detail beside it and a chevron to the page with all of it. */
@Composable
internal fun BoardSectionHead(title: String, detail: String? = null, onAll: (() -> Unit)? = null) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.weight(1f)) {
            LargeTextRow(gap = ForgeMetrics.space2) {
                GoalSectionHeader(title, wide = false)
                if (detail != null) Text(detail, style = Forge.type.caption, color = Forge.sceneInk.secondary, modifier = Modifier.padding(top = 12.dp))
            }
        }
        if (onAll != null) IconButton(onClick = onAll, modifier = Modifier.padding(top = 12.dp)) {
            Icon(Icons.Rounded.ChevronRight, contentDescription = StudioText.t("All"), tint = Forge.sceneInk.secondary, modifier = Modifier.size(20.dp))
        }
    }
}

/** Weekly or monthly goals, two beside each other; one alone, or with large text, takes the whole width. */
@Composable
internal fun GoalTileGrid(goals: List<CoreGoals.Period>, onOpen: (String) -> Unit, onChanged: () -> Unit) {
    val columns = if (goals.size == 1 || isLargeText()) 1 else 2
    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        goals.chunked(columns).forEach { row ->
            Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                row.forEach { goal ->
                    GoalTile(goal, wide = goals.size == 1, Modifier.weight(1f).fillMaxHeight(), onOpen, onChanged)
                }
                if (row.size < columns) Spacer(Modifier.weight(1f))
            }
        }
    }
}

/** One goal: its symbol and name, the count large and light, and a fine line for how far it is. A long press offers its actions. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun GoalTile(goal: CoreGoals.Period, wide: Boolean, modifier: Modifier, onOpen: (String) -> Unit, onChanged: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val colors = Forge.colors
    val tint = goalMetricColor(goal.metric)
    var menu by remember { mutableStateOf(false) }
    var pausing by remember { mutableStateOf(false) }
    fun change(action: String, reason: String? = null) {
        scope.launch {
            if (!withContext(Dispatchers.IO) { CoreGoals.changePeriodGoal(goal.id, action, reason = reason) }.ok) sayNotSaved(context)
            onChanged()
        }
    }
    val spoken = listOf(goalTitle(goal), stateWord(goal.state), goalProgressText(goal), goalRemainingLine(goal)).joinToString(", ")
    val shape = RoundedCornerShape(ForgeMetrics.cardRadius)
    Box(modifier) {
        Column(Modifier.fillMaxWidth().fillMaxHeight().heightIn(min = if (wide) 0.dp else 148.dp).clip(shape)
                   .background(colors.surface.let { it.copy(alpha = it.alpha * 0.72f) })
                   .combinedClickable(role = Role.Button, onClick = { onOpen(goal.id) }, onLongClick = { menu = true },
                                      onLongClickLabel = StudioText.t("Change goal"))
                   .semantics(mergeDescendants = true) { contentDescription = spoken }
                   .padding(ForgeMetrics.space4)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                Icon(goalMetricIcon(goal.metric), contentDescription = null, tint = tint, modifier = Modifier.size(15.dp))
                Text(goalShortName(goal), style = Forge.type.caption, color = colors.textSecondary, modifier = Modifier.weight(1f),
                     maxLines = if (isLargeText()) Int.MAX_VALUE else 1, overflow = TextOverflow.Ellipsis)
                if (goal.state == "achieved") Icon(Icons.Rounded.Check, contentDescription = null, tint = tint, modifier = Modifier.size(15.dp))
            }
            if (wide) Spacer(Modifier.height(ForgeMetrics.space4)) else Spacer(Modifier.weight(1f).heightIn(min = ForgeMetrics.space4))
            if (goal.aggregation == "average") {
                Text(goalAmount(context, goal.current, goal.metric), style = forgeFigureStyle(30f), color = colors.text, maxLines = 1,
                     overflow = TextOverflow.Ellipsis)
            } else Row {
                Text(goalNumber(context, goal.current, goal.metric), style = forgeFigureStyle(38f), color = colors.text, maxLines = 1,
                     modifier = Modifier.alignByBaseline())
                val target = " / " + if (goal.aggregation == "sum") goalAmount(context, goal.periodTarget, goal.metric)
                                     else goalNumber(context, goal.periodTarget, goal.metric)
                Text(target, style = Forge.type.caption, color = colors.textTertiary, maxLines = 1, overflow = TextOverflow.Ellipsis,
                     modifier = Modifier.alignByBaseline())
            }
            // Only a state that asks for a look gets words; the line and the tick say the rest.
            if (needsAttention(goal.state)) {
                Text(stateWord(goal.state), style = Forge.type.caption, color = stateColor(goal.state).legibleText(), maxLines = 1,
                     overflow = TextOverflow.Ellipsis)
            }
            Spacer(Modifier.height(ForgeMetrics.space3))
            GoalTileLine(goal, tint)
        }
        DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
            DropdownMenuItem(text = { Text(StudioText.t("Change goal")) }, onClick = { menu = false; onOpen(goal.id) })
            DropdownMenuItem(text = { Text(stringResource(R.string.forge_goals_pause)) }, onClick = { menu = false; pausing = true })
            DropdownMenuItem(text = { Text(stringResource(R.string.forge_goals_end)) }, onClick = { menu = false; change("end") })
        }
    }
    if (pausing) PauseDialog(onDismiss = { pausing = false }) { reason -> pausing = false; change("pause", reason) }
}

/** One short dash a day where days count in a week, else a line filled as far as the goal is. */
@Composable
private fun GoalTileLine(goal: CoreGoals.Period, tint: Color) {
    if (goal.aggregation == "hitDays" && goal.period == "week") {
        Row(horizontalArrangement = Arrangement.spacedBy(3.dp)) {
            goal.periodDays.indices.forEach { i ->
                val alpha = when {
                    (goal.dayValues.getOrNull(i) ?: 0.0) > 0 -> 1f
                    i == goal.todayIndex -> 0.35f
                    else -> 0.13f
                }
                Box(Modifier.weight(1f).height(3.dp).background(tint.copy(alpha = alpha), CircleShape))
            }
        }
    } else Box(Modifier.fillMaxWidth().height(3.dp).background(tint.copy(alpha = 0.15f), CircleShape)) {
        Box(Modifier.fillMaxWidth(goal.fraction.coerceIn(0.015, 1.0).toFloat()).height(3.dp).background(tint, CircleShape))
    }
}

// MARK: - All goals of one period

/** Every weekly or monthly goal by how it stands, with the order Today shows them in (iOS `PeriodGoalsListView`). */
@Composable
internal fun PeriodGoalsPage(period: String, output: CoreGoals.Output?, onBack: () -> Unit, onOpen: (String) -> Unit,
                             onAdd: () -> Unit, onChanged: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var arranging by remember { mutableStateOf(false) }
    val goals = output?.period.orEmpty().filter { it.period == period }
    SettingsColumn {
        val title = if (period == "week") StudioText.t("Weekly goals") else StudioText.t("Monthly goals")
        val arrange = if (arranging) StudioText.t("Done") else StudioText.t("Arrange")
        PageTitle(title, onBack) {
            if (goals.size > 1) TextButton(onClick = { arranging = !arranging }) {
                Text(arrange, style = Forge.type.subhead, color = Forge.colors.accent)
            }
        }
        if (output == null) { ForgePageLoading(); return@SettingsColumn }
        val onCourse = goals.count { it.state in setOf("onTrack", "ahead", "achieved") }
        Column {
            Text(if (goals.isEmpty()) StudioText.t("No goals yet") else StudioText.t("%lld of %lld on course", onCourse, goals.size),
                 style = Forge.type.title2, color = Forge.sceneInk.text)
            goals.firstOrNull()?.let { Text(goalRange(it.periodDays), style = Forge.type.footnote, color = Forge.sceneInk.secondary) }
        }
        if (arranging) ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius) {
            Text(StudioText.t("Today shows the first three."), style = Forge.type.caption, color = Forge.colors.textTertiary)
            fun move(id: String, action: String) {
                scope.launch {
                    if (!withContext(Dispatchers.IO) { CoreGoals.changePeriodGoal(id, action) }.ok) sayNotSaved(context)
                    onChanged()
                }
            }
            goals.forEachIndexed { i, goal ->
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    val line = "${i + 1}. " + goalTitle(goal)
                    Text(line, style = Forge.type.footnote, color = Forge.colors.text, modifier = Modifier.weight(1f))
                    MoveButton(Icons.Rounded.KeyboardArrowUp, StudioText.t("Move up"), i > 0) { move(goal.id, "moveUp") }
                    MoveButton(Icons.Rounded.KeyboardArrowDown, StudioText.t("Move down"), i < goals.lastIndex) { move(goal.id, "moveDown") }
                }
            }
        } else {
            val open = goals.filterNot { needsAttention(it.state) }
            GoalGroup(StudioText.t("Needs attention"), goals.filter { needsAttention(it.state) }, onOpen)
            GoalGroup(StudioText.t("On course"), open.filter { it.state in setOf("onTrack", "ahead") }, onOpen)
            GoalGroup(StudioText.t("Starting"), open.filter { it.state !in setOf("onTrack", "ahead", "achieved") }, onOpen)
            GoalGroup(StudioText.t("Achieved"), open.filter { it.state == "achieved" }, onOpen)
        }
        GoalAddRow(stringResource(if (period == "week") R.string.forge_goals_add_weekly else R.string.forge_goals_add_monthly), onAdd)
    }
}

@Composable
private fun MoveButton(icon: ImageVector, label: String, enabled: Boolean, onClick: () -> Unit) {
    IconButton(onClick = onClick, enabled = enabled) {
        Icon(icon, contentDescription = label, tint = Forge.colors.accent.copy(alpha = if (enabled) 1f else 0.3f))
    }
}

@Composable
private fun GoalGroup(title: String, goals: List<CoreGoals.Period>, onOpen: (String) -> Unit) {
    if (goals.isEmpty()) return
    GoalSectionHeader(title)
    ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius) {
        goals.forEachIndexed { i, goal ->
            PeriodRow(goal) { onOpen(goal.id) }
            if (i < goals.lastIndex) RowDivider()
        }
    }
}

// MARK: - The page's questions

/** What the page asks: a goal whose long-term goal ended, a weekly goal under a long-term rate, and too many weekly goals. */
@Composable
internal fun GoalOfferCards(output: CoreGoals.Output, onPauseOne: () -> Unit, onChanged: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    fun answer(kind: String, id: String, yes: Boolean) {
        scope.launch {
            if (!withContext(Dispatchers.IO) { CoreGoals.answerOffer(kind, id, yes) }.ok) sayNotSaved(context)
            onChanged()
        }
    }
    output.offers.forEach { offer ->
        if (offer.kind == "chain") {
            QuestionCard(offer.text, StudioText.t("Keep it running as a habit, or end it too?"),
                         StudioText.t("Keep it") to { answer("chain", offer.goalId, true) },
                         StudioText.t("End it") to { answer("chain", offer.goalId, false) })
        } else {
            QuestionCard(offer.text, StudioText.t("Forge suggests each step at the start of a week; you confirm it."),
                         StudioText.t("Add weekly goal") to { answer("link", offer.goalId, true) },
                         StudioText.t("No thanks") to { answer("link", offer.goalId, false) })
        }
    }
    if (output.crowded) {
        QuestionCard(StudioText.t("More than four weekly goals get hard to follow. Want to pause one?"), null,
                     StudioText.t("Pause one") to { answer("crowded", "", true); onPauseOne() },
                     StudioText.t("Keep going") to { answer("crowded", "", false) })
    }
}

@Composable
private fun QuestionCard(title: String, note: String?, yes: Pair<String, () -> Unit>, no: Pair<String, () -> Unit>) {
    ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius) {
        Text(title, style = Forge.type.subhead, color = Forge.colors.text)
        if (note != null) Text(note, style = Forge.type.footnote, color = Forge.colors.textSecondary)
        Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            listOf(yes, no).forEach { (label, act) ->
                TextButton(onClick = act) { Text(label, style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.accent) }
            }
        }
    }
}

// MARK: - New goal: the quick list

/**
 * What one tap adds, from the wearer's own data, then the packs and the ways to set a goal by hand. [onPick] opens the
 * step by step setup, with the metric chosen when a row was tapped.
 */
@Composable
internal fun GoalQuickList(setup: CoreGoals.Setup, period: String, onPick: (CoreGoals.Suggestion?) -> Unit, onLongTerm: () -> Unit,
                           onChanged: () -> Unit) {
    val scope = rememberCoroutineScope()
    var added by remember { mutableStateOf(emptySet<String>()) }
    var failed by remember { mutableStateOf<String?>(null) }
    val failedText = stringResource(R.string.forge_goals_failed)
    val limitText = StudioText.t("You have reached your limit of %lld weekly and monthly goals. Raise it in goal settings or end one.", setup.periodLimit)
    val shown = setup.suggestions.filter { it.period == period }
    ForgeTitledCard(title = StudioText.t("Suggested for you"), blurb = setup.limitLine) {
        failed?.let { Text(it, style = Forge.type.caption, color = ForgeTokens.Color.systemRed.resolve()) }
        shown.forEachIndexed { i, item ->
            val key = "${item.metric}-${item.period}"
            val done = key in added
            Row(Modifier.fillMaxWidth().padding(vertical = ForgeMetrics.space1), verticalAlignment = Alignment.CenterVertically) {
                Row(Modifier.weight(1f).heightIn(min = ForgeMetrics.minHitTarget)
                        .clickable(enabled = !item.exists && !done, onClickLabel = StudioText.t("Customize"), role = Role.Button) { onPick(item) },
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                    val tint = goalMetricColor(item.metric)
                    Box(Modifier.size(32.dp).background(tint.copy(alpha = 0.14f), CircleShape), contentAlignment = Alignment.Center) {
                        Icon(goalMetricIcon(item.metric), contentDescription = null, tint = tint, modifier = Modifier.size(17.dp))
                    }
                    Column(Modifier.weight(1f)) {
                        Text(item.title, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold),
                             color = if (item.exists) Forge.colors.textTertiary else Forge.colors.text)
                        Text(item.line, style = Forge.type.caption,
                             color = if (item.warns) ForgeTokens.Color.systemOrange.resolve().legibleText() else Forge.colors.textSecondary)
                    }
                }
                if (done) {
                    Icon(Icons.Rounded.CheckCircle, contentDescription = StudioText.t("Added"), tint = Forge.colors.charge,
                         modifier = Modifier.padding(12.dp).size(24.dp))
                } else if (!item.exists && setup.limitLine == null) IconButton(onClick = {
                    scope.launch {
                        val result = withContext(Dispatchers.IO) { CoreGoals.addPeriodGoal(item.metric, item.period, item.target, item.threshold) }
                        failed = when { result.ok -> null; result.error == "limitReached" -> limitText; else -> failedText }
                        if (result.ok || result.error == "duplicate") { added = added + key; onChanged() }
                    }
                }) {
                    Icon(Icons.Rounded.AddCircle, contentDescription = StudioText.t("Add %@", item.goalTitle), tint = Forge.colors.accent)
                }
            }
            if (i < shown.lastIndex) RowDivider()
        }
    }
    GoalPacks(setup, period, limitText, failedText, onChanged)
    ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius) {
        QuickLink(Icons.Rounded.Tune, StudioText.t("Set up step by step")) { onPick(null) }
        RowDivider()
        QuickLink(Icons.Rounded.Flag, StudioText.t("A long-term goal instead"), onLongTerm)
    }
}

@Composable
private fun QuickLink(icon: ImageVector, title: String, onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth().heightIn(min = ForgeMetrics.minHitTarget).clickable(role = Role.Button, onClick = onClick),
        verticalAlignment = Alignment.CenterVertically) {
        Icon(icon, contentDescription = null, tint = Forge.colors.accent, modifier = Modifier.size(20.dp))
        Spacer(Modifier.width(ForgeMetrics.space3))
        Text(title, style = Forge.type.subhead, color = Forge.colors.text, modifier = Modifier.weight(1f))
        Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = Forge.colors.textTertiary, modifier = Modifier.size(18.dp))
    }
}

/** Two goals that belong together, added at once (iOS `StartPacksView`, `StartPackSheet`). */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun GoalPacks(setup: CoreGoals.Setup, period: String, limitText: String, failedText: String, onChanged: () -> Unit) {
    val packs = setup.packs.filter { it.period == period }
    if (packs.isEmpty()) return
    var open by remember { mutableStateOf<CoreGoals.Pack?>(null) }
    GoalSectionHeader(StudioText.t("Start packs"))
    Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).height(IntrinsicSize.Min),
        horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        packs.forEach { pack ->
            ForgeCard(Modifier.width(220.dp.withText()).fillMaxHeight().clickable(role = Role.Button) { open = pack }, radius = ForgeMetrics.groupedRadius) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                    Icon(packIcon(pack.id), contentDescription = null, tint = Forge.colors.accent, modifier = Modifier.size(18.dp))
                    Text(pack.title, style = Forge.type.subhead, color = Forge.colors.text)
                }
                Spacer(Modifier.height(ForgeMetrics.space1))
                pack.goals.forEach { Text(it.title, style = Forge.type.caption, color = Forge.colors.textSecondary, maxLines = 2, overflow = TextOverflow.Ellipsis) }
                Spacer(Modifier.height(ForgeMetrics.space3))
                Text(StudioText.t("Look"), style = Forge.type.caption, color = Forge.colors.accent)
            }
        }
    }
    val pack = open ?: return
    val scope = rememberCoroutineScope()
    var chosen by remember(pack) { mutableStateOf(pack.goals.filterNot { it.exists }.toSet()) }
    var message by remember(pack) { mutableStateOf<String?>(null) }
    ForgeBottomSheet(onDismissRequest = { open = null }, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
                     containerColor = Forge.colors.canvas) {
        Column(Modifier.fillMaxWidth().forgeSheetGlow().verticalScroll(rememberScrollState()).navigationBarsPadding()
                   .padding(horizontal = ForgeMetrics.screenPadding).padding(bottom = ForgeMetrics.space4),
               verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            Text(pack.title, style = Forge.type.title2, color = Forge.colors.text)
            ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius) {
                pack.goals.forEachIndexed { i, goal ->
                    if (goal.exists) SettingRow(goal.title, StudioText.t("Already a goal")) {}
                    else ForgeToggleRow(goal.title, detail = null, checked = goal in chosen) { on -> chosen = if (on) chosen + goal else chosen - goal }
                    if (i < pack.goals.lastIndex) RowDivider()
                }
            }
            Text(StudioText.t("Values are read from your last weeks. You can change each goal later."), style = Forge.type.caption,
                 color = Forge.colors.textSecondary)
            message?.let { Text(it, style = Forge.type.caption, color = ForgeTokens.Color.systemRed.resolve()) }
            androidx.compose.material3.Button(colors = com.noop.ui.solidButtonColors(), enabled = chosen.isNotEmpty(), modifier = Modifier.fillMaxWidth(), onClick = {
                scope.launch {
                    val errors = withContext(Dispatchers.IO) {
                        pack.goals.filter { it in chosen }.mapNotNull { CoreGoals.addPeriodGoal(it.metric, period, it.target, it.threshold, sports = it.sports)
                            .takeUnless { r -> r.ok || r.error == "duplicate" }?.error }
                    }
                    message = when { errors.isEmpty() -> null; "limitReached" in errors -> limitText; else -> failedText }
                    onChanged()
                    if (errors.isEmpty()) open = null
                }
            }) { Text(StudioText.t("Add")) }
        }
    }
}

private fun packIcon(id: String): ImageVector = when (id) {
    "run" -> Icons.Rounded.DirectionsRun
    "sleep" -> Icons.Rounded.Bedtime
    "strength" -> Icons.Rounded.Dumbbell
    "recovery" -> Icons.Rounded.Eco
    else -> Icons.Rounded.SportsGymnastics
}
