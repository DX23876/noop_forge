package com.noop.ui.forge

import com.noop.ui.legibleText
import com.noop.ui.Palette
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.FormatListBulleted
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.automirrored.rounded.ListAlt
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Air
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.Calculate
import androidx.compose.material.icons.rounded.CalendarMonth
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.Favorite
import com.noop.ui.Dumbbell
import androidx.compose.material.icons.rounded.History
import androidx.compose.material.icons.rounded.Lightbulb
import androidx.compose.material.icons.rounded.Link
import androidx.compose.material.icons.rounded.MoreHoriz
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.Speed
import androidx.compose.material.icons.rounded.SportsGymnastics
import androidx.compose.material.icons.rounded.Star
import androidx.compose.material.icons.rounded.Timer
import androidx.compose.material.icons.rounded.TrackChanges
import androidx.compose.material.icons.rounded.Tune
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.positionInParent
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.composed
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.noop.NoopApplication
import com.noop.R
import com.noop.analytics.Sport
import com.noop.analytics.WorkoutSport
import com.noop.core.CoreGoals
import com.noop.core.CoreGymCoach
import com.noop.core.CoreInput
import com.noop.core.CorePrefs
import com.noop.core.CoreRead
import com.noop.core.CoreStrengthRound
import com.noop.core.CoreTraining
import com.noop.core.CoreWorkoutDetail
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import com.noop.ui.LiveWorkoutScreen
import com.noop.ui.NoopPrefs
import com.noop.ui.RecentSportsPrefs
import com.noop.ui.StartWorkoutSheet
import com.noop.ui.legibleOnWash
import com.noop.ui.rememberRequestLocation
import com.noop.ui.solidButtonColors
import com.noop.ui.sportIcon
import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.time.format.TextStyle
import java.util.Locale
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlin.math.roundToInt
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

/** Runs [block] on the IO dispatcher with the core's store open. */
internal suspend fun <T> core(context: android.content.Context, block: () -> T): T =
    withContext(Dispatchers.IO) { CoreRead.open(context); block() }

/** The same active-strap dismissal spans supplied to the daily core pass. */
internal suspend fun dismissedTrainingWorkouts(context: android.content.Context): List<String> {
    val app = context.applicationContext as NoopApplication
    return app.repository.dismissedDetectedUnion(app.activeDeviceId).map { "${it.startTs}:${it.endTs}" }
}

/** Keeps only the live session page across an activity recreation; [TrainingPage.Session] has nothing to save. */
private val SessionPageSaver = androidx.compose.runtime.saveable.Saver<TrainingPage?, String>(
    save = { if (it == TrainingPage.Session) "session" else null },
    restore = { if (it == "session") TrainingPage.Session else null },
)

/** What the Training tab has open over itself; one page at a time, as the Forge overlay host holds one. */
private sealed interface TrainingPage {
    data object Session : TrainingPage
    data class Routine(val routine: CoreTraining.Routine?) : TrainingPage
    data object Schedule : TrainingPage
    /** One date of this week, changed without the weekly schedule (iOS `TrainingDayEditorView`). */
    data class Day(val day: CoreTraining.PlannedDay) : TrainingPage
    data object Starters : TrainingPage
    data class Detail(val session: CoreTraining.Session) : TrainingPage
    /** The page of a workout just saved in the logger, as iOS shows its summary after the finish. */
    data class Saved(val id: String) : TrainingPage
    data object Muscles : TrainingPage
    data object Load : TrainingPage
    data object Strength : TrainingPage
    data object Cardio : TrainingPage
    /** "Fitness and progress", behind its analysis tile as on iOS. */
    data object Fitness : TrainingPage
    data object History : TrainingPage
    data object Workouts : TrainingPage
    data object HevyRoutines : TrainingPage
    data object Import : TrainingPage
    data object Library : TrainingPage
    /** The new design's "Plan and library", as iOS's training page behind Tools: plan, routines, library, past sessions. */
    data object PlanLibrary : TrainingPage
    /** The plans the wearer holds, and one plan's own page. */
    data object Plans : TrainingPage
    data class PlanDetail(val id: String) : TrainingPage
    data object PlanBuilder : TrainingPage
    /** The builder opened from "New plan" in "Your plans": back closes it, as iOS's sheet does. */
    data object PlanBuilderFromHub : TrainingPage
    data class PlanAdjust(val id: String) : TrainingPage
    data object PlanTemplates : TrainingPage
    data class PlanEditor(val plan: com.noop.core.CorePlans.Plan?) : TrainingPage
    /** The new design's "This week's plan" (iOS `ForgeWeekPlanView`). */
    data object WeekPlan : TrainingPage
}

/** Activities offered before the wearer's own recents fill the list (`WorkoutQuickStart.starterNames`). */
private val STARTER_SPORTS = listOf("Walking", "Running", "Cycling")

/** Sports that start the strength logger instead (`ActiveSessionController.strengthSportKeys`). */
internal val STRENGTH_SPORTS = setOf("strength", "strength training", "bodybuilding", "weightlifting", "powerlifting",
                                    "calisthenics", "traditional strength training", "functional strength training")

/**
 * Fork (DX23876), Android parity plan 2.3: the Training tab as iOS lays it out (`TrainingHubView`): start a workout,
 * the planned week, the routines with their muscles, the recent sessions, a year of consistency and the muscle
 * analytics. Everything is read from and written through the shared core (`CoreTraining`), so a session started here
 * is prefilled, progressed and completed by the same code as on the iPhone, and the figures shade the same readings.
 */
@Composable
fun ForgeTrainingScreen(padding: PaddingValues, viewModel: AppViewModel) = TrainingArea { TrainingScreen(padding, viewModel) }

