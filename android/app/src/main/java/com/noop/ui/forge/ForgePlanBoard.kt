package com.noop.ui.forge

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AccessibilityNew
import androidx.compose.material.icons.rounded.ArrowOutward
import androidx.compose.material.icons.rounded.CalendarMonth
import androidx.compose.material.icons.rounded.Check
import androidx.compose.ui.unit.sp
import androidx.compose.material.icons.rounded.EventRepeat
import androidx.compose.material.icons.rounded.Scale
import androidx.compose.material.icons.rounded.CenterFocusStrong
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.DirectionsRun
import androidx.compose.material.icons.rounded.DirectionsWalk
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.FitnessCenter
import androidx.compose.material.icons.rounded.Flag
import androidx.compose.material.icons.rounded.Home
import androidx.compose.material.icons.rounded.Layers
import androidx.compose.material.icons.rounded.Healing
import androidx.compose.material.icons.rounded.LocationCity
import androidx.compose.material.icons.rounded.MonitorHeart
import androidx.compose.material.icons.rounded.Park
import androidx.compose.material.icons.rounded.Place
import androidx.compose.material.icons.rounded.PushPin
import androidx.compose.material.icons.rounded.Restaurant
import androidx.compose.material.icons.rounded.Schedule
import androidx.compose.material.icons.rounded.SwapHoriz
import androidx.compose.material.icons.rounded.TrackChanges
import androidx.compose.material.icons.rounded.TrendingDown
import androidx.compose.material.icons.rounded.TrendingFlat
import androidx.compose.material.icons.rounded.TrendingUp
import androidx.compose.material.icons.rounded.SyncAlt
import androidx.compose.material3.Icon
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.core.CorePlans
import com.noop.core.CoreTrainingFlagship
import com.noop.ui.NoopPrefs
import kotlinx.coroutines.launch
import org.json.JSONObject

/**
 * "Build a plan" (strength planner, 2026-12-07): a few cards, then the plan as a board that every answer rebuilds,
 * the iPhone's `TrainingPlanBuilderView`. The path, the plan, the reasons and the words all come from the core
 * (`plans.intake`, `plans.build`, `plans.boardTexts`); this file only draws them.
 */
