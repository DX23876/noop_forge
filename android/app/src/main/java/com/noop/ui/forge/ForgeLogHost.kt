package com.noop.ui.forge

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.noop.NoopApplication
import com.noop.R
import com.noop.analytics.Sport
import com.noop.analytics.WorkoutSport
import com.noop.core.CoreCoach
import com.noop.core.CoreHelpTour
import com.noop.core.CoreQuickAction
import com.noop.tiles.QuickActionNavigation
import com.noop.tiles.QuickActionPage
import com.noop.ui.AppViewModel
import com.noop.ui.RecentSportsPrefs
import com.noop.ui.rememberRequestLocation
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** What the plus, a quick action or a help topic asks [ForgeLogHost] to open. */
internal object ForgeLogRequest {
    /** The plus sheet itself. */
    var pending by mutableStateOf(false)
    var startWorkout by mutableStateOf(false)
    /** The form for a workout that already happened. */
    var addWorkout by mutableStateOf(false)
    var status by mutableStateOf(false)
}

/** The tour's steps as they are done, from wherever they are done (`HelpTour` in the core); Today's card reads again. */
internal object ForgeTour {
    val revision = MutableStateFlow(0)

    fun mark(scope: CoroutineScope, topic: String) {
        val coachOn = com.noop.ui.BottomBarStyleStore.coachEnabled
        scope.launch(Dispatchers.IO) { CoreHelpTour.mark(topic, coachOn); revision.value += 1 }
    }
}

/**
 * The plus and what it opens, over whichever tab is open (usability round, 2026-12-26, as iOS's `openLogEntry`): closing it
 * puts the wearer back where they were. Before, the plus of every tab moved to Today, which owned the sheet. Only adding a
 * sleep still goes to its tab, whose editor needs the nights there.
 */
