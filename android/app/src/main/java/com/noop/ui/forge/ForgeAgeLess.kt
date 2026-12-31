package com.noop.ui.forge

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Info
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.Checklist
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.HourglassBottom
import androidx.compose.material.icons.rounded.RadioButtonUnchecked
import androidx.compose.material.icons.rounded.Tune
import androidx.compose.material.icons.rounded.WbTwilight
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.setProgress
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.ChartFigure
import com.noop.core.CoreAgeLess
import com.noop.core.CoreRead
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.text.NumberFormat
import java.util.Locale
import kotlin.math.abs
import kotlin.math.roundToInt

/** The pages over AgeLess, kept as a path so Back returns to where one was opened. */
private const val DRIVER = "driver:"
private const val GOAL = "goal:"
private const val SET_GOAL = "set:"
private const val METHOD = "method"
private const val SLIDERS = "sliders"

/**
 * Fork (DX23876): the AgeLess page as iOS's `ForgeAgeLessView`. One question, "am I ageing faster or slower than the
 * calendar, and what moves it?", answered by the ring with the gap to the birthday age and the aging speed. Below them
 * the story, every measure by the years it moves (each opening its own page), the strongest next steps with their goals,
 * the age over time (which also picks the week the page shows), the VO₂max beside it and how the age is figured. Before
 * the first age it says what is still missing. Every number and sentence arrives resolved from the shared core
 * (`CoreAgeLess`). Analysis migration required: no.
 */
@Composable
internal fun ForgeAgeLessPage(viewModel: AppViewModel, onBack: () -> Unit, onOpenRhythm: () -> Unit = {}) {
    val context = LocalContext.current
    var output by remember { mutableStateOf<CoreAgeLess.Output?>(null) }
    var loaded by remember { mutableStateOf(false) }
    var changed by remember { mutableIntStateOf(0) }
    val revision = rememberDataKey("series", "daily", "body", "profile")
    ForgeRereadEffect(revision, changed) {
        val read = withContext(Dispatchers.IO) { CoreRead.open(context); CoreAgeLess.snapshot(context) }
        if (read != null) output = read
        loaded = true
    }
    // The page's own place and week outlive a page opened over it.
    val scroll = rememberScrollState()
    var picked by rememberSaveable { mutableStateOf<Int?>(null) }
    var path by rememberSaveable { mutableStateOf("") }
    fun open(page: String) { path = if (path.isEmpty()) page else "$path|$page" }
    fun close() { path = path.substringBeforeLast('|', "") }
    val weeks = output?.weeks.orEmpty()
    val shown = (picked ?: weeks.lastIndex).coerceIn(0, maxOf(0, weeks.lastIndex))
    val week = weeks.getOrNull(shown)
    val page = path.substringAfterLast('|')
    if (page.isNotEmpty() && week != null) {
        BackHandler { close() }
        val out = output ?: return
        val openGoal: (CoreAgeLess.Lever) -> Unit = { l -> open(if (l.goalId != null) GOAL + l.goalId else SET_GOAL + l.component) }
        when {
            page == SLIDERS -> { ForgeAgeSlidersPage(viewModel, onBack = ::close, onOpen = {}); return }
            page == METHOD -> { AgeLessMethodPage(out, onBack = ::close); return }
            page.startsWith(GOAL) -> {
                ForgeGoalsPage(onBack = { changed++; close() }, initialPage = "lt:" + page.removePrefix(GOAL)); return
            }
            page.startsWith(SET_GOAL) -> {
                val goal = week.levers.firstOrNull { it.component == page.removePrefix(SET_GOAL) }?.goal
                if (goal != null) {
                    LongTermSetupPage(onBack = ::close, onCreated = { changed++; close() }, prefill = goal); return
                }
            }
            page.startsWith(DRIVER) -> {
                val component = page.removePrefix(DRIVER)
                if (out.measure(component) != null) {
                    AgeLessDriverPage(out, week, component, onGoal = openGoal, onBack = ::close); return
                }
            }
        }
    }
    var about by remember { mutableStateOf(false) }
    SettingsColumn(scroll) {
        PageTitle(stringResource(R.string.forge_ageless_title), onBack) {
            IconButton(onClick = { about = true }) {
                Icon(Icons.Outlined.Info, contentDescription = StudioText.t("About AgeLess"), tint = Forge.sceneInk.secondary)
            }
        }
        val out = output
        when {
            week != null && out != null -> {
                ForgeAgeEmber(week, held = { scroll.isScrollInProgress })
                week.pace?.let { ForgeAgingSpeed(week, it) }
                HeroCard(out, week, isLatest = shown == weeks.lastIndex)
                AgelessSection(StudioText.t("What is moving it"))
                DriversCard(out, week, onOpen = { open(DRIVER + it) })
                if (week.levers.isNotEmpty()) LeversCard(out, week) { l ->
                    open(if (l.goalId != null) GOAL + l.goalId else SET_GOAL + l.component)
                }
                if (pageReady("ageSliders")) ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius, contentPadding = 0.dp) {
                    HubRow(Icons.Rounded.Tune, Forge.colors.charge, MoreDest.AgeSliders.pageTitle(), StudioText.t("Your age with other habits")) { open(SLIDERS) }
                }
                if (weeks.size > 1) {
                    AgelessSection(StudioText.t("Over time"))
                    OverTimeCard(weeks, shown, onPick = { picked = it })
                }
                week.vo2max?.let { FitnessQuestion(it) }
                ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius, contentPadding = 0.dp) {
                    HubRow(Icons.Rounded.WbTwilight, Forge.colors.charge, stringResource(R.string.forge_al_rhythm),
                           stringResource(R.string.forge_al_rhythm_sub), onOpenRhythm)
                    HubRow(Icons.Rounded.Checklist, Forge.colors.charge, StudioText.t("How this is figured"),
                           StudioText.t("What it reads, and what it is not")) { open(METHOD) }
                }
                Text(stringResource(R.string.forge_al_beta), style = Forge.type.caption, color = Forge.sceneInk.tertiary)
            }
            !loaded -> ForgePageLoading(cards = 2)
            else -> {
                ForgePagePhoto(wearerPhoto(R.drawable.age_less_intro_photo_m, R.drawable.age_less_intro_photo, R.drawable.age_less_intro_photo), height = 96.dp)
                AgelessCard { AgeLessBuilding(out?.building) }
            }
        }
        // One more age, so it stands with AgeLess whether or not AgeLess has enough weeks yet.
        ForgeFitnessAge(viewModel)
    }
    if (about) AgeLessAboutSheet(onDismiss = { about = false })
}