@Composable
internal fun ForgePlanBuilder(onBack: () -> Unit, onSaved: (String) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val prefs = remember(context) { NoopPrefs.of(context) }
    val usualEquipment = remember { com.noop.core.CoreTraining.effectiveEquipment(context).toList() }
    val profiles = remember { prefs.getString("training.equipmentProfiles", null) }
    val detailed = remember { (prefs.getString("training.detailMode", null) ?: "detailed") == "detailed" }
    val accent = ForgeTokens.StrandPalette.forgeTrainingAccent.resolve()

    var t by remember { mutableStateOf<Map<String, String>>(emptyMap()) }
    var intake by remember { mutableStateOf<CorePlans.Intake?>(null) }
    var step by remember { mutableIntStateOf(0) }
    val a = remember { BoardAnswers() }
    var answers by remember { mutableStateOf(a) }
    var preview by remember { mutableStateOf<CorePlans.Preview?>(null) }
    var revision by remember { mutableIntStateOf(0) }
    var busy by remember { mutableStateOf(false) }
    var lever by remember { mutableStateOf<String?>(null) }
    var swapping by remember { mutableStateOf<CorePlans.PreviewEntry?>(null) }

    LaunchedEffect(Unit) {
        t = core(context) { CorePlans.boardTexts() }
        val safety = CoreTrainingFlagship.safetyAnswers(context)
        val path = core(context) {
            CorePlans.intake(equipmentKnown = usualEquipment.isNotEmpty(), healthAnswered = safety.knownCondition != null,
                             hasEatingPlan = prefs.getString("food.plan", null) != null, detailed = detailed,
                             muscleIds = BOARD_MUSCLE_IDS)
        }
        intake = path
        path?.let {
            answers = answers.copy(days = it.daysPerWeek, minutes = it.minutes, experience = it.experience,
                                   knownCondition = safety.knownCondition, pulseMedication = safety.pulseMedication)
        }
        revision++
    }
    // Every answer rebuilds the plan through the core.
    LaunchedEffect(revision, answers) {
        if (intake == null) return@LaunchedEffect
        val x = answers
        preview = core(context) {
            CorePlans.build(x.days, equipment = usualEquipment, experience = x.experience, emphasis = x.emphasis,
                            minutes = x.minutes, weightStepKg = x.weightStepKg ?: TrainingStepPrefs.weightIncrementKg(context),
                            blockWeeks = x.blockWeeks, goal = x.goal, dueDay = x.dueDay?.toString(),
                            important = x.important, cue = x.cue, place = x.place, focus = x.focus,
                            spare = x.spare.toList(), pins = x.pins, equipmentProfiles = profiles ?: "{}")
        }
    }

    val path = intake
    val cards = path?.cards.orEmpty()
    val onBoard = path != null && step >= cards.size
    fun tx(key: String) = t[key] ?: ""
    fun fmt(key: String, n: Int, m: Int = 0) = tx(key).replace("9001", "$n").replace("9002", "$m")

    BackHandler {
        when {
            lever != null -> lever = null
            swapping != null -> swapping = null
            step > 0 -> step--
            else -> onBack()
        }
    }

    fun save(follow: Boolean) {
        val x = answers
        scope.launch {
            busy = true
            val result = core(context) {
                CorePlans.build(x.days, equipment = usualEquipment, experience = x.experience, emphasis = x.emphasis,
                                minutes = x.minutes, weightStepKg = x.weightStepKg ?: TrainingStepPrefs.weightIncrementKg(context),
                                blockWeeks = x.blockWeeks, goal = x.goal, dueDay = x.dueDay?.toString(),
                                important = x.important, cue = x.cue, place = x.place, focus = x.focus,
                                spare = x.spare.toList(), pins = x.pins, equipmentProfiles = profiles ?: "{}",
                                save = true, activate = follow)
            }
            if (result != null) {
                // Health answers and the eating goal are written only now, as on the iPhone.
                x.knownCondition?.let { v ->
                    core(context) { CoreTrainingFlagship.updateSafety(context, JSONObject().put("action", "knownCondition").put("value", v)) }
                }
                x.pulseMedication?.let { v ->
                    core(context) { CoreTrainingFlagship.updateSafety(context, JSONObject().put("action", "pulseMedication").put("value", v)) }
                }
                val eat = x.eating
                if (eat != null && cards.contains("nutrition")) {
                    val weight = dietPerson(context).weightKg.takeIf { it > 0 }
                    core(context) { CorePlans.eatingGoal(eat, prefs.getString("food.plan", null), weight) }
                        ?.let { prefs.edit().putString("food.plan", it).apply() }
                }
                val id = core(context) { CorePlans.snapshot() }?.plans?.lastOrNull { it.title == result.title }?.id
                busy = false
                if (id != null) onSaved(id) else onBack()
            } else busy = false
        }
    }

    Column(Modifier.fillMaxSize()) {
        Column(Modifier.weight(1f).fillMaxWidth().statusBarsPadding().verticalScroll(rememberScrollState())
                   .padding(horizontal = ForgeMetrics.screenPadding).padding(bottom = ForgeMetrics.space4),
               verticalArrangement = Arrangement.spacedBy(ForgeMetrics.gap)) {
            PageTitle(if (onBoard) tx("board_title") else tx("build_title"), onBack)
            if (path == null) return@Column
            if (!onBoard) {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
                    cards.indices.forEach { i ->
                        Box(Modifier.weight(1f).height(4.dp)
                                .background(if (i <= step) accent else Forge.colors.surface, CircleShape))
                    }
                }
                AnimatedContent(targetState = step, label = "card",
                                transitionSpec = {
                                    (slideInHorizontally { it / 3 } + fadeIn()) togetherWith
                                        (slideOutHorizontally { -it / 3 } + fadeOut())
                                }) { s ->
                    val card = cards.getOrNull(s) ?: return@AnimatedContent
                    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space5)) {
                        CardHead(card, tx("card.$card.title"), tx("card.$card.line"), accent)
                        CardContent(card, answers, t, path, accent) { answers = it }
                    }
                }
            } else {
                Levers(path.levers, answers, t, accent) { lever = it }
                val shown = preview
                // The weekday each session falls on, as the iPhone's column heads show it.
                var weekdays by remember { mutableStateOf<List<Int>>(emptyList()) }
                LaunchedEffect(shown?.routines?.size, answers.emphasis) {
                    val n = shown?.routines?.size ?: 0
                    weekdays = if (n == 0) emptyList() else core(context) { CorePlans.weekShape(n, answers.emphasis) }.map { it.first }
                }
                if (shown == null || shown.routines.isEmpty()) {
                    if (shown == null && revision > 0) Text(tx("no_plan"), style = Forge.type.subhead,
                                                            color = ForgeTokens.Color.systemRed.resolve())
                } else {
                    Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                        shown.routines.forEachIndexed { i, routine ->
                            DayColumn(routine, weekdays.getOrNull(i), fmt("minutes", routine.minutes), t, accent) { swapping = it }
                        }
                    }
                    PlanReviewCard(shown.review, emptyMap(), shown.volumeRange, shown.volumeNote)
                    PanelButton(tx("save_and_start"), Icons.Rounded.Check) { if (!busy) save(true) }
                    PanelButton(tx("save_only"), Icons.Rounded.PushPin) { if (!busy) save(false) }
                    Text(tx("save_note"), style = Forge.type.caption, color = Forge.colors.textSecondary)
                }
            }
        }
        if (path != null && !onBoard) {
            val shown = preview
            Column(Modifier.fillMaxWidth().background(Forge.colors.surface).navigationBarsPadding()
                       .padding(horizontal = ForgeMetrics.space5, vertical = ForgeMetrics.space3),
                   verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                AnimatedVisibility(step >= path.planVisibleAfter && shown != null && shown.routines.isNotEmpty()) {
                    val count = shown?.routines?.sumOf { it.entries.size } ?: 0
                    Row(verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                        Icon(Icons.Rounded.Layers, contentDescription = null, tint = accent, modifier = Modifier.size(22.dp))
                        Text(fmt("plan_so_far", shown?.routines?.size ?: 0, count), style = Forge.type.subhead,
                             fontWeight = FontWeight.SemiBold, color = Forge.colors.text)
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                    if (step > 0) BoardButton(tx("back_button"), filled = false, accent, Modifier) { step-- }
                    BoardButton(if (step == cards.size - 1) tx("show_plan") else tx("next"), filled = true, accent,
                                Modifier.weight(1f)) { step++ }
                }
            }
        }
    }

    lever?.let { l ->
        val leverTitle = tx("lever.$l.title")
        ForgeSheet(onDismiss = { lever = null }, title = leverTitle) {
            LeverEditor(l, answers, t, path, accent) { answers = it }
        }
    }
    swapping?.let { entry ->
        ForgeSheet(onDismiss = { swapping = null }, title = tx("swap_title")) {
            SwapList(entry, usualEquipment, t, accent) { chosen ->
                val pattern = entry.pattern
                val occurrence = entry.occurrence
                if (pattern != null && occurrence != null) {
                    answers = answers.copy(pins = answers.pins.filterNot { it.pattern == pattern && it.occurrence == occurrence } +
                        CorePlans.Pin(pattern, occurrence, chosen))
                }
                swapping = null
            }
        }
    }
}

