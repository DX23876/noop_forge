package com.noop.ui.forge

import androidx.compose.foundation.layout.padding
import android.content.Context
import android.content.Intent
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import com.noop.ui.AppViewModel
import kotlinx.coroutines.launch

/**
 * Fork (DX23876), Android plan E-3: the Forge app, shown by `NoopRoot` after the terms and onboarding gates with
 * the app's view model. The classic screens and their `forge_ui` launch switch were removed on 2026-12-09.
 */
object ForgeUi {
    /** Starts the app afresh, so a restored store is what it opens with. */
    fun restart(context: Context) {
        val launch = context.packageManager.getLaunchIntentForPackage(context.packageName) ?: return
        context.startActivity(launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK))
        Runtime.getRuntime().exit(0)
    }
}

@Composable
fun ForgeRoot(viewModel: AppViewModel) {
    val context = LocalContext.current
    remember { ForgeBackground.load(context) }
    // ForgeDesign.load runs in MainActivity before the theme, so the theme's first colours are the stored profile's.
    // A dashboard style this build dropped hands its arrangement to the style it resolves to, once.
    remember { DashboardStylePrefs.migrateRetiredStyle(context) }
    // The workout list Today's timeline, its latest-workout card, the dashboards and Training's count read: the view
    // model filled it only when the Workouts page, Insights or Data Sources opened, so those stayed empty until then.
    // Loaded at start and again after each analysis pass, when a synced workout can have arrived.
    val coreRevision by com.noop.core.CoreShadow.dataRevision.collectAsState()
    androidx.compose.runtime.LaunchedEffect(coreRevision) { viewModel.loadWorkouts() }
    // The tabs' kept figures belong to the strap they were read for: another strap starts from nothing, as a cold start.
    com.noop.ui.KeepScreenOnWhileSyncing(viewModel)
    val strap by viewModel.activeStrapIdFlow.collectAsState()
    remember(strap) { ForgeTabCache.belongTo(strap) }
    // Settings and pairing open over the tabs in the same window (`ForgeOverlayHost`).
    // Everything of it stands in one place, so whatever opens a page can close the rest first.
    val covers = rememberForgeCovers()
    // The coach can log food in its chat; the pages under it read again when it closes.
    androidx.compose.runtime.LaunchedEffect(covers.coach) { if (!covers.coach) com.noop.core.CoreRevisions.refresh() }
    val coachIsTab = FreeTab.shows(ForgeTab.Coach)
    // A tab asked for by a page drawn over the shell (search, a tapped page, "You", the coach). The shell hands its own
    // switch only to the tabs inside it, so up here `LocalForgeTabSelect` did nothing: a routine started from the search
    // began and left the reader on the search.
    var askedTab by androidx.compose.runtime.remember { androidx.compose.runtime.mutableStateOf<ForgeTab?>(null) }
    // Whatever asks for the chat opens its tab while it has one, instead of a second chat over it.
    androidx.compose.runtime.LaunchedEffect(covers.coach, coachIsTab) {
        if (!covers.coach || !coachIsTab) return@LaunchedEffect
        covers.close()
        askedTab = ForgeTab.Coach
    }
    val coachScope = androidx.compose.runtime.rememberCoroutineScope()
    val openCoach: ((CoachPage?) -> Unit)? =
        if (ForgeDesign.preview && (com.noop.ui.BottomBarStyleStore.coachEnabled || ForgeDemoStart.asksForCoach(context))) { page ->
            if (page != null) {
                val suggestions = coachPageSuggestions(context, page.kind)
                coachScope.launch(kotlinx.coroutines.Dispatchers.IO) { com.noop.core.CoreCoach.page(page.kind, page.day, suggestions) }
            }
            // The tour's coach step (`HelpTour`) is done once the coach has been opened.
            coachScope.launch(kotlinx.coroutines.Dispatchers.IO) { com.noop.core.CoreHelpTour.mark("coach", true) }
            covers.coach = true
        } else null
    ForgeOverlayHost {
        androidx.compose.runtime.CompositionLocalProvider(
            LocalForgeOpenMore provides (if (ForgeDesign.preview) ({ covers.settings = true }) else null),
            LocalForgeOpenSearch provides (if (ForgeDesign.preview) ({ covers.search = true }) else null),
            LocalForgeOpenSettings provides (if (ForgeDesign.preview) ({ covers.settings = true }) else null),
            LocalForgeOpenCoach provides openCoach,
            LocalForgeOpenBattery provides { covers.battery = true },
            LocalForgeOpenDest provides { dest -> covers.tapped.push(MoreRoute.Dest(dest)) },
            // The tabs lie under the search while it is open.
            LocalForgeCovered provides (LocalForgeCovered.current || (covers.search && ForgeDesign.preview))) {
        ForgeShell { tab, padding, width ->
            val asked = askedTab
            val switchTab = LocalForgeTabSelect.current
            androidx.compose.runtime.LaunchedEffect(asked) {
                if (asked == null) return@LaunchedEffect
                switchTab(asked)
                askedTab = null
            }
            // A weight widget's tap: Today pushes the weight page, so the shell moves there first.
            val openWeight by com.noop.widget.WeightNavigation.open.collectAsState()
            val selectTab = LocalForgeTabSelect.current
            androidx.compose.runtime.LaunchedEffect(openWeight, tab) {
                if (!openWeight) return@LaunchedEffect
                if (FreeTab.shows(ForgeTab.Weight)) {
                    com.noop.widget.WeightNavigation.open.value = false
                    selectTab(ForgeTab.Weight)
                } else if (tab != ForgeTab.Today) selectTab(ForgeTab.Today)
            }
            // A widget ring's tap (`ScoreNavigation`): Today's hero opens that score, so the shell moves there first.
            val openScore by com.noop.widget.ScoreNavigation.open.collectAsState()
            androidx.compose.runtime.LaunchedEffect(openScore, tab) {
                if (openScore != null && tab != ForgeTab.Today) selectTab(ForgeTab.Today)
            }
            // The Wind-down shortcut can be opened over Sleep itself or over another tab.
            val windDown = SleepArrival.windDown
            androidx.compose.runtime.LaunchedEffect(windDown) {
                if (!windDown) return@LaunchedEffect
                covers.close()
                selectTab(ForgeTab.Sleep)
            }
            // Notification taps open destinations through Today. Close covering screens first.
            val openJournal by com.noop.notif.JournalNavigation.open.collectAsState()
            val openBreathe by com.noop.notif.StressCheckInNotifier.openBreathe.collectAsState()
            androidx.compose.runtime.LaunchedEffect(openJournal, openBreathe, tab) {
                if (!openJournal && !openBreathe) return@LaunchedEffect
                covers.close()
                if (openJournal && FreeTab.shows(ForgeTab.Journal)) {
                    com.noop.notif.JournalNavigation.open.value = false
                    selectTab(ForgeTab.Journal)
                } else if (tab != ForgeTab.Today) selectTab(ForgeTab.Today)
            }
            // A help topic's "Show me" (guide page, coach, tips): what covers Today closes and Today opens the place.
            val helpTarget = ForgeHelpRequest.target
            androidx.compose.runtime.LaunchedEffect(helpTarget) {
                if (helpTarget == null) return@LaunchedEffect
                covers.close()
                // What the plus holds and the pages of "You" open over the tab the reader is on; Today opens the rest.
                val here: (() -> Unit)? = when (helpTarget) {
                    "add" -> ({ ForgeLogRequest.pending = true })
                    "status" -> ({ ForgeLogRequest.status = true })
                    "startWorkout" -> ({ ForgeLogRequest.startWorkout = true })
                    "addSleep" -> ({ SleepArrival.requestAdd(); selectTab(ForgeTab.Sleep) })
                    "data" -> ({ covers.tapped.push(MoreRoute.Dest(MoreDest.Data)) })
                    // A main page that stands in the bar is its tab; else Today opens it as before.
                    else -> FreeTab.offered[helpTarget]?.takeIf(FreeTab::shows)?.let { shown -> { selectTab(shown) } }
                }
                if (here != null) {
                    ForgeHelpRequest.target = null
                    here()
                } else if (tab != ForgeTab.Today) selectTab(ForgeTab.Today)
            }
            // A tapped notification: the core names its page, what covers the tabs closes and the page opens. The tap
            // is cleared last, because clearing it ends this effect.
            val tap by com.noop.notif.NotificationOpen.pending.collectAsState()
            androidx.compose.runtime.LaunchedEffect(tap) {
                val asked = tap ?: return@LaunchedEffect
                val route = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                    runCatching {
                        val store = com.noop.ui.UpdateStore.from(context)
                        val found = com.noop.core.CoreMessages.route(store.inboxJson(), asked, com.noop.core.CoreMessages.letterMode(context))
                        val id = asked.messageId
                        if (found?.inList == true && id != null) {
                            store.markMessageRead(id)
                            // The chat is set up before the coach opens, so its first line is already there.
                            if (found.page == "coach" && found.coach && openCoach != null) com.noop.core.CoreCoach.openMessage(id)
                        }
                        found
                    }.getOrNull()
                }
                covers.close()
                when (route?.page) {
                    "updates", "devices", "backupSync", "goals", "trends" -> ForgeHelpRequest.target = route.page
                    "helpTopic" -> ForgeHelpRequest.target = route.helpTarget ?: "updates"
                    "letter" -> if (route.inList) MomentumRequest.pending.value = MomentumRequest.LETTER + asked.messageId
                                else ForgeHelpRequest.target = "updates"
                    // With the coach off its message still stands in the list.
                    "coach" -> if (openCoach != null) covers.coach = true else ForgeHelpRequest.target = "updates"
                    "sleep" -> selectTab(ForgeTab.Sleep)
                    "windDown" -> SleepArrival.requestWindDown()
                    "training" -> selectTab(ForgeTab.Training)
                    // Its tab, or the page while another one has that place (the shell's `select`).
                    "food" -> selectTab(ForgeTab.Nutrition)
                    "weight" -> selectTab(ForgeTab.Weight)
                    "journal" -> com.noop.notif.JournalNavigation.open.value = true
                    "breathe" -> com.noop.notif.StressCheckInNotifier.openBreathe.value = true
                    "alarms" -> covers.tapped.push(MoreRoute.Dest(MoreDest.Alarms))
                    "medication" -> covers.tapped.push(MoreRoute.Dest(MoreDest.Medication))
                    "trainingLoad" -> covers.tapped.push(MoreRoute.Dest(MoreDest.TrainingLoad))
                    "workouts" -> covers.tapped.push(MoreRoute.Dest(MoreDest.Workouts))
                    "cycle", "jetLag", "reports" -> covers.tappedPage = route.page
                    // Back to the running workout; one that ended meanwhile leads to Training, where it stands now.
                    "activeWorkout" -> if (viewModel.activeWorkout.value != null) covers.liveWorkout = true
                                       else if (runsStrengthWorkout(context)) openRunningWorkout(selectTab) else selectTab(ForgeTab.Training)
                    else -> selectTab(ForgeTab.Today)
                }
                com.noop.notif.NotificationOpen.pending.value = null
            }
            // Every other widget's tap: its page over the tabs, or its tab (`WidgetPage`).
            ForgeWidgetPageHost(viewModel, covers, onOpenCoach = openCoach?.let { open -> { open(null) } })
            ForgeDemoStart.SelectTab()
            when (tab) {
                // The four tabs a connected source feeds carry the pull gesture (`ForgePullToRefresh`),
                // wrapped here rather than inside each screen so one place decides which tabs offer it
                // and no screen can quietly stop offering it.
                ForgeTab.Today -> ForgePullToRefresh(viewModel) { ForgeTodayScreen(padding, width, viewModel) }
                ForgeTab.Trends -> if (ForgeDesign.preview) ForgeFreeTabPage(tab, padding, width, viewModel)
                                   else ForgeTrendsScreen(padding, width, viewModel)
                ForgeTab.Health -> ForgePullToRefresh(viewModel) { ForgeHealthTab(padding, width, viewModel) }
                ForgeTab.Training -> ForgePullToRefresh(viewModel) { ForgeTrainingScreen(padding, viewModel) }
                ForgeTab.Sleep -> ForgePullToRefresh(viewModel) { ForgeSleepScreen(padding, width, viewModel) }
                ForgeTab.More -> ForgeMoreScreen(padding, viewModel)
                // The food log in its own tab (owner, 2026-11-21); leaving it returns to Today, as the coach's tab.
                ForgeTab.Nutrition -> {
                    val select = LocalForgeTabSelect.current
                    androidx.activity.compose.BackHandler { select(ForgeTab.Today) }
                    androidx.compose.foundation.layout.Box(androidx.compose.ui.Modifier.padding(padding)) {
                        ForgeFoodPage(onBack = { select(ForgeTab.Today) }, asTab = true, viewModel = viewModel)
                    }
                }
                // In the bar only where the wearer put them (`FreeTab`); selecting the coach without a tab opens its sheet.
                ForgeTab.Coach, ForgeTab.Goals, ForgeTab.Journal, ForgeTab.Weight -> ForgeFreeTabPage(tab, padding, width, viewModel)
            }
        }
        }
        // Everything from here on lies over the shell: a tab asked for there closes what covers the tabs and moves there.
        androidx.compose.runtime.CompositionLocalProvider(LocalForgeTabSelect provides { t ->
            covers.close()
            askedTab = t
        }) {
        if (ForgeDesign.preview) ForgeSyncLight(viewModel)
        // Debug builds only: the start route a screenshot comparison asks for (`ForgeDemoStart`).
        ForgeDemoStart.Host(viewModel, onOpenSettings = { covers.settings = true })
        androidx.compose.animation.AnimatedVisibility(covers.search && ForgeDesign.preview,
            enter = androidx.compose.animation.slideInHorizontally { it } + androidx.compose.animation.fadeIn(),
            exit = androidx.compose.animation.slideOutHorizontally { it } + androidx.compose.animation.fadeOut()) {
            ForgeSearchOverlay(viewModel, onDismiss = { covers.search = false })
        }
        // The header's person opens the You page, as on iOS; Settings is the gear at its top.
        if (covers.settings && ForgeDesign.preview) {
            ForgeYouPage(viewModel, onClose = { covers.settings = false },
                         onSearch = { covers.settings = false; covers.search = true })
        }
        // In the new design the coach sits in each main page's header and opens as a sheet, as on iOS; the floating
        // button is for the shipped tabs.
        if (covers.coach && openCoach != null && !coachIsTab) ForgeCoachSheet(viewModel, onDismiss = { covers.coach = false })
        if (!ForgeDesign.preview) ForgeCoachButton(viewModel)
        MoreOverlay(covers.tapped, viewModel, onOpenSettings = { covers.settings = true })
        // The plus and what it opens, over whichever tab is open.
        ForgeLogHost(viewModel, covers, onOpenSettings = { covers.settings = true })
        if (covers.battery) ForgeOverlayPage(onDismiss = { covers.battery = false }) {
            androidx.activity.compose.BackHandler { covers.battery = false }
            ForgeSceneBackdrop(ForgeBackdrop.Sky) {
                ForgeStrapBatteryPage(viewModel, onBack = { covers.battery = false }, onDevices = { covers.battery = false; covers.strap = true })
            }
        }
        if (covers.strap) ForgeOverlayPage(onDismiss = { covers.strap = false }) {
            ForgeSettings(viewModel, onClose = { covers.strap = false }, initialPage = ForgeSettingsPage.Strap)
        }
        ForgeJetLagOverlay(covers.tappedPage == "jetLag") { covers.tappedPage = null }
        when (covers.tappedPage) {
            "cycle" -> ForgeCycleOverlay(viewModel, onDismiss = { covers.tappedPage = null })
            "reports" -> ForgeOverlayPage(onDismiss = { covers.tappedPage = null }) {
                ForgeSettings(viewModel, onClose = { covers.tappedPage = null }, initialPage = ForgeSettingsPage.Roadmap)
            }
        }
        // A workout that waits for the strap's double tap, and the live one once the tap started it.
        ForgeStrapWorkoutHost(viewModel, covers)
        // The summary of a recording that was just saved, wherever it was ended (iOS `WorkoutCompletionView`).
        val finished by viewModel.finishedWorkout.collectAsState()
        finished?.let { start ->
            ForgeOverlayPage(onDismiss = viewModel::finishedWorkoutShown) {
                ForgeSceneBackdrop(ForgeBackdrop.Canvas) {
                    ForgeTrainingSessionDetailPage(com.noop.core.CoreTrainingSession.startingAt(start), justSaved = true,
                                                   onClose = viewModel::finishedWorkoutShown)
                }
            }
        }
        // "How was yesterday?" opens as a sheet from the inbox row, as on iOS.
        ForgeYesterdayCheckHost()
        // Food text shared from a chat app (ACTION_SEND): its preview over the app, as iOS's "Log Food from Text".
        FoodBlockShareHost()
        // Yesterday's journal page on the first opening of the morning, as iOS's shell does.
        ForgeMorningJournalHost(covers)
        // A start while a workout runs, and what the app was closed on: a strength workout or a guided session.
        StrengthStartHost()
        ForgeUnfinishedHost(viewModel)
        }
    }
}

