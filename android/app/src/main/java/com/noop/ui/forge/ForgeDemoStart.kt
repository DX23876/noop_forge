package com.noop.ui.forge

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.util.Log
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.systemBars
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import com.noop.BuildConfig
import com.noop.ui.AppViewModel

/**
 * Debug-only start route, the counterpart of the iOS launch arguments `--demo-tab` and `--demo-route`, so a screenshot
 * of one page on each platform can be taken from a cold start. The Intent string extras `demo_tab` and `demo_route`
 * carry the same names iOS uses (`RootTabView`); a name this app has no page for is ignored and logged once.
 * Release builds never read the extras.
 *
 * Analysis migration required: no. Navigation only, no stored or derived value changes.
 */
object ForgeDemoStart {
    const val EXTRA_TAB = "demo_tab"
    const val EXTRA_ROUTE = "demo_route"
    /** Boolean extra, iOS `--demo-fresh`: past the terms, onboarding and What's New, with nothing seeded. */
    const val EXTRA_FRESH = "demo_fresh"
    /** The state Strap Health shows in the demo flavour (iOS `--demo-strap noPulse`, `StrapHealthDemo`). */
    const val EXTRA_STRAP = "demo_strap"
    /** What Today's message card is given (iOS has no twin): "0", "1", "2", "5" or "warning" (`demoMessages`). */
    const val EXTRA_MESSAGES = "demo_messages"
    @Volatile
    var strapKind: String? = null
        private set
    /** The start opens "Finish setting up", which demo data has no rows for on its own. */
    @Volatile
    var finishSetup = false
        private set
    @Volatile
    private var messagesKind: String? = null
    /** The page of the setup a demo start opens on, by its name (`SetupStep`) or its number: iOS `--onboarding-step`. */
    const val EXTRA_SETUP = "demo_setup"
    @Volatile
    var setupPage: String? = null
        private set
    /** Boolean extra, iOS `--demo-locked`: the private pages show their lock, which demo data otherwise leaves open. */
    const val EXTRA_LOCKED = "demo_locked"
    @Volatile
    var locked = false
        private set
    /** Who stands beside Today's message, iOS `--demo-figure`: "svea", "grist", "marv", or "offer" for the question. */
    const val EXTRA_FIGURE = "demo_figure"
    @Volatile
    var figure: String? = null

    /** The state the meal plan and the shopping list show (iOS `--demo-mealplan short`, core `MealPlanDemo.Kind`). */
    const val EXTRA_MEAL_PLAN = "demo_mealplan"
    @Volatile
    var mealPlan: String? = null
        private set
    /** Boolean extra, iOS `--demo-sync`: the light of a running sync, without a strap. */
    const val EXTRA_SYNC = "demo_sync"
    @Volatile
    var syncing = false
        private set
    /** Boolean extra, iOS `--demo-catchup`: every page as it looks while a longer backlog loads, at 40 percent. */
    const val EXTRA_CATCH_UP = "demo_catchup"
    @Volatile
    var catchUp = false
        private set
    /** The page about a store that does not open (iOS `--demo-store-problem`, core `StoreProblemDemo`): "damaged",
     *  "newer", "migration", "full", "unreadable", "foreign", or "result" and "empty" for the page after a rebuild. */
    const val EXTRA_STORE_PROBLEM = "demo_store_problem"
    @Volatile
    var storeProblem: String? = null
        private set
    private const val TAG = "ForgeDemoStart"

    /**
     * True for a debug launch with [EXTRA_FRESH]: the demo flavour then writes no demo account (`CoreRead.open`), no
     * demo person and no demo device, so every page shows its empty state. Set by [acceptFresh] before anything opens
     * the core in the activity; a background job that opened it earlier in the same process has already seeded, so the
     * reliable fresh start is a cleared app (`pm clear`) or the Full flavour, which never seeds.
     */
    @Volatile
    var fresh = false
        private set