@Composable
internal fun AgelessSection(title: String) {
    Text(title, style = Forge.type.title2.copy(fontWeight = FontWeight.Bold), color = Forge.sceneInk.text,
         modifier = Modifier.padding(top = ForgeMetrics.space2, start = ForgeMetrics.space1))
}

@Composable
internal fun AgelessCard(wash: Color? = null, content: @Composable () -> Unit) {
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = ForgeMetrics.space4, wash = wash) {
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(10.dp)) { content() }
    }
}

/** A card's quiet heading (iOS `ForgeFont.rowLabel`). */
@Composable
internal fun AgelessLabel(text: String, modifier: Modifier = Modifier) {
    Text(text, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.textSecondary, modifier = modifier)
}

@Composable
internal fun AgelessChip(text: String, ink: Color, ground: Color, alpha: Float = AGELESS_WASH) {
    Text(text, style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = ink,
         modifier = Modifier.background(ground.copy(alpha = ground.alpha * alpha), CircleShape).padding(horizontal = 10.dp, vertical = 5.dp))
}

/**
 * iOS's `ForgeAgeLessBuilding`: the nights read so far against the nights AgeLess wants and each measure it cannot do
 * without, ticked once there is something behind it; or that the age is being worked out, when the nights are there and
 * no pass has stored a count yet. Null while nothing could be read.
 */