/** The answers the board is built from, the iPhone's `PlanBuilderState`. */
internal data class BoardAnswers(
    val days: Int = 3, val minutes: Int = 60, val experience: String = "beginner", val emphasis: String = "balanced",
    val blockWeeks: Int? = null, val weightStepKg: Double? = null, val goal: String = "stronger",
    val dueDay: java.time.LocalDate? = null, val important: Boolean = false, val cue: String? = null,
    val place: String? = null, val focus: List<String> = emptyList(), val spare: Set<String> = emptySet(),
    val pins: List<CorePlans.Pin> = emptyList(), val knownCondition: Boolean? = null,
    val pulseMedication: Boolean? = null, val eating: String? = "maintain",
)

/** The muscle ids the figure draws; the core says which region each belongs to (`plans.intake`). */
private val BOARD_MUSCLE_IDS = listOf(
    "chest", "upper_chest", "lower_chest", "serratus", "front_delts", "side_delts", "rear_delts", "rotator_cuff",
    "triceps", "biceps", "forearms", "lats", "upper_back", "rhomboids", "traps", "upper_traps", "lower_traps",
    "lower_back", "abdominals", "upper_abs", "lower_abs", "obliques", "quadriceps", "inner_quadriceps",
    "outer_quadriceps", "hamstrings", "glutes", "abductors", "hip_flexors", "adductors", "calves", "tibialis",
)

private val GOALS = listOf("stronger", "muscle", "healthy", "sport", "everyday")
private val PLACES = listOf("gym", "home", "outside")
private val REGIONS = listOf("chest", "back", "shoulders", "arms", "core", "legs")
private val SPOTS = listOf("shoulder", "elbow", "wrist", "lowerBack", "hip", "knee", "ankle")
private val EATING = listOf("lose", "maintain", "gain", "recomp")
private val MINUTE_STEPS = listOf(20, 30, 45, 60, 75, 90, 120)

private fun cardIcon(card: String): ImageVector = when (card) {
    "goal" -> Icons.Rounded.TrackChanges
    "week" -> Icons.Rounded.CalendarMonth
    "place" -> Icons.Rounded.Place
    "body" -> Icons.Rounded.AccessibilityNew
    "health" -> Icons.Rounded.MonitorHeart
    else -> Icons.Rounded.Restaurant
}