    /** Reads [EXTRA_FRESH] once from the launching intent and marks the first-run gates as passed (debug only). */
    fun acceptFresh(context: Context, intent: android.content.Intent?) {
        if (!BuildConfig.DEMO_ROUTES) return
        strapKind = intent?.getStringExtra(EXTRA_STRAP)
        finishSetup = intent?.getStringExtra(EXTRA_ROUTE) == "finishsetup"
        messagesKind = intent?.getStringExtra(EXTRA_MESSAGES)
        setupPage = intent?.getStringExtra(EXTRA_SETUP)
        figure = intent?.getStringExtra(EXTRA_FIGURE)
        locked = intent?.getBooleanExtra(EXTRA_LOCKED, false) == true
        mealPlan = intent?.getStringExtra(EXTRA_MEAL_PLAN)
        syncing = intent?.getBooleanExtra(EXTRA_SYNC, false) == true
        catchUp = intent?.getBooleanExtra(EXTRA_CATCH_UP, false) == true
        storeProblem = intent?.getStringExtra(EXTRA_STORE_PROBLEM)
        // A stack photographed twice must start whole: what was wiped away last time is remembered under this key.
        if (messagesKind != null) com.noop.ui.NoopPrefs.of(context).edit().remove(com.noop.core.CoreTodayMessages.STATE_KEY).apply()
        if (intent?.getBooleanExtra(EXTRA_FRESH, false) != true) return
        fresh = true
        com.noop.ui.NoopPrefs.of(context).edit()
            .putString(com.noop.ui.NoopPrefs.KEY_ACCEPTED_TERMS_VERSION, com.noop.ui.Terms.CURRENT_VERSION)
            .putString(com.noop.ui.NoopPrefs.KEY_ACCEPTED_TERMS_AT, java.time.Instant.now().toString())
            .putBoolean(com.noop.ui.NoopPrefs.KEY_ONBOARDED, true)
            .putString(com.noop.ui.NoopPrefs.KEY_LAST_SEEN_CHANGELOG, com.noop.ui.AppChangelog.CURRENT_VERSION)
            .apply()
    }

    /** Where a route lands once resolved. */
    internal sealed interface Target {
        data class More(val dest: MoreDest) : Target
        data class Settings(val page: ForgeSettingsPage?, val sub: ForgeSettingsSub?) : Target
        object Trends : Target
        object Cycle : Target
        object WeeklyReport : Target
        object WeekPlan : Target
        /** The day page, today or the day before. */
        data class Day(val back: Long) : Target
        /** The strap's battery page (iOS `TabRoute.battery`, `--demo-route battery` on Android). */
        object Battery : Target
        /** The You page behind the profile photo, which the shell opens itself. */
        object You : Target
        /** The jet-lag plan (iOS `ForgeRoute.jetLag`). */
        object JetLag : Target
        /** The year letter in the coach letter view, built as Trends' "Your year" builds it (iOS `--demo-route yearletter`). */
        object YearLetter : Target
        object StrengthChanges : Target
        object EnduranceStrength : Target
        /** The plus sheet (iOS `--demo-route log`). */
        object Log : Target
        /** The More page with its search field focused (iOS `ForgeRoute.search`). */
        object Search : Target
        class Metric(val metric: com.noop.core.CoreRead.Metric) : Target
        object FullDay : Target
        class Score(val kind: com.noop.core.CoreScoreDay.Kind) : Target
        /** The theme editor on a copy of Lumen, and the font picker (iOS `sub-themeeditor`, `sub-fontpicker`). */
        object ThemeEditor : Target
        object FontPicker : Target
    }

    /**
     * What Today's message card is told it has to say, for a photo of each size of the stack: [EXTRA_MESSAGES] "0" (nothing),
     * "1", "2", "5" messages, or "warning" (a night that moved, in front of two more). Null outside a demo start, so the card
     * reads what the phone really has. The core's own `found` shape (`CoreTodayMessages.Found`).
     */
    internal fun demoMessages(): org.json.JSONObject? {
        if (!BuildConfig.DEMO_ROUTES) return null
        val kind = messagesKind ?: return null
        val found = org.json.JSONObject()
        fun news(n: Int) = org.json.JSONArray().apply {
            for (i in 1..n) put(org.json.JSONObject().put("id", "demo-news-$i").put("title", "Demo message $i")
                .put("body", "A line to show how message $i stands on the card."))
        }
        when (kind) {
            "0" -> Unit
            "warning" -> {
                found.put("illness", org.json.JSONObject().put("title", "Your night moved").put("note", "A demo warning")
                    .put("signals", org.json.JSONArray(listOf("Resting heart rate up", "HRV down"))))
                found.put("whatsNew", news(2))
            }
            else -> found.put("whatsNew", news(kind.toIntOrNull()?.coerceIn(1, 9) ?: 1))
        }
        return found
    }