@Composable
internal fun AgeLessBuilding(building: CoreAgeLess.Building?) {
    val colors = Forge.colors
    val head = Forge.type.title2.copy(fontSize = ForgeDisplaySize.stat, fontWeight = FontWeight.SemiBold)
    if (building == null) { ForgeLinesLoading(lines = 3); return }
    if (building.calculating) {
        Text(StudioText.t("Calculating your age"), style = head, color = colors.text)
        Text(StudioText.t("Your nights are here. The age follows with the next update of your data."), style = Forge.type.body,
             color = colors.textSecondary)
        return
    }
    Text(StudioText.t("Reading your first nights"), style = head, color = colors.text)
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(verticalAlignment = Alignment.Bottom) {
            Text(StudioText.t("%lld of %lld nights", building.nights, building.need), color = colors.text, modifier = Modifier.weight(1f),
                 style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold))
            val left = building.need - building.nights
            Text(if (left > 0) StudioText.t("%lld to go", left) else StudioText.t("Enough nights"), style = Forge.type.caption,
                 color = colors.textSecondary)
        }
        Box(Modifier.fillMaxWidth().height(8.dp).background(colors.inset, CircleShape)) {
            val share = if (building.need > 0) building.nights.toFloat() / building.need else 0f
            if (share > 0f) Box(Modifier.fillMaxWidth(share.coerceIn(0f, 1f)).fillMaxHeight().background(colors.charge, CircleShape))
        }
    }
    val present = StudioText.t("ready")
    val absent = StudioText.t("missing")
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        building.parts.forEach { part ->
            Row(Modifier.semantics(mergeDescendants = true) { stateDescription = if (part.missing) absent else present },
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Icon(if (part.missing) Icons.Rounded.RadioButtonUnchecked else Icons.Rounded.CheckCircle, null,
                     tint = if (part.missing) colors.textTertiary else colors.charge, modifier = Modifier.size(20.dp))
                Text(part.name, style = Forge.type.body, color = if (part.missing) colors.textSecondary else colors.text)
            }
        }
    }
    Text(StudioText.t("AgeLess will not guess from a partial picture. It names an age once all of this is there."),
         style = Forge.type.caption, color = colors.textTertiary)
}

/** The verdict in words: both ages, the story of the week and how many days stand behind it. */
@Composable
private fun HeroCard(output: CoreAgeLess.Output, week: CoreAgeLess.Week, isLatest: Boolean) {
    val helper = week.helper?.let { output.measure(it)?.name }
    val lever = week.lever?.let { output.measure(it)?.name }
    val (title, body) = when (week.narrative) {
        "reversing" -> R.string.forge_ageless_n_reversing to helper?.let { stringResource(R.string.forge_ageless_b_reversing, it) }
        "youngerSteady" -> R.string.forge_ageless_n_younger_steady to helper?.let { stringResource(R.string.forge_ageless_b_younger_steady, it) }
        "youngerAccelerating" -> R.string.forge_ageless_n_younger_acc to lever?.let { stringResource(R.string.forge_ageless_b_younger_acc, it) }
        "olderImproving" -> R.string.forge_ageless_n_older_improving to lever?.let { stringResource(R.string.forge_ageless_b_older_improving, it) }
        else -> R.string.forge_ageless_n_older_acc to lever?.let { stringResource(R.string.forge_ageless_b_older_acc, it) }
    }
    AgelessCard {
        Text(StudioText.t("%@ instead of %@ years", ageLessYears(week.age), ageLessYears(week.actualAge)),
             style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.textSecondary)
        Text(stringResource(title), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
        Text(body ?: stringResource(R.string.forge_ageless_b_filling), style = Forge.type.body, color = Forge.colors.textSecondary)
        Text(if (isLatest) stringResource(R.string.forge_al_based, week.coveredDays)
             else stringResource(R.string.forge_al_week_based, week.label, week.coveredDays),
             style = Forge.type.caption, color = Forge.colors.textTertiary)
    }
}

/** Every measure with the years it adds or takes off, largest first, each opening its own page. */
@Composable
private fun DriversCard(output: CoreAgeLess.Output, week: CoreAgeLess.Week, onOpen: (String) -> Unit) {
    val colors = Forge.colors
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        Column(Modifier.padding(vertical = 4.dp)) {
            week.ranked.forEachIndexed { i, d ->
                val measure = output.measure(d.component) ?: return@forEachIndexed
                val years = d.years ?: 0.0
                if (i > 0) Box(Modifier.padding(horizontal = 14.dp).fillMaxWidth().height(ForgeMetrics.hairline).background(colors.divider))
                val spoken = listOfNotNull(measure.name, signedYears(years), d.valueText).joinToString(", ")
                Column(Modifier.fillMaxWidth().clickable(role = Role.Button) { onOpen(d.component) }
                           .semantics(mergeDescendants = true) { contentDescription = spoken }
                           .padding(horizontal = 14.dp, vertical = 12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Row(Modifier.clearAndSetSemantics { }, verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text(measure.name, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = colors.text,
                             modifier = Modifier.weight(1f))
                        Text(signedYears(years), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = ageColor(years))
                        Icon(Icons.Rounded.ChevronRight, null, tint = colors.textTertiary, modifier = Modifier.size(18.dp))
                    }
                    d.position?.let { ForgeDriverScaleSlim(measure, it) }
                }
            }
        }
    }
}

/** iOS's `ForgeAgeLessLevers`: the next steps that take the most years off, each with its goal and its way into the plan. */
@Composable
private fun LeversCard(output: CoreAgeLess.Output, week: CoreAgeLess.Week, onGoal: (CoreAgeLess.Lever) -> Unit) {
    val colors = Forge.colors
    AgelessCard {
        AgelessLabel(StudioText.t("What would move it"))
        week.levers.forEachIndexed { i, lever ->
            if (i > 0) Box(Modifier.fillMaxWidth().height(ForgeMetrics.hairline).background(colors.divider))
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Box(Modifier.size(28.dp).background(colors.charge.copy(alpha = AGELESS_WASH), CircleShape), contentAlignment = Alignment.Center) {
                    Text((i + 1).toString(), style = Forge.type.subhead.copy(fontWeight = FontWeight.Bold), color = colors.chargeInk)
                }
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(output.measure(lever.component)?.name ?: "", style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = colors.text)
                    Text(stringResource(R.string.forge_join_arrow, lever.currentText, lever.nextText), style = Forge.type.captionNumber,
                         color = colors.textSecondary)
                    LeverActions(lever, onGoal)
                }
                LeverYears(lever)
            }
        }
    }
}