/** The lever chips' icons, as iOS `PlanBoardText.symbol(_ lever:)`. */
private fun leverIcon(lever: String): ImageVector = when (lever) {
    "days" -> Icons.Rounded.CalendarMonth
    "minutes" -> Icons.Rounded.Schedule
    "goal" -> Icons.Rounded.TrackChanges
    "place" -> Icons.Rounded.Place
    "body" -> Icons.Rounded.AccessibilityNew
    "experience" -> Icons.Rounded.TrendingUp
    "emphasis" -> Icons.Rounded.CenterFocusStrong
    "block" -> Icons.Rounded.Layers
    "weightStep" -> Icons.Rounded.Scale
    "ifThen" -> Icons.Rounded.EventRepeat
    else -> Icons.Rounded.Flag
}

private fun goalIcon(goal: String): ImageVector = when (goal) {
    "stronger" -> Icons.Rounded.FitnessCenter
    "muscle" -> Icons.Rounded.AccessibilityNew
    "healthy" -> Icons.Rounded.Favorite
    "sport" -> Icons.Rounded.DirectionsRun
    else -> Icons.Rounded.DirectionsWalk
}

private fun placeIcon(place: String): ImageVector = when (place) {
    "gym" -> Icons.Rounded.LocationCity
    "home" -> Icons.Rounded.Home
    else -> Icons.Rounded.Park
}

private fun eatingIcon(goal: String): ImageVector = when (goal) {
    "lose" -> Icons.Rounded.TrendingDown
    "gain" -> Icons.Rounded.TrendingUp
    "recomp" -> Icons.Rounded.SyncAlt
    else -> Icons.Rounded.TrendingFlat
}

@Composable
private fun CardHead(card: String, title: String, line: String, accent: Color) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space4)) {
        Box(Modifier.size(64.dp).background(accent, CircleShape), contentAlignment = Alignment.Center) {
            Icon(cardIcon(card), contentDescription = null, tint = Color.White, modifier = Modifier.size(30.dp))
        }
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
            Text(title, style = Forge.type.title2, color = Forge.colors.text)
            Text(line, style = Forge.type.subhead, color = Forge.colors.textSecondary)
        }
    }
}