@Composable
internal fun ForgeLogHost(viewModel: AppViewModel, covers: ForgeCovers, onOpenSettings: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val select = LocalForgeTabSelect.current
    val pages = covers.logged
    fun startOrReturn() {
        if (viewModel.activeWorkout.value != null) covers.liveWorkout = true
        else scope.launch { if (runsStrengthWorkout(context)) openRunningWorkout(select) else covers.pickingWorkout = true }
    }
    // The page over the tab, alone on its stack: Back leads to the tab.
    fun page(dest: MoreDest) {
        pages.clear()
        pages.push(MoreRoute.Dest(dest))
    }

    // A tile or the app icon asked for a page: it opens as the plus opens it, while the press is fresh.
    val asked by QuickActionNavigation.open.collectAsState()
    var routeSport by remember { mutableStateOf<Sport?>(null) }
    val startWithRoute = rememberRequestLocation { granted ->
        routeSport?.let { sport -> viewModel.startWorkout(sport, gpsEnabled = granted) { covers.liveWorkout = true } }
        routeSport = null
    }
    suspend fun startLastWorkout() {
        val host = (context.applicationContext as NoopApplication).workouts
        host.restored()
        val busy = viewModel.activeWorkout.value != null || host.busy()
        val answer = withContext(Dispatchers.IO) { CoreQuickAction.workout(RecentSportsPrefs.recent(context), busy) }
        val sport = answer?.sport?.let { name -> WorkoutSport.all.firstOrNull { it.name == name } }
        when {
            // A running strength session opens its logger; anything else that runs stands on the Training tab.
            answer?.answer == "backToRunning" ->
                if (viewModel.activeWorkout.value != null) covers.liveWorkout = true
                else if (runsStrengthWorkout(context)) openRunningWorkout(select) else select(ForgeTab.Training)
            sport == null -> covers.pickingWorkout = true
            else -> {
                val route = QuickStartPrefs.route(context, sport)
                QuickStartPrefs.remember(context, sport, route, QuickStartPrefs.targetZone(context, sport.name))
                if (route) { routeSport = sport; startWithRoute() }
                else viewModel.startWorkout(sport, gpsEnabled = false) { covers.liveWorkout = true }
            }
        }
    }
    LaunchedEffect(asked) {
        val request = asked ?: return@LaunchedEffect
        // On the host's own scope: taking the request changes this effect's key and would cancel it here.
        scope.launch {
            QuickActionNavigation.open.value = null
            if (!withContext(Dispatchers.IO) { CoreQuickAction.fresh(request.atMs) }) return@launch
            covers.close()
            when (request.page) {
                QuickActionPage.StartWorkout -> startLastWorkout()
                QuickActionPage.LogFood -> { FoodArrival.requestAdd(); page(MoreDest.Food) }
                QuickActionPage.Counter -> page(MoreDest.RepCounter)
            }
        }
    }
    LaunchedEffect(ForgeLogRequest.pending) { if (ForgeLogRequest.pending) ForgeTour.mark(scope, "logEntry") }
    LaunchedEffect(ForgeLogRequest.startWorkout) {
        if (ForgeLogRequest.startWorkout) { ForgeLogRequest.startWorkout = false; startOrReturn() }
    }
    LaunchedEffect(ForgeLogRequest.addWorkout) {
        if (ForgeLogRequest.addWorkout) { ForgeLogRequest.addWorkout = false; covers.addingWorkout = true }
    }
    LaunchedEffect(covers.pickingWorkout) { if (covers.pickingWorkout) ForgeTour.mark(scope, "startWorkout") }

    // Log by photo (iOS `coachPhoto`): the picked image goes to the coach with one question, then the chat opens.
    val photoQuestion = stringResource(R.string.forge_log_photo_question)
    val coachPhoto = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        if (uri != null) scope.launch {
            withContext(Dispatchers.IO) { coachPhotoPng(context, uri)?.let { CoreCoach.sendPhoto(it, photoQuestion) } }
            select(ForgeTab.Coach)
        }
    }
    if (ForgeLogRequest.pending) {
        val coachOn = com.noop.ui.BottomBarStyleStore.coachEnabled
        val photos by produceState(false, coachOn) { value = coachOn && withContext(Dispatchers.IO) { CoreCoach.acceptsPhotos() } }
        ForgeLogSheet(viewModel, coachOn = coachOn, coachPhotos = photos, onDismiss = { ForgeLogRequest.pending = false }) { choice ->
            ForgeLogRequest.pending = false
            when (choice) {
                ForgeLogChoice.CoachWrite, ForgeLogChoice.CoachSpeak -> select(ForgeTab.Coach)
                ForgeLogChoice.CoachPhoto -> coachPhoto.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
                // "Add workout" is for one that already happened; "Start workout" starts a live one, or returns to it.
                ForgeLogChoice.AddWorkout -> covers.addingWorkout = true
                ForgeLogChoice.StartWorkout -> startOrReturn()
                ForgeLogChoice.Status -> ForgeLogRequest.status = true
                ForgeLogChoice.Journal -> page(MoreDest.Journal)
                ForgeLogChoice.Drink -> page(MoreDest.Hydration)
                ForgeLogChoice.Food -> { FoodArrival.requestAdd(); page(MoreDest.Food) }
                ForgeLogChoice.Sleep -> { SleepArrival.requestAdd(); select(ForgeTab.Sleep) }
                ForgeLogChoice.HealthRecords -> page(MoreDest.Biomarkers)
                ForgeLogChoice.Medication -> page(MoreDest.Medication)
                ForgeLogChoice.Breathe -> page(MoreDest.Breathe)
                ForgeLogChoice.Counter -> page(MoreDest.RepCounter)
                ForgeLogChoice.LiveHeartRate -> page(MoreDest.Live)
                // The sheet itself starts and ends a fast.
                ForgeLogChoice.Fasting -> Unit
            }
        }
    }
    if (ForgeLogRequest.status) ForgeActivityStatusSheetHost(onDismiss = { ForgeLogRequest.status = false })
    if (covers.addingWorkout) com.noop.ui.ManualWorkoutDialog(editing = null, onDismiss = { covers.addingWorkout = false },
        onSave = { row, replacing -> viewModel.saveManualWorkout(row, replacing); covers.addingWorkout = false })
    // The workout picker, then the live workout once one runs, as the Training tab opens them.
    if (covers.pickingWorkout) com.noop.ui.StartWorkoutSheet(vm = viewModel, onDismiss = {
        covers.pickingWorkout = false
        if (viewModel.activeWorkout.value != null) covers.liveWorkout = true
    })
    if (covers.liveWorkout) Dialog(onDismissRequest = { covers.liveWorkout = false }, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        com.noop.ui.LiveWorkoutScreen(vm = viewModel, onClose = { covers.liveWorkout = false })
    }
    InterruptedWorkoutSheet(viewModel) { covers.liveWorkout = true }
    MoreOverlay(pages, viewModel, onOpenSettings = onOpenSettings)
}