@Composable
private fun TrainingScreen(padding: PaddingValues, viewModel: AppViewModel) {
    // A recent session opened from the list, as iOS opens `ForgeRoute.workout`.
    var recentOpen by remember { mutableStateOf<com.noop.data.WorkoutRow?>(null) }
    // A recent session edited or copied from its "•••", as on the Workouts page.
    var recentEditing by remember { mutableStateOf<Pair<com.noop.data.WorkoutRow, Boolean>?>(null) }
    recentOpen?.let { row ->
        ForgeWorkoutDetail(vm = viewModel, row = row, onDismiss = { recentOpen = null }, actions = { now, changed ->
            ForgeWorkoutActions(viewModel, now, onChanged = changed, onEdit = { r, copy -> recentOpen = null; recentEditing = r to copy },
                                onRemoved = { recentOpen = null })
        })
    }
    recentEditing?.let { (row, copy) ->
        ForgeWorkoutEditDialog(viewModel, row, copy, onClose = { recentEditing = null })
    }
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    // Opens on what Training showed last (`ForgeTabCache`) and reads again behind it.
    var snapshot by remember { mutableStateOf(ForgeTabCache.get<CoreTraining.Snapshot>("training.snapshot")) }
    var snapshotRead by remember { mutableStateOf(false) }
    var revision by remember { mutableIntStateOf(0) }
    // The open strength session survives a rotation, dark mode or a language change (its draft is in the core);
    // other pages hold objects that are not saved and close as before.
    var page by androidx.compose.runtime.saveable.rememberSaveable(stateSaver = SessionPageSaver) {
        mutableStateOf<TrainingPage?>(null)
    }
    // A page of this tab chosen in the app's search (`MoreDest.trainingPage`), opened once.
    LaunchedEffect(ForgeDesign.openTraining) {
        val asked = ForgeDesign.openTraining ?: return@LaunchedEffect
        ForgeDesign.openTraining = null
        page = when (asked) {
            "weekPlan" -> TrainingPage.WeekPlan
            "routines" -> TrainingPage.PlanLibrary
            "exercises" -> TrainingPage.Library
            "muscles" -> TrainingPage.Muscles
            "session" -> TrainingPage.Session
            // The workout was saved or dropped from outside its page.
            "sessionOver" -> page.takeIf { it != TrainingPage.Session }
            // A strength plan picked from the ready programmes (`ForgeProgrammesPage`), on its own page.
            else -> if (asked.startsWith("plan:")) TrainingPage.PlanDetail(asked.removePrefix("plan:")) else TrainingPage.Fitness
        }
    }
    var deleting by remember { mutableStateOf<CoreTraining.Routine?>(null) }
    // A page opened from Plan and library returns there when it closes, not to the tab.
    var returnToPlan by remember { mutableStateOf(false) }
    var showLive by remember { mutableStateOf(false) }
    var showAll by remember { mutableStateOf(false) }
    var addingWorkout by remember { mutableStateOf(false) }
    var configuring by remember { mutableStateOf<Sport?>(null) }
    // Only which sport is running: the workout itself is published with every beat, and this page is long.
    val runningState = viewModel.activeWorkout.collectAsStateWithLifecycle()
    val runningSport by remember { androidx.compose.runtime.derivedStateOf { runningState.value?.sport } }
    // Also after each analysis pass, so a session synced while the tab stays open reaches Recent and the year.
    val coreRevision = rememberDataKey("strength", "workouts", "soreness", "profile", "daily")
    LaunchedEffect(revision, coreRevision) {
        val dismissed = withContext(Dispatchers.IO) { dismissedTrainingWorkouts(context) }
        snapshot = ForgeTabCache.put("training.snapshot", core(context) { CoreTraining.snapshot(dismissed) })
        snapshotRead = true
        withContext(Dispatchers.IO) { com.noop.notif.SessionRatingReminderWorker.synchronize(context) }
    }
    fun reload() { revision++ }
    // A workout that runs already is asked about first (`StrengthStarts`).
    fun start(routineIds: List<String>) = scope.launch { StrengthStarts.startOrSay(context, routineIds) { page = TrainingPage.Session } }
    var pendingSport by remember { mutableStateOf<Sport?>(null) }
    // The fitness test (Q78) waits for the same location answer as a route workout; it needs the route.
    var pendingTest by remember { mutableStateOf<String?>(null) }
    val startWithGps = rememberRequestLocation { granted ->
        val test = pendingTest
        pendingTest = null
        if (test != null) { if (granted) viewModel.startFitnessTest(test) { showLive = true } }
        else pendingSport?.let { viewModel.startWorkout(it, gpsEnabled = granted) { showLive = true } }
    }
    fun startCardio(sport: Sport, gps: Boolean, zone: Int? = QuickStartPrefs.targetZone(context, sport.name)) {
        QuickStartPrefs.remember(context, sport, gps, zone)
        if (gps) { pendingSport = sport; startWithGps() } else viewModel.startWorkout(sport, gpsEnabled = false) { showLive = true }
    }

    val s = snapshot
    // While the coach is on, a quick ask goes to it with its prompt, as iOS's `onAsk`.
    val selectTab = LocalForgeTabSelect.current
    val askCoach: ((String) -> Unit)? = if (com.noop.ui.BottomBarStyleStore.coachEnabled) { p ->
        com.noop.ui.CoachHandoff.pendingPrompt = p; selectTab(ForgeTab.Coach)
    } else null
    // The Training guidance and "Your plans" read again after a change there (also after a Studio plan rests).
    var flagshipKey by remember { mutableIntStateOf(0) }
    // Goals and the other pages behind More, opened over the tab as Today opens them (new design).
    val more = rememberMoreNavigator()
    val workouts by viewModel.workouts.collectAsState()
    // iOS's page picker (design round 2026-12-02): the tab is for acting; understanding lives on Analysis, the log on History.
    var tab by androidx.compose.runtime.saveable.rememberSaveable { mutableIntStateOf(0) }
    // Each page keeps its place; only the open one is composed and read.
    val pageScrolls = listOf(rememberScrollState(), rememberScrollState(), rememberScrollState())
    val pageShift = remember { androidx.compose.runtime.mutableFloatStateOf(0f) }
    // The sections' order and what is hidden (#96), arranged by holding one (package 9).
    val arrange = rememberPageArrange(com.noop.core.CorePageLayout.TRAINING)
    Column(
        Modifier.fillMaxSize()
            // Swiping turns one page (#128), as on iOS; the picker stays the way without a gesture. Not while arranging,
            // where a card is dragged.
            .pageSwipe(tab, TRAINING_PAGES, enabled = ForgeDesign.preview && s != null && !(tab == 0 && arrange.arranging), pageShift,
                       handsOn = TabBarHabits.swipes) { tab = it }
            .verticalScroll(pageScrolls[tab]).padding(padding)
            .padding(horizontal = ForgeMetrics.gutter).widthIn(max = ForgeMetrics.maxContentWidth),
        verticalArrangement = Arrangement.spacedBy(ForgeMetrics.cardGapTab(ForgeMetrics.sectionGap)),
    ) {
        val openMore = LocalForgeOpenMore.current
        var tuning by remember { mutableStateOf(false) }
        // The new design's header, as iOS's `ForgeLargeHeader`: the title with today's date, the profile at the end.
        if (openMore != null) ForgeTabHeader(
            ForgeHeaderContent(stringResource(R.string.forge_training), CoachPage("training", java.time.LocalDate.now().toString()),
                               onProfile = LocalForgeOpenSettings.current ?: openMore), viewModel)
        else Row(Modifier.fillMaxWidth().padding(top = ForgeMetrics.space4), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
            Text(stringResource(R.string.forge_training_overline), style = Forge.type.overline,
                 color = Forge.sceneInk.secondary)
            Text(stringResource(R.string.forge_training), style = Forge.type.title1, color = Forge.sceneInk.text)
            }
        }
        if (s == null) {
            if (!snapshotRead) ForgePageLoading(cards = 3)
            return@Column
        }
        if (ForgeDesign.preview) {
            // The column's own gap is the room under the switch (owner 2026-12-09); a spacer here counted it twice.
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
                Box(Modifier.weight(1f)) { TrainingPagePicker(tab) { tab = it } }
                // The settings of this tab, where they apply; Settings has the same page (2026-12-26, as iOS).
                val trainingSettingsKey = "trainingSettings"
                val label = rememberAppPages()?.search?.get(trainingSettingsKey)?.title ?: stringResource(R.string.forge_training)
                Box(Modifier.size(ForgeMetrics.minHitTarget).clickable(role = Role.Button) { tuning = true }.semantics { contentDescription = label },
                    contentAlignment = Alignment.Center) {
                    Icon(Icons.Rounded.Tune, contentDescription = null, tint = Forge.colors.text, modifier = Modifier.size(22.dp))
                }
            }
        }
        // Everything under the picker, in one column so a swiped page can arrive with a small push (not indented: the
        // whole page is inside).
        Column(Modifier.fillMaxWidth().graphicsLayer { translationX = pageShift.floatValue },
               verticalArrangement = Arrangement.spacedBy(ForgeMetrics.sectionGap)) {
        val showW = !ForgeDesign.preview || tab == 0
        val daySession = rememberDaySession()
        val showA = ForgeDesign.preview && tab == 1
        val showH = ForgeDesign.preview && tab == 2
        // The tab opens on its one action, as iOS's `startHero` (design round 2026-12-02); a session in progress resumes below.
        // The week leads the page; a wearer who hid "Your week" keeps it hidden (iOS `weekHead`).
        if (showW && ForgeDesign.preview && com.noop.core.CorePageLayout.WEEK in arrange.layout.visible) TrainingWeekHead(s.week, viewModel)
        else if (showW) ForgePlaceRoom(200.dp) else ForgePlaceDark()
        if (showW && ForgeDesign.preview && !s.hasDraft && runningSport == null) {
            TrainingStartHero(daySession, onStart = { showAll = true }, onAdd = { addingWorkout = true },
                              onImported = { viewModel.loadWorkouts() })
            ForgeRecordDaySlot(viewModel)
        }
        if (showW && ForgeDesign.preview) MovementTodayRows()
        // The way to every ready programme and every exercise, right under the start button, as iOS's `exercisesRow` (owner 2026-12-26).
        if (showW && ForgeDesign.preview) ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
            val programmes = LocalForgeOpenDest.current.takeIf { pageReady("programmes") }
            if (programmes != null) TrainingGroupRow(MoreDest.Programmes.icon, Forge.colors.effort, MoreDest.Programmes.pageTitle(),
                                                     com.noop.core.StudioText.t("Mobility, stretching, core and strength plans"), false) { programmes(MoreDest.Programmes) }
            TrainingGroupRow(Icons.Rounded.SportsGymnastics, Forge.colors.effort, stringResource(R.string.forge_library_title),
                             stringResource(R.string.forge_library_subtitle), programmes != null) { page = TrainingPage.Library }
        }
        // The way to the routes, for the run, the walk and the ride (iOS `routesRow`).
        if (showW && ForgeDesign.preview) ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
            TrainingGroupRow(MoreDest.Ways.icon, Forge.colors.effort, MoreDest.Ways.pageTitle(),
                             com.noop.core.StudioText.t("Plan a route or take one of yours"), false) { more.push(MoreRoute.Dest(MoreDest.Ways)) }
        }
        // The morning after a workout: how the night went, one row that opens it (iOS `morningRow`).
        val morning by androidx.compose.runtime.produceState<com.noop.core.CoreSessionEcho.Morning?>(null, coreRevision, workouts) {
            val dismissed = dismissedTrainingWorkouts(context)
            value = core(context) { com.noop.core.CoreSessionEcho.morning(dismissed) }
        }
        if (showW && ForgeDesign.preview) morning?.let { m ->
            SessionEchoMorningRow(m) { workouts.firstOrNull { it.startTs == m.startTs }?.let { recentOpen = it } }
        }
        // The new design opens on the week's workouts, then starting, as iOS's `weekHead` over `startRow`.
        // Training Load plan, phase 2: today's advice with its offers (Q5, Q26); "enough?" sits under the week's
        // goals (Q33), as iOS, so the week is told in one section, not three.
        val guidance = rememberTrainingGuidance(flagshipKey)
        // iOS's `TrainingSettingsSheet` behind the header's sliders: focus, view, pulse and health.
        if (tuning) TrainingSettingsSheet(guidance?.detailMode ?: "detailed", onChanged = { flagshipKey++ }) { tuning = false }
        if (showW && !ForgeDesign.preview) guidance?.let { ForgeAdviceCard(it, showPlanned = false) }
        // Phase 3 (§9.7): the safety notes, the way back after a break, today's moments and the walking and running
        // plans, with "Not feeling well?" always in reach, as iOS's Training tab.
        // In the new design the plans sit together as iOS's "Your plans": today's strength routine, the followed
        // strength plan, walking and running, "New plan" and the coach for today.
        val todayOpenIds = s.week.firstOrNull { it.isToday }?.openRoutineIds.orEmpty()
        val plannedToday = s.routines.firstOrNull { it.id in todayOpenIds }
        val hubbed = ForgeDesign.preview && !s.hasDraft && runningSport == null
        val flagship: @Composable (Boolean, Boolean, Boolean) -> Unit = { showPlans, showBody, showSafety -> ForgeTrainingFlagship(
            guidance, onChanged = { flagshipKey++ },
            strengthToday = if (hubbed && plannedToday != null) { { plan ->
                TrainingPlannedToday(plannedToday, plan, onOpenPlan = plan?.let { p -> { page = TrainingPage.PlanDetail(p.id) } },
                                     onAsk = askCoach,
                                     onSkip = { reason ->
                                         scope.launch {
                                             core(context) {
                                                 com.noop.core.CorePlans.skipDay(LocalDate.now().toString(), plannedToday.id, reason,
                                                                   firstWeekday = if (NoopPrefs.of(context).getString("training.weekStartsOn", null) == "sunday") 1 else 2)
                                             }
                                             revision++
                                         }
                                     })
            } } else null,
            hasStrengthToday = plannedToday != null,
            // The coming session while nothing is due today (iOS `nextStrength`).
            nextStrength = s.next?.takeIf { plannedToday == null }?.let { n ->
                s.routines.firstOrNull { it.id == n.routineId }?.let { n.day to it }
            },
            onNewStrength = if (ForgeDesign.preview) { { page = TrainingPage.PlanBuilderFromHub } } else null,
            onOpenStrength = { page = TrainingPage.PlanDetail(it) },
            onWeek = if (ForgeDesign.preview) { { page = TrainingPage.WeekPlan } } else null,
            onAsk = if (hubbed) askCoach else null, daySuggested = daySession?.isNull("line") == false && !s.hasDraft && runningSport == null,
            onStartRoutine = { id -> start(listOf(id)) },
            heartRate = { viewModel.bpm.value },
            showPlans = showPlans, showBody = showBody, showSafety = showSafety) }
        if (showW && !ForgeDesign.preview) flagship(true, true, true)
        val live = runningSport
        if (!showW) Unit else if (s.hasDraft || live != null) {
            InProgressCard(subtitle = live?.name, onResume = {
                if (live != null) showLive = true else page = TrainingPage.Session
            })
        } else if (ForgeDesign.preview) {
            // Today's routine and "Plan today with the coach" moved into "Your plans" above, as iOS.
            Unit
        } else {
            val today = s.week.firstOrNull { it.isToday }?.openRoutineIds.orEmpty()
            QuickStartCard(
                todayTitles = s.routines.filter { it.id in today }.map { it.title },
                onStrength = { start(today) },
                onSport = { sport -> startCardio(sport, QuickStartPrefs.route(context, sport)) },
                onSettings = { configuring = it },
                onAll = { showAll = true })
        }
        // The new design's sections in the wearer's order (#96): the same six as iOS's `workoutsSection`, ordered and
        // hidden by the core's `PageSectionLayout` and arranged by holding one (package 9), as iOS.
        if (showW && ForgeDesign.preview && arrange.arranging) {
            ForgeArrangeBoard(arrange, Forge.colors.trainingAccent)
        } else if (showW && ForgeDesign.preview) {
            ForgeArrangeHint()
            val layout = arrange.layout
            val plansHidden = com.noop.core.CorePageLayout.PLANS !in layout.visible
            // A section with nothing to show today leaves no gap behind its hold.
            // The advice card shows here only with a plan to move (`ForgeAdviceCard`, showAdvice false).
            arrange.shown.filterNot { (it == com.noop.core.CorePageLayout.ADVICE && guidance?.movablePlan == null) }.forEach { section ->
                androidx.compose.foundation.layout.Box(Modifier.arrangeHold(arrange)) {
                when (TrainingPageBlock.of(section)) {
                    null -> {}
                    // As iOS's `TrainingAdviceCard(showYesterday: false)`: yesterday's check is asked on Today, not here.
                    TrainingPageBlock.Advice -> guidance?.let {
                        ForgeAdviceCard(it, showPlanned = false, showAdvice = false, showYesterday = false)
                    }
                    TrainingPageBlock.Plans -> flagship(true, false, true)
                    // "Plan and library" as one row, as iOS: the routines, plans and library sit on that page.
                    // Always, also with no routine in a followed plan: it is the way to the resting plans and to a first one.
                    TrainingPageBlock.Library -> ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
                        TrainingGroupRow(Icons.AutoMirrored.Rounded.FormatListBulleted, Forge.colors.effort,
                                         stringResource(R.string.forge_tr_plan_library), "", false) { page = TrainingPage.PlanLibrary }
                    }
                    // The muscles' state as one card, opening on the load each muscle took (owner 2026-12-09), as iOS.
                    TrainingPageBlock.Muscles -> Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.gap)) {
                        TrainingSectionHead(stringResource(R.string.forge_report_muscles), null)
                        ForgeCard(Modifier.fillMaxWidth()) {
                            MuscleAnalyticsSurface(s.muscles, compact = true) { _, _ -> page = TrainingPage.Muscles }
                        }
                    }
                    TrainingPageBlock.Body -> flagship(false, true, plansHidden)
                    // "Enough this week?" alone, as iOS's `yourWeek`: the days and hours lead the page. The week's
                    // single goals live on the Goals page behind the heading's link.
                    TrainingPageBlock.Week -> if (guidance?.thisWeek != null) {
                        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.gap)) {
                            TrainingSectionHead(stringResource(R.string.forge_tr_your_week), stringResource(R.string.forge_tr_goals)) {
                                more.push(MoreRoute.Dest(MoreDest.Goals))
                            }
                            ForgeCard(Modifier.fillMaxWidth()) {
                                ForgeEnoughCard(guidance, embedded = true, onChanged = { flagshipKey++ })
                            }
                        }
                    } else ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
                        TrainingGroupRow(Icons.Rounded.TrackChanges, Forge.colors.effort, stringResource(R.string.forge_tr_goals), "", false) {
                            more.push(MoreRoute.Dest(MoreDest.Goals))
                        }
                    }
                }
                }
            }
            ForgeArrangeFoot(arrange)
            // The safety notes still show while both of their places are hidden.
            if (plansHidden && com.noop.core.CorePageLayout.BODY !in layout.visible) flagship(false, false, true)
        }
        if (showW && !ForgeDesign.preview) {
        run {
            ForgeGoalsContextCard("training")
            guidance?.let { ForgeEnoughCard(it) }
        }

        // The planned week (the schedule), after starting; the new design opens it from Tools, as iOS does.
        if (!ForgeDesign.preview) Section(stringResource(R.string.forge_th_this_week), stringResource(R.string.forge_th_schedule),
                trailing = { TintButton(stringResource(R.string.forge_th_edit)) { page = TrainingPage.Schedule } }) {
            WeekStrip(s.week) { page = TrainingPage.Day(it) }
        }

        Section(stringResource(R.string.forge_th_routines), stringResource(R.string.forge_th_your_training), trailing = {
            var menu by remember { mutableStateOf(false) }
            Box {
                TintButton(stringResource(R.string.forge_th_add), Icons.Rounded.Add) { menu = true }
                DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                    DropdownMenuItem(text = { Text(stringResource(R.string.forge_training_new_routine)) },
                                     onClick = { menu = false; page = TrainingPage.Routine(null) })
                    DropdownMenuItem(text = { Text(stringResource(R.string.forge_hevy_routines)) },
                                     onClick = { menu = false; page = TrainingPage.HevyRoutines })
                    DropdownMenuItem(text = { Text(stringResource(R.string.forge_th_browse_starters)) },
                                     onClick = { menu = false; page = TrainingPage.Starters })
                }
            }
        }) {
            if (s.routines.isEmpty()) {
                ForgeCard(Modifier.fillMaxWidth()) {
                    Text(stringResource(R.string.forge_th_build_plan), style = Forge.type.headline, color = Forge.colors.text)
                    Spacer(Modifier.height(ForgeMetrics.space2))
                    Text(stringResource(R.string.forge_th_build_plan_detail), style = Forge.type.subhead,
                         color = Forge.colors.textSecondary)
                    Spacer(Modifier.height(ForgeMetrics.space2))
                    Text(stringResource(R.string.forge_th_browse_starters), style = Forge.type.subhead,
                         color = Forge.colors.trainingAccent,
                         modifier = Modifier.background(Forge.colors.trainingAccent.copy(alpha = 0.15f), RoundedCornerShape(ForgeMetrics.mRadius))
                             .clickable(role = Role.Button) { page = TrainingPage.Starters }.padding(horizontal = 12.dp, vertical = 7.dp))
                }
            } else {
                Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.gap)) {
                    s.routines.forEach { routine ->
                        RoutineCard(routine, onStart = { start(listOf(routine.id)) },
                                    onEdit = { page = TrainingPage.Routine(routine) },
                                    onDuplicate = { title ->
                                        scope.launch { core(context) { CoreTraining.duplicateRoutine(routine.id, title) }; reload() }
                                    },
                                    onDelete = { deleting = routine })
                    }
                }
            }
        }

        }

        // The new design lists every recent activity with its Effort, as iOS's `recentActivities`.
        if (showH) Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.gap)) {
            // As iOS: "All" opens the Workouts page, a session opens itself.
            TrainingSectionHead(StudioText.t("Last 30 days"), stringResource(R.string.forge_tr_all_link)) {
                page = TrainingPage.Workouts
            }
            YearInSportRow()
            TrainingRecentList(workouts, viewModel, onEdit = { row, copy -> recentEditing = row to copy }) { recentOpen = it }
        } else if (!ForgeDesign.preview) Section(stringResource(R.string.forge_th_recent), stringResource(R.string.forge_th_logged_in_noop)) {
            ForgeCard(Modifier.fillMaxWidth()) {
                if (s.sessions.isEmpty()) {
                    Text(stringResource(R.string.forge_th_no_recent), style = Forge.type.subhead,
                         color = Forge.colors.textSecondary)
                } else {
                    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        s.sessions.take(5).forEach { session ->
                            SessionRow(session) { page = TrainingPage.Detail(session) }
                        }
                    }
                }
            }
        }

        // The new design's Key metrics after the recent sessions, as iOS orders them.
        if (showA) {
            TrainingKeyMetrics(s.week, viewModel, onWorkouts = { page = TrainingPage.History }, onCardio = { page = TrainingPage.Cardio })
            TrainingAnalysisGroup(onLoad = { page = TrainingPage.Load }, onFitness = { page = TrainingPage.Fitness },
                                  onStrength = { page = TrainingPage.Strength },
                                  onCardio = { page = TrainingPage.Cardio })
        }

        // iOS's Training tab has no year grid; in the new design it stays in the reports (ForgeTrainingReports).
        if (!ForgeDesign.preview) Section(stringResource(R.string.forge_th_consistency), stringResource(R.string.forge_th_past_year)) {
            ForgeCard(Modifier.fillMaxWidth()) {
                ActivityHeatmap(s.activity)
                Spacer(Modifier.height(ForgeMetrics.space2))
                Text(stringResource(R.string.forge_th_consistency_caption), style = Forge.type.caption,
                     color = Forge.colors.textTertiary)
            }
        }

        // iOS's Training tab has no muscle map; in the new design it opens from a row in the list below.
        if (!ForgeDesign.preview) Section(stringResource(R.string.forge_th_muscle_analytics), stringResource(R.string.forge_th_all_sources)) {
            ForgeCard(Modifier.fillMaxWidth()) {
                MuscleAnalyticsSurface(s.muscles, compact = true) { _, _ -> page = TrainingPage.Muscles }
                Spacer(Modifier.height(ForgeMetrics.space3))
                PanelButton(stringResource(R.string.forge_th_explore_muscles), Icons.Rounded.Dumbbell) {
                    page = TrainingPage.Muscles
                }
            }
        }

        if (!ForgeDesign.preview) Section(stringResource(R.string.forge_th_understand), stringResource(R.string.forge_th_noop_analysis)) {
            ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
                AnalysisRow(stringResource(R.string.forge_th_strength), stringResource(R.string.forge_th_strength_detail),
                            Icons.Rounded.Dumbbell) { page = TrainingPage.Strength }
                AnalysisRow(stringResource(R.string.forge_tl_cardio), stringResource(R.string.forge_th_cardio_detail),
                            Icons.Rounded.Speed) { page = TrainingPage.Cardio }
                AnalysisRow(stringResource(R.string.forge_history_title), stringResource(R.string.forge_history_subtitle),
                            Icons.Rounded.History) { page = TrainingPage.History }
                AnalysisRow(stringResource(R.string.forge_library_title), stringResource(R.string.forge_library_subtitle),
                            Icons.Rounded.Search) { page = TrainingPage.Library }
                AnalysisRow(stringResource(R.string.forge_lifting_title), stringResource(R.string.forge_lifting_detail),
                            Icons.Rounded.Add) { page = TrainingPage.Import }
                AnalysisRow(stringResource(R.string.forge_th_load_title), stringResource(R.string.forge_th_load_detail),
                            Icons.Rounded.Speed) { page = TrainingPage.Load }
                if (ForgeDesign.preview) AnalysisRow(stringResource(R.string.forge_th_muscle_analytics),
                                                     stringResource(R.string.forge_th_explore_muscles),
                                                     Icons.Rounded.Dumbbell) { page = TrainingPage.Muscles }
            }
        }
        // "All in Training" at the foot of the tab (navigation round 2026-12-17, as iOS).
        // Every page of the tab has one door: what a card, a heading's link, Analysis or History opens is no row here.
        if (showW && ForgeDesign.preview) ForgeAllInFooter(AllInTab.training,
                without = trainingPagesAbove(arrange.layout.visible)) { dest ->
            when (dest) {
                MoreDest.WeekPlan -> page = TrainingPage.WeekPlan
                MoreDest.Routines -> page = TrainingPage.PlanLibrary
                MoreDest.Exercises -> page = TrainingPage.Library
                MoreDest.Workouts -> page = TrainingPage.Workouts
                MoreDest.Strength -> page = TrainingPage.Strength
                MoreDest.Muscles -> page = TrainingPage.Muscles
                MoreDest.Cardio -> page = TrainingPage.Cardio
                MoreDest.TrainingLoad -> page = TrainingPage.Load
                MoreDest.Fitness -> page = TrainingPage.Fitness
                else -> more.push(MoreRoute.Dest(dest))
            }
        }
        }
        Spacer(Modifier.height(ForgeMetrics.space4))
    }

    MoreOverlay(more, viewModel, onOpenSettings = {})
    page?.let { open ->
        val close: () -> Unit = {
            page = if (returnToPlan && open != TrainingPage.PlanLibrary) TrainingPage.PlanLibrary else null
            if (page == null) returnToPlan = false
            reload()
            // The week's head counts the app's workout list, which a session saved on a page here changes.
            viewModel.loadWorkouts()
        }
        ForgeOverlayPage(onDismiss = close) {
            ForgeSceneBackdrop(ForgeBackdrop.Canvas) {
                when (open) {
                    TrainingPage.WeekPlan -> {
                        androidx.activity.compose.BackHandler { page = null; reload() }
                        val select = LocalForgeTabSelect.current
                        ForgeWeekPlanPage(viewModel, onBack = { page = null; reload() }, onSchedule = { page = TrainingPage.Schedule },
                            onAsk = if (com.noop.ui.BottomBarStyleStore.coachEnabled) { p ->
                                com.noop.ui.CoachHandoff.pendingPrompt = p; page = null; select(ForgeTab.Coach)
                            } else null)
                    }
                    TrainingPage.PlanLibrary -> {
                        androidx.activity.compose.BackHandler { returnToPlan = false; page = null; reload() }
                        PlanAndLibrary(s, onBack = { returnToPlan = false; page = null; reload() }, onOpen = { next ->
                            returnToPlan = true; page = next
                        }, onStart = { start(listOf(it.id)) }, onDelete = { deleting = it }, onDuplicate = { r, title ->
                            scope.launch { core(context) { CoreTraining.duplicateRoutine(r.id, title) }; reload() }
                        })
                    }
                    // A routine of the followed Studio plan ends on the Studio's completion screen first (iOS
                    // `ActiveSessionPresentation`, S51); any other workout shows its summary as before.
                    is TrainingPage.Saved -> com.noop.ui.forge.studio.StudioLoggedCompletionGate(
                        routineIds = emptyList(), startedAt = 0L, endedAt = 0L, onClose = close, workoutId = open.id,
                        summary = { ForgeTrainingSessionDetailPage(open.id, justSaved = true, onClose = close) })
                    TrainingPage.Session -> ForgeTrainingSession(s?.exercises.orEmpty(), onClose = close,
                        onSaved = { id -> page = TrainingPage.Saved(id); reload(); viewModel.loadWorkouts() },
                        strap = remember(viewModel) { StrapTapHost(claim = { viewModel.strapDoubleTapOverride = it },
                                             confirm = { viewModel.buzz(it) }, log = viewModel::strapLog) },
                        heartRate = { viewModel.bpm.value })
                    // A routine with no plan named joins the plan being followed, which the store
                    // decides once for both platforms.
                    is TrainingPage.Routine -> ForgeRoutineEditorPage(
                        routineId = open.routine?.id, planId = null, onClose = close)
                    TrainingPage.Schedule -> ScheduleEditor(s?.routines.orEmpty(), onClose = close)
                    is TrainingPage.Day -> DayEditor(open.day, s?.routines.orEmpty(), onClose = close)
                    TrainingPage.Starters -> StarterPlans(onClose = close)
                    TrainingPage.Plans -> ForgePlanLibrary(
                        onBack = close, onOpen = { page = TrainingPage.PlanDetail(it) },
                        onBuild = { page = TrainingPage.PlanBuilder },
                        onTemplates = { page = TrainingPage.PlanTemplates },
                        onNewPlan = { page = TrainingPage.PlanEditor(null) })
                    is TrainingPage.PlanDetail -> {
                        val select = LocalForgeTabSelect.current
                        ForgePlanDetail(open.id, onBack = { page = TrainingPage.Plans },
                        onEdit = { page = TrainingPage.PlanEditor(it) },
                        onNewGoal = { page = TrainingPage.PlanBuilder },
                        onAdjust = { page = TrainingPage.PlanAdjust(it) },
                        onCoach = { page = null; select(ForgeTab.Coach) })
                    }
                    TrainingPage.PlanBuilder -> ForgePlanBuilder(
                        onBack = { page = TrainingPage.Plans },
                        onSaved = { page = TrainingPage.PlanDetail(it) })
                    TrainingPage.PlanBuilderFromHub -> ForgePlanBuilder(
                        onBack = close,
                        onSaved = { id ->
                            // A new strength plan lives beside a followed Studio plan (owner 2026-12-21).
                            flagshipKey++
                            page = TrainingPage.PlanDetail(id)
                        })
                    is TrainingPage.PlanAdjust -> ForgePlanBuilder(
                        onBack = { page = TrainingPage.PlanDetail(open.id) },
                        onSaved = { page = TrainingPage.PlanDetail(it) }, adjusting = open.id)
                    TrainingPage.PlanTemplates -> ForgePlanTemplates(
                        onBack = { page = TrainingPage.Plans },
                        onSaved = { page = TrainingPage.PlanDetail(it) })
                    is TrainingPage.PlanEditor -> ForgePlanEditor(open.plan, onClose = {
                        page = open.plan?.let { TrainingPage.PlanDetail(it.id) } ?: TrainingPage.Plans
                    })
                    is TrainingPage.Detail -> ForgeTrainingSessionDetailPage(open.session.id, onClose = close)
                    TrainingPage.Muscles -> s?.let { MuscleAnalyticsPage(it.muscles, onClose = close) }
                    TrainingPage.Load -> ForgeTrainingLoadPage(onClose = close, onStrength = { page = TrainingPage.Strength },
                                                               onCardio = { page = TrainingPage.Cardio })
                    TrainingPage.Strength -> ForgeStrengthHub(onClose = close, onStart = { start(listOf(it)) },
                                                              onOpenPlan = { page = TrainingPage.PlanLibrary })
                    TrainingPage.Fitness -> ForgeFitnessPage(flagshipKey, onClose = close) {
                        // Your fitness with the self tests, then what works for you, compact until opened.
                        ForgeFitnessProfileCard(flagshipKey, workoutRunning = runningSport != null,
                                                onStartWalk = { pendingTest = "sixMinuteWalk"; close(); startWithGps() })
                        ForgeWhatWorksCard(flagshipKey)
                    }
                    TrainingPage.Cardio -> ForgeCardioPage(onClose = close, onStartTest = { kind ->
                        pendingTest = kind; close(); startWithGps()
                    })
                    TrainingPage.HevyRoutines -> ForgeHevyRoutines(onClose = close, onConnect = { page = TrainingPage.Import })
                    TrainingPage.Import -> ForgeLiftingImport(onClose = close)
                    TrainingPage.History -> ForgeTrainingHistoryPage(onClose = close)
                    TrainingPage.Workouts -> ForgeWorkoutsPage(viewModel, onBack = close)
                    TrainingPage.Library -> ForgeExerciseLibrary(onClose = close, onAdded = {
                        scope.launch {
                            val dismissed = withContext(Dispatchers.IO) { dismissedTrainingWorkouts(context) }
                            snapshot = ForgeTabCache.put("training.snapshot", core(context) { CoreTraining.snapshot(dismissed) })
                            page = TrainingPage.Session
                        }
                    })
                }
            }
        }
    }
    if (showLive) {
        Dialog(onDismissRequest = { showLive = false; reload() },
               properties = DialogProperties(usePlatformDefaultWidth = false)) {
            LiveWorkoutScreen(vm = viewModel, onClose = { showLive = false; reload() })
        }
    }
    if (showAll) {
        // Strength first on the start page, as iOS: today's plan when the week has one, otherwise freestyle.
        val today = snapshot?.week?.firstOrNull { it.isToday }?.openRoutineIds.orEmpty()
        val titles = snapshot?.routines?.filter { it.id in today }?.map { it.title }.orEmpty()
        StartWorkoutSheet(vm = viewModel, onDismiss = { showAll = false; reload() },
                          strength = com.noop.ui.StrengthStart(titles, { start(today) }, { start(emptyList()) },
                              snapshot?.routines.orEmpty().filter { it.id !in today }.map { com.noop.ui.StrengthStart.Routine(it.id, it.title, it.exerciseCount) },
                              { id -> start(listOf(id)) }))
    }
    if (addingWorkout) com.noop.ui.ManualWorkoutDialog(editing = null, onDismiss = { addingWorkout = false },
        onSave = { row, replacing -> viewModel.saveManualWorkout(row, replacing); addingWorkout = false; reload() })
    configuring?.let { sport ->
        var route by remember(sport) { mutableStateOf(QuickStartPrefs.route(context, sport)) }
        var zone by remember(sport) { mutableStateOf(QuickStartPrefs.targetZone(context, sport.name)) }
        val shown = com.noop.ui.WorkoutEditing.shownSport(sport.name)
        AlertDialog(
            onDismissRequest = { configuring = null },
            title = { Text(shown) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                    com.noop.ui.TargetZoneRow(zone) { zone = it }
                    if (sport.isDistanceSport) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(stringResource(R.string.forge_th_route), style = Forge.type.body, modifier = Modifier.weight(1f))
                            Switch(checked = route, onCheckedChange = { route = it }, colors = forgeSwitchColors())
                        }
                    }
                    com.noop.ui.StrapReadyButton(viewModel, sport, route && sport.isDistanceSport, onReady = {
                        QuickStartPrefs.setTargetZone(context, sport.name, zone)
                        com.noop.ui.WorkoutVoicePrefs.setTargetZone(context, zone)
                        configuring = null
                    })
                }
            },
            confirmButton = {
                TextButton(onClick = { configuring = null; startCardio(sport, route && sport.isDistanceSport, zone) }) {
                    Text(stringResource(R.string.forge_training_start_routine, shown))
                }
            },
            dismissButton = { TextButton(onClick = { configuring = null }) { Text(stringResource(R.string.forge_th_cancel)) } },
        )
    }
    deleting?.let { routine ->
        AlertDialog(
            onDismissRequest = { deleting = null },
            text = { Text(stringResource(R.string.forge_training_delete_routine) + ": " + routine.title) },
            confirmButton = {
                TextButton(onClick = {
                    deleting = null
                    scope.launch {
                        if (core(context) { CoreTraining.deleteRoutine(routine.id) } != true)
                            sayFailed(context, "The routine could not be deleted.")
                        reload()
                    }
                }) { Text(stringResource(R.string.forge_th_delete), color = ForgeTokens.Color.systemRed.resolve()) }
            },
            dismissButton = { TextButton(onClick = { deleting = null }) { Text(stringResource(R.string.forge_th_cancel)) } },
        )
    }
}