@Composable
private fun CardContent(card: String, a: BoardAnswers, t: Map<String, String>, path: CorePlans.Intake, accent: Color,
                        change: (BoardAnswers) -> Unit) {
    fun tx(key: String) = t[key] ?: ""
    fun fmt(key: String, n: Int) = tx(key).replace("9001", "$n")
    when (card) {
        "goal" -> TileGrid(GOALS) { g ->
            ChoiceTile(goalIcon(g), tx("goal.$g"), null, a.goal == g, accent, Modifier.weight(1f)) {
                change(a.copy(goal = g, emphasis = when (g) { "stronger" -> "strength"; "muscle" -> "hypertrophy"; else -> "balanced" },
                              eating = if (g == "muscle") "gain" else "maintain"))
            }
        }
        "week" -> Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space5)) {
            val daysLine = tx("days_a_week." + a.days)
            Text(daysLine, style = Forge.type.headline, color = Forge.colors.text)
            Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                (2..6).forEach { n ->
                    Box(Modifier.weight(1f).heightIn(min = 48.dp)
                            .background(if (a.days == n) accent else Forge.colors.surface, RoundedCornerShape(12.dp))
                            .clickable { change(a.copy(days = n)) }
                            .semantics { selected = a.days == n; role = Role.Button },
                        contentAlignment = Alignment.Center) {
                        Text(n.toString(), style = Forge.type.title2, color = if (a.days == n) Color.White else Forge.colors.text)
                    }
                }
            }
            WeekDaysStrip(a.days, a.emphasis, accent)
            Text(fmt("minutes_each", a.minutes), style = Forge.type.headline, color = Forge.colors.text)
            // Seven equal steps across the width, as on the iPhone.
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
                MINUTE_STEPS.forEach { m ->
                    Box(Modifier.weight(1f).heightIn(min = 44.dp)
                            .background(if (a.minutes == m) accent else Forge.colors.surface, CircleShape)
                            .clickable { change(a.copy(minutes = m)) }
                            .semantics { selected = a.minutes == m; role = Role.Button },
                        contentAlignment = Alignment.Center) {
                        Text(m.toString(), style = Forge.type.subhead, fontWeight = FontWeight.SemiBold,
                             color = if (a.minutes == m) Color.White else Forge.colors.text)
                    }
                }
            }
        }
        "place" -> Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            PLACES.forEach { p ->
                ChoiceTile(placeIcon(p), tx("place.$p"), tx("place.$p.caption"), a.place == p, accent, Modifier.fillMaxWidth()) {
                    change(a.copy(place = p))
                }
            }
        }
        "body" -> BodyCard(a, t, path, accent, change)
        "health" -> Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space5)) {
            YesNo(tx("known_condition"), tx("known_condition_caption"), a.knownCondition, t, accent) { change(a.copy(knownCondition = it)) }
            YesNo(tx("pulse_question"), tx("pulse_caption"), a.pulseMedication, t, accent) { change(a.copy(pulseMedication = it)) }
        }
        else -> Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            TileGrid(EATING) { g ->
                ChoiceTile(eatingIcon(g), tx("eating.$g"), null, a.eating == g, accent, Modifier.weight(1f)) { change(a.copy(eating = g)) }
            }
            ChoiceTile(Icons.Rounded.Restaurant, tx("not_now"), null, a.eating == null, accent, Modifier.fillMaxWidth(), compact = true) {
                change(a.copy(eating = null))
            }
            Text(tx("eating_note"), style = Forge.type.caption, color = Forge.colors.textSecondary)
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun BodyCard(a: BoardAnswers, t: Map<String, String>, path: CorePlans.Intake, accent: Color,
                     change: (BoardAnswers) -> Unit) {
    fun tx(key: String) = t[key] ?: ""
    var side by remember { mutableStateOf("front") }
    val context = LocalContext.current
    val sex = remember { com.noop.ui.ProfileStore.from(context).sex }
    val fills = remember(a.focus) {
        BOARD_MUSCLE_IDS.filter { path.regions[it] in a.focus }.mapNotNull { MuscleMapArt.muscle(it) }.associateWith { accent }
    }
    fun toggleRegion(region: String) =
        change(a.copy(focus = if (region in a.focus) a.focus - region else a.focus + region))
    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space5)) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(tx("grow_prompt"), style = Forge.type.headline, color = Forge.colors.text, modifier = Modifier.weight(1f))
                Chip(tx("front"), side == "front", accent) { side = "front" }
                Spacer(Modifier.width(ForgeMetrics.space2))
                Chip(tx("back"), side == "back", accent) { side = "back" }
            }
            ForgeBodyMap(if (sex == "female") "female" else "male", side, fills, Modifier.fillMaxWidth().height(260.dp)) { slug ->
                val id = BOARD_MUSCLE_IDS.firstOrNull { MuscleMapArt.muscle(it) == slug } ?: return@ForgeBodyMap
                path.regions[id]?.takeIf { it in REGIONS }?.let(::toggleRegion)
            }
            FlowRow(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2),
                    verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                REGIONS.forEach { r ->
                    Chip(tx("region.$r"), r in a.focus, accent) {
                        // Turn the figure to where the chosen region shows: the back from behind.
                        if (r !in a.focus) when (r) { "back" -> side = "back"; "chest", "core" -> side = "front" }
                        toggleRegion(r)
                    }
                }
            }
        }
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            Text(tx("hurt_prompt"), style = Forge.type.headline, color = Forge.colors.text)
            FlowRow(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2),
                    verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                SPOTS.forEach { s ->
                    Chip(tx("spot.$s"), s in a.spare, accent) {
                        change(a.copy(spare = if (s in a.spare) a.spare - s else a.spare + s))
                    }
                }
            }
            Text(tx("hurt_note"), style = Forge.type.caption, color = Forge.colors.textSecondary)
        }
    }
}

@Composable
private fun YesNo(title: String, caption: String, value: Boolean?, t: Map<String, String>, accent: Color,
                  change: (Boolean) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        Text(title, style = Forge.type.headline, color = Forge.colors.text)
        Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            ChoiceTile(Icons.Rounded.Check, t["yes"] ?: "", null, value == true, accent, Modifier.weight(1f), compact = true) { change(true) }
            ChoiceTile(Icons.Rounded.Close, t["no"] ?: "", null, value == false, accent, Modifier.weight(1f), compact = true) { change(false) }
        }
        Text(caption, style = Forge.type.caption, color = Forge.colors.textSecondary)
    }
}

/** The training days of the chosen week and what each session is called, as iOS's `TrainingWeekStrip`. */
@Composable
private fun WeekDaysStrip(days: Int, emphasis: String, accent: Color) {
    val context = LocalContext.current
    var shape by remember { mutableStateOf<List<Pair<Int, String>>>(emptyList()) }
    LaunchedEffect(days, emphasis) { shape = core(context) { CorePlans.weekShape(days, emphasis) } }
    val chosen = shape.map { it.first }.toSet()
    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            java.time.DayOfWeek.entries.forEach { d ->
                val on = d.value in chosen
                Box(Modifier.weight(1f).height(40.dp)
                        .background(if (on) accent.copy(alpha = 0.18f) else Forge.colors.surface, RoundedCornerShape(10.dp))
                        .then(if (on) Modifier.border(1.dp, accent, RoundedCornerShape(10.dp)) else Modifier),
                    contentAlignment = Alignment.Center) {
                    Text(d.getDisplayName(java.time.format.TextStyle.NARROW, java.util.Locale.getDefault()),
                         style = Forge.type.caption, fontWeight = FontWeight.SemiBold,
                         color = if (on) accent else Forge.colors.textSecondary)
                }
            }
        }
        if (shape.isNotEmpty()) Text(shape.joinToString(" · ") { it.second }, style = Forge.type.caption,
                                     color = Forge.colors.textSecondary)
    }
}