    /** Tab names as iOS's `--demo-tab` spells them. */
    internal fun resolveTab(name: String): ForgeTab? = when (name.lowercase()) {
        "today" -> ForgeTab.Today
        "trends" -> ForgeTab.Trends
        "health" -> ForgeTab.Health
        "training" -> ForgeTab.Training
        "sleep" -> ForgeTab.Sleep
        "nutrition" -> ForgeTab.Nutrition
        "more" -> ForgeTab.More
        "coach" -> ForgeTab.Coach
        else -> null
    }

    private val moreRoutes: Map<String, MoreDest> = mapOf(
        "momentum" to MoreDest.Momentum, "insights" to MoreDest.Insights, "insightshub" to MoreDest.Insights,
        "goals" to MoreDest.Goals, "goaljourney" to MoreDest.Goals, "journey" to MoreDest.Goals,
        "explore" to MoreDest.Explore, "compare" to MoreDest.Compare,
        "fused" to MoreDest.Fused, "fusedrecord" to MoreDest.Fused,
        "training" to MoreDest.Training, "plan" to MoreDest.Training,
        "workouts" to MoreDest.Workouts, "forgeworkouts" to MoreDest.Workouts,
        "strength" to MoreDest.Strength, "forgestrength" to MoreDest.Strength,
        "cardio" to MoreDest.Cardio, "trainingload" to MoreDest.TrainingLoad,
        "weight" to MoreDest.Weight, "body" to MoreDest.Body,
        "food" to MoreDest.Food, "forgefood" to MoreDest.Food,
        "energy" to MoreDest.EnergyDay, "energyplan" to MoreDest.Energy,
        "health" to MoreDest.Health, "vitalbands" to MoreDest.Vitals,
        "ageless" to MoreDest.AgeLess, "forgeageless" to MoreDest.AgeLess,
        "rhythmage" to MoreDest.RhythmAge, "rhythm" to MoreDest.BeatRhythm,
        "labbook" to MoreDest.Biomarkers, "stress" to MoreDest.Stress, "ecg" to MoreDest.Ecg,
        "live" to MoreDest.Live, "breathe" to MoreDest.Breathe,
        "hydration" to MoreDest.Hydration, "alarms" to MoreDest.Alarms,
        "intelligence" to MoreDest.Scoring, "journal" to MoreDest.Journal,
        "trainingstudio" to MoreDest.TrainingStudio, "race" to MoreDest.Race,
        "inbox" to MoreDest.Inbox, "history" to MoreDest.History, "data" to MoreDest.Data,
        // Round B: opened by name before they have their content, so that a package sees its page while it builds it.
        "extras" to MoreDest.Extras, "programmes" to MoreDest.Programmes, "movementcheck" to MoreDest.MovementCheck, "daysession" to MoreDest.DaySession, "runwalk" to MoreDest.RunWalk, "planpause" to MoreDest.PlanPause,
        "speed" to MoreDest.Speed, "heat" to MoreDest.Heat, "strengthtest" to MoreDest.StrengthTest, "ways" to MoreDest.Ways,
        "planroute" to MoreDest.PlanRoute, "privateplaces" to MoreDest.PrivatePlaces, "newroutes" to MoreDest.NewRoutes, "yearinsport" to MoreDest.YearInSport, "mealplan" to MoreDest.MealPlan,
        "shoppinglist" to MoreDest.ShoppingList, "labreport" to MoreDest.LabReport, "sober" to MoreDest.Sober, "medication" to MoreDest.Medication,
        "agesliders" to MoreDest.AgeSliders, "straphelp" to MoreDest.StrapHelp, "forgecore" to MoreDest.Forgecore, "bodyscan" to MoreDest.BodyScan,
        "recordday" to MoreDest.RecordDay, "skills" to MoreDest.SkillLadders, "counter" to MoreDest.RepCounter,
    )