/** The goal that sets a next step, or the one already running, beside its way into the training plan. */
@OptIn(androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
@Composable
internal fun LeverActions(lever: CoreAgeLess.Lever, onGoal: (CoreAgeLess.Lever) -> Unit, plan: Boolean = true) {
    val colors = Forge.colors
    androidx.compose.foundation.layout.FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp),
                                               verticalArrangement = Arrangement.spacedBy(6.dp)) {
        val label = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold)
        if (lever.goalId != null) {
            Row(Modifier.heightIn(min = 30.dp).clickable(role = Role.Button) { onGoal(lever) }.padding(vertical = 4.dp),
                verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Rounded.ChevronRight, null, tint = colors.textSecondary, modifier = Modifier.size(16.dp))
                Text(lever.goalWords.orEmpty(), style = label, color = colors.textSecondary)
            }
        } else if (lever.goal != null) {
            Row(Modifier.heightIn(min = 30.dp).background(colors.charge.copy(alpha = AGELESS_WASH), CircleShape)
                    .clickable(role = Role.Button) { onGoal(lever) }.padding(horizontal = 10.dp, vertical = 4.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                Icon(com.noop.ui.forge.studio.studioSymbol("flag.fill"), null, tint = colors.chargeInk, modifier = Modifier.size(14.dp))
                Text(StudioText.t("Set as goal"), style = label, color = colors.chargeInk)
            }
        }
        if (plan) com.noop.ui.forge.studio.ForgeAgeLessPlanButton(lever.component)
    }
}

@Composable
internal fun LeverYears(lever: CoreAgeLess.Lever) {
    Column(horizontalAlignment = Alignment.End) {
        Text(signedNumber(lever.years), style = Forge.type.title2.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.goodInk)
        Text(StudioText.t("years"), style = Forge.type.caption, color = Forge.colors.textTertiary)
    }
}

/** The other question next to the age: how fit the body is, which is a measure and not an age. */
@Composable
private fun FitnessQuestion(vo2: Double) {
    AgelessCard {
        AgelessLabel(StudioText.t("A different question"))
        Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(ageLessNumber(vo2, 0), style = Forge.type.title1.copy(fontSize = ForgeDisplaySize.largeTitle, fontWeight = FontWeight.Bold),
                 color = Forge.colors.text)
            Text(StudioText.t("fitness (VO₂max)"), style = Forge.type.caption, color = Forge.colors.textSecondary,
                 modifier = Modifier.padding(bottom = 6.dp))
        }
        Text(StudioText.t("How much oxygen your body can use is a measure of fitness. It is one of the things that moves your age, not an age of its own."),
             style = Forge.type.body, color = Forge.colors.textSecondary)
    }
}