/** Two tiles a row, the iPhone's two-column grid. */
@Composable
private fun TileGrid(items: List<String>, tile: @Composable androidx.compose.foundation.layout.RowScope.(String) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        items.chunked(2).forEach { row ->
            // Both tiles of a row as tall as the taller one, as on the iPhone.
            Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                row.forEach { tile(it) }
                if (row.size == 1) Spacer(Modifier.weight(1f))
            }
        }
    }
}

@Composable
private fun ChoiceTile(icon: ImageVector, title: String, caption: String?, chosen: Boolean, accent: Color,
                       modifier: Modifier, compact: Boolean = false, onClick: () -> Unit) {
    // One line, icon beside the words: for yes and no and other short answers that need no big tile (as on iOS).
    if (compact) {
        Row(modifier.heightIn(min = 56.dp)
                .background(if (chosen) accent else Forge.colors.surface, RoundedCornerShape(16.dp))
                .clickable(onClick = onClick)
                .semantics { selected = chosen; role = Role.Button }
                .padding(horizontal = ForgeMetrics.space4),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            Icon(icon, contentDescription = null, tint = if (chosen) Color.White else accent, modifier = Modifier.size(22.dp))
            Text(title, style = Forge.type.subhead, fontWeight = FontWeight.SemiBold,
                 color = if (chosen) Color.White else Forge.colors.text)
        }
        return
    }
    Column(modifier.heightIn(min = 92.dp).fillMaxHeight()
               .background(if (chosen) accent else Forge.colors.surface, RoundedCornerShape(16.dp))
               .clickable(onClick = onClick)
               .semantics { selected = chosen; role = Role.Button }
               .padding(ForgeMetrics.space4),
           verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        Icon(icon, contentDescription = null, tint = if (chosen) Color.White else accent, modifier = Modifier.size(24.dp))
        Spacer(Modifier.weight(1f, fill = false))
        Text(title, style = Forge.type.subhead, fontWeight = FontWeight.SemiBold,
             color = if (chosen) Color.White else Forge.colors.text)
        if (!caption.isNullOrEmpty()) Text(caption, style = Forge.type.caption,
                                           color = if (chosen) Color.White.copy(alpha = 0.85f) else Forge.colors.textSecondary)
    }
}

@Composable
private fun Chip(label: String, chosen: Boolean, accent: Color, icon: ImageVector? = null, onClick: () -> Unit) {
    Row(Modifier.heightIn(min = 36.dp)
            .background(if (chosen) accent else Forge.colors.surface, CircleShape)
            .clickable(onClick = onClick)
            .semantics { selected = chosen; role = Role.Button }
            .padding(horizontal = ForgeMetrics.space3),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        icon?.let { Icon(it, contentDescription = null, tint = if (chosen) Color.White else accent, modifier = Modifier.size(16.dp)) }
        Text(label, style = Forge.type.subhead, fontWeight = FontWeight.Medium,
             color = if (chosen) Color.White else Forge.colors.text)
    }
}

@Composable
private fun BoardButton(label: String, filled: Boolean, accent: Color, modifier: Modifier, onClick: () -> Unit) {
    Box(modifier.heightIn(min = 50.dp)
            .background(if (filled) accent else Forge.colors.surfaceTop, RoundedCornerShape(14.dp))
            .clickable(onClick = onClick)
            .semantics { role = Role.Button }
            .padding(horizontal = ForgeMetrics.space5),
        contentAlignment = Alignment.Center) {
        Text(label, style = Forge.type.headline, color = if (filled) Color.White else Forge.colors.text)
    }
}

/** The levers as chips with their current answer; Detailed shows every question the old form asked. */
@Composable
private fun Levers(levers: List<String>, a: BoardAnswers, t: Map<String, String>, accent: Color, open: (String) -> Unit) {
    fun tx(key: String) = t[key] ?: ""
    fun fmt(key: String, n: Int) = tx(key).replace("9001", "$n")
    Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        levers.forEach { l ->
            val value = when (l) {
                "days" -> tx("days_a_week.${a.days}")
                "minutes" -> fmt("minutes", a.minutes)
                "goal" -> tx("goal.${a.goal}")
                "place" -> a.place?.let { tx("place.$it") } ?: tx("my_equipment")
                "body" -> (a.focus.size + a.spare.size).let { n -> if (n == 0) tx("body_lever") else fmt("body_marked", n) }
                "experience" -> tx("experience.${a.experience}")
                "emphasis" -> tx("emphasis.${a.emphasis}")
                "block" -> a.blockWeeks?.let { fmt("weeks", it) } ?: tx("no_end")
                "weightStep" -> tx("lever.weightStep.title")
                "ifThen" -> a.cue?.let { tx("cue.$it") } ?: tx("when_lever")
                else -> a.dueDay?.format(java.time.format.DateTimeFormatter.ofLocalizedDate(java.time.format.FormatStyle.MEDIUM))
                    ?: tx("no_date")
            }
            Chip(value, false, accent, icon = leverIcon(l)) { open(l) }
        }
    }
}