    private val settingsSubs: Map<String, ForgeSettingsSub> = mapOf(
        "settings-devices" to ForgeSettingsSub.DevicesSources, "settings-scores" to ForgeSettingsSub.ScoringGuide,
        "applehealth" to ForgeSettingsSub.AppleHealth, "sub-applehealth" to ForgeSettingsSub.AppleHealth,
        "datasources" to ForgeSettingsSub.DataSources, "sub-datasources" to ForgeSettingsSub.DataSources,
        "backup" to ForgeSettingsSub.BackupSync, "backupsync" to ForgeSettingsSub.BackupSync,
        "sub-backupsync" to ForgeSettingsSub.BackupSync, "sub-selfhostedpush" to ForgeSettingsSub.SelfHostedPush, "sub-storage" to ForgeSettingsSub.Storage,
        "testcentre" to ForgeSettingsSub.TestCentre, "sub-testcentre" to ForgeSettingsSub.TestCentre,
        "limits" to ForgeSettingsSub.Limitations, "nooplimitations" to ForgeSettingsSub.Limitations,
        "sub-limitations" to ForgeSettingsSub.Limitations,
        "sub-heartratesharing" to ForgeSettingsSub.HeartRateSharing, "devices" to ForgeSettingsSub.Devices,
        "sub-straphealth" to ForgeSettingsSub.StrapHealth,
        "sub-trainingsensors" to ForgeSettingsSub.TrainingSensors, "sub-sensortest" to ForgeSettingsSub.SensorTest,
        "sub-equipment" to ForgeSettingsSub.Equipment, "sub-exercisemedia" to ForgeSettingsSub.ExerciseMedia,
        "sub-warmupsteps" to ForgeSettingsSub.WarmupSteps, "sub-resttimer" to ForgeSettingsSub.RestTimer,
        "sub-ownedweights" to ForgeSettingsSub.OwnedWeights,
        "howitworks" to ForgeSettingsSub.HowItWorks,
        "learned" to ForgeSettingsSub.Learned, "accuracy" to ForgeSettingsSub.Accuracy,
        "sub-themelibrary" to ForgeSettingsSub.ThemeLibrary, "readylooks" to ForgeSettingsSub.ReadyLooks,
        "finishsetup" to ForgeSettingsSub.FinishSetup, "siri" to ForgeSettingsSub.QuickActions,
    )

    /** Route names as iOS's `--demo-route` spells them; null when this app has no page for the name. */
    internal fun resolveRoute(name: String): Target? {
        val key = name.lowercase()
        return when {
            // "settings" is the Settings hub here and the You page on iOS; "settings-hub" and "you" name each page
            // the same way on both (docs/fork/pages.json).
            key == "settings" -> Target.Settings(null, null)
            key == "settings-hub" -> Target.Settings(null, null)
            key == "you" -> Target.You
            key == "settings-strap" -> Target.Settings(ForgeSettingsPage.Strap, null)
            key.startsWith("page-") ->
                ForgeSettingsPage.entries.firstOrNull { "page-" + it.name.lowercase() == key }
                    ?.let { Target.Settings(it, null) }
            key in settingsSubs -> Target.Settings(null, settingsSubs.getValue(key))
            key == "trends" -> Target.Trends
            key == "forgecycle" -> Target.Cycle
            key == "weekly" -> Target.WeeklyReport
            key == "weekplan" -> Target.WeekPlan
            key == "programme" -> Target.More(MoreDest.Programmes)
            key == "day" -> Target.Day(0)
            key == "yesterday" -> Target.Day(1)
            key == "battery" -> Target.Battery
            key == "jetlag" -> Target.JetLag
            key == "yearletter" -> Target.YearLetter
            key == "strengthchanges" -> Target.StrengthChanges
            key == "endurancestrength" -> Target.EnduranceStrength
            key == "log" -> Target.Log
            key == "search" -> Target.Search
            key == "fullday" -> Target.FullDay
            key == "charge" -> Target.Score(com.noop.core.CoreScoreDay.Kind.Charge)
            key == "forge-effort" -> Target.Score(com.noop.core.CoreScoreDay.Kind.Effort)
            key == "forge-rest" -> Target.Score(com.noop.core.CoreScoreDay.Kind.Rest)
            key == "sub-themeeditor" -> Target.ThemeEditor
            key == "sub-fontpicker" -> Target.FontPicker
            key == "metric-hrv" -> Target.Metric(com.noop.core.CoreRead.Metric.Hrv)
            key == "metric-recovery" -> Target.Metric(com.noop.core.CoreRead.Metric.Charge)
            key == "metric-steps" -> Target.Metric(com.noop.core.CoreRead.Metric.Steps)
            else -> moreRoutes[key]?.let { Target.More(it) }
        }
    }

    /** Every route name this build can open, for the screenshot tool's self-check. */
    internal fun knownRoutes(): Set<String> =
        moreRoutes.keys + settingsSubs.keys + setOf("settings", "settings-hub", "you", "settings-strap", "trends", "forgecycle", "weekly", "weekplan", "programme", "day", "yesterday", "battery",
              "jetlag", "yearletter", "strengthchanges", "endurancestrength", "log", "search", "fullday", "charge", "forge-effort",
              "forge-rest", "sub-themeeditor", "sub-fontpicker", "metric-hrv", "metric-recovery", "metric-steps")