/** The route choice each activity starts with, remembered per sport (iOS `WorkoutStartSettings.remembered`). */
internal object QuickStartPrefs {
    private fun key(name: String) = "training.quickStart.route.$name"
    fun route(context: android.content.Context, sport: Sport): Boolean =
        sport.isDistanceSport && context.getSharedPreferences(NoopPrefs.NAME, android.content.Context.MODE_PRIVATE)
            .getBoolean(key(sport.name), true)
    fun setRoute(context: android.content.Context, name: String, on: Boolean) {
        context.getSharedPreferences(NoopPrefs.NAME, android.content.Context.MODE_PRIVATE).edit()
            .putBoolean(key(name), on).apply()
    }

    /** The zone the coach holds this activity to, null until the wearer picks one, so nothing buzzes unasked. */
    fun targetZone(context: android.content.Context, name: String): Int? = NoopPrefs.of(context)
        .getInt("training.quickStart.zone.$name", 0).takeIf { it in 1..5 }
    fun setTargetZone(context: android.content.Context, name: String, zone: Int?) =
        NoopPrefs.of(context).edit().putInt("training.quickStart.zone.$name", zone ?: 0).apply()

    /** Keeps what [sport] starts with for next time, and puts it among the recent ones. */
    fun remember(context: android.content.Context, sport: Sport, gps: Boolean, zone: Int?) {
        RecentSportsPrefs.record(context, sport.name)
        setRoute(context, sport.name, gps)
        setTargetZone(context, sport.name, zone)
        // What the workout starts with, whichever way it starts: here, or with a double tap on the strap.
        com.noop.ui.WorkoutVoicePrefs.setTargetZone(context, zone)
    }
}

/** A section as iOS heads it (`SectionHeader(title, overline:)`): small caps over a title, an action on the right. */
@Composable
internal fun Section(title: String, overline: String?, trailing: (@Composable () -> Unit)? = null,
                    content: @Composable () -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.gap)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f).padding(top = ForgeMetrics.space3),
                   verticalArrangement = Arrangement.spacedBy(2.dp)) {
                // The new design heads a section with its title alone, as iOS's Training tab.
                if (overline != null && !ForgeDesign.preview) Text(overline, style = Forge.type.overline, color = Forge.sceneInk.secondary)
                ForgeSectionLabel(title, Forge.type.title2, Forge.sceneInk.text)
            }
            trailing?.invoke()
        }
        content()
    }
}

/** Workouts, Analysis and History. */
private const val TRAINING_PAGES = 3

/** iOS's Workouts / Analysis / History picker at the head of the Training tab. */
@Composable
private fun TrainingPagePicker(selected: Int, onPick: (Int) -> Unit) {
    val colors = Forge.colors
    val names = listOf(R.string.forge_more_workouts, R.string.forge_more_analysis, R.string.forge_goals_history)
    val tinted = forgeSelection
    Row(Modifier.fillMaxWidth().background(colors.inset, CircleShape).padding(3.dp).selectableGroup()) {
        names.forEachIndexed { i, res ->
            val sel = i == selected
            // At least as tall as drawn, so a large text size is not cut; Compose widens the touch to 48 dp.
            Box(Modifier.weight(1f).heightIn(min = 36.dp)
                    // A white thumb on a grey track, as iOS's segmented control: white on white said nothing.
                    .then(when {
                        !sel -> Modifier
                        tinted != null -> Modifier.background(tinted.fill, CircleShape)
                        else -> Modifier.shadow(2.dp, CircleShape).background(colors.segmentThumb, CircleShape)
                    })
                    .selectable(sel, role = androidx.compose.ui.semantics.Role.Tab) { onPick(i) },
                contentAlignment = Alignment.Center) {
                Text(stringResource(res), style = Forge.type.subhead,
                     color = when { sel && tinted != null -> tinted.ink; sel -> colors.text; else -> colors.textSecondary }, maxLines = 1)
            }
        }
    }
}

/**
 * iOS's `startHero` (design round 2026-12-02): one flat training-orange capsule, the tab's one action, and under it a
 * single quiet chip whose menu holds adding a session that already happened, live heart rate and the interval timer.
 */
@Composable
private fun TrainingStartHero(day: org.json.JSONObject?, onStart: () -> Unit, onAdd: () -> Unit, onImported: () -> Unit) {
    val fill = Forge.colors.trainingFill
    val ink = Forge.colors.onTrainingAccent
    val context = androidx.compose.ui.platform.LocalContext.current
    val vm: com.noop.ui.AppViewModel = androidx.lifecycle.viewmodel.compose.viewModel()
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    var importing by remember { mutableStateOf(false) }
    var summary by remember { mutableStateOf<com.noop.core.CoreImport.ActivityBatch?>(null) }
    // Several workout files at once (GPX, TCX or FIT), stored by the core's `ActivityFileImport`, as iOS (#99, #113).
    val picker = androidx.activity.compose.rememberLauncherForActivityResult(
        androidx.activity.result.contract.ActivityResultContracts.OpenMultipleDocuments()) { uris ->
        if (uris.isEmpty()) return@rememberLauncherForActivityResult
        importing = true
        scope.launch {
            val batch = com.noop.core.CoreImport.importActivityFiles(context, uris)
                ?: com.noop.core.CoreImport.ActivityBatch(0, uris.map { it.lastPathSegment ?: "?" })
            if (batch.imported > 0) {
                // The files' source as a device, so a strap-less day can take its heart rate (#137 B1); paired, never
                // active, as the iPhone registers it.
                val now = System.currentTimeMillis() / 1000
                vm.registerDevice(com.noop.data.PairedDeviceRow(
                    id = "activity-file", brand = "Workout files", model = "", nickname = null, peripheralId = null,
                    sourceKind = com.noop.data.SourceKind.activityFile.name, capabilities = com.noop.data.Metric.hr.name,
                    status = com.noop.data.DeviceStatus.paired.name, addedAt = now, lastSeenAt = now), makeActive = false)
                withContext(Dispatchers.IO) { com.noop.core.CoreFinishSetup.done("importData") }
                onImported()
            }
            importing = false
            summary = batch
        }
    }
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(Modifier.fillMaxWidth().heightIn(min = 52.dp).background(fill, CircleShape)
                .clickable(role = androidx.compose.ui.semantics.Role.Button, onClick = onStart)
                .padding(start = 10.dp, end = 20.dp),
            verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(32.dp).background(ink.copy(alpha = 0.18f), CircleShape), contentAlignment = Alignment.Center) {
                Icon(Icons.Rounded.PlayArrow, contentDescription = null, tint = ink, modifier = Modifier.size(20.dp))
            }
            Spacer(Modifier.width(12.dp))
            Text(stringResource(R.string.forge_tr_start_training), style = Forge.type.title2,
                 color = ink, modifier = Modifier.weight(1f))
            Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = ink.copy(alpha = 0.7f), modifier = Modifier.size(20.dp))
        }
        // On a day without a plan one line says what would do today; it takes the place of the coach's chip.
        ForgeDaySessionLine(day)
        // Two buttons with one job each (owner 2026-12-12), as iOS: workout files, and a session that was not recorded.
        ForgeEqualPair(Modifier.fillMaxWidth()) {
            StartChip(stringResource(if (importing) R.string.forge_tr_importing else R.string.forge_tr_import),
                      Icons.Rounded.Download) {
                if (!importing) picker.launch(arrayOf("*/*"))
            }
            StartChip(stringResource(R.string.forge_tr_log_past_workout), Icons.Rounded.Add, onClick = onAdd)
        }
    }
    summary?.let { batch ->
        AlertDialog(
            onDismissRequest = { summary = null },
            title = { Text(stringResource(if (batch.failedNames.isEmpty()) R.string.forge_tr_import_done
                                          else R.string.forge_tr_import_partly_done)) },
            text = {
                Text(buildString {
                    append(stringResource(R.string.forge_tr_import_count, batch.imported))
                    if (batch.failedNames.isNotEmpty()) {
                        append("\n")
                        append(stringResource(R.string.forge_tr_import_failed, batch.failedNames.joinToString(", ")))
                    }
                })
            },
            confirmButton = { androidx.compose.material3.TextButton(onClick = { summary = null }) { Text(stringResource(R.string.forge_library_ok)) } },
        )
    }
}