@Composable
private fun LeverEditor(lever: String, a: BoardAnswers, t: Map<String, String>, path: CorePlans.Intake?, accent: Color,
                        change: (BoardAnswers) -> Unit) {
    fun tx(key: String) = t[key] ?: ""
    fun fmt(key: String, n: Int) = tx(key).replace("9001", "$n")
    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        when (lever) {
            "days", "minutes" -> CardContent("week", a, t, path ?: return@Column, accent, change)
            "goal" -> CardContent("goal", a, t, path ?: return@Column, accent, change)
            "place" -> CardContent("place", a, t, path ?: return@Column, accent, change)
            "body" -> BodyCard(a, t, path ?: return@Column, accent, change)
            "experience" -> listOf("beginner", "intermediate", "advanced").forEach { e ->
                ChoiceTile(Icons.Rounded.FitnessCenter, tx("experience.$e"), null, a.experience == e, accent, Modifier.fillMaxWidth()) {
                    change(a.copy(experience = e))
                }
            }
            "emphasis" -> {
                listOf("balanced", "strength", "hypertrophy", "upperBody", "lowerBody").forEach { e ->
                    ChoiceTile(Icons.Rounded.TrackChanges, tx("emphasis.$e"), null, a.emphasis == e, accent, Modifier.fillMaxWidth()) {
                        change(a.copy(emphasis = e))
                    }
                }
                Text(tx("lean_note"), style = Forge.type.caption, color = Forge.colors.textSecondary)
            }
            "block" -> {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Text(tx("run_for_weeks"), style = Forge.type.subhead, color = Forge.colors.text, modifier = Modifier.weight(1f))
                    Switch(checked = a.blockWeeks != null, onCheckedChange = { change(a.copy(blockWeeks = if (it) 8 else null)) })
                }
                a.blockWeeks?.let { w ->
                    Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2), verticalAlignment = Alignment.CenterVertically) {
                        Text(fmt("weeks_last_lighter", w), style = Forge.type.subhead, color = Forge.colors.text, modifier = Modifier.weight(1f))
                        Chip("−", false, accent) { if (w > 4) change(a.copy(blockWeeks = w - 1)) }
                        Chip("+", false, accent) { if (w < 16) change(a.copy(blockWeeks = w + 1)) }
                    }
                }
            }
            "weightStep" -> Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                listOf(0.5, 1.0, 1.25, 2.5, 5.0).forEach { kg ->
                    Chip("$kg kg", a.weightStepKg == kg, accent) { change(a.copy(weightStepKg = kg)) }
                }
            }
            "ifThen" -> {
                val cues = listOf("beforeWork", "lunchBreak", "afterWork", "evening", "weekendMorning")
                ChoiceTile(Icons.Rounded.Schedule, tx("not_yet"), null, a.cue == null, accent, Modifier.fillMaxWidth()) { change(a.copy(cue = null)) }
                cues.forEach { c ->
                    ChoiceTile(Icons.Rounded.Schedule, tx("cue.$c"), null, a.cue == c, accent, Modifier.fillMaxWidth()) { change(a.copy(cue = c)) }
                }
                Text(tx("if_then_note"), style = Forge.type.caption, color = Forge.colors.textSecondary)
            }
            else -> {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Text(tx("by_date"), style = Forge.type.subhead, color = Forge.colors.text, modifier = Modifier.weight(1f))
                    Switch(checked = a.dueDay != null, onCheckedChange = {
                        change(a.copy(dueDay = if (it) java.time.LocalDate.now().plusMonths(3) else null, important = false))
                    })
                }
                a.dueDay?.let { d ->
                    Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                        listOf(1L, 3L, 6L, 12L).forEach { m ->
                            val day = java.time.LocalDate.now().plusMonths(m)
                            Chip(day.format(java.time.format.DateTimeFormatter.ofLocalizedDate(java.time.format.FormatStyle.SHORT)),
                                 d == day, accent) { change(a.copy(dueDay = day)) }
                        }
                    }
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        Text(tx("date_matters"), style = Forge.type.subhead, color = Forge.colors.text, modifier = Modifier.weight(1f))
                        Switch(checked = a.important, onCheckedChange = { change(a.copy(important = it)) })
                    }
                }
                Text(tx("urgency_note"), style = Forge.type.caption, color = Forge.colors.textSecondary)
            }
        }
    }
}