/** The AgeLess age week by week against the dashed actual age; held, a week is read; a tap picks the week the page shows. */
@Composable
private fun OverTimeCard(weeks: List<CoreAgeLess.Week>, shown: Int, onPick: (Int) -> Unit) {
    val colors = Forge.colors
    val actual = weeks[shown].actualAge
    val values = weeks.map { it.age } + actual
    val lo = kotlin.math.floor(values.min()) - 1
    val hi = kotlin.math.ceil(values.max()) + 1
    val tint = ageTint(weeks[shown].age - actual)
    val ruler = colors.textSecondary
    val surface = colors.surface
    val grid = colors.divider
    val axis = Forge.type.caption.copy(fontSize = ForgeDisplaySize.caption2, color = colors.textSecondary)
    val measurer = rememberTextMeasurer()
    val label = stringResource(R.string.forge_al_chart_label)
    val picked = weeks[shown].label + ", " + ageLessYears(weeks[shown].age)
    // The axis on the leading side, clear of the newest week's dot.
    val gutter = 30.dp
    val edge = 8.dp
    fun place(x: Float, width: Float, left: Float, right: Float): Int =
        if (weeks.size == 1) 0
        else (((x - left) / (width - left - right).coerceAtLeast(1f)) * (weeks.size - 1)).roundToInt().coerceIn(0, weeks.lastIndex)
    AgelessCard {
        val reader = rememberChartReader(weeks)
        ForgeChartReadout(reader, shown) { i -> weeks.getOrNull(i)?.let { ChartReading(ageLessYears(it.age), it.label) } }
        val density = androidx.compose.ui.platform.LocalDensity.current
        val leftPx = with(density) { gutter.toPx() }
        val edgePx = with(density) { edge.toPx() }
        fun x(i: Int, width: Float) = leftPx + (width - leftPx - edgePx) * (if (weeks.size == 1) 0.5f else i / (weeks.size - 1f))
        fun y(v: Double, height: Float) = ((hi - v) / (hi - lo)).toFloat() * height
        Canvas(Modifier.fillMaxWidth().height(140.dp)
                .forgeChartReading(reader, weeks.size) { at, size -> place(at.x, size.width.toFloat(), leftPx, edgePx) }
                .forgeChartMark(reader) { i -> weeks.getOrNull(i)?.let { ChartMark(x(i, size.width), y(it.age, size.height), tint) } }
                // The drag for a reader who cannot see where to touch: TalkBack's up and down step through the weeks.
                .semantics {
                    stateDescription = picked
                    if (weeks.size > 1) {
                        progressBarRangeInfo = ProgressBarRangeInfo(shown.toFloat(), 0f..weeks.lastIndex.toFloat(), (weeks.size - 2).coerceAtLeast(0))
                        setProgress { onPick(it.roundToInt().coerceIn(0, weeks.lastIndex)); true }
                    }
                }
                .spokenChart(label, weeks.map { it.age }, ChartFigure.Number(1))
                .pointerInput(weeks.size) { detectTapGestures { onPick(place(it.x, size.width.toFloat(), leftPx, edgePx)) } }) {
            ForgeChart.ticks(lo, hi).forEach { v ->
                forgeGridLine(grid, y(v, size.height), left = leftPx)
                val l = measurer.measure(ageLessNumber(v, 0), axis)
                drawText(l, topLeft = Offset(0f, (y(v, size.height) - l.size.height / 2f).coerceIn(0f, maxOf(0f, size.height - l.size.height))))
            }
            drawLine(ruler, Offset(leftPx, y(actual, size.height)), Offset(size.width, y(actual, size.height)), 1.5.dp.toPx(),
                     pathEffect = PathEffect.dashPathEffect(floatArrayOf(5.dp.toPx(), 4.dp.toPx())))
            val at = weeks.mapIndexed { i, wk -> Offset(x(i, size.width), y(wk.age, size.height)) }
            forgeTrendLine(at, tint, surface, floor = null, end = false)
            // One dot: the week whose figures stand above, the newest until another is picked.
            forgeDot(at[shown], tint, surface)
        }
        if (weeks.size > 1) {
            Row(Modifier.fillMaxWidth().padding(start = gutter).clearAndSetSemantics { }, horizontalArrangement = Arrangement.SpaceBetween) {
                listOf(weeks.first(), weeks.last()).forEach { Text(it.label, style = Forge.type.caption, color = colors.textSecondary) }
            }
            val change = weeks[shown].age - weeks.first().age
            AgelessChip(if (abs(change) < 0.05) StudioText.t("No change since %@", weeks.first().label)
                        else StudioText.t("%@ since %@", signedYears(change), weeks.first().label), ageColor(change), ageTint(change))
        }
        Text(StudioText.t("Dashed: your actual age. Hold to read, tap to show another week."), style = Forge.type.caption, color = colors.textSecondary)
    }
}