    private class Parsed(val tab: ForgeTab?, val target: Target?)

    private var parsed: Parsed? = null
    private var parsedNames: Pair<String?, String?> = null to null
    private var tabTaken = false
    private var targetTaken = false
    private val warned = HashSet<String>()

    private fun warnOnce(what: String, name: String) {
        if (warned.add("$what:$name")) Log.w(TAG, "no $what for '$name' in this build; ignored")
    }

    private fun parse(context: Context): Parsed {
        var c: Context? = context
        while (c is ContextWrapper && c !is Activity) c = c.baseContext
        val intent = (c as? Activity)?.intent
        val tabName = intent?.getStringExtra(EXTRA_TAB)
        val routeName = intent?.getStringExtra(EXTRA_ROUTE)
        // A later launch into the same process (`am start --activity-clear-task`) that names another page opens it:
        // a photo round then needs one cold start instead of one per page. The same names are the same request.
        if (tabName to routeName != parsedNames) {
            parsedNames = tabName to routeName
            parsed = null; tabTaken = false; targetTaken = false
        }
        parsed?.let { return it }
        val tab = tabName?.let { n -> resolveTab(n).also { if (it == null) warnOnce("tab", n) } }
        val target = routeName?.let { n -> resolveRoute(n).also { if (it == null) warnOnce("route", n) } }
        return Parsed(tab, target).also { parsed = it }
    }

    /** A debug launch that names a tab or a route (the screen captures): nothing should open over it by itself. */
    internal fun requested(context: Context): Boolean =
        BuildConfig.DEMO_ROUTES && parse(context).let { it.tab != null || it.target != null }

    /**
     * The start asks for the coach sheet, which opens then whether or not the coach is switched on (as iOS's `--demo-tab
     * coach`): the switch stays as it is, so the other pages of a photo round show what they always show.
     */
    internal fun asksForCoach(context: Context): Boolean = BuildConfig.DEMO_ROUTES && parse(context).tab == ForgeTab.Coach

    private fun takeTab(context: Context): ForgeTab? {
        if (!BuildConfig.DEMO_ROUTES) return null
        val tab = parse(context).tab
        if (tabTaken) return null
        tabTaken = true
        return tab
    }

    private fun takeTarget(context: Context): Target? {
        if (!BuildConfig.DEMO_ROUTES) return null
        val target = parse(context).target
        if (targetTaken) return null
        targetTaken = true
        // "programme" is one programme's own page, the same one iOS opens.
        if (parsedNames.second.equals("programme", ignoreCase = true)) ProgrammeAsked.id = "before-bed"
        return target
    }

    /** Selects the requested tab once. Placed inside the shell, where the tab selection is provided. */
    @Composable
    internal fun SelectTab() {
        if (!BuildConfig.DEMO_ROUTES) return
        val context = LocalContext.current
        val select = LocalForgeTabSelect.current
        LaunchedEffect(Unit) {
            val tab = takeTab(context) ?: return@LaunchedEffect
            // The new design has no Trends tab; iOS maps both names to its second tab, Health.
            select(if (tab == ForgeTab.Trends && ForgeDesign.preview && !FreeTab.shows(ForgeTab.Trends)) ForgeTab.Health else tab)
        }
    }