/** One training day: its title and minutes, then a card per exercise with why it is there. */
@Composable
private fun DayColumn(routine: CorePlans.PreviewRoutine, weekday: Int?, minutes: String, t: Map<String, String>,
                      accent: Color, swap: (CorePlans.PreviewEntry) -> Unit) {
    Column(Modifier.width(290.dp)
               .background(Forge.colors.surface.copy(alpha = 0.6f), RoundedCornerShape(20.dp))
               .padding(ForgeMetrics.space4)
               .animateContentSize(),
           verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        weekday?.let { d ->
            Text(java.time.DayOfWeek.of(d).getDisplayName(java.time.format.TextStyle.FULL, java.util.Locale.getDefault())
                     .uppercase(java.util.Locale.getDefault()),
                 style = Forge.type.caption, fontWeight = FontWeight.SemiBold, color = accent, letterSpacing = 1.5.sp)
        }
        Text(routine.shownTitle, style = Forge.type.headline, color = Forge.colors.text)
        Text(minutes, style = Forge.type.caption, color = Forge.colors.textSecondary)
        routine.entries.forEach { e ->
            Row(Modifier.fillMaxWidth()
                    .background(Forge.colors.surface, RoundedCornerShape(14.dp))
                    .clickable { swap(e) }
                    .padding(ForgeMetrics.space3),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                ExerciseMusclePicture(e.exerciseId, e.primary, e.secondary, 48.dp)
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
                    Text(e.name, style = Forge.type.subhead, fontWeight = FontWeight.SemiBold, color = Forge.colors.text,
                         maxLines = 2)
                    Text(e.sets, style = Forge.type.caption, color = Forge.colors.textSecondary)
                    e.reason?.let { r ->
                        val key = "reason." + r.replace(':', '.')
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
                            Icon(when {
                                     r.startsWith("focus") -> Icons.Rounded.ArrowOutward
                                     r.startsWith("spares") -> Icons.Rounded.Healing
                                     else -> Icons.Rounded.PushPin
                                 }, contentDescription = null, tint = accent, modifier = Modifier.size(14.dp))
                            Text(t[key] ?: "", style = Forge.type.caption, fontWeight = FontWeight.SemiBold, color = accent)
                        }
                    }
                }
                Icon(Icons.Rounded.SwapHoriz, contentDescription = t["swap_title"], tint = Forge.colors.textTertiary,
                     modifier = Modifier.size(18.dp))
            }
        }
    }
}

@Composable
private fun SwapList(entry: CorePlans.PreviewEntry, equipment: List<String>, t: Map<String, String>, accent: Color,
                     choose: (String) -> Unit) {
    val context = LocalContext.current
    var options by remember { mutableStateOf<List<Pair<String, String>>>(emptyList()) }
    LaunchedEffect(entry.exerciseId) { options = core(context) { CorePlans.swapOptions(entry.exerciseId, equipment) } }
    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        SwapRow(entry.name, chosen = true, accent) { choose(entry.exerciseId) }
        Text(t["keep_note"] ?: "", style = Forge.type.caption, color = Forge.colors.textSecondary)
        Spacer(Modifier.height(ForgeMetrics.space2))
        Text(t["other_exercises"] ?: "", style = Forge.type.headline, color = Forge.colors.text)
        options.forEach { (id, name) -> SwapRow(name, chosen = false, accent) { choose(id) } }
    }
}

@Composable
private fun SwapRow(name: String, chosen: Boolean, accent: Color, onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp)
            .background(Forge.colors.surface, RoundedCornerShape(12.dp))
            .clickable(onClick = onClick)
            .padding(horizontal = ForgeMetrics.space4),
        verticalAlignment = Alignment.CenterVertically) {
        Text(name, style = Forge.type.subhead, color = Forge.colors.text, modifier = Modifier.weight(1f))
        if (chosen) Icon(Icons.Rounded.PushPin, contentDescription = null, tint = accent, modifier = Modifier.size(18.dp))
    }
}

/** A sheet for one lever or one swap, the iPhone's medium sheet. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun ForgeSheet(onDismiss: () -> Unit, title: String, content: @Composable () -> Unit) {
    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
                     containerColor = Forge.colors.canvas) {
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState())
                   .padding(horizontal = ForgeMetrics.space5).padding(bottom = ForgeMetrics.space8),
               verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space4)) {
            Text(title, style = Forge.type.title2, color = Forge.colors.text)
            content()
        }
    }
}