/** The cards that lead to the page, with their heading and chevron. */
@Composable
private fun AgeLessEntry(onOpen: () -> Unit, wash: Color? = null, content: @Composable () -> Unit) {
    val colors = Forge.colors
    ForgeCard(Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onOpen), contentPadding = ForgeMetrics.space4, wash = wash) {
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Icon(Icons.Rounded.HourglassBottom, null, tint = colors.text, modifier = Modifier.size(18.dp))
                Text(stringResource(R.string.forge_ageless_title), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold),
                     color = colors.text, modifier = Modifier.weight(1f))
                Icon(Icons.Rounded.ChevronRight, null, tint = colors.textTertiary, modifier = Modifier.size(18.dp))
            }
            content()
        }
    }
}

/**
 * iOS's `ForgeAgeLessHero`, the way in from Health: the small ring with the aging speed beside it, or what the first age
 * still waits for. [output] is null while the week is read.
 */
@Composable
internal fun ForgeAgeLessHealthCard(output: CoreAgeLess.Output?, onOpen: () -> Unit) {
    val week = output?.weeks?.lastOrNull()
    AgeLessEntry(onOpen, wash = week?.let { ageTint(it.age - it.actualAge) }) {
        when {
            week != null -> LargeTextTiles(gap = 8.dp, alignment = Alignment.CenterVertically) { beside ->
                // The figure stands inside the ring, which does not grow with the text.
                FixedTextSize { ForgeAgeEmber(week, Modifier.width(150.dp), compact = true) }
                Column(beside, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    week.pace?.let {
                        Text(StudioText.t("Aging speed"), style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.textSecondary)
                        Text(paceText(it), color = if (it < 1) Forge.colors.goodInk else Forge.colors.effortInk,
                             style = Forge.type.title1.copy(fontSize = ForgeDisplaySize.largeTitle, fontWeight = FontWeight.Light, fontFeatureSettings = "tnum"))
                        Text(paceState(week.paceClass), style = Forge.type.caption, color = Forge.colors.textSecondary)
                    }
                    Text(StudioText.t("%@ instead of %@ years", ageLessYears(week.age), ageLessYears(week.actualAge)),
                         style = Forge.type.caption, color = Forge.colors.textSecondary, modifier = Modifier.padding(top = 4.dp))
                }
            }
            else -> AgeLessBuilding(output?.building)
        }
    }
}

/**
 * iOS's `ForgeAgeLessSummary`: the top of the AgeLess page on one age line, opening the page. Today's wide AgeLess card
 * draws it; without a week it still opens the page, which says what is missing. [output] is null while the week is read.
 */
@Composable
internal fun ForgeAgeLessSummary(output: CoreAgeLess.Output?, onOpen: () -> Unit) {
    val colors = Forge.colors
    val week = output?.weeks?.lastOrNull()
    AgeLessEntry(onOpen) {
        if (week != null) {
            Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                Text(ageLessYears(week.age), style = Forge.type.title1.copy(fontSize = ForgeDisplaySize.largeTitle, fontWeight = FontWeight.Bold),
                     color = ageColor(week.age - week.actualAge))
                Text(StudioText.t("AgeLess age · actual %@", ageLessYears(week.actualAge)), style = Forge.type.caption,
                     color = colors.textSecondary, modifier = Modifier.padding(bottom = 6.dp))
            }
            ForgeAgeLine(week.actualAge, week.age, week.projectedAge, Modifier.fillMaxWidth().height(70.dp))
            week.pace?.let { Text(paceSentence(week, it), style = Forge.type.caption, color = colors.textSecondary) }
        } else if (output == null) {
            ForgeLinesLoading()
        } else {
            Text(stringResource(R.string.forge_al_health_age), style = Forge.type.caption, color = colors.textSecondary)
        }
    }
}

/**
 * iOS's `ForgeAgeLine`: one axis with the actual age and the AgeLess age as dots, the gap between them shaded and
 * named, and a dashed ring where six more months at the current pace lead.
 */