/**
 * Yesterday's journal page over the app on the first opening of the morning (journal plan 2026-12-07): checked on
 * every resume, `JournalMorning.due` says yes once a morning, between four and noon, while the wearer leaves the
 * switch on. iOS opens the same sheet from its shell (`RootTabView`); the classic Android shell did until it went.
 * A debug launch aimed at a tab or route (the screen captures) is left alone.
 */
@Composable
private fun ForgeMorningJournalHost(covers: ForgeCovers) {
    val context = LocalContext.current
    // A letter from the coach that opens by itself once (`popup` mode), after the morning page, as iOS `RootTabView`.
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    val owner = androidx.lifecycle.compose.LocalLifecycleOwner.current
    androidx.compose.runtime.DisposableEffect(owner) {
        val observer = androidx.lifecycle.LifecycleEventObserver { _, event ->
            if (event == androidx.lifecycle.Lifecycle.Event.ON_RESUME && !covers.journal && covers.letter == null && !covers.coach &&
                // Someone who tapped a notification wants its page; what opens by itself waits for the next time.
                !com.noop.notif.NotificationOpen.openedJustNow() && !ForgeDemoStart.requested(context)) {
                scope.launch {
                    val due = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                        runCatching { com.noop.ui.JournalMorning.due(context.applicationContext) }.getOrDefault(false)
                    }
                    if (due) { covers.journal = true; return@launch }
                    val store = com.noop.ui.UpdateStore.from(context)
                    val letter = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                        // The mode as the picker stored it (it lives with the app's preferences, not the inbox's).
                        runCatching { store.popupLetter(com.noop.core.CoreMessages.letterMode(context)) }.getOrNull()
                    }
                    if (letter != null) { store.markMessageRead(letter); covers.letter = letter }
                }
            }
        }
        owner.lifecycle.addObserver(observer)
        onDispose { owner.lifecycle.removeObserver(observer) }
    }
    // The morning talk's way on (plan "lebendig"): yesterday's journal page, or today's letter, which no longer opens
    // by itself.
    val request by MomentumRequest.pending
    androidx.compose.runtime.LaunchedEffect(request) {
        request?.takeIf { it.startsWith(MomentumRequest.LETTER) }?.let { covers.journal = false; covers.letter = it.removePrefix(MomentumRequest.LETTER) }
        when (request) {
            "journalYesterday" -> covers.journal = true
            "morningLetter" -> {
                val store = com.noop.ui.UpdateStore.from(context)
                val id = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                    runCatching { com.noop.core.CoreMessages.morningLetter(store.inboxJson()) }.getOrNull()
                }
                if (id != null) { store.markMessageRead(id); covers.letter = id }
            }
        }
        if (request != null) MomentumRequest.pending.value = null
    }
    if (covers.journal) com.noop.ui.JournalMorningSheet(onDismiss = { covers.journal = false })
    covers.letter?.let { id ->
        com.noop.ui.CoachLetterDialog(com.noop.ui.UpdateStore.from(context), id,
                                      onTalk = { covers.coach = true }, onDismiss = { covers.letter = null })
    }
}