/** iOS's quick-start chip: a light capsule with a dark icon and title, at least 46 dp tall. */
@Composable
private fun StartChip(label: String, icon: ImageVector, modifier: Modifier = Modifier, onClick: () -> Unit) {
    Row(modifier.heightIn(min = 46.dp).background(Forge.colors.surface.copy(alpha = 0.75f), CircleShape)
            .clickable(role = androidx.compose.ui.semantics.Role.Button, onClick = onClick).padding(horizontal = 14.dp),
        verticalAlignment = Alignment.CenterVertically) {
        Icon(icon, contentDescription = null, tint = Forge.colors.text, modifier = Modifier.size(18.dp))
        Spacer(Modifier.width(6.dp))
        Text(label, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text, maxLines = 2,
             overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
    }
}

/** A text button in the app tint (iOS tints the tab bar and plain buttons with the Charge colour). */
@Composable
private fun TintButton(label: String, icon: ImageVector? = null, onClick: () -> Unit) {
    Row(Modifier.heightIn(min = ForgeMetrics.minHitTarget).clickable(role = Role.Button, onClick = onClick).padding(horizontal = ForgeMetrics.space1),
        verticalAlignment = Alignment.CenterVertically) {
        if (icon != null) {
            Icon(icon, contentDescription = null, tint = Forge.colors.trainingAccent, modifier = Modifier.size(20.dp))
            Spacer(Modifier.width(ForgeMetrics.space1))
        }
        Text(label, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.trainingAccent.legibleText())
    }
}

/** One analysis destination (`analysisRow`): a cyan glyph, its title and what it covers, a chevron. */
@Composable
private fun AnalysisRow(title: String, subtitle: String, icon: ImageVector, onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = ForgeMetrics.cardPadding, vertical = ForgeMetrics.space3),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Icon(icon, contentDescription = null, tint = Palette.metricCyan,
             modifier = Modifier.width(28.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
            Text(subtitle, style = Forge.type.caption, color = Forge.colors.textTertiary)
        }
        Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, contentDescription = null, tint = Forge.colors.textTertiary,
             modifier = Modifier.size(16.dp))
    }
}

/** A secondary button on the raised panel surface (`NoopButton(kind: .secondary)`). */
@Composable
internal fun PanelButton(label: String, icon: ImageVector, onClick: () -> Unit) {
    Row(Modifier.heightIn(min = 48.dp)
            .background(Forge.colors.surfaceTop, RoundedCornerShape(ForgeTokens.NoopButtonMetrics.cornerRadius.dp))
            .border(BorderStroke(ForgeMetrics.hairline, Forge.colors.divider.copy(alpha = 0.4f)),
                    RoundedCornerShape(ForgeTokens.NoopButtonMetrics.cornerRadius.dp))
            .clickable(role = Role.Button, onClick = onClick).padding(horizontal = ForgeTokens.NoopButtonMetrics.hPadding.dp),
        verticalAlignment = Alignment.CenterVertically) {
        Icon(icon, contentDescription = null, tint = Forge.colors.text, modifier = Modifier.size(20.dp))
        Spacer(Modifier.width(ForgeTokens.NoopButtonMetrics.iconSpacing.dp))
        Text(label, style = Forge.type.headline, color = Forge.colors.text)
    }
}

@Composable
private fun InProgressCard(subtitle: String?, onResume: () -> Unit) {
    ForgeCard(Modifier.fillMaxWidth()) {
        Text(stringResource(R.string.forge_th_in_progress), style = Forge.type.headline, color = Forge.colors.text)
        if (subtitle != null) Text(subtitle, style = Forge.type.subhead, color = Forge.colors.textSecondary)
        Spacer(Modifier.height(ForgeMetrics.space3))
        Row(Modifier.fillMaxWidth().background(Forge.colors.trainingFill, RoundedCornerShape(ForgeMetrics.buttonRadius)).clickable(role = Role.Button, onClick = onResume)
                .padding(vertical = ForgeMetrics.space3),
            horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.PlayArrow, contentDescription = null, tint = Forge.colors.onTrainingAccent)
            Spacer(Modifier.width(ForgeMetrics.space2))
            Text(stringResource(R.string.forge_th_resume), style = Forge.type.headline, color = Forge.colors.onTrainingAccent)
        }
    }
}

private val ICON_SIZE = 40.dp

/** The top of the tab (`TrainingQuickStartCard`): today's plan or freestyle, recent activities, all workouts. */
@Composable
private fun QuickStartCard(todayTitles: List<String>, onStrength: () -> Unit, onSport: (Sport) -> Unit,
                           onSettings: (Sport) -> Unit, onAll: () -> Unit) {
    val context = LocalContext.current
    val activities = remember {
        val picked = mutableListOf<Sport>()
        fun add(name: String) {
            if (picked.size >= 4 || name.lowercase() in STRENGTH_SPORTS) return
            val sport = WorkoutSport.all.firstOrNull { it.name.equals(name, ignoreCase = true) } ?: return
            if (picked.none { it.name == sport.name }) picked.add(sport)
        }
        RecentSportsPrefs.recent(context).forEach(::add)
        for (name in STARTER_SPORTS) if (picked.size < 3) add(name)
        picked.toList()
    }
    val effort = Palette.effortColor
    ForgeCard(Modifier.fillMaxWidth()) {
        Text(stringResource(R.string.forge_th_start_workout), style = Forge.type.headline, color = Forge.colors.text)
        Spacer(Modifier.height(ForgeMetrics.space2))
        if (todayTitles.isNotEmpty()) {
            QuickStartRow(stringResource(R.string.forge_th_start_today), todayTitles.joinToString(" · "),
                          onStart = onStrength) { SymbolIcon(Icons.Rounded.CalendarMonth) }
        } else {
            QuickStartRow(stringResource(R.string.forge_th_freestyle), stringResource(R.string.forge_th_freestyle_detail),
                          onStart = onStrength) { SymbolIcon(Icons.Rounded.Dumbbell) }
        }
        QuickStartDivider()
        activities.forEach { sport ->
            val route = if (!sport.isDistanceSport) null
                        else stringResource(if (QuickStartPrefs.route(context, sport)) R.string.forge_th_route
                                            else R.string.forge_th_no_route)
            val zone = QuickStartPrefs.targetZone(context, sport.name)
            val detail = listOfNotNull(route, zone?.let { StudioText.t("Zone %lld", it) } ?: StudioText.t("No zone coach")).joinToString(" · ")
            QuickStartRow(com.noop.ui.WorkoutEditing.shownSport(sport.name), detail, onStart = { onSport(sport) }, onSettings = { onSettings(sport) }) {
                Box(Modifier.size(ICON_SIZE).background(effort.copy(alpha = 0.12f), CircleShape),
                    contentAlignment = Alignment.Center) {
                    Icon(sportIcon(sport.name), contentDescription = null, tint = effort.legibleOnWash(0.12f), modifier = Modifier.size(20.dp))
                }
            }
            QuickStartDivider()
        }
        Row(Modifier.fillMaxWidth().heightIn(min = 56.dp).clickable(role = Role.Button, onClick = onAll).padding(vertical = ForgeMetrics.space2),
            verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(ICON_SIZE).background(Forge.colors.surface, CircleShape)
                    .border(BorderStroke(ForgeMetrics.hairline, Forge.colors.divider.copy(alpha = 0.35f)), CircleShape),
                contentAlignment = Alignment.Center) {
                Icon(Icons.Rounded.Search, contentDescription = null, tint = Forge.colors.textSecondary,
                     modifier = Modifier.size(20.dp))
            }
            Spacer(Modifier.width(ForgeMetrics.space3))
            Text(stringResource(R.string.forge_th_all_workouts), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold),
                 color = Forge.colors.text, modifier = Modifier.weight(1f))
            Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, contentDescription = null, tint = Forge.colors.textTertiary)
        }
    }
}

@Composable
private fun QuickStartDivider() {
    HorizontalDivider(color = Forge.colors.divider.copy(alpha = 0.5f), thickness = ForgeMetrics.hairline,
                      modifier = Modifier.padding(start = ICON_SIZE + ForgeMetrics.space3))
}

@Composable
private fun SymbolIcon(icon: ImageVector) {
    Box(Modifier.size(ICON_SIZE).background(Forge.colors.trainingAccent.copy(alpha = 0.12f), CircleShape),
        contentAlignment = Alignment.Center) {
        Icon(icon, contentDescription = null, tint = Forge.colors.trainingAccent.legibleOnWash(0.12f), modifier = Modifier.size(20.dp))
    }
}

/** One startable line: the row starts at once, the settings button opens the choices first (`QuickStartRow`). */
@Composable
private fun QuickStartRow(title: String, detail: String?, onStart: () -> Unit, onSettings: (() -> Unit)? = null,
                          icon: @Composable () -> Unit) {
    Row(Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(vertical = ForgeMetrics.space2),
        verticalAlignment = Alignment.CenterVertically) {
        Row(Modifier.weight(1f).clickable(role = Role.Button, onClick = onStart), verticalAlignment = Alignment.CenterVertically) {
            icon()
            Spacer(Modifier.width(ForgeMetrics.space3))
            Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
                Text(title, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text,
                     maxLines = 2, overflow = TextOverflow.Ellipsis)
                if (detail != null) {
                    Text(detail, style = Forge.type.footnote, color = Forge.colors.textSecondary, maxLines = 2,
                         overflow = TextOverflow.Ellipsis)
                }
            }
        }
        if (onSettings != null) {
            Box(Modifier.size(44.dp).clickable(role = Role.Button, onClick = onSettings), contentAlignment = Alignment.Center) {
                Icon(Icons.Rounded.Tune, stringResource(R.string.forge_th_workout_settings),
                     tint = Forge.colors.textSecondary, modifier = Modifier.size(20.dp))
            }
        }
        Box(Modifier.size(44.dp).clickable(role = Role.Button, onClick = onStart), contentAlignment = Alignment.Center) {
            Box(Modifier.size(32.dp).background(Forge.colors.accentFill, CircleShape), contentAlignment = Alignment.Center) {
                Icon(Icons.Rounded.PlayArrow, contentDescription = null, tint = Forge.colors.onAccentFixed, modifier = Modifier.size(18.dp))
            }
        }
    }
}

@Composable
private fun WeekStrip(week: List<CoreTraining.PlannedDay>, onDay: (CoreTraining.PlannedDay) -> Unit) {
    val locale = Locale.getDefault()
    ForgeCard(Modifier.fillMaxWidth()) {
        Row(horizontalArrangement = Arrangement.spacedBy(7.dp)) {
            week.forEach { d ->
                val date = LocalDate.parse(d.day)
                val spoken = date.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.FULL)) + ", " +
                    StudioText.t("%lld routines", d.routineIds.size)
                Column(
                    Modifier.weight(1f)
                        .background(if (d.isToday) Forge.colors.trainingAccent.copy(alpha = 0.10f) else Color.Transparent,
                                    RoundedCornerShape(12.dp))
                        .clickable(role = Role.Button) { onDay(d) }.clearAndSetSemantics {
                            contentDescription = spoken; role = Role.Button; onClick(action = { onDay(d); true })
                        }.padding(vertical = 8.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Text(date.dayOfWeek.getDisplayName(TextStyle.NARROW, locale), style = Forge.type.caption,
                         color = Forge.colors.textTertiary)
                    Text(date.dayOfMonth.toString(), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold),
                         color = Forge.colors.text)
                    Box(Modifier.size(6.dp).background(
                        if (d.routineIds.isEmpty()) Forge.colors.border else Forge.colors.trainingAccent, CircleShape))
                }
            }
        }
    }
}

/** A routine card (`routinesCard`): its muscles, title and size, Start, and the options menu. */
@Composable
private fun RoutineCard(routine: CoreTraining.Routine, onStart: () -> Unit, onEdit: () -> Unit,
                        onDuplicate: (String) -> Unit, onDelete: () -> Unit) {
    var menu by remember { mutableStateOf(false) }
    val copyTitle = stringResource(R.string.forge_th_copy_title, routine.title)
    ForgeCard(Modifier.fillMaxWidth()) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            if (routine.muscles.isEmpty()) {
                Box(Modifier.width(72.dp), contentAlignment = Alignment.Center) {
                    Icon(Icons.AutoMirrored.Rounded.ListAlt, contentDescription = null, tint = Forge.colors.trainingAccent)
                }
            } else {
                MiniMusclePreview(routine.muscles)
            }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text(routine.title, style = Forge.type.headline, color = Forge.colors.text, maxLines = 2,
                     overflow = TextOverflow.Ellipsis)
                Text(listOfNotNull(routine.planTitle?.ifEmpty { null },
                                   androidx.compose.ui.res.pluralStringResource(R.plurals.forge_nx_exercises, routine.exerciseCount, routine.exerciseCount)).joinToString(" · "),
                     style = Forge.type.caption, color = Forge.colors.textTertiary)
            }
            Box(Modifier.height(34.dp).width(44.dp).background(Forge.colors.accentFill, RoundedCornerShape(17.dp))
                    .clickable(role = Role.Button, onClick = onStart), contentAlignment = Alignment.Center) {
                Icon(Icons.Rounded.PlayArrow, stringResource(R.string.forge_training_start_routine, routine.title),
                     tint = Forge.colors.onAccentFixed, modifier = Modifier.size(18.dp))
            }
            Box {
                Box(Modifier.size(28.dp).border(BorderStroke(1.5.dp, Forge.colors.textSecondary), CircleShape)
                        .clickable(role = Role.Button) { menu = true }, contentAlignment = Alignment.Center) {
                    Icon(Icons.Rounded.MoreHoriz, stringResource(R.string.forge_th_routine_options),
                         tint = Forge.colors.textSecondary, modifier = Modifier.size(16.dp))
                }
                DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                    DropdownMenuItem(text = { Text(stringResource(R.string.forge_th_edit)) },
                                     onClick = { menu = false; onEdit() })
                    DropdownMenuItem(text = { Text(stringResource(R.string.forge_th_duplicate)) },
                                     onClick = { menu = false; onDuplicate(copyTitle) })
                    DropdownMenuItem(text = { Text(stringResource(R.string.forge_th_delete),
                                                   color = ForgeTokens.Color.systemRed.resolve()) },
                                     onClick = { menu = false; onDelete() })
                }
            }
        }
    }
}

@Composable
private fun SessionRow(session: CoreTraining.Session, onOpen: () -> Unit) {
    Row(Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onOpen), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(session.title, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text,
                 maxLines = 2, overflow = TextOverflow.Ellipsis)
            Text(stringResource(R.string.forge_th_session_line, session.exerciseCount, session.workingSets),
                 style = Forge.type.caption, color = Forge.colors.textTertiary)
        }
        Text(longDate(session.startTs), style = Forge.type.caption, color = Forge.colors.textTertiary)
        Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, contentDescription = null, tint = Forge.colors.textTertiary,
             modifier = Modifier.size(16.dp))
    }
}

private fun longDate(ts: Long): String = Instant.ofEpochSecond(ts).atZone(ZoneId.systemDefault())
    .format(DateTimeFormatter.ofLocalizedDate(FormatStyle.LONG).withLocale(Locale.getDefault()))

/**
 * A year of training days (`TrainingActivityHeatmap`): one column per week, one row per weekday, the squares scaled
 * to the card's width, darker for more time logged.
 */
@Composable
internal fun ActivityHeatmap(days: List<CoreTraining.ActivityDay>) {
    val columns = maxOf(1, (days.size + 6) / 7)
    val accent = Forge.colors.trainingAccent
    val empty = Forge.colors.border.copy(alpha = Forge.colors.border.alpha * 0.55f)
    val trained = days.count { it.minutes > 0 }
    val minutes = days.sumOf { it.minutes }.toInt()
    val time = StudioText.t("%lld h %lld min", minutes / 60, minutes % 60)
    val spoken = StudioText.t("Training days in the past year: %lld. Time logged: %@.", trained, time)
    Canvas(Modifier.fillMaxWidth().aspectRatio(columns / 7f).semantics { contentDescription = spoken }) {
        val pitch = size.width / columns
        val gap = maxOf(1f, pitch * 0.22f)
        val cell = pitch - gap
        days.forEachIndexed { index, day ->
            val color = if (day.minutes <= 0) empty
                        else accent.copy(alpha = 0.25f + (day.minutes / 90).coerceIn(0.18, 1.0).toFloat() * 0.75f)
            drawRoundRect(color, Offset((index / 7) * pitch, (index % 7) * pitch), Size(cell, cell),
                          CornerRadius(minOf(2.dp.toPx(), cell * 0.25f)))
        }
    }
}

// MARK: - Pages

/** The weekly schedule (`TrainingScheduleEditorView`): per weekday, a switch for each routine. */
@Composable
private fun ScheduleEditor(routines: List<CoreTraining.Routine>, onClose: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val schedule = remember {
        mutableStateMapOf<Int, List<String>>().apply {
            for (day in 1..7) put(day, routines.filter { day in it.weekdays }.map { it.id })
        }
    }
    BackHandler { onClose() }
    val locale = Locale.getDefault()
    SettingsColumn {
        PageTitle(stringResource(R.string.forge_th_weekly_schedule), onClose, trailing = {
            TextButton(enabled = routines.isNotEmpty(), onClick = {
                scope.launch {
                    val saved = core(context) { CoreTraining.setSchedule(schedule.toMap()) }
                    if (saved != true) sayFailed(context, "The schedule could not be saved.")
                    onClose()
                }
            }) { Text(stringResource(R.string.forge_th_save), color = Forge.colors.trainingAccent.legibleText(),
                      style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold)) }
        })
        if (routines.isEmpty()) {
            ForgeCard(Modifier.fillMaxWidth()) {
                Column(Modifier.fillMaxWidth().padding(vertical = ForgeMetrics.space5),
                       horizontalAlignment = Alignment.CenterHorizontally,
                       verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                    Icon(Icons.Rounded.CalendarMonth, contentDescription = null, tint = Forge.colors.textTertiary)
                    Text(stringResource(R.string.forge_th_no_routines_yet), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold),
                         color = Forge.colors.text)
                    Text(stringResource(R.string.forge_th_no_routines_detail), style = Forge.type.caption,
                         color = Forge.colors.textSecondary)
                }
            }
        } else {
            for (day in 1..7) {
                Column {
                    SectionHeader(DayOfWeek.of(day).getDisplayName(TextStyle.FULL, locale),
                                  Modifier.padding(bottom = ForgeMetrics.space1))
                    ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius,
                              contentPadding = ForgeMetrics.space2) {
                        routines.forEachIndexed { i, routine ->
                            Box(Modifier.padding(horizontal = ForgeMetrics.space2)) {
                                ForgeToggleRow(routine.title, null, routine.id in schedule[day].orEmpty()) { enabled ->
                                    val ids = schedule[day].orEmpty()
                                    schedule[day] = if (enabled) (ids + routine.id).distinct() else ids - routine.id
                                }
                            }
                            if (i < routines.lastIndex) RowDivider()
                        }
                    }
                }
            }
        }
    }
}