@Composable
internal fun ForgeAgeLine(actual: Double, age: Double, projected: Double?, modifier: Modifier) {
    val colors = Forge.colors
    val younger = age <= actual
    val tint = ageTint(age - actual)
    val ink = ageColor(age - actual)
    val points = listOfNotNull(actual, age, projected)
    val lo = points.min() - 1.5
    val hi = points.max() + 1.5
    val gapText = if (younger) stringResource(R.string.forge_al_years_younger, ageLessYears(actual - age))
                  else stringResource(R.string.forge_al_years_older, ageLessYears(age - actual))
    val actualWord = stringResource(R.string.forge_al_actual)
    val sixMonths = stringResource(R.string.forge_al_in_6_months)
    val measurer = rememberTextMeasurer()
    val gapStyle = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold, color = ink)
    val smallStyle = Forge.type.caption.copy(fontSize = ForgeDisplaySize.caption2, color = colors.textSecondary)
    val track = colors.inset
    val card = colors.surface
    val secondary = colors.textSecondary
    Canvas(modifier) {
        val w = size.width
        fun x(v: Double) = ((v - lo) / (hi - lo)).toFloat() * w
        val mid = 30.dp.toPx()
        drawRoundRect(track, topLeft = Offset(0f, mid - 3.dp.toPx()), size = Size(w, 6.dp.toPx()), cornerRadius = CornerRadius(3.dp.toPx()))
        val left = minOf(x(actual), x(age))
        drawRoundRect(tint.copy(alpha = 0.35f), topLeft = Offset(left, mid - 7.dp.toPx()),
                      size = Size(maxOf(6.dp.toPx(), abs(x(actual) - x(age))), 14.dp.toPx()), cornerRadius = CornerRadius(7.dp.toPx()))
        projected?.let {
            drawCircle(tint, 7.dp.toPx(), Offset(x(it), mid),
                       style = Stroke(2.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 3.dp.toPx()))))
        }
        drawCircle(card, 10.dp.toPx(), Offset(x(actual), mid))
        drawCircle(secondary, 8.5.dp.toPx(), Offset(x(actual), mid), style = Stroke(3.dp.toPx()))
        drawCircle(card, 12.dp.toPx(), Offset(x(age), mid))
        drawCircle(tint, 9.dp.toPx(), Offset(x(age), mid))
        val gapLayout = measurer.measure(gapText, gapStyle)
        val gx = ((x(actual) + x(age)) / 2).coerceIn(60.dp.toPx(), w - 60.dp.toPx()) - gapLayout.size.width / 2
        drawText(gapLayout, topLeft = Offset(gx, 6.dp.toPx() - gapLayout.size.height / 2))
        val actualLayout = measurer.measure(actualWord, smallStyle)
        drawText(actualLayout, topLeft = Offset(x(actual) - actualLayout.size.width / 2, mid + 24.dp.toPx() - actualLayout.size.height / 2))
        projected?.let {
            val crowded = abs(x(it) - x(actual)) < 80.dp.toPx()
            val l = measurer.measure(sixMonths, smallStyle)
            val px = x(it).coerceIn(36.dp.toPx(), w - 36.dp.toPx()) - l.size.width / 2
            drawText(l, topLeft = Offset(px, mid + (if (crowded) 38 else 24).dp.toPx() - l.size.height / 2))
        }
    }
}

internal fun ageLessNumber(v: Double, digits: Int): String =
    NumberFormat.getNumberInstance(Locale.getDefault()).apply { minimumFractionDigits = digits; maximumFractionDigits = digits }.format(v)

internal fun ageLessYears(v: Double): String = ageLessNumber(v, 1)

/** "−0.9" or "+1.2": a signed figure where the unit stands beside it. */
internal fun signedNumber(v: Double): String = ageLessYears(abs(v)).let { if (abs(v) < 0.05) it else if (v < 0) "−$it" else "+$it" }

@Composable
internal fun signedYears(v: Double): String = when {
    abs(v) < 0.05 -> stringResource(R.string.forge_ageless_yrs, ageLessYears(abs(v)))
    v < 0 -> stringResource(R.string.forge_ageless_yrs_minus, ageLessYears(abs(v)))
    else -> stringResource(R.string.forge_ageless_yrs_plus, ageLessYears(v))
}