    /** Opens the requested page once, over the tabs. Placed inside the overlay host. */
    @Composable
    internal fun Host(viewModel: AppViewModel, onOpenSettings: () -> Unit) {
        if (!BuildConfig.DEMO_ROUTES) return
        val context = LocalContext.current
        val nav = rememberMoreNavigator()
        var open by remember { mutableStateOf<Target?>(null) }
        LaunchedEffect(Unit) {
            when (val t = takeTarget(context)) {
                is Target.More -> nav.push(MoreRoute.Dest(t.dest))
                Target.You -> onOpenSettings()
                Target.Log -> ForgeLogRequest.pending = true
                null -> Unit
                else -> open = t
            }
        }
        MoreOverlay(nav, viewModel, onOpenSettings = onOpenSettings)
        val close = { open = null }
        when (val t = open) {
            is Target.Settings -> ForgeOverlayPage(onDismiss = close) {
                ForgeSettings(viewModel, onClose = close, initialPage = t.page, initialSub = t.sub)
            }
            Target.Trends -> ForgeOverlayPage(onDismiss = close) {
                ForgeSceneBackdrop(ForgeBackdrop.Sky) {
                    ForgeOverlayHost {
                        ForgeTrendsScreen(WindowInsets.systemBars.asPaddingValues(), ForgeWidth.Compact, viewModel, onBack = close)
                    }
                }
            }
            Target.Cycle -> ForgeOverlayPage(onDismiss = close) {
                ForgeSceneBackdrop(ForgeBackdrop.Sky) { ForgeCyclePage(viewModel, onBack = close) }
            }
            Target.WeeklyReport -> ForgeOverlayPage(onDismiss = close) {
                ForgeSceneBackdrop(ForgeBackdrop.Sky) {
                    ForgeOverlayHost { ForgeWeeklyReportPage(viewModel, onBack = close, onAsk = null) }
                }
            }
            Target.WeekPlan -> ForgeOverlayPage(onDismiss = close) {
                ForgeSceneBackdrop(ForgeBackdrop.Sky) { ForgeWeekPlanPage(viewModel, onBack = close, onSchedule = {}, onAsk = null) }
            }
            is Target.Day -> ForgeOverlayPage(onDismiss = close) {
                ForgeSceneBackdrop(ForgeBackdrop.Sky) {
                    ForgeOverlayHost { ForgeDayPage(viewModel, com.noop.ui.logicalDayNow().minusDays(t.back).toString(), onBack = close) {} }
                }
            }
            Target.Battery -> ForgeOverlayPage(onDismiss = close) {
                ForgeSceneBackdrop(ForgeBackdrop.Sky) {
                    ForgeStrapBatteryPage(viewModel, onBack = close, onDevices = { open = Target.Settings(null, ForgeSettingsSub.DevicesSources) })
                }
            }
            Target.JetLag -> ForgeJetLagOverlay(open = true, onClose = close)
            Target.YearLetter -> DemoYearLetter(onClose = close)
            Target.StrengthChanges -> ForgeOverlayPage(onDismiss = close) {
                ForgeSceneBackdrop(ForgeBackdrop.Sky) { ForgeStrengthChangesPage(onClose = close) }
            }
            Target.EnduranceStrength -> ForgeOverlayPage(onDismiss = close) {
                ForgeSceneBackdrop(ForgeBackdrop.Sky) { ForgeStrengthEndurancePage(onClose = close) }
            }
            is Target.Metric -> ForgeMetricDetail(t.metric, viewModel, onDismiss = close)
            Target.FullDay -> ForgeOverlayPage(onDismiss = close) {
                ForgeSceneBackdrop(ForgeBackdrop.Sky) {
                    Hosted(null, close) { com.noop.ui.FullDayChartScreen(vm = viewModel, onBack = close) }
                }
            }
            // Today's page with its day bar, as a tap on the ring opens it.
            is Target.Score -> ForgeScoreDayOverlay(ForgeScoreDayTarget(t.kind, com.noop.ui.logicalDayNow().toString()), viewModel, close)
            Target.Search -> ForgeSearchOverlay(viewModel, onDismiss = close)
            Target.ThemeEditor -> {
                val session = remember { ThemeRegistry.byId("lumen")?.let { duplicateTheme(context, it) } }
                if (session != null) ForgeOverlayPage(onDismiss = close) {
                    ForgeSceneBackdrop(ForgeBackdrop.Sky) { ThemeEditorPage(session, onClose = close, onSaved = close) }
                }
            }
            Target.FontPicker -> ForgeOverlayPage(onDismiss = close) {
                ForgeSceneBackdrop(ForgeBackdrop.Sky) {
                    ThemeFontPickerPage("Font", selection = "", onSelect = {}, onRemoveFamily = {}, onBack = close)
                }
            }
            else -> Unit
        }
    }

    /// The year letter asked for as Trends asks for it (`openYearLetter`), opened in the letter view once built; closes
    /// at once when the demo year holds too few days.
    @Composable
    private fun DemoYearLetter(onClose: () -> Unit) {
        val context = LocalContext.current
        var id by remember { mutableStateOf<String?>(null) }
        LaunchedEffect(Unit) {
            id = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { openYearLetter(context) }
            if (id == null) onClose()
        }
        val shown = id ?: return
        com.noop.ui.CoachLetterDialog(com.noop.ui.UpdateStore.from(context), shown, onTalk = null, onDismiss = onClose)
    }
}