/** A write the store refused, said where the wearer stands. [key]: the English catalogue key. */
internal fun sayFailed(context: android.content.Context, key: String) =
    android.widget.Toast.makeText(context, StudioText.t(key), android.widget.Toast.LENGTH_LONG).show()

/** One date's training: a rest day or other routines, without touching the weekly schedule. */
@Composable
private fun DayEditor(day: CoreTraining.PlannedDay, routines: List<CoreTraining.Routine>, onClose: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var rest by remember { mutableStateOf(day.change == "rest") }
    var chosen by remember { mutableStateOf(day.routineIds.toSet()) }
    fun write(failure: String, change: () -> Boolean) {
        scope.launch {
            if (core(context) { change() } != true) sayFailed(context, failure)
            onClose()
        }
    }
    BackHandler { onClose() }
    SettingsColumn {
        PageTitle(LocalDate.parse(day.day).format(DateTimeFormatter.ofLocalizedDate(FormatStyle.FULL)), onClose, trailing = {
            TextButton(onClick = {
                val ids = routines.map { it.id }.filter { it in chosen }
                write("The day could not be changed.") { CoreTraining.setDay(day.day, ids, rest) }
            }) { Text(stringResource(R.string.forge_th_save), color = Forge.colors.trainingAccent.legibleText(),
                      style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold)) }
        })
        ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius, contentPadding = ForgeMetrics.space2) {
            Box(Modifier.padding(horizontal = ForgeMetrics.space2)) {
                ForgeToggleRow(StudioText.t("Rest day"),
                               StudioText.t("A day change affects this date only. Your weekly schedule stays intact."), rest) { rest = it }
            }
        }
        if (!rest && routines.isNotEmpty()) Column {
            SectionHeader(stringResource(R.string.forge_th_routines), Modifier.padding(bottom = ForgeMetrics.space1))
            ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius, contentPadding = ForgeMetrics.space2) {
                routines.forEachIndexed { i, routine ->
                    Box(Modifier.padding(horizontal = ForgeMetrics.space2)) {
                        ForgeToggleRow(routine.title, null, routine.id in chosen) { on ->
                            chosen = if (on) chosen + routine.id else chosen - routine.id
                        }
                    }
                    if (i < routines.lastIndex) RowDivider()
                }
            }
        }
        if (day.change != null) TintButton(StudioText.t("Use weekly schedule")) {
            write("The day could not be reset.") { CoreTraining.resetDay(day.day) }
        }
    }
}

/** The starter plans (`starterPlans`): a tap adds one as an editable routine. */
@Composable
private fun StarterPlans(onClose: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var starters by remember { mutableStateOf<List<CoreTraining.Starter>>(emptyList()) }
    LaunchedEffect(Unit) { starters = core(context) { CoreTraining.starters() } }
    BackHandler { onClose() }
    SettingsColumn {
        PageTitle(stringResource(R.string.forge_th_starter_plans), onClose)
        ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius, contentPadding = 0.dp) {
            starters.forEachIndexed { i, starter ->
                Column(Modifier.fillMaxWidth().clickable(role = Role.Button) {
                    scope.launch { core(context) { CoreTraining.addStarter(starter.index) }; onClose() }
                }.padding(horizontal = ForgeMetrics.cardPadding, vertical = 10.dp),
                       verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(starter.title, style = Forge.type.headline, color = Forge.colors.text)
                    Text(starter.exercises.joinToString(" · "), style = Forge.type.caption,
                         color = Forge.colors.textSecondary, maxLines = 2, overflow = TextOverflow.Ellipsis)
                }
                if (i < starters.lastIndex) HubDivider()
            }
        }
        Text(stringResource(R.string.forge_th_starter_footer), style = Forge.type.footnote,
             color = Forge.sceneInk.secondary, modifier = Modifier.padding(horizontal = ForgeMetrics.space4))
    }
}

// MARK: - The session in progress

/**
 * A strength session in progress (iOS `LiftSessionView`, list form): each exercise with its sets, weight and reps
 * editable, a set ticked off when done, sets and exercises added or removed. Every change goes through the core and
 * the draft it saves, so a session survives the app being closed exactly as on the iPhone.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun ForgeTrainingSession(exercises: List<CoreTraining.Exercise>, onClose: () -> Unit,
                                 onSaved: (String) -> Unit = { onClose() },
                                 strap: StrapTapHost? = null,
                                 heartRate: () -> Int? = { null }) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    // The rest after a completed set (`LiftSessionView.restBand`); the screen stays on while logging when asked.
    // It belongs to the workout, not to this page: leaving the page keeps it and its alarm running (`KeptRest`).
    var rest by remember { KeptRest.of(context) }
    KeepScreenOnWhileLogging()
    TrackLoggerOnScreen()
    var draft by remember { mutableStateOf<CoreTraining.Draft?>(null) }
    var picking by remember { mutableStateOf(false) }
    /** The exercise being swapped (Q29); the picker then replaces it instead of adding one. */
    var swapping by remember { mutableStateOf<String?>(null) }
    /** "This joint hurts" (Q24): the entry and the core's answer, shown as a choice of swaps. */
    var painFor by remember { mutableStateOf<Pair<String, CoreTraining.JointPain>?>(null) }
    /** "Machine is taken": the entry and the core's answer, what to do meanwhile. */
    var takenFor by remember { mutableStateOf<Pair<String, CoreTraining.WhileTaken>?>(null) }
    val view = androidx.compose.ui.platform.LocalView.current
    // The exercise a set is being spoken for ([SpokenSetSheet]).
    var speaking by remember { mutableStateOf<String?>(null) }
    // The plate calculator's starting total, while it is open (`TrainingPlateRequest`).
    var plateTarget by remember { mutableStateOf<Double?>(null) }
    // The exercise whose library page, with the wearer's history of it, is open ("Exercise history").
    var historyFor by remember { mutableStateOf<String?>(null) }
    var finishing by remember { mutableStateOf(false) }
    // Why a finish did not save, as the core names it, so the dialog stops blaming the sets for a clock
    // that went backwards or a store that refused the write (#43, #47).
    var finishProblem by remember { mutableStateOf<CoreTraining.Finish?>(null) }
    val definitions = remember(exercises) { exercises.associateBy { it.id } }
    // Settings › Training's per-set effort scale; "off" hides the column and keeps ratings already logged.
    val storedEffortScale = remember { com.noop.ui.NoopPrefs.of(context).getString(CorePrefs.EFFORT_SCALE, null) ?: "rpe" }
    // How much this page shows (`WorkoutDetail`), its words and the one offer, from the core.
    var detail by remember { mutableStateOf<CoreWorkoutDetail.Page?>(null) }
    var level by remember { mutableStateOf(com.noop.ui.NoopPrefs.of(context).getString(CoreWorkoutDetail.KEY, null) ?: CoreWorkoutDetail.FULL) }
    val full = level == CoreWorkoutDetail.FULL
    val effortScale = if (full) storedEffortScale else "off"
    var guidedStep by remember { mutableStateOf<CoreWorkoutDetail.Step?>(null) }
    var guidedRead by remember { mutableStateOf(false) }
    /** The exercise and set the guided page just completed, for taking a mistaken tap back. */
    var guidedUndo by remember { mutableStateOf<Pair<String, String>?>(null) }
    fun setLevel(key: String) {
        level = key
        com.noop.ui.NoopPrefs.of(context).edit().putString(CoreWorkoutDetail.KEY, key).apply()
        detail = detail?.copy(level = key, offer = null)
    }
    LaunchedEffect(Unit) {
        val prefs = com.noop.ui.NoopPrefs.of(context)
        detail = core(context) { CoreWorkoutDetail.page(prefs.getString(CoreWorkoutDetail.KEY, null), prefs.getString(CoreWorkoutDetail.OFFERED, null),
                                                              prefs.getLong(CoreWorkoutDetail.GUIDED_SINCE, 0)) }
        detail?.let { prefs.edit().putLong(CoreWorkoutDetail.GUIDED_SINCE, it.guidedSince).apply() }
    }
    // Settings › Training's "Workout view", also switched from the page's menu (`ActiveWorkoutLayout`).
    var layout by remember { mutableStateOf(com.noop.ui.NoopPrefs.of(context).getString(WORKOUT_LAYOUT, "list") ?: "list") }
    var effortRequest by remember { mutableStateOf<Pair<String, CoreTraining.DraftSet>?>(null) }
    LaunchedEffect(Unit) { draft = core(context) { CoreTraining.draft() }.also { KeptRest.belongsTo(context, it) } }
    LaunchedEffect(Unit) { withContext(Dispatchers.IO) { RestRules.load(context) } }
    // The page's one line of passing news: why a strap double-tap did nothing
    // (`NativeWorkoutSessionModel.strapDoubleTap`), and that a change was not saved. Tapping it clears it.
    var strapNotice by remember { mutableStateOf<String?>(null) }
    // Coaching in the gym (W2-1, iOS `NativeWorkoutSessionModel.loadOffer`, `lighterDay`, `GymRestReadiness`): the
    // one next weight after a set (W3-C: the logged reserve's offer first, else the history's), the lighter day at the
    // start and the ready cue, all decided and worded in the core.
    var coachHint by remember { mutableStateOf<CoreGymCoach.Hint?>(null) }
    var lighter by remember { mutableStateOf<CoreGymCoach.Lighter?>(null) }
    var coach by remember { mutableStateOf(CoreGymCoach.State(false, null)) }
    var cue by remember { mutableStateOf(CoreGymCoach.Cue.NONE) }
    /** Live readings of this sitting (epoch seconds, bpm), about three hours at most, for the set's peak. */
    val liveSamples = remember { ArrayDeque<Pair<Long, Int>>() }
    val chargeName = stringResource(R.string.trends_charge)
    LaunchedEffect(Unit) {
        coach = core(context) { CoreGymCoach.state(emptyList()) }
        if (coach.mayCoach) {
            val dismissed = dismissedTrainingWorkouts(context)
            lighter = core(context) { CoreGymCoach.lighterDay(chargeName, dismissed) }
        }
    }
    LaunchedEffect(Unit) {
        var tick = 0
        while (true) {
            val nowSec = System.currentTimeMillis() / 1000
            heartRate()?.takeIf { it > 0 }?.let { bpm ->
                if (liveSamples.lastOrNull()?.first != nowSec) liveSamples.addLast(nowSec to bpm)
                while (liveSamples.size > 10_800) liveSamples.removeFirst()
            }
            // The session's level is read again every half minute, as the strap flushes.
            if (tick % 30 == 29) {
                val bpms = liveSamples.map { it.second }
                coach = core(context) { CoreGymCoach.state(bpms) }
            }
            tick++
            delay(1_000)
        }
    }
    /**
     * After a logged set, or a reserve logged for one: the one next weight for that exercise (`GymCoach.nextSet`), the
     * logged reserve's offer first, else the history's while the dial lets the gym coach speak (the core checks it).
     */
    fun askCoach(exercise: String, set: String) = scope.launch {
        val dismissed = dismissedTrainingWorkouts(context)
        // The stored unit, step and plates; the core resolves the step and the unit by the iPhone's rule.
        val stepPrefs = TrainingStepPrefs.coreArgs(context)
        val hint = core(context) { CoreGymCoach.afterSet(exercise, set, stepPrefs, dismissed) }
        if (hint != null || coachHint?.exercise == exercise) coachHint = hint
    }
    /**
     * One change to the draft, through the core, which answers with the draft it SAVED. A nil answer is
     * therefore not nothing: the store refused the write (a busy timeout under a long backfill, a full
     * disk), or the draft is gone. Drawing the change anyway is what produced the report this screen is
     * known for: every set green and "mark at least one set as done" on the finish, because the finish
     * reads the store. So the screen keeps what the store has and says that the change did not take.
     */
    // One change at a time and in the order they were asked for: a typed number is stored before the step or the tick
    // that follows it.
    val changes = remember { Mutex() }
    fun change(block: () -> CoreTraining.Draft?) = scope.launch {
        val saved = changes.withLock { core(context, block)?.also { draft = it } }
        if (saved != null) return@launch
        // The workout was finished or dropped elsewhere while this page stayed open: there is nothing left to change.
        if (draft != null && core(context) { CoreTraining.snapshot(emptyList()) }?.hasDraft == false) { onClose(); return@launch }
        strapNotice = context.getString(R.string.forge_training_not_saved)
        (context.applicationContext as NoopApplication).ble
            .externalLog("Training: a change did not take — no draft, or the store refused the write")
    }
    // The exercise last removed or cut short, until it is brought back or the bar goes (iOS `removal`).
    var removal by remember { mutableStateOf<WorkoutRemoval?>(null) }
    fun takeOut(exercise: CoreTraining.DraftExercise, title: String, skipped: Boolean) {
        change {
            CoreTraining.exerciseUndo(exercise.id)?.let { removal = WorkoutRemoval(title, skipped, it) }
            if (skipped) CoreTraining.skipExercise(exercise.id) else CoreTraining.removeExercise(exercise.id)
        }
        if (!skipped && exercise.sets.any { it.id == rest?.setId }) rest = null
    }
    // Ticking a set off starts its rest. How long is the core's rule on both phones (`NativeWorkoutEngine.restTimer`): the
    // exercise's own, the warm-up's, the short pause after a rest-pause set, the walk inside a superset, none in a
    // circuit on the clock. It reads the saved draft, so it is asked once the tick is stored.
    fun startRest(exercise: String, set: String) = scope.launch {
        val ticked = System.currentTimeMillis()
        val pause = TrainingStepPrefs.restPauseSeconds(context)
        val due = core(context) { CoreStrengthRound.rest(exercise, set, pause) }
        RestNotification.announce(context, due.next)
        rest = if (due.seconds > 0) RunningRest(set, ticked + due.seconds * 1000L, ticked) else null
    }
    // The circuits and the timed set of the session, read once a second only while one of them runs.
    var clock by remember { mutableStateOf<CoreStrengthRound.Clock?>(null) }
    var strengthSheet by remember { mutableStateOf<LoggerSheet?>(null) }
    val draftNow = draft
    LaunchedEffect(draftNow) {
        if (draftNow == null || (draftNow.circuits.isEmpty() && draftNow.timedSetId == null)) { clock = null; return@LaunchedEffect }
        var left = clock?.timed?.takeIf { it.setId == draftNow.timedSetId }?.remaining
        while (true) {
            val read = core(context) { CoreStrengthRound.clock() }
            clock = read
            val now = read?.timed?.remaining
            // The set's time is up: said once, on the phone and on the wrist, and the set stays until it is finished.
            // With the page away the notification says it, and buzzes the wrist when it may.
            if ((left ?: 0) > 0 && now == 0) {
                timerEnded(context)
                if (!RestNotification.reachesStrap(context)) strap?.confirm?.invoke(2)
            }
            left = now
            if (draftNow.paused || (read?.timed == null && read?.circuits?.none { it.isRunning } != false)) break
            delay(1_000)
        }
    }
    // Its end as a notification too, for a phone that is locked or in another app, as the iPhone sets it. It outlives this
    // page while the set runs, and goes when the set is finished, paused or thrown away.
    val timedEnd = clock?.timed?.endsAtTs
    LaunchedEffect(draftNow?.timedSetId, draftNow?.paused, timedEnd) {
        if (draftNow == null) return@LaunchedEffect
        if (draftNow.timedSetId == null || draftNow.paused) RestNotification.cancelTimedSet(context)
        else if (timedEnd != null && timedEnd * 1000 > System.currentTimeMillis()) RestNotification.scheduleTimedSet(context, timedEnd * 1000)
    }
    /** Finishes the running timed set and starts the rest that follows it, as ticking a set does. */
    fun finishTimedSet() {
        val set = draft?.timedSetId ?: return
        val exercise = draft?.exercises?.firstOrNull { e -> e.sets.any { it.id == set } }?.id ?: return
        change { CoreTraining.finishTimedSet() }.invokeOnCompletion {
            if (draft?.timedSetId == null) { startRest(exercise, set); askCoach(exercise, set) }
        }
    }

    // A strap double-tap logs the next prepared set (`NativeWorkoutSessionModel.strapDoubleTap`); the core
    // picks the set, this page keeps the knock window and the confirming buzz.
    var lastStrapStepAt by remember { mutableStateOf(0L) }
    fun strapTap() = scope.launch {
        val host = strap ?: return@launch
        val now = System.currentTimeMillis()
        if (now - lastStrapStepAt in 0 until 5_000) {
            host.log("Strength session: double-tap not acted on, ${(now - lastStrapStepAt) / 1000} s after the last one it acted on (under 5 s is taken as a knock)")
            strapNotice = context.getString(R.string.forge_tap_knock)
            return@launch
        }
        val before = draft
        val step = core(context) { CoreTraining.strapStep() } ?: return@launch
        when (step.outcome) {
            "completed" -> {
                lastStrapStepAt = now
                host.confirm(1)
                strapNotice = null
                RestTimerPrefs.strapTapTipDone(context)
                val after = step.draft ?: return@launch
                draft = after
                after.exercises.forEach { e ->
                    e.sets.firstOrNull { set -> set.done && before?.exercises?.firstOrNull { it.id == e.id }
                        ?.sets?.firstOrNull { it.id == set.id }?.done == false }
                        ?.let {
                            startRest(e.id, it.id)
                            lighter = null
                            askCoach(e.id, it.id)
                        }
                }
                host.log("Strength session: double-tap completed the next set")
            }
            "paused" -> strapNotice = context.getString(R.string.forge_tap_paused)
            "allDone" -> strapNotice = context.getString(R.string.forge_tap_done)
            "missingNumbers" -> {
                val label = when {
                    step.warmup -> context.getString(R.string.forge_warmup)
                    step.segment == "restPause" -> context.getString(R.string.forge_rest_pause)
                    step.segment != null -> context.getString(R.string.forge_drop_set)
                    else -> context.getString(R.string.forge_set_n, step.number ?: 1)
                }
                val title = definitions[step.exerciseId]?.title ?: step.exerciseId.orEmpty()
                strapNotice = context.getString(R.string.forge_tap_missing, label, title)
            }
        }
        if (step.outcome != "completed") host.log("Strength session: double-tap not acted on (${step.outcome})")
    }
    DisposableEffect(strap) {
        if (strap != null && RestTimerPrefs.strapDoubleTap(context)) strap.claim { strapTap() }
        onDispose { strap?.claim?.invoke(null) }
    }
    BackHandler { onClose() }

    fun replace(entry: String, with: String, standIn: Boolean = false) {
        val steps = TrainingStepPrefs.coreArgs(context)
        val movesOn = level == CoreWorkoutDetail.GUIDED && guidedStep?.leads == true
        change { CoreTraining.replaceExercise(entry, with, steps, standIn = standIn, movesOn = movesOn) }
    }
    if (picking) {
        BackHandler { picking = false }
        ExercisePicker(multiple = false, onBack = { picking = false }) { ids ->
            picking = false
            ids.firstOrNull()?.let { id -> change { CoreTraining.addExercise(id) } }
        }
        return
    }
    swapping?.let { target ->
        BackHandler { swapping = null }
        ExercisePicker(multiple = false, onBack = { swapping = null }) { ids ->
            swapping = null
            ids.firstOrNull()?.let { id -> replace(target, id) }
        }
        return
    }
    painFor?.let { (entry, pain) ->
        androidx.compose.material3.AlertDialog(
            onDismissRequest = { painFor = null },
            title = { Text(pain.title) },
            text = {
                Column {
                    pain.suggestions.forEach { (id, title) ->
                        TextButton(onClick = { painFor = null; replace(entry, id) }) { Text(title) }
                    }
                    TextButton(onClick = { painFor = null; swapping = entry }) { Text(pain.library) }
                }
            },
            confirmButton = { TextButton(onClick = { painFor = null }) { Text(pain.keep) } })
    }
    takenFor?.let { (entry, taken) ->
        androidx.compose.material3.AlertDialog(
            onDismissRequest = { takenFor = null },
            title = { Text(taken.title) },
            text = {
                Column {
                    taken.doLater?.let { label ->
                        TextButton(onClick = { takenFor = null; change { CoreTraining.postponeExercise(entry) } }) { Text(label) }
                    }
                    taken.suggestions.forEach { (id, title) ->
                        TextButton(onClick = { takenFor = null; replace(entry, id, standIn = true) }) { Text(title) }
                    }
                    TextButton(onClick = { takenFor = null; swapping = entry }) { Text(taken.library) }
                }
            },
            confirmButton = { TextButton(onClick = { takenFor = null }) { Text(taken.wait) } })
    }
    historyFor?.let { id ->
        BackHandler { historyFor = null }
        ForgeExerciseDetailPage(id, onClose = { historyFor = null }, instructionsFirst = level == CoreWorkoutDetail.GUIDED)
        return
    }
    plateTarget?.let { kg ->
        ForgePlateCalculator(kg, onClose = { plateTarget = null })
        return
    }
    val d = draft
    val massUnits = strengthUnits()
    val distanceUnits = com.noop.ui.UnitPrefs.distanceSystem(context)
    // The header's running figures and the PREVIOUS column, both from the core (`WorkoutLoggerHeader`, `previousCell`).
    var figures by remember { mutableStateOf<CoreTraining.Figures?>(null) }
    LaunchedEffect(d) { if (d != null) figures = core(context) { CoreTraining.figures() } }
    LaunchedEffect(d, level) {
        if (d != null && level == CoreWorkoutDetail.GUIDED) {
            guidedStep = core(context) { CoreWorkoutDetail.step() }
            guidedRead = true
        }
    }
    // A circuit runs on its own card and clock, so such a workout keeps the list.
    val guides = level == CoreWorkoutDetail.GUIDED && guidedStep?.leads == true
    // Until the first step is read, neither view is drawn: the list would show for a moment and jump.
    val listed = !guides && (level != CoreWorkoutDetail.GUIDED || guidedRead)
    // Nothing is left to rest for after the last set.
    LaunchedEffect(guides, guidedStep?.set, rest != null) { if (guides && guidedStep?.set == null) rest = null }
    val setIds = d?.exercises?.flatMap { e -> e.sets.map { it.id } }
    var previous by remember { mutableStateOf<Map<String, CoreTraining.PreviousSet>>(emptyMap()) }
    LaunchedEffect(setIds) {
        if (setIds != null) previous = withContext(Dispatchers.IO) {
            CoreTraining.previousSets(dismissedTrainingWorkouts(context), effortScale)
        }
    }
    // The line that helps with the weight of an exercise done for the first time (`FirstTimeGuide`): which exercises are
    // new is asked once per list of exercises, the line again after each change.
    val exerciseIds = d?.exercises?.map { it.exerciseId }?.toSet()
    var newExercises by remember { mutableStateOf<List<String>>(emptyList()) }
    LaunchedEffect(exerciseIds) {
        if (exerciseIds != null) newExercises = withContext(Dispatchers.IO) {
            CoreTraining.newExercises(dismissedTrainingWorkouts(context))
        }
    }
    var firstTimeLines by remember { mutableStateOf<Map<String, String>>(emptyMap()) }
    LaunchedEffect(d, newExercises) {
        if (d != null) firstTimeLines = withContext(Dispatchers.IO) { CoreTraining.firstTimeLines(newExercises) }
    }
    var restRequest by remember { mutableStateOf<CoreTraining.DraftExercise?>(null) }
    var noteRequest by remember { mutableStateOf<CoreTraining.DraftExercise?>(null) }
    var confirmingDiscard by remember { mutableStateOf(false) }
    var confirmingPartial by remember { mutableStateOf(false) }
    /**
     * What the draft held when a finish was attempted, which is all this screen can attribute about one.
     * It names the sets rather than the outcome, so a log line carrying it says why a refusal was right
     * ("0 ticked") or that it was not ("9 ticked" against the core finding no completed work).
     */
    fun draftShape(): String {
        val exercises = draft?.exercises ?: emptyList()
        val sets = exercises.sumOf { it.sets.size }
        val ticked = exercises.sumOf { e -> e.sets.count { it.done } }
        return "${exercises.size} exercise(s), $sets set(s), $ticked ticked"
    }

    /**
     * Save the workout and, when it does not save, say why. The reason is the core's, and every attempt is
     * written to the strap log with the draft's shape, the save included.
     *
     * Until 2026-11-15 only a failure that was not about the sets was logged, on the grounds that an empty
     * workout is the wearer's own doing and not worth a line. The effect was a log that could not answer
     * the one report this screen produces. A tester wrote on 2026-11-14 that a routine finished once and
     * then never again, and his strap log held nothing at all about either: not the save, not the refusals,
     * because the common refusal was the excluded one and the save was never logged in the first place. A
     * workout finish happens a handful of times a day, so the cost of saying so is nothing.
     */
    suspend fun finishWorkout(rpe: Double?) {
        val shape = draftShape()
        val finished = core(context) { CoreTraining.finishSession(rpe) }
        val outcome = finished?.outcome ?: CoreTraining.Finish.NO_CORE
        val ble = (context.applicationContext as NoopApplication).ble
        if (outcome == CoreTraining.Finish.SAVED) {
            KeptRest.end(context)
            ble.externalLog("Training: workout saved — $shape")
            // Every reader of the store reads again, the goal cards included: without it the tab kept "no workouts
            // this week" and the goal at 0/4 after a saved session (emulator walk-through 2026-11-27).
            com.noop.core.CoreShadow.noteDataChanged()
            // intervals.icu: the core uploads the session now when uploads are on and automatic.
            com.noop.ui.IntervalsICUAutoScheduler.afterWorkoutSaved(context)
            finished?.sessionId?.let(onSaved) ?: onClose()
            return
        }
        finishing = false
        finishProblem = outcome
        ble.externalLog("Training: the workout did not save — $outcome ($shape)")
    }

    /**
     * The finish button's own guard: without a ticked set there is nothing to save, so the core is never
     * asked and it reports the same reason the core would have. That short-circuit is why the refusal has
     * to be logged HERE as well — a log written only where the core answers stays silent on the most
     * common refusal of all, and says nothing about what the draft held when it happened.
     *
     * It reads [draft], the state, NOT the `d` snapshot the body takes. The top bar used to be handed
     * `::requestFinish`, and a reference to a local function carries the locals it closed over: the one
     * the bar kept was made on the first composition, when the draft had not loaded yet, so the guard
     * asked an empty draft for ever after. Every tick was stored, the header counted them, the screen drew
     * them, and the finish said "mark at least one set as done" — the loop reported on Discord on
     * 2026-11-20 and reproduced here. The bar now gets a lambda, and the guard reads the state through it,
     * so neither half can go stale again.
     */
    fun requestFinish() {
        if (draft?.exercises?.any { e -> e.sets.any { it.done } } == true) {
            // As iOS: open sets are said before the rating, since only ticked ones are saved.
            if (draft?.exercises?.any { e -> e.sets.any { !it.done } } == true) confirmingPartial = true
            else finishing = true
            return
        }
        finishProblem = CoreTraining.Finish.NO_COMPLETED_WORK
        (context.applicationContext as NoopApplication).ble
            .externalLog("Training: finish refused before the core was asked — ${draftShape()}")
    }

    /** A set was ticked off: its rest and the next weight, once the tick is stored. */
    fun afterTick(exercise: String, set: String, saving: Job) {
        // The start has passed: an unanswered lighter-day card goes (the ledger keeps it as said).
        lighter = null
        saving.invokeOnCompletion { startRest(exercise, set); askCoach(exercise, set) }
    }
    /** A spoken set the wearer confirmed (iOS `logSpoken`): the core writes its row and ticks a new one off, then the rest starts as after any tick. */
    suspend fun logSpoken(proposal: org.json.JSONObject, entry: String): Boolean {
        val saved = changes.withLock {
            CoreInput.spokenSave(context, proposal, entry).json?.also { core(context) { CoreTraining.draft() }?.let { draft = it } }
        } ?: return false
        val exercise = saved.optString("exercise")
        val set = saved.optString("set")
        if (saved.optBoolean("isNew")) {
            guidedUndo = exercise to set
            lighter = null
            ForgeHaptic.COMMIT.play(view)
            startRest(exercise, set)
        }
        askCoach(exercise, set)
        return true
    }
    speaking?.let { entry -> SpokenSetSheet(entry, onDismiss = { speaking = null }) { logSpoken(it, entry) } }
    fun askTaken(entry: String) = scope.launch {
        val dismissed = dismissedTrainingWorkouts(context)
        withContext(Dispatchers.IO) { CoreTraining.whileTaken(context, entry, dismissed) }?.let { takenFor = entry to it }
    }
    fun askPain(exercise: CoreTraining.DraftExercise) = scope.launch {
        withContext(Dispatchers.IO) { CoreTraining.jointPain(context, exercise.exerciseId) }?.let { painFor = exercise.id to it }
    }

    /** One set and one button (iOS `guidedContent`); once no set is open, the way out. */
    @Composable
    fun Guided(session: CoreTraining.Draft, step: CoreWorkoutDetail.Step) {
        val undo: (() -> Unit)? = guidedUndo?.let { (exercise, id) ->
            {
                guidedUndo = null
                rest = null
                session.exercises.firstOrNull { it.id == exercise }?.sets?.firstOrNull { it.id == id && it.done }?.let { set ->
                    change { CoreTraining.setValues(exercise, set.copy(done = false)); CoreTraining.selectExercise(exercise) }
                }
            }
        }
        val exercise = session.exercises.firstOrNull { it.id == step.exercise }
        val set = exercise?.sets?.firstOrNull { it.id == step.set }
        if (exercise == null || set == null) {
            // Only the core's word ends the workout: an exercise just swapped is unknown until the next answer.
            if (step.set == null) GuidedEnd(step, undo, onAdd = { picking = true }) { requestFinish() }
            return
        }
        val definition = definitions[exercise.exerciseId]
        val columns = TrainingSetInput.columns(definition?.mode ?: "weight_reps", definition?.unilateral == true, exercise.loadSemantics)
        val timed = TrainingSetInput.Seconds in columns && TrainingSetInput.Distance !in columns && session.timedSetId == null
        GuidedSetPage(step, figures, exercise, set, definition?.title ?: exercise.exerciseId, columns, firstTimeLines[exercise.id],
                      progressionLine(exercise.progressionReason), massUnits, distanceUnits, GuidedActions(
            undo = undo,
            adjust = { field, up ->
                val steps = TrainingStepPrefs.coreArgs(context)
                change { CoreWorkoutDetail.adjust(set.id, field.coreName, up, steps) }
            },
            commit = { typed -> change { CoreTraining.setValues(exercise.id, typed) } },
            done = { typed ->
                guidedUndo = exercise.id to set.id
                afterTick(exercise.id, set.id, change { CoreTraining.setValues(exercise.id, typed) })
            },
            startTimed = if (timed) { { rest = null; change { CoreTraining.startTimedSet(exercise.id, set.id) } } } else null,
            taken = { askTaken(exercise.id) }, howTo = { historyFor = exercise.exerciseId }, hurts = { askPain(exercise) },
            speak = { speaking = exercise.id }))
    }

    var openFigure by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf<String?>(null) }

    @Composable
    fun ExerciseCard(exercise: CoreTraining.DraftExercise, compact: Boolean) {
        val definition = definitions[exercise.exerciseId]
        val title = definition?.title ?: stringResource(R.string.forge_report_exercise)
        val mode = definition?.mode ?: "weight_reps"
        val columns = TrainingSetInput.columns(mode, definition?.unilateral == true, exercise.loadSemantics)
        // A movement the catalogue calls bodyweight can still carry a plate; the switch sits in this
        // exercise's own menu and the column above follows it (#43).
        val bodyweight = mode == "bodyweight_reps" || mode == "repetitions"
        val carriesWeight = exercise.loadSemantics == "added_bodyweight"
        val previousColumn = showsPreviousColumn(mode)
        ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius) {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                LoggerExerciseHeader(title, if (compact) null else definition?.primaryMuscle?.let { muscleName(it) }, picture = {
                    ForgeFigureThumb(exercise.exerciseId, title) { openFigure = if (openFigure == exercise.id) null else exercise.id }
                }) {
                    if (compact) {
                        Text(stringResource(R.string.forge_count_of, exercise.sets.count { it.done }, exercise.sets.size),
                             style = Forge.type.caption, color = Forge.colors.textSecondary)
                    } else Box {
                        var menu by remember { mutableStateOf(false) }
                        IconButton(onClick = { menu = true }) {
                            Icon(Icons.Rounded.MoreHoriz, stringResource(R.string.forge_lg_exercise_options), tint = Forge.colors.trainingAccent)
                        }
                        DropdownMenu(menu, onDismissRequest = { menu = false }) {
                            // First in the menu: the one entry the wearer needs in a hurry.
                            if (exercise.sets.any { !it.done }) DropdownMenuItem(
                                text = { Text(StudioText.t("Machine is taken")) },
                                onClick = { menu = false; askTaken(exercise.id) })
                            if (mode == "weight_reps") DropdownMenuItem(text = { Text(stringResource(R.string.forge_pl_title)) }, onClick = {
                                menu = false; plateTarget = exercise.sets.firstOrNull { !it.warmup }?.weightKg ?: 60.0
                            })
                            if (bodyweight) DropdownMenuItem(
                                text = { Text(stringResource(if (carriesWeight) R.string.forge_lg_added_weight_off
                                                             else R.string.forge_lg_added_weight_on)) },
                                onClick = {
                                    menu = false
                                    change {
                                        CoreTraining.loadSemantics(exercise.id,
                                            if (carriesWeight) "bodyweight_only" else "added_bodyweight")
                                    }
                                })
                            // Swap and superset (Q29), as the iPhone's exercise menu.
                            DropdownMenuItem(text = { Text(stringResource(R.string.forge_lg_swap)) },
                                             onClick = { menu = false; swapping = exercise.id })
                            DropdownMenuItem(text = { Text(stringResource(R.string.forge_lg_joint_hurts)) },
                                             onClick = { menu = false; askPain(exercise) })
                            if (exercise.supersetId != null) DropdownMenuItem(
                                text = { Text(stringResource(R.string.forge_lg_superset_remove)) },
                                onClick = { menu = false; change { CoreTraining.dissolveSuperset(exercise.id) } })
                            else if (full) {
                                if (draft?.exercises?.lastOrNull()?.id != exercise.id) DropdownMenuItem(
                                    text = { Text(stringResource(R.string.forge_lg_superset_next)) },
                                    onClick = { menu = false; change { CoreTraining.supersetWithNext(exercise.id) } })
                                if ((draft?.exercises?.size ?: 0) > 1) DropdownMenuItem(
                                    text = { Text(StudioText.t("Superset with others")) },
                                    onClick = { menu = false; strengthSheet = LoggerSheet.Superset(exercise.id) })
                            }
                            val group = exercise.supersetId
                            if (full && group != null && clock?.circuits?.firstOrNull { it.group == group }?.isStarted != true) DropdownMenuItem(
                                text = { Text(StudioText.t("As a circuit on the clock")) },
                                onClick = { menu = false; strengthSheet = LoggerSheet.Circuit(group) })
                            if (full && TrainingSetInput.Reps in columns && exercise.sets.any { !it.warmup && !it.done }) DropdownMenuItem(
                                text = { Text(StudioText.t("Hold each repetition")) },
                                onClick = { menu = false; strengthSheet = LoggerSheet.Hold(exercise.id) })
                            // The rest of the iPhone's exercise menu, its words from the shared catalogue.
                            DropdownMenuItem(text = { Text(StudioText.t("Add warm-up set")) },
                                             onClick = { menu = false; change { CoreTraining.addWarmup(exercise.id) } })
                            val position = draft?.exercises?.indexOfFirst { it.id == exercise.id } ?: -1
                            DropdownMenuItem(text = { Text(StudioText.t("Move up")) }, enabled = position > 0,
                                             onClick = { menu = false; change { CoreTraining.moveExercise(exercise.id, -1) } })
                            DropdownMenuItem(text = { Text(StudioText.t("Move down")) },
                                             enabled = position >= 0 && position + 1 < (draft?.exercises?.size ?: 0),
                                             onClick = { menu = false; change { CoreTraining.moveExercise(exercise.id, 1) } })
                            DropdownMenuItem(text = { Text(StudioText.t("Exercise history")) },
                                             onClick = { menu = false; historyFor = exercise.exerciseId })
                            if (exercise.sets.any { !it.done }) DropdownMenuItem(
                                text = { Text(StudioText.t("Skip remaining sets")) },
                                onClick = { menu = false; takeOut(exercise, definitions[exercise.exerciseId]?.title ?: exercise.exerciseId, skipped = true) })
                            DropdownMenuItem(text = { Text(stringResource(R.string.forge_lg_remove), color = ForgeTokens.Color.systemRed.resolve()) },
                                             onClick = { menu = false; takeOut(exercise, definitions[exercise.exerciseId]?.title ?: exercise.exerciseId, skipped = false) })
                        }
                    }
                }
                if (!compact) {
                    // A superset partner is marked, as the iPhone's "Superset" label (Q29).
                    if (exercise.supersetId != null) Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Rounded.Link, contentDescription = null, tint = Forge.colors.trainingAccent, modifier = Modifier.size(14.dp))
                        Spacer(Modifier.width(4.dp))
                        Text(stringResource(R.string.forge_session_superset), style = Forge.type.caption, color = Forge.colors.trainingAccent)
                    }
                    // One figure at a time, behind the small picture beside the name: each is a page of its own to draw.
                    ForgeWorkoutFigure(exercise.exerciseId, title, open = openFigure == exercise.id)
                    exercise.note?.let { Text(it, style = Forge.type.caption, color = Forge.colors.textSecondary, maxLines = 2) }
                    LoggerChips(stringResource(R.string.forge_lg_rest_chip, restText(exercise.restSeconds)),
                                onRest = { restRequest = exercise }, onNote = { noteRequest = exercise },
                                hold = exercise.sets.firstOrNull { !it.warmup && !it.done }?.let { next ->
                                    next.holdPerRepS?.let { seconds ->
                                        seconds to { rest = null; change { CoreTraining.startTimedSet(exercise.id, next.id) }; Unit }
                                    }
                                })
                    // Why today's target is what it is (`forgeGuidance` on the iPhone).
                    progressionLine(exercise.progressionReason)?.let {
                        Text(it, style = Forge.type.caption, color = Forge.colors.trainingAccent)
                    }
                    firstTimeLines[exercise.id]?.let { line ->
                        Row(verticalAlignment = Alignment.Top) {
                            Icon(Icons.Rounded.Lightbulb, contentDescription = null, tint = Forge.colors.trainingAccent, modifier = Modifier.size(16.dp))
                            Spacer(Modifier.width(6.dp))
                            Text(line, style = Forge.type.caption, color = Forge.colors.text)
                        }
                    }
                }
                // Compact (`compactExerciseCard`) shows only the next open set, or that the exercise is complete.
                val shown = if (compact) exercise.sets.withIndex().filter { !it.value.done }.take(1)
                            else exercise.sets.withIndex().toList()
                if (compact && shown.isEmpty()) Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Rounded.Check, contentDescription = null, tint = Forge.colors.trainingAccent, modifier = Modifier.size(16.dp))
                    Spacer(Modifier.width(6.dp))
                    Text(stringResource(R.string.forge_wl_complete), style = Forge.type.caption, color = Forge.colors.trainingAccent.legibleText())
                } else LoggerSetHeader(columns, previousColumn, effortScale)
                var working = 0
                // One set number everywhere: a warm-up and a drop or rest-pause segment take none of their own.
                val numbers = exercise.sets.map { if (it.warmup || it.segment) null else ++working }
                shown.forEach { (i, set) ->
                    LoggerSetRow(numbers[i], set, columns, previous[set.id], previousColumn, isNext = figures?.nextSetId == set.id,
                                 massUnits = massUnits, distanceUnits = distanceUnits, effortScale = effortScale,
                                 onEffort = { effortRequest = exercise.id to set },
                                 // The core is the authority (`NativeWorkoutEngine.canRemoveSet`) and also
                                 // refuses a set that drop-set segments hang off; this gate is the cheap
                                 // half of that rule: a set with segments hanging off it keeps its menu entry
                                 // away, so the refusal is never silent.
                                 onRemove = if (exercise.sets.size > 1 && exercise.sets.none { it.parentSetId == set.id }) {
                                     { change { CoreTraining.removeSet(exercise.id, set.id) } }
                                 } else null,
                                 onKind = { phase, intensifier ->
                                     change { CoreTraining.setKind(exercise.id, set.id, phase, intensifier) } },
                                 onTechnique = if (!full) null else { intensifier ->
                                     change { CoreTraining.technique(exercise.id, set.id, intensifier) } },
                                 allKinds = full, assisted = mode == "assisted_bodyweight",
                                 onDuplicate = { change { CoreTraining.duplicateSet(exercise.id, set.id) } },
                                 // A set held for time runs on the clock instead of being typed in afterwards.
                                 onStartTimed = if (set.done || TrainingSetInput.Seconds !in columns
                                                    || TrainingSetInput.Distance in columns || draft?.timedSetId != null) null
                                                else { { rest = null; change { CoreTraining.startTimedSet(exercise.id, set.id) } } },
                                 // Offered only where there is a later open set to carry the numbers
                                 // into, so the entry never appears with nothing to do.
                                 onCopyDown = if (exercise.sets.drop(i + 1).any { !it.done && it.warmup == set.warmup }) {
                                     { change { CoreTraining.copySet(exercise.id, set.id) } }
                                 } else null) { updated ->
                        val saving = change { CoreTraining.setValues(exercise.id, updated) }
                        if (!set.done && updated.done) afterTick(exercise.id, set.id, saving)
                        // The tick came too early: its rest and the alarm go with it.
                        if (set.done && !updated.done && rest?.setId == set.id) rest = null
                    }
                }
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2), verticalAlignment = Alignment.CenterVertically) {
                    Row(Modifier.weight(1f).heightIn(min = 48.dp)
                            .background(Forge.colors.inset, RoundedCornerShape(ForgeMetrics.groupedRadius))
                            .clickable(role = Role.Button) { change { CoreTraining.addSet(exercise.id) } },
                        horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Rounded.Add, contentDescription = null, tint = Forge.colors.text, modifier = Modifier.size(18.dp))
                        Spacer(Modifier.width(6.dp))
                        Text(stringResource(R.string.forge_training_add_set), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold),
                             color = Forge.colors.text)
                    }
                    SpokenSetButton { speaking = exercise.id }
                }
            }
        }
    }

    @Composable
    fun SessionCircuit(circuit: CoreStrengthRound.Circuit, session: CoreTraining.Draft) {
        val stations = session.exercises.filter { it.supersetId == circuit.group }.map { member ->
            val definition = definitions[member.exerciseId]
            (definition?.title ?: member.exerciseId) to stationDetail(member, TrainingSetInput.columns(
                definition?.mode ?: "weight_reps", definition?.unilateral == true, member.loadSemantics), massUnits)
        }
        val group = circuit.group
        CircuitCard(circuit, stations, CircuitActions(
            edit = { strengthSheet = LoggerSheet.Circuit(group) }, start = { rest = null; change { CoreTraining.startCircuit(group) } },
            log = { change { CoreTraining.logRound(group) } }, undo = { change { CoreTraining.undoRound(group) } },
            finish = { reps -> change { CoreTraining.finishCircuit(group, reps) } }))
    }

    /** The circuit an exercise opens, above it until that runs: with its first member, or with each in the focus view. */
    @Composable
    fun WaitingCircuit(exercise: CoreTraining.DraftExercise, session: CoreTraining.Draft, always: Boolean = false) {
        val group = exercise.supersetId ?: return
        val circuit = clock?.circuits?.firstOrNull { it.group == group && !it.isRunning } ?: return
        if (always || session.exercises.firstOrNull { it.supersetId == group }?.id == exercise.id) SessionCircuit(circuit, session)
    }

    val page = rememberScrollState()
    val tops = remember { mutableStateMapOf<String, Int>() }
    if (d != null && listed) LoggerMovesOn(d, layout, figures?.nextSetId, page, tops, rest, clock?.timed != null,
                                           effortScale != "off") { change { CoreTraining.moveOn() } }

    Box(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize().statusBarsPadding().verticalScroll(page)
                   .padding(horizontal = ForgeMetrics.screenPadding).navigationBarsPadding()
                   .padding(bottom = if (rest != null || clock?.timed != null) 150.dp else ForgeMetrics.space4),
               verticalArrangement = Arrangement.spacedBy(14.dp)) {
            LoggerTopBar(d?.title ?: stringResource(R.string.forge_training), onMinimize = onClose, onFinish = { requestFinish() }) { dismiss ->
                DropdownMenuItem(text = { Text(stringResource(R.string.forge_lg_add_exercise)) },
                                 leadingIcon = { Icon(Icons.Rounded.Add, contentDescription = null) },
                                 onClick = { dismiss(); picking = true })
                DropdownMenuItem(text = { Text(StudioText.t("Add routine")) },
                                 leadingIcon = { Icon(Icons.Rounded.Add, contentDescription = null) },
                                 onClick = { dismiss(); strengthSheet = LoggerSheet.AddRoutine })
                HorizontalDivider()
                detail?.levels?.forEach { option ->
                    DropdownMenuItem(text = { Text(option.title) }, onClick = { dismiss(); setLevel(option.key) },
                        leadingIcon = { if (level == option.key) Icon(Icons.Rounded.Check, contentDescription = null) else Spacer(Modifier.size(24.dp)) })
                }
                HorizontalDivider()
                if (listed) listOf("focus" to R.string.forge_wl_focus, "list" to R.string.forge_wl_list,
                       "compact" to R.string.forge_wl_compact).forEach { (id, label) ->
                    DropdownMenuItem(text = { Text(stringResource(label)) }, onClick = {
                        layout = id; dismiss()
                        com.noop.ui.NoopPrefs.of(context).edit().putString(WORKOUT_LAYOUT, id).apply()
                    }, leadingIcon = { if (layout == id) Icon(Icons.Rounded.Check, contentDescription = null) else Spacer(Modifier.size(24.dp)) })
                }
                HorizontalDivider()
                DropdownMenuItem(text = { Text(stringResource(R.string.forge_lg_discard), color = ForgeTokens.Color.systemRed.resolve()) },
                                 leadingIcon = { Icon(Icons.Rounded.Delete, contentDescription = null, tint = ForgeTokens.Color.systemRed.resolve()) },
                                 onClick = { dismiss(); confirmingDiscard = true })
            }
            if (d != null) {
                detail?.offer?.takeIf { d.exercises.none { e -> e.sets.any { it.done } } }?.let { offer ->
                    DetailOfferCard(offer) { take ->
                        com.noop.ui.NoopPrefs.of(context).edit().putString(CoreWorkoutDetail.OFFERED, offer.offered).apply()
                        if (take) setLevel(offer.key) else detail = detail?.copy(offer = null)
                    }
                }
                if (guides) guidedStep?.let { Guided(d, it) }
                LoggerHeaderCard(figures, massUnits, heartRate) { change { CoreTraining.togglePause() } }
                if (strap != null && !guides && RestTimerPrefs.strapDoubleTap(context)) StrapTapHint()
                strapNotice?.let { notice ->
                    ForgeCard(Modifier.fillMaxWidth().clickable(role = Role.Button) { strapNotice = null }, radius = ForgeMetrics.groupedRadius) {
                        Text(notice, style = Forge.type.subhead, color = Forge.colors.text)
                    }
                }
                lighter?.let { card ->
                    GymLighterCard(card, onTake = { choice ->
                        lighter = null
                        change { CoreGymCoach.answerLighterDay(true, choice) }
                    }, onDismiss = {
                        lighter = null
                        scope.launch { core(context) { CoreGymCoach.answerLighterDay(false) } }
                    })
                }
                coachHint?.let { hint ->
                    GymHintCard(hint, onTake = {
                        coachHint = null
                        change { CoreGymCoach.acceptWeight(hint) }
                    }, onDismiss = { coachHint = null })
                }
                // A running circuit stays on top: its rounds go on after the planned sets are used up.
                clock?.circuits?.filter { it.isRunning }?.forEach { SessionCircuit(it, d) }
                if (listed) when (layout) {
                    "focus" -> d.exercises.getOrNull(d.activeIndex)?.let { exercise ->
                        val index = d.activeIndex
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            TextButton(enabled = index > 0, onClick = { change { CoreTraining.selectExercise(d.exercises[index - 1].id) } }) {
                                Text("‹ " + stringResource(R.string.forge_wl_back), style = Forge.type.caption.copy(fontWeight = FontWeight.SemiBold))
                            }
                            Spacer(Modifier.weight(1f))
                            Text(stringResource(R.string.forge_wl_position, index + 1, d.exercises.size), style = Forge.type.caption,
                                 color = Forge.colors.textSecondary)
                            Spacer(Modifier.weight(1f))
                            TextButton(enabled = index + 1 < d.exercises.size, onClick = { change { CoreTraining.selectExercise(d.exercises[index + 1].id) } }) {
                                Text(stringResource(R.string.forge_wl_next) + " ›", style = Forge.type.caption.copy(fontWeight = FontWeight.SemiBold))
                            }
                        }
                        WaitingCircuit(exercise, d, always = true)
                        ExerciseCard(exercise, compact = false)
                    }
                    "compact" -> d.exercises.forEach { WaitingCircuit(it, d); ExerciseCard(it, compact = true) }
                    else -> d.exercises.forEach {
                        WaitingCircuit(it, d)
                        Box(Modifier.onGloballyPositioned { at -> tops[it.id] = at.positionInParent().y.roundToInt() }) {
                            ExerciseCard(it, compact = false)
                        }
                    }
                }
                if (listed) {
                    LoggerAddExerciseButton { picking = true }
                    LoggerNotesCard(d.note) { text -> change { CoreTraining.workoutNote(text) } }
                }
            }
        }
        clock?.timed?.let { timed ->
            TimedSetDock(timed, onFinish = { finishTimedSet() },
                         modifier = Modifier.align(Alignment.BottomCenter).navigationBarsPadding())
        }
        rest?.takeIf { clock?.timed == null }?.let { r ->
            // The ready cue (iOS `GymRestReadiness`): live readings against the set's peak and the session's level.
            LaunchedEffect(r.startedAtMs, r.pausedLeftMs, coach.mayCoach) {
                cue = CoreGymCoach.Cue.NONE
                while (coach.mayCoach && r.pausedLeftMs == null) {
                    val nowSec = System.currentTimeMillis() / 1000
                    val recent = liveSamples.filter { it.first >= r.startedAtMs / 1000 - 120 }
                    val floor = coach.floor
                    cue = core(context) { CoreGymCoach.restCue(recent, r.startedAtMs / 1000, nowSec, floor) }
                    delay(2_000)
                }
            }
            RestDock(r, onChange = { rest = it }, cue = cue,
                     modifier = Modifier.align(Alignment.BottomCenter).navigationBarsPadding())
        }
        val bottom = Modifier.align(Alignment.BottomCenter).navigationBarsPadding()
        val gone = removal
        if (gone != null) WorkoutUndoBar(gone, onUndo = { removal = null; change { CoreTraining.restoreExercise(gone.undo) } },
                                         onGone = { removal = null }, modifier = bottom)
        else if (rest == null && !guides && draft?.let { readyToFinish(it, clock?.circuits?.any { c -> c.isRunning } == true) } == true) WorkoutFinishBar({ requestFinish() }, bottom)
    }
    strengthSheet?.let { sheet ->
        val open = d
        fun title(id: String) = open?.exercises?.firstOrNull { it.id == id }?.let { definitions[it.exerciseId]?.title ?: it.exerciseId }.orEmpty()
        if (open != null) when (sheet) {
            // Joins the running session, prefilled like a fresh start (iOS `routinePicker`).
            LoggerSheet.AddRoutine -> AddRoutineSheet(onDismiss = { strengthSheet = null }) { id ->
                strengthSheet = null
                scope.launch {
                    val dismissed = withContext(Dispatchers.IO) { dismissedTrainingWorkouts(context) }
                    change { CoreTraining.addRoutine(id, dismissed) }
                }
            }
            is LoggerSheet.Superset -> SupersetPickerSheet(open.exercises.map { it.id to title(it.id) }, sheet.exercise,
                onForm = { ids -> change { CoreTraining.formSuperset(ids) } }, onDismiss = { strengthSheet = null })
            is LoggerSheet.Circuit -> CircuitSetupSheet(sheet.group, open.circuit(sheet.group),
                onSave = { plan -> change { CoreTraining.setCircuit(plan) } },
                onRemove = { change { CoreTraining.removeCircuit(sheet.group) } }, onDismiss = { strengthSheet = null })
            is LoggerSheet.Hold -> HoldPickerSheet(title(sheet.exercise),
                open.exercises.firstOrNull { it.id == sheet.exercise }?.sets?.firstOrNull { !it.warmup && !it.done }?.holdPerRepS ?: 0,
                onPick = { seconds -> change { CoreTraining.holdPerRep(sheet.exercise, seconds) } }, onDismiss = { strengthSheet = null })
        }
    }
    restRequest?.let { exercise ->
        RestPickerDialog(definitions[exercise.exerciseId]?.title.orEmpty(), exercise.restSeconds,
                         onPick = { seconds -> change { CoreTraining.restSeconds(exercise.id, seconds) } },
                         onDismiss = { restRequest = null })
    }
    noteRequest?.let { exercise ->
        NoteDialog(definitions[exercise.exerciseId]?.title.orEmpty(), exercise.note.orEmpty(),
                   onSave = { text -> change { CoreTraining.exerciseNote(exercise.id, text) } },
                   onDismiss = { noteRequest = null })
    }
    if (confirmingPartial) {
        AlertDialog(onDismissRequest = { confirmingPartial = false },
            title = { Text(stringResource(R.string.forge_lg_incomplete_q)) },
            text = { Text(stringResource(R.string.forge_lg_incomplete_msg)) },
            confirmButton = { TextButton(onClick = { confirmingPartial = false; finishing = true }) {
                Text(stringResource(R.string.forge_lg_save_completed)) } },
            dismissButton = { TextButton(onClick = { confirmingPartial = false }) { Text(stringResource(R.string.forge_lg_keep)) } })
    }
    if (confirmingDiscard && d != null) {
        AlertDialog(onDismissRequest = { confirmingDiscard = false },
            title = { Text(stringResource(R.string.forge_lg_discard_q)) },
            text = { Text(stringResource(R.string.forge_lg_discard_msg)) },
            confirmButton = { TextButton(onClick = {
                confirmingDiscard = false
                KeptRest.end(context)
                scope.launch { core(context) { CoreTraining.discard(d.id) }; onClose() }
            }) { Text(stringResource(R.string.forge_lg_discard), color = ForgeTokens.Color.systemRed.resolve()) } },
            dismissButton = { TextButton(onClick = { confirmingDiscard = false }) { Text(stringResource(R.string.forge_lg_keep)) } })
    }
    effortRequest?.let { (exerciseId, set) ->
        EffortPickerSheet(effortScale, set.effortValue?.takeIf { set.effortScale == effortScale },
            onPick = { value ->
                val saving = change { CoreTraining.setEffort(exerciseId, set.id, effortScale, value) }
                // A reserve logged for a done set can change the next set's offer, as on the iPhone.
                if (set.done) saving.invokeOnCompletion { askCoach(exerciseId, set.id) }
            },
            onDismiss = { effortRequest = null })
    }
    finishProblem?.let { problem ->
        AlertDialog(onDismissRequest = { finishProblem = null },
                    text = { Text(stringResource(when (problem) {
                        CoreTraining.Finish.NO_COMPLETED_WORK -> R.string.forge_training_finish_empty
                        CoreTraining.Finish.CLOCK_WENT_BACKWARDS -> R.string.forge_training_finish_clock
                        CoreTraining.Finish.NO_DRAFT -> R.string.forge_training_finish_gone
                        else -> R.string.forge_training_finish_failed
                    })) },
                    confirmButton = { TextButton(onClick = { finishProblem = null }) { Text(stringResource(com.noop.R.string.forge_library_ok)) } })
    }
    if (finishing) {
        // iOS's `LiftSessionView.finishSheet`, not a bare dialog with a number in it: the question, what
        // the number is FOR, what saving adds to the week's goals, and one way to save. Two buttons is
        // what iOS removed on purpose, because Skip saved exactly the same way and read as a second
        // choice; an empty field is simply no rating.
        // Rated sets already tell how hard it was: the page opens with that, to be confirmed or changed.
        var rpe by remember { mutableStateOf<Double?>(null) }
        var suggested by remember { mutableStateOf<Double?>(null) }
        LaunchedEffect(Unit) {
            suggested = core(context) { CoreStrengthRound.suggestedRating() }
            if (rpe == null) rpe = suggested
        }
        val preview by produceState(emptyList<CoreGoals.Preview>()) {
            value = withContext(Dispatchers.IO) {
                CoreGoals.lines(context, dismissedTrainingWorkouts(context), draft = true)?.preview.orEmpty()
            }
        }
        ForgeBottomSheet(onDismissRequest = { finishing = false },
                         sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
                         containerColor = Forge.colors.canvas) {
            Column(Modifier.fillMaxWidth().forgeSheetGlow().verticalScroll(rememberScrollState()).navigationBarsPadding()
                       .padding(horizontal = ForgeMetrics.screenPadding).padding(bottom = ForgeMetrics.space4),
                   verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                Text(stringResource(R.string.forge_fin_title), style = Forge.type.title2.copy(fontWeight = FontWeight.Bold),
                     color = Forge.colors.text)
                Text(stringResource(R.string.forge_fin_sub), style = Forge.type.caption, color = Forge.colors.textSecondary)
                ForgeCard(Modifier.fillMaxWidth()) {
                    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                        Text(stringResource(R.string.forge_fin_question), style = Forge.type.overline,
                             color = Forge.colors.textSecondary)
                        SessionEffortPicker(rpe) { rpe = it }
                        if (suggested != null && rpe == suggested) {
                            Text(StudioText.t("From your sets. Tap another number if the whole session felt different."),
                                 style = Forge.type.footnote, color = Forge.colors.textSecondary)
                        }
                    }
                }
                preview.forEach { line ->
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(if (line.reaches) Icons.Rounded.Star else Icons.Rounded.TrackChanges, contentDescription = null,
                             tint = if (line.reaches) ForgeTokens.StrandPalette.statusWarningForeground.resolve() else Forge.colors.trainingAccent,
                             modifier = Modifier.size(14.dp))
                        Spacer(Modifier.width(6.dp))
                        Text(line.text, style = Forge.type.footnote, color = Forge.colors.textSecondary)
                    }
                }
                Button(colors = solidButtonColors(), onClick = {
                    finishing = false
                    val value = rpe?.takeIf { it in 1.0..10.0 }
                    scope.launch { finishWorkout(value) }
                }, modifier = Modifier.fillMaxWidth()) { Text(stringResource(R.string.forge_fin_save)) }
            }
        }
    }
}

/** What an exercise's menu opens to be set: the members of a superset, its circuit, or the hold. */
private sealed interface LoggerSheet {
    data class Superset(val exercise: String) : LoggerSheet
    data class Circuit(val group: String) : LoggerSheet
    data class Hold(val exercise: String) : LoggerSheet
    data object AddRoutine : LoggerSheet
}

/** The routines of the plan, one of which joins the running session. */
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
private fun AddRoutineSheet(onDismiss: () -> Unit, onPick: (String) -> Unit) {
    val context = LocalContext.current
    val routines by produceState<List<CoreTraining.Routine>?>(null) {
        value = core(context) { CoreTraining.snapshot(days = 14)?.routines.orEmpty() }
    }
    ForgeBottomSheet(onDismissRequest = onDismiss, containerColor = Forge.colors.canvas) {
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = ForgeMetrics.screenPadding)
                   .padding(bottom = ForgeMetrics.space4)) {
            Text(StudioText.t("Add routine"), style = Forge.type.headline, color = Forge.colors.text,
                 modifier = Modifier.padding(bottom = ForgeMetrics.space2))
            val list = routines
            if (list == null) ForgePageLoading(cards = 1)
            else if (list.isEmpty()) Text(StudioText.t("No routines yet"), style = Forge.type.subhead, color = Forge.colors.textSecondary)
            else list.forEach { routine ->
                Column(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Button) { onPick(routine.id) }
                           .padding(vertical = ForgeMetrics.space2)) {
                    Text(routine.title, style = Forge.type.body, color = Forge.colors.text)
                    Text(pluralStringResource(R.plurals.forge_nx_exercises, routine.exerciseCount, routine.exerciseCount),
                         style = Forge.type.caption, color = Forge.colors.textSecondary)
                }
                HubDivider()
            }
        }
    }
}

/** What the strength session needs from the app for the strap double-tap: claiming the gesture, the confirming
 *  buzz and the strap log. */
internal class StrapTapHost(val claim: ((() -> Unit)?) -> Unit, val confirm: (Int) -> Unit, val log: (String) -> Unit)

/** iOS's `TrainingPreferences.activeLayoutKey`: focus, list (default) or compact. */
internal const val WORKOUT_LAYOUT = "training.activeWorkout.layout"

// MARK: - Exercise picker and routine editor

@Composable
internal fun ExercisePicker(multiple: Boolean, onBack: () -> Unit, onPicked: (List<String>) -> Unit) {
    ForgeExerciseLibrary(onClose = onBack, multiple = multiple, onPicked = onPicked)
}


/**
 * The new design's "Plan and library", as iOS's training page behind Tools ("Schedule, routines, imports, past
 * sessions"): the week's plan, every routine with its menu, starter plans and Hevy routines, the exercise library,
 * the past sessions, the muscles and the lifting imports. The shipped design keeps these on the tab itself.
 */
@Composable
private fun PlanAndLibrary(s: CoreTraining.Snapshot?, onBack: () -> Unit, onOpen: (TrainingPage) -> Unit,
                           onStart: (CoreTraining.Routine) -> Unit, onDelete: (CoreTraining.Routine) -> Unit,
                           onDuplicate: (CoreTraining.Routine, String) -> Unit) {
    SettingsColumn {
        // "Ask coach" about the whole plan (iOS `TrainingHubView.coachContext`).
        PageTitle(stringResource(R.string.forge_tr_plan_library), onBack,
                  trailing = askCoachButton(s?.planCoach, rememberMayAskCoach("planning", "workouts"), LocalForgeTabSelect.current))
        if (s != null) {
            Section(stringResource(R.string.forge_th_this_week), null,
                    trailing = { TintButton(stringResource(R.string.forge_th_edit)) { onOpen(TrainingPage.Schedule) } }) {
                WeekStrip(s.week) { onOpen(TrainingPage.Day(it)) }
            }
            Section(stringResource(R.string.forge_th_routines), null,
                    trailing = { TintButton(stringResource(R.string.forge_th_add), Icons.Rounded.Add) { onOpen(TrainingPage.Routine(null)) } }) {
                Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.gap)) {
                    if (s.routines.isEmpty()) NoRoutinesCard(onBuild = { onOpen(TrainingPage.PlanBuilder) }) { onOpen(TrainingPage.Routine(null)) }
                    s.routines.forEach { routine ->
                        RoutineCard(routine, onStart = { onStart(routine) }, onEdit = { onOpen(TrainingPage.Routine(routine)) },
                                    onDuplicate = { title -> onDuplicate(routine, title) }, onDelete = { onDelete(routine) })
                    }
                }
            }
            // What was saved in a plan that rests: out of the week, never out of reach (as on the iPhone).
            if (s.resting.isNotEmpty()) Section(stringResource(R.string.forge_plan_resting), null) {
                Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.gap)) {
                    s.resting.forEach { routine ->
                        RoutineCard(routine, onStart = { onStart(routine) }, onEdit = { onOpen(TrainingPage.Routine(routine)) },
                                    onDuplicate = { title -> onDuplicate(routine, title) }, onDelete = { onDelete(routine) })
                    }
                }
            }
        }
        ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
            // One hue each (the menu-colour rule, ForgeMenuHues), not the effort orange on every row.
            TrainingGroupRow(Icons.Rounded.CalendarMonth, MenuHue.indigo.color(), stringResource(R.string.forge_plan_plans), "", false, plain = false) { onOpen(TrainingPage.Plans) }
            TrainingGroupRow(Icons.Rounded.Add, MenuTopic.training.color(), stringResource(R.string.forge_th_browse_starters), "", true, plain = false) { onOpen(TrainingPage.Starters) }
            TrainingGroupRow(Icons.Rounded.Dumbbell, MenuTopic.water.color(), stringResource(R.string.forge_hevy_routines), "", true, plain = false) { onOpen(TrainingPage.HevyRoutines) }
            // no topic of its own; a free hue
            TrainingGroupRow(Icons.Rounded.Search, MenuHue.blue.color(), stringResource(R.string.forge_library_title),
                             stringResource(R.string.forge_library_subtitle), true, plain = false) { onOpen(TrainingPage.Library) }
            TrainingGroupRow(Icons.Rounded.History, MenuTopic.journal.color(), stringResource(R.string.forge_history_title),
                             stringResource(R.string.forge_history_subtitle), true, plain = false) { onOpen(TrainingPage.History) }
            TrainingGroupRow(Icons.Rounded.Dumbbell, MenuTopic.body.color(), stringResource(R.string.forge_th_muscle_analytics),
                             stringResource(R.string.forge_th_explore_muscles), true, plain = false) { onOpen(TrainingPage.Muscles) }
            // water teal is the Hevy import's; another import in the neighbouring hue
            TrainingGroupRow(Icons.Rounded.Add, MenuHue.cyan.color(), stringResource(R.string.forge_lifting_title),
                             stringResource(R.string.forge_lifting_detail), true, plain = false) { onOpen(TrainingPage.Import) }
        }
    }
}

/** No routine in a followed plan: what one is for, and the two ways to one, as the iPhone's page says it. */
@Composable
private fun NoRoutinesCard(onBuild: () -> Unit, onNew: () -> Unit) {
    ForgeCard(Modifier.fillMaxWidth()) {
        Text(stringResource(R.string.forge_th_build_plan), style = Forge.type.headline, color = Forge.colors.text)
        Spacer(Modifier.height(ForgeMetrics.space2))
        Text(StudioText.t("Start from scratch or from a template, then change exercises, sets, rest and progression to fit you."),
             style = Forge.type.subhead, color = Forge.colors.textSecondary)
        Spacer(Modifier.height(ForgeMetrics.space3))
        PanelButton(stringResource(R.string.forge_training_new_routine), Icons.Rounded.Add, onNew)
        Spacer(Modifier.height(ForgeMetrics.space2))
        PanelButton(StudioText.t("Build a plan"), Icons.Rounded.Dumbbell, onBuild)
    }
}

/** The training settings as iOS's `TrainingSettingsSheet`: the same three settings blocks the Training Load page shows. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun TrainingSettingsSheet(detailMode: String, onChanged: () -> Unit, onDismiss: () -> Unit) {
    ForgeBottomSheet(onDismissRequest = onDismiss,
        sheetState = androidx.compose.material3.rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = Forge.colors.canvas) {
        Column(Modifier.fillMaxWidth().forgeSheetGlow().verticalScroll(rememberScrollState()).navigationBarsPadding()
                   .padding(horizontal = ForgeMetrics.screenPadding).padding(bottom = ForgeMetrics.space4),
               verticalArrangement = Arrangement.spacedBy(ForgeMetrics.gap)) {
            val words = rememberCoreWords("training") { com.noop.core.CoreTrainingFlagship.texts() }
            Box(Modifier.fillMaxWidth()) {
                Text(StudioText.t("Training settings"), style = Forge.type.headline, color = Forge.colors.text,
                     modifier = Modifier.align(Alignment.Center))
                Box(Modifier.align(Alignment.CenterEnd)) { TintButton(words?.more?.done.orEmpty(), onClick = onDismiss) }
            }
            var templatesOpen by remember { mutableStateOf(false) }
            val templatesTitle = rememberCoreWords("intervals") { com.noop.ui.IntervalCore.words() }?.optString("templates").orEmpty()
            ForgeGuidanceSettings(onChanged) {
                ForgeModeSettings(detailMode) { onChanged() }
                // The wearer's own interval templates (owner 2026-12-12), as iOS's training settings row.
                ForgeCard {
                    Row(Modifier.fillMaxWidth().clickable(role = Role.Button) { templatesOpen = true }.padding(vertical = 6.dp),
                        verticalAlignment = Alignment.CenterVertically) {
                        Text(templatesTitle, style = Forge.type.subhead, color = Forge.colors.text, modifier = Modifier.weight(1f))
                        Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = Forge.colors.textSecondary)
                    }
                }
            }
            if (templatesOpen) com.noop.ui.IntervalTemplatesDialog { templatesOpen = false }
            ForgeSafetySettings(onChanged)
        }
    }
}
