package com.noop.ui.forge

import androidx.compose.material.icons.rounded.SportsGymnastics
import androidx.compose.material.icons.rounded.Accessibility
import androidx.compose.material.icons.rounded.MonitorWeight
import androidx.compose.material.icons.rounded.LocalFireDepartment
import androidx.compose.material.icons.rounded.Restaurant
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.WaterDrop
import androidx.compose.material.icons.rounded.ShowChart
import androidx.compose.material.icons.rounded.Air
import androidx.compose.material.icons.rounded.Alarm
import androidx.compose.material.icons.rounded.Notifications
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.Bolt
import androidx.compose.material.icons.rounded.Build
import androidx.compose.material.icons.rounded.CompareArrows
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.noop.ui.rememberWatchActive
import androidx.compose.material.icons.rounded.Forum
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.FavoriteBorder
import androidx.compose.material.icons.rounded.GridView
import androidx.compose.material.icons.rounded.Layers
import androidx.compose.material.icons.rounded.MenuBook
import androidx.compose.material.icons.rounded.MonitorHeart
import androidx.compose.material.icons.rounded.Psychology
import androidx.compose.material.icons.rounded.Science
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material.icons.rounded.Timer
import androidx.compose.material.icons.rounded.TrackChanges
import androidx.compose.material.icons.rounded.Waves
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import kotlinx.coroutines.withContext
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.compose.material.icons.rounded.CalendarMonth
import androidx.compose.material.icons.rounded.History
import androidx.compose.material3.IconButton
import androidx.compose.foundation.layout.Row
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.systemBars
import androidx.compose.material.icons.rounded.Flight
import androidx.compose.material.icons.rounded.Mood
import androidx.compose.material.icons.rounded.SettingsInputAntenna
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.rounded.BarChart
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.DirectionsRun
import androidx.compose.material.icons.rounded.FitnessCenter
import androidx.compose.material.icons.rounded.HourglassBottom
import androidx.compose.material.icons.rounded.WbTwilight
import androidx.compose.ui.Alignment
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.material.icons.rounded.AutoFixHigh
import androidx.compose.material.icons.rounded.Handyman
import androidx.compose.material.icons.rounded.SportsScore
import androidx.compose.material.icons.automirrored.rounded.HelpOutline
import androidx.compose.material.icons.rounded.AddLink
import androidx.compose.material.icons.rounded.Battery5Bar
import androidx.compose.material.icons.rounded.Bedtime
import androidx.compose.material.icons.rounded.BugReport
import androidx.compose.material.icons.rounded.CallSplit
import androidx.compose.material.icons.rounded.CloudSync
import androidx.compose.material.icons.rounded.DeleteOutline
import androidx.compose.material.icons.rounded.Dns
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.EmojiEvents
import androidx.compose.material.icons.rounded.FolderOpen
import androidx.compose.material.icons.rounded.Healing
import androidx.compose.material.icons.rounded.Info
import androidx.compose.material.icons.rounded.IosShare
import androidx.compose.material.icons.rounded.Lightbulb
import androidx.compose.material.icons.rounded.PanTool
import androidx.compose.material.icons.rounded.QueryStats
import androidx.compose.material.icons.rounded.Sync
import androidx.compose.material.icons.rounded.Upload
import androidx.compose.material.icons.rounded.AccessibilityNew
import androidx.compose.material.icons.rounded.AltRoute
import androidx.compose.material.icons.rounded.BatteryChargingFull
import androidx.compose.material.icons.rounded.BuildCircle
import androidx.compose.material.icons.rounded.DirectionsWalk
import androidx.compose.material.icons.rounded.DocumentScanner
import androidx.compose.material.icons.rounded.Extension
import androidx.compose.material.icons.rounded.LocationOff
import androidx.compose.material.icons.rounded.Map
import androidx.compose.material.icons.rounded.Medication
import androidx.compose.material.icons.rounded.PauseCircleOutline
import androidx.compose.material.icons.rounded.RestaurantMenu
import androidx.compose.material.icons.rounded.ShoppingCart
import androidx.compose.material.icons.rounded.Spa
import androidx.compose.material.icons.rounded.Speed
import androidx.compose.material.icons.rounded.Today
import androidx.compose.material.icons.rounded.Tune
import androidx.compose.material.icons.rounded.WbSunny
import com.noop.R
import com.noop.ui.AppViewModel
import com.noop.ui.BreatheScreen
import com.noop.ui.CoachScreen
import com.noop.ui.CoachIdentityEditor
import com.noop.ui.CoachSettingsScreen
import com.noop.ui.CoachViewModel
import com.noop.ui.CompareScreen
import com.noop.ui.FusedRecordRoute
import com.noop.ui.InsightsHubScreen
import com.noop.ui.InsightsScreen
import com.noop.ui.IntelligenceScreen
import com.noop.ui.LabBookScreen
import com.noop.ui.LiveScreen
import com.noop.ui.RhythmRoute
import com.noop.ui.SmartAlarmScreen
import com.noop.ui.StressScreen
import com.noop.ui.TrendsExploreScreen
import com.noop.ui.WorkoutsScreen

/** The More categories, as iOS groups them (`MoreCategory`). */
enum class MoreCategory(val titleRes: Int, val subtitleRes: Int, val icon: ImageVector) {
    // The nearest Material glyphs to iOS's `wand.and.sparkles`, `heart.text.square.fill` and `wrench.and.screwdriver.fill`.
    Analysis(R.string.forge_more_analysis, R.string.forge_more_analysis_sub, Icons.Rounded.AutoFixHigh),
    HealthBody(R.string.forge_more_health_body, R.string.forge_more_health_body_sub, Icons.Rounded.MonitorHeart),
    Tools(R.string.forge_more_tools, R.string.forge_more_tools_sub, Icons.Rounded.Handyman),
}

/**
 * Every place More opens, as iOS has them (`MoreCatalog`): the category whose tint the row takes (null for the
 * root rows), its title, icon and search words. Which rows each category page lists, and in what order, is
 * [MORE_GROUPS]; [searchOnly] destinations are found by the search but have no row, as iOS's `searchOnlyEntries`.
 * Titles follow iOS's names since 2026-11 (Health records, What works, Heart rhythm, Values by source, Your scoring
 * model); the former names stay as search words.
 */
enum class MoreDest(val category: MoreCategory?, val titleRes: Int, val icon: ImageVector,
                    /** Its search words, where the shared table has no such page. */
                    val keywords: List<String> = emptyList(), val searchOnly: Boolean = false,
                    /** Its id in the table both phones share (`AppPages`): name, search words and place in the lists. */
                    val page: String? = null,
                    /** The name of a page of round B by its English key, resolved from the shared texts: it has no string of its own. */
                    val english: String? = null) {
    Momentum(MoreCategory.Analysis, R.string.forge_momentum_title, Icons.Rounded.Bolt, page = "momentum"),
    Insights(MoreCategory.Analysis, R.string.forge_more_what_works, Icons.Rounded.AutoAwesome, page = "whatWorks"),
    Scoring(MoreCategory.Analysis, R.string.forge_more_scoring_model, Icons.Rounded.Psychology, page = "scoringModel"),
    Goals(null, R.string.forge_goals_more_title, Icons.Rounded.TrackChanges, page = "goals"),
    Journal(MoreCategory.Analysis, R.string.forge_more_journal, Icons.Rounded.MenuBook, page = "journal"),
    Explore(MoreCategory.Analysis, R.string.nav_explore, Icons.Rounded.GridView, page = "allMetrics"),
    Compare(MoreCategory.Analysis, R.string.nav_compare, Icons.Rounded.CompareArrows, page = "compare"),
    Fused(MoreCategory.Analysis, R.string.forge_more_values_by_source, Icons.Rounded.Layers, page = "valuesBySource"),
    Training(MoreCategory.HealthBody, R.string.forge_training, Icons.Rounded.FitnessCenter,
             listOf("workouts", "strength", "cardio", "training load", "sessions", "exercise")),
    // The weight page (iOS `TabRoute.weight`), opened from Today's weight tile, the Health tab and the Body page.
    Weight(MoreCategory.HealthBody, R.string.wt_title, Icons.Rounded.MonitorWeight, page = "weight", searchOnly = true),
    Body(MoreCategory.HealthBody, R.string.forge_body_title, Icons.Rounded.Accessibility, page = "body"),
    Food(MoreCategory.HealthBody, R.string.food_title, Icons.Rounded.Restaurant, page = "food"),
    Energy(MoreCategory.HealthBody, R.string.f_energy_plan, Icons.Rounded.LocalFireDepartment, page = "energyPlan"),
    // The Health Monitor's old entry (navigation round 2026-12-17): it now opens the Health tab, where the vitals live.
    Health(MoreCategory.HealthBody, R.string.nav_health, Icons.Rounded.Favorite,
           listOf("biometrics", "vitality", "skin temperature", "vitals"), searchOnly = true),
    // Each vital on its band against the wearer's usual (iOS `ForgeRoute.vitalBands`): from Health's list and the search.
    Vitals(MoreCategory.HealthBody, R.string.forge_hh_your_vitals, Icons.Rounded.FavoriteBorder, page = "vitals", searchOnly = true),
    AgeLess(MoreCategory.HealthBody, R.string.forge_ageless_title, Icons.Rounded.HourglassBottom, page = "ageless"),
    RhythmAge(MoreCategory.HealthBody, R.string.forge_rhythm_title, Icons.Rounded.WbTwilight, page = "dailyRhythm"),
    Biomarkers(MoreCategory.HealthBody, R.string.forge_log_health_records, Icons.Rounded.Science, page = "healthRecords"),
    Stress(MoreCategory.HealthBody, R.string.nav_stress, Icons.Rounded.Bolt, page = "stress"),
    BeatRhythm(MoreCategory.HealthBody, R.string.forge_more_heart_rhythm, Icons.Rounded.Waves, page = "heartRhythm"),
    Ecg(MoreCategory.HealthBody, R.string.forge_ecg_title, Icons.Rounded.MonitorHeart, page = "ecg"),
    Live(MoreCategory.Tools, R.string.forge_hh_live_readings, Icons.Rounded.MonitorHeart, page = "live"),
    Breathe(MoreCategory.Tools, R.string.nav_breathe, Icons.Rounded.Air, page = "breathe"),
    Settings(null, R.string.nav_settings, Icons.Rounded.Settings, listOf("preferences", "options", "configuration")),
    Alarms(null, R.string.nav_alarms, Icons.Rounded.Alarm, page = "alarms"),
    // Found by the search only. iOS reaches the coach through its button and Today card, and its settings
    // under Settings › AI Coach; the training reports sit behind Training.
    Coach(MoreCategory.Analysis, R.string.nav_coach, Icons.Rounded.Forum, page = "coach", searchOnly = true),
    Workouts(MoreCategory.HealthBody, R.string.forge_more_workouts, Icons.Rounded.DirectionsRun, page = "workouts", searchOnly = true),
    Strength(MoreCategory.HealthBody, R.string.forge_more_strength, Icons.Rounded.FitnessCenter, page = "strength", searchOnly = true),
    Cardio(MoreCategory.HealthBody, R.string.forge_report_endurance, Icons.Rounded.DirectionsRun, page = "endurance", searchOnly = true),
    // The drink log (iOS `TabRoute.hydration`): the water tile and the Log sheet's Drink open it.
    Hydration(MoreCategory.HealthBody, R.string.nav_hydration, Icons.Rounded.WaterDrop, page = "water", searchOnly = true),
    TrainingLoad(MoreCategory.HealthBody, R.string.forge_more_training_load, Icons.Rounded.BarChart, page = "trainingLoad", searchOnly = true),
    // The inbox behind Today's bell (package F, iOS's search entry "Messages" on Today): found by the search too.
    Inbox(null, R.string.f_messages, Icons.Rounded.Notifications, page = "messages", searchOnly = true),
    // Every other page of the tabs' "All in" lists, so that what has a home there is found by the search too
    // (`Tools/test_all_in_lists.py`). They have no row on a category page.
    Charge(null, R.string.forge_charge, Icons.Rounded.Favorite, page = "charge", searchOnly = true),
    TrainingStudio(MoreCategory.HealthBody, R.string.forge_page_studio, Icons.Rounded.AutoFixHigh, page = "trainingStudio", searchOnly = true),
    Race(MoreCategory.HealthBody, R.string.forge_page_race, Icons.Rounded.SportsScore, page = "race", searchOnly = true),
    WeekPlan(MoreCategory.HealthBody, R.string.forge_w_week_plan, Icons.Rounded.CalendarMonth, page = "weekPlan", searchOnly = true),
    Exercises(MoreCategory.HealthBody, R.string.forge_library_title, Icons.Rounded.SportsGymnastics, page = "exercises", searchOnly = true),
    Routines(MoreCategory.HealthBody, R.string.forge_so_routines, Icons.Rounded.FitnessCenter, page = "routines", searchOnly = true),
    Muscles(MoreCategory.HealthBody, R.string.forge_so_muscles, Icons.Rounded.Accessibility, page = "muscles", searchOnly = true),
    Fitness(MoreCategory.HealthBody, R.string.f_fitness_progress, Icons.Rounded.ShowChart, page = "fitness", searchOnly = true),
    EnergyDay(MoreCategory.HealthBody, R.string.forge_ed_title, Icons.Rounded.LocalFireDepartment, page = "energyDay", searchOnly = true),
    HeartDay(MoreCategory.HealthBody, R.string.f_heart_rate_day, Icons.Rounded.MonitorHeart, page = "heartDay", searchOnly = true),
    Cycle(MoreCategory.HealthBody, R.string.f_cycle, Icons.Rounded.CalendarMonth, page = "cycle", searchOnly = true),
    Mood(MoreCategory.HealthBody, R.string.forge_m_mood, Icons.Rounded.Mood, page = "mood", searchOnly = true),
    Trends(MoreCategory.HealthBody, R.string.nav_trends, Icons.Rounded.ShowChart, page = "trends", searchOnly = true),
    WeeklyReport(MoreCategory.HealthBody, R.string.forge_hv_weekly, Icons.Rounded.CalendarMonth, page = "weeklyReport", searchOnly = true),
    JetLag(MoreCategory.HealthBody, R.string.w2_jetlag_all_in, Icons.Rounded.Flight, page = "jetLag", searchOnly = true),
    Devices(null, R.string.nav_devices, Icons.Rounded.SettingsInputAntenna, page = "devices", searchOnly = true),
    // The two pages that are a list themselves, behind Health's and You's rows (usability round, 2026-12-26).
    History(MoreCategory.HealthBody, R.string.nav_trends, Icons.Rounded.QueryStats, page = "history", searchOnly = true),
    Data(null, R.string.forge_settings_data_backup, Icons.Rounded.FolderOpen, page = "data", searchOnly = true),
    // What You and Data list. These live in Settings' own stack ([settingsSub], [settingsPage]) and open there.
    Achievements(null, R.string.forge_you_achievements, Icons.Rounded.EmojiEvents, page = "achievements", searchOnly = true),
    Strap(null, R.string.l10n_settings_screen_strap_02b88eeb, Icons.Rounded.SettingsInputAntenna, page = "strap", searchOnly = true),
    Learned(null, R.string.learned_title, Icons.Rounded.Lightbulb, page = "learned", searchOnly = true),
    Help(null, R.string.f_you_help, Icons.AutoMirrored.Rounded.HelpOutline, page = "help", searchOnly = true),
    DataSources(null, R.string.nav_data_sources, Icons.Rounded.Download, page = "dataSources", searchOnly = true),
    AppleHealth(null, R.string.nav_apple_health, Icons.Rounded.Favorite, page = "appleHealth", searchOnly = true),
    SourceChoice(null, R.string.forge_set_devices_sources, Icons.Rounded.CallSplit, page = "sourceChoice", searchOnly = true),
    Backup(null, R.string.fsw4_backup_sync, Icons.Rounded.CloudSync, page = "backup", searchOnly = true),
    ExportAll(null, R.string.e_export_title, Icons.Rounded.IosShare, page = "exportAll", searchOnly = true),
    Storage(null, R.string.fsp5_storage_title, Icons.Rounded.Dns, page = "storage", searchOnly = true),
    DeleteAll(null, R.string.e_delete_title, Icons.Rounded.DeleteOutline, page = "deleteAll", searchOnly = true),
    YourData(null, R.string.forge_your_data, Icons.Rounded.PanTool, page = "yourData", searchOnly = true),
    PowerSaving(null, R.string.forge_settings_battery, Icons.Rounded.Battery5Bar, page = "powerSaving", searchOnly = true),
    IntervalsICU(null, R.string.icu_title, Icons.Rounded.Sync, page = "intervalsICU", searchOnly = true),
    SelfHostedPush(null, R.string.nav_self_hosted_push, Icons.Rounded.Upload, page = "selfHostedPush", searchOnly = true),
    TestCentre(null, R.string.nav_test_centre, Icons.Rounded.BugReport, page = "testCentre", searchOnly = true),
    WhatIsRead(null, R.string.nav_noop_limitations, Icons.Rounded.Info, page = "whatNoopReads", searchOnly = true),
    // Things to do rather than pages, found by the search ([opens]).
    ArrangeToday(null, R.string.forge_qa_customize_home, Icons.Rounded.GridView, page = "arrangeToday", searchOnly = true),
    AddSleep(null, R.string.forge_log_sleep, Icons.Rounded.Bedtime, page = "addSleep", searchOnly = true),
    StartWorkout(null, R.string.forge_qa_start_workout, Icons.Rounded.DirectionsRun, page = "startWorkout", searchOnly = true),
    Status(null, R.string.forge_log_status, Icons.Rounded.Healing, page = "status", searchOnly = true),
    AddDevice(null, R.string.nav_devices, Icons.Rounded.AddLink, page = "addDevice", searchOnly = true),
    // Round B ([ForgeNewPage]). The core's table names a page only once it has its content (`PageReady`); until then it is
    // in no list and no search ([shown]).
    Extras(null, 0, Icons.Rounded.Extension, page = "extras", searchOnly = true, english = "Extras"),
    DaySession(MoreCategory.HealthBody, 0, Icons.Rounded.Today, page = "daySession", searchOnly = true, english = "Your session for today"),
    RunWalk(MoreCategory.HealthBody, 0, Icons.Rounded.DirectionsWalk, page = "runWalk", searchOnly = true, english = "Run with walking breaks"),
    PlanPause(MoreCategory.HealthBody, 0, Icons.Rounded.PauseCircleOutline, page = "planPause", searchOnly = true, english = "Pause the plan"),
    Speed(MoreCategory.HealthBody, 0, Icons.Rounded.Speed, page = "speed", searchOnly = true, english = "Speed and best times"),
    Heat(MoreCategory.HealthBody, 0, Icons.Rounded.WbSunny, page = "heat", searchOnly = true, english = "Used to heat"),
    StrengthTest(MoreCategory.HealthBody, 0, Icons.Rounded.FitnessCenter, page = "strengthTest", searchOnly = true, english = "Find your weights"),
    Ways(MoreCategory.HealthBody, 0, Icons.Rounded.Map, page = "ways", searchOnly = true, english = "Your ways"),
    PrivatePlaces(MoreCategory.HealthBody, 0, Icons.Rounded.LocationOff, page = "privatePlaces", searchOnly = true, english = "Private places"),
    NewRoutes(MoreCategory.HealthBody, 0, Icons.Rounded.AltRoute, page = "newRoutes", searchOnly = true, english = "New routes"),
    YearInSport(MoreCategory.HealthBody, 0, Icons.Rounded.EmojiEvents, page = "yearInSport", searchOnly = true, english = "Your year in sport"),
    MealPlan(MoreCategory.HealthBody, 0, Icons.Rounded.RestaurantMenu, page = "mealPlan", searchOnly = true, english = "Meal plan"),
    ShoppingList(MoreCategory.HealthBody, 0, Icons.Rounded.ShoppingCart, page = "shoppingList", searchOnly = true, english = "Shopping list"),
    LabReport(MoreCategory.HealthBody, 0, Icons.Rounded.DocumentScanner, page = "labReport", searchOnly = true, english = "Read a report"),
    Sober(MoreCategory.HealthBody, 0, Icons.Rounded.Spa, page = "sober", searchOnly = true, english = "Sober counter"),
    Medication(MoreCategory.HealthBody, 0, Icons.Rounded.Medication, page = "medication", searchOnly = true, english = "Medication plan"),
    AgeSliders(MoreCategory.HealthBody, 0, Icons.Rounded.Tune, page = "ageSliders", searchOnly = true, english = "What if"),
    StrapHelp(null, 0, Icons.Rounded.BuildCircle, page = "strapHelp", searchOnly = true, english = "Connection help"),
    Forgecore(null, 0, Icons.Rounded.BatteryChargingFull, page = "forgecore", searchOnly = true, english = "Forgecore"),
    BodyScan(MoreCategory.HealthBody, 0, Icons.Rounded.AccessibilityNew, page = "bodyScan", searchOnly = true, english = "Body scan"),
}

/** The Settings screen a destination is, for the pages that live in Settings' own stack. */
internal val MoreDest.settingsSub: ForgeSettingsSub?
    get() = when (this) {
        MoreDest.Learned -> ForgeSettingsSub.Learned
        MoreDest.DataSources -> ForgeSettingsSub.DataSources
        MoreDest.AppleHealth -> ForgeSettingsSub.AppleHealth
        MoreDest.SourceChoice -> ForgeSettingsSub.DevicesSources
        MoreDest.Backup -> ForgeSettingsSub.BackupSync
        MoreDest.ExportAll -> ForgeSettingsSub.ExportEverything
        MoreDest.Storage -> ForgeSettingsSub.Storage
        MoreDest.DeleteAll -> ForgeSettingsSub.DeleteEverything
        MoreDest.YourData -> ForgeSettingsSub.YourData
        MoreDest.Devices -> ForgeSettingsSub.Devices
        MoreDest.IntervalsICU -> ForgeSettingsSub.IntervalsICU
        MoreDest.SelfHostedPush -> ForgeSettingsSub.SelfHostedPush
        MoreDest.TestCentre -> ForgeSettingsSub.TestCentre
        MoreDest.WhatIsRead -> ForgeSettingsSub.Limitations
        else -> null
    }

internal val MoreDest.settingsPage: ForgeSettingsPage?
    get() = when (this) {
        MoreDest.Strap -> ForgeSettingsPage.Strap
        MoreDest.Help -> ForgeSettingsPage.Help
        MoreDest.PowerSaving -> ForgeSettingsPage.BatteryRecording
        else -> null
    }

/** Where the search goes for something that is no page (`AppPages.ID.opens` in the core, a `HelpTarget`). */
internal val MoreDest.opens: String?
    get() = when (this) {
        MoreDest.ArrangeToday -> "todayEdit"
        MoreDest.AddSleep -> "addSleep"
        MoreDest.StartWorkout -> "startWorkout"
        MoreDest.Status -> "status"
        MoreDest.AddDevice -> "devices"
        else -> null
    }

/** The page of the Training tab a destination stands for: the tab holds these pages, so the search moves there. */
internal val MoreDest.trainingPage: String?
    get() = when (this) {
        MoreDest.WeekPlan -> "weekPlan"; MoreDest.Routines -> "routines"; MoreDest.Exercises -> "exercises"
        MoreDest.Muscles -> "muscles"; MoreDest.Fitness -> "fitness"
        else -> null
    }

/** Each category page's rows in iOS order (`MoreCatalog.groups`); Goals is listed in Analysis as well as at the root. */
internal val MORE_GROUPS: Map<MoreCategory, List<MoreDest>> = mapOf(
    MoreCategory.Analysis to listOf(MoreDest.Momentum, MoreDest.Insights, MoreDest.Scoring, MoreDest.Goals,
                                    MoreDest.Journal, MoreDest.Explore, MoreDest.Compare, MoreDest.Fused),
    MoreCategory.HealthBody to listOf(MoreDest.Training, MoreDest.Body, MoreDest.Food, MoreDest.Energy,
                                      MoreDest.AgeLess, MoreDest.RhythmAge, MoreDest.Biomarkers, MoreDest.Stress,
                                      MoreDest.BeatRhythm, MoreDest.Ecg),
    MoreCategory.Tools to listOf(MoreDest.Live, MoreDest.Breathe),
)

/** The "Quick access" rows under the categories (`MoreCatalog.rootEntries`). */
internal val MORE_QUICK_ACCESS = listOf(MoreDest.Settings, MoreDest.Alarms)

/** Lab features appear only while switched on, as iOS lists them. */
internal fun MoreDest.shown(context: android.content.Context): Boolean =
    when (this) {
        MoreDest.AgeLess -> com.noop.core.CoreFeatures.healthspan(context)
        MoreDest.RhythmAge -> com.noop.core.CoreFeatures.rhythmAge(context)
        // "Enable AI Coach" off hides the coach, as on iOS; Settings → AI Coach keeps the switch to bring it back.
        MoreDest.Coach -> com.noop.ui.BottomBarStyleStore.coachEnabled
        // The iPhone's rule (`ForgeHealthAllIn`): an unused cycle page explains itself and offers the switch.
        MoreDest.Cycle -> !com.noop.ui.NoopPrefs.cycleAwarenessHidden(context) && (com.noop.ui.NoopPrefs.cycleTracking(context) ||
            com.noop.ui.cycleOptInApplies(com.noop.ui.ProfileStore.from(context).sex))
        // The beat-to-beat picture reads a strap's R-R intervals and motion, which a watch never stores (as on iOS).
        MoreDest.BeatRhythm -> !com.noop.core.CoreHealthPlatform.isActive(
            (context.applicationContext as? com.noop.NoopApplication)?.activeDeviceId)
        // A watch wearer has no strap: neither its page nor its battery and recording.
        MoreDest.Strap, MoreDest.PowerSaving -> MoreDest.BeatRhythm.shown(context)
        // The core decides about the pages of round B: finished, and switched on where they have a switch.
        else -> english == null || com.noop.core.CorePages.cached(pageSwitches(context))?.search?.containsKey(page) == true
    }

/** The name without the core's table, for a list that is built outside a composition. */
internal fun MoreDest.ownTitle(context: android.content.Context): String = english?.let { com.noop.core.StudioText.t(it) } ?: context.getString(titleRes)

/** The page's name on both phones (`AppPages.title`); the app's own string until the core has answered. */
@Composable
internal fun MoreDest.pageTitle(): String = page?.let { rememberAppPages()?.search?.get(it)?.title } ?: ownTitle(LocalContext.current)

/** The switches the shared table asks for, as this phone has them now. */
internal fun pageSwitches(context: android.content.Context) = com.noop.core.CorePages.Switches(
    cycle = MoreDest.Cycle.shown(context), ageless = MoreDest.AgeLess.shown(context), dailyRhythm = MoreDest.RhythmAge.shown(context),
    beatToBeat = MoreDest.BeatRhythm.shown(context), coach = MoreDest.Coach.shown(context),
    nutritionTab = !ForgeDesign.preview || FreeTab.shows(ForgeTab.Nutrition),
    cycleOffered = com.noop.ui.NoopPrefs.cycleTracking(context) || com.noop.ui.cycleOptInApplies(com.noop.ui.ProfileStore.from(context).sex),
    sober = ForgeExtras.isOn(context, ForgeExtras.SOBER), medication = ForgeExtras.isOn(context, ForgeExtras.MEDICATION),
    forgecore = ForgeExtras.isOn(context, ForgeExtras.FORGECORE))

/** One step of the More stack: a category page or a destination. */
internal sealed interface MoreRoute {
    data class Category(val category: MoreCategory) : MoreRoute
    data class Dest(val dest: MoreDest) : MoreRoute
}

private fun List<MoreRoute>.encode(): String = joinToString(",") {
    when (it) {
        is MoreRoute.Category -> "c:${it.category.name}"
        is MoreRoute.Dest -> "d:${it.dest.name}"
    }
}

private fun decodeMoreRoutes(raw: String): List<MoreRoute> = raw.split(",").filter { it.isNotEmpty() }.mapNotNull {
    val (kind, name) = it.split(":", limit = 2).let { p -> p[0] to p.getOrElse(1) { "" } }
    when (kind) {
        "c" -> MoreCategory.entries.firstOrNull { c -> c.name == name }?.let(MoreRoute::Category)
        "d" -> MoreDest.entries.firstOrNull { d -> d.name == name }?.let(MoreRoute::Dest)
        else -> null
    }
}

/** The More stack (category pages and destinations over the tab), kept across rotation. */
class MoreNavigator internal constructor(private val raw: () -> String, private val set: (String) -> Unit) {
    internal val stack: List<MoreRoute> get() = decodeMoreRoutes(raw())
    internal fun push(route: MoreRoute) = set((stack + route).encode())
    internal fun pop() = set(stack.dropLast(1).encode())
}

@Composable
fun rememberMoreNavigator(): MoreNavigator {
    var raw by rememberSaveable { mutableStateOf("") }
    return MoreNavigator({ raw }, { raw = it })
}

/**
 * Fork (DX23876), Android parity plan 2.1: the More index as iOS draws it (`RootTabView.moreTab`): a search over every
 * destination, Goals on its own card, the three categories under "Browse", each a card of its own opening its page,
 * and Settings and Alarms under "Quick access". Destinations Android has as classic screens open in the Forge frame
 * (`Hosted`), so every page has one look. Drawn inside the More tab's column; [MoreOverlay] shows the pages.
 */
@Composable
fun MoreIndexSections(nav: MoreNavigator, onOpenSettings: () -> Unit,
                      onOpenSettingsPage: (ForgeSettingsPage) -> Unit = { onOpenSettings() }) {
    val context = LocalContext.current
    // The one watch-active question, so the Settings results leave out what the hub leaves out.
    val watchActive = rememberWatchActive()
    var query by rememberSaveable { mutableStateOf("") }
    // Opening a page from the search closes the keyboard first; otherwise it stayed up over the page it opened.
    val focus = LocalFocusManager.current
    val keyboard = LocalSoftwareKeyboardController.current
    fun dismissKeyboard() { keyboard?.hide(); focus.clearFocus() }
    fun open(dest: MoreDest) {
        dismissKeyboard()
        if (dest == MoreDest.Settings) onOpenSettings() else nav.push(MoreRoute.Dest(dest))
    }
    // A tab header's magnifier asked for the search: the cursor goes in the field once (`ForgeDesign.focusSearch`).
    val searchFocus = remember { androidx.compose.ui.focus.FocusRequester() }
    LaunchedEffect(ForgeDesign.focusSearch) {
        if (ForgeDesign.focusSearch) { ForgeDesign.focusSearch = false; runCatching { searchFocus.requestFocus() } }
    }
    SearchField(query, Modifier.focusRequester(searchFocus)) { query = it }
    if (query.isNotBlank()) {
        val q = query.trim()
        // Metrics first, then screens, then settings pages, as iOS's one search lists them; the core matches them in the
        // reader's language.
        val found = rememberSearchResults(q, watchActive)
        val hits = found.screens
        val metrics = found.metrics
        // iOS lists up to six Settings sections, each by its own name with "Settings" under it; here the page it
        // lives on is the caption, since a tap opens that page.
        val pages = found.settings
        if (found.isEmpty) {
            if (!found.settled) return
            Text(com.noop.core.StudioText.t("Nothing found for “%@”. Try a shorter word or another one.", q), style = Forge.type.subhead,
                 color = Forge.sceneInk.secondary, modifier = Modifier.padding(ForgeMetrics.space2))
            // Three places most people look for, and the guide, so a search never ends in nothing.
            DestCard(listOf(MoreDest.Weight, MoreDest.Alarms, MoreDest.Data, MoreDest.Help), ::open)
            return
        }
        if (metrics.isNotEmpty()) {
            SectionHeader(stringResource(R.string.forge_search_metrics))
            ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius, contentPadding = 0.dp) {
                metrics.forEachIndexed { i, (key, title, category) ->
                    HubRow(Icons.Rounded.ShowChart, Forge.colors.charge, title, category) {
                        SearchRecents.remember(context, q)
                        com.noop.ui.ExploreLaunch.pendingKey = key
                        open(MoreDest.Explore)
                    }
                    if (i < metrics.lastIndex) HubDivider()
                }
            }
        }
        val screens: @Composable () -> Unit = {
            if (hits.isNotEmpty()) {
                if (metrics.isNotEmpty() || found.settingsFirst) SectionHeader(stringResource(R.string.forge_search_screens))
                DestCard(hits) { SearchRecents.remember(context, q); open(it) }
            }
        }
        if (!found.settingsFirst) screens()
        if (pages.isNotEmpty()) {
            SectionHeader(stringResource(R.string.nav_settings))
            ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius, contentPadding = 0.dp) {
                pages.forEachIndexed { i, e ->
                    HubRow(e.page.icon, e.page.tint(), e.title(LocalContext.current), stringResource(e.page.titleRes)) {
                        dismissKeyboard()
                        SearchRecents.remember(context, q)
                        onOpenSettingsPage(e.page)
                    }
                    if (i < pages.lastIndex) HubDivider()
                }
            }
        }
        if (found.settingsFirst) screens()
        if (found.help.isNotEmpty()) {
            SectionHeader(com.noop.core.StudioText.t("Help"))
            ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius, contentPadding = 0.dp) {
                found.help.forEachIndexed { i, topic ->
                    HelpRow(topic, helpHue(topic.symbol).symbol(), found.showMe) {
                        dismissKeyboard()
                        SearchRecents.remember(context, q)
                        ForgeHelpRequest.target = topic.target
                    }
                    if (i < found.help.lastIndex) HubDivider(MenuRowLabelInset)
                }
            }
        }
        return
    }
    // The last searches as chips, as iOS keeps them on the search page; one tap searches again.
    var recents by remember { mutableStateOf(SearchRecents.load(context)) }
    if (recents.isNotEmpty()) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            SectionHeader(stringResource(R.string.forge_search_recent), Modifier.weight(1f))
            androidx.compose.material3.TextButton(onClick = { SearchRecents.clear(context); recents = emptyList() }) {
                Text(stringResource(R.string.forge_search_clear), style = Forge.type.subhead, color = Forge.colors.accent)
            }
        }
        @OptIn(androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
        androidx.compose.foundation.layout.FlowRow(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2),
                                                   verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            recents.forEach { r ->
                Text(r, style = Forge.type.subhead, color = Forge.colors.text,
                     modifier = Modifier.clip(androidx.compose.foundation.shape.CircleShape).background(Forge.colors.surfaceTop)
                         .clickable(role = Role.Button) { query = r }.padding(horizontal = 14.dp, vertical = ForgeMetrics.space2))
            }
        }
    }
    DestCard(listOf(MoreDest.Goals), ::open)
    SectionHeader(stringResource(R.string.forge_more_browse))
    MoreCategory.entries.forEach { c ->
        LargeRow(c.icon, categoryTint(c), stringResource(c.titleRes), stringResource(c.subtitleRes)) {
            nav.push(MoreRoute.Category(c))
        }
    }
    SectionHeader(stringResource(R.string.forge_more_quick_access))
    DestCard(MORE_QUICK_ACCESS, ::open)
}

/**
 * A row that is a card of its own, as iOS draws the categories, the profile and the device on More
 * (`MoreCategoryRow`): a 42 pt icon tile or [leading], the headline over a two-line footnote, the chevron.
 */
@Composable
internal fun LargeRow(icon: ImageVector?, tint: Color, title: String, subtitle: String,
                      leading: (@Composable () -> Unit)? = null, detail: (@Composable () -> Unit)? = null,
                      onClick: () -> Unit) {
    val colors = Forge.colors
    ForgeCard(Modifier.fillMaxWidth().clip(RoundedCornerShape(ForgeMetrics.groupedRadius))
                  .clickable(role = Role.Button, onClick = onClick),
              radius = ForgeMetrics.groupedRadius, contentPadding = ForgeMetrics.space4) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            if (leading != null) leading() else if (icon != null) {
                ForgeMenuIcon(icon, tint, 42.dp)
            }
            Spacer(Modifier.width(14.dp))
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text(title, style = Forge.type.headline, color = colors.text)
                if (detail != null) detail()
                else Text(subtitle, style = Forge.type.subhead, color = colors.textSecondary, maxLines = 2,
                          overflow = TextOverflow.Ellipsis)
            }
            Spacer(Modifier.width(ForgeMetrics.space2))
            Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = colors.textTertiary, modifier = Modifier.size(18.dp))
        }
    }
}

/** The More pages over the tab: a category's list or a destination, with Back walking the stack. */
@Composable
fun MoreOverlay(nav: MoreNavigator, viewModel: AppViewModel, onOpenSettings: () -> Unit) {
    val stack = nav.stack
    if (stack.isEmpty()) return
    fun open(dest: MoreDest) = if (dest == MoreDest.Settings) onOpenSettings() else nav.push(MoreRoute.Dest(dest))
    ForgeOverlayPage(onDismiss = nav::pop) {
        BackHandler { nav.pop() }
        ForgeSceneBackdrop(ForgeBackdrop.Sky) {
            // Each page keeps its place while one it opened lies over it, so Back returns to where the reader was.
            val pages = androidx.compose.runtime.saveable.rememberSaveableStateHolder()
            var before by remember { mutableStateOf(stack) }
            LaunchedEffect(stack) {
                before.indices.filter { stack.take(it + 1) != before.take(it + 1) }
                    .forEach { pages.removeState(before.take(it + 1).encode()) }
                before = stack
            }
            AnimatedContent(
                targetState = stack,
                transitionSpec = {
                    val forward = targetState.size > initialState.size
                    (slideInHorizontally { w -> if (forward) w else -w / 3 } + fadeIn()) togetherWith
                        (slideOutHorizontally { w -> if (forward) -w / 3 else w } + fadeOut())
                },
            ) { shown -> pages.SaveableStateProvider(shown.encode()) {
                when (val top = shown.lastOrNull()) {
                    is MoreRoute.Category -> CategoryPage(top.category, onBack = nav::pop, onOpen = ::open)
                    is MoreRoute.Dest -> MoreDestination(top.dest, viewModel, onBack = nav::pop, onOpen = ::open)
                    null -> Unit
                }
            } }
        }
    }
}

@Composable
private fun CategoryPage(category: MoreCategory, onBack: () -> Unit, onOpen: (MoreDest) -> Unit) {
    SettingsColumn {
        PageTitle(stringResource(category.titleRes), onBack)
        val context = LocalContext.current
        // The Forge Health tab's Nutrition card on iOS (`FoodHealthCard`); on Android, Health & body is that place.
        if (category == MoreCategory.HealthBody) {
            FoodTodayCard(onOpen = { onOpen(MoreDest.Food) }, onAdd = { FoodArrival.requestAdd(); onOpen(MoreDest.Food) })
        }
        DestCard(MORE_GROUPS.getValue(category).filter { it.shown(context) }, onOpen)
    }
}

/** A grouped card of destination rows: icon tile and title, as the iOS More list draws them. */
@Composable
internal fun DestCard(dests: List<MoreDest>, onOpen: (MoreDest) -> Unit) {
    ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius, contentPadding = 0.dp) {
        dests.forEachIndexed { i, d ->
            MoreHubRow(d.icon, destTint(d), d.pageTitle()) { onOpen(d) }
            if (i < dests.lastIndex) HubDivider(MenuRowLabelInset)
        }
    }
}

@Composable
private fun SearchField(query: String, modifier: Modifier = Modifier, onChange: (String) -> Unit) {
    val colors = Forge.colors
    OutlinedTextField(
        value = query, onValueChange = onChange, singleLine = true,
        placeholder = { Text(com.noop.core.StudioText.t("Values, pages, settings")) },
        leadingIcon = { Icon(Icons.Rounded.Search, contentDescription = null) },
        shape = RoundedCornerShape(ForgeMetrics.groupedRadius),
        colors = OutlinedTextFieldDefaults.colors(
            focusedContainerColor = colors.surface, unfocusedContainerColor = colors.surface,
            focusedBorderColor = Color.Transparent, unfocusedBorderColor = Color.Transparent,
            focusedTextColor = colors.text, unfocusedTextColor = colors.text,
        ),
        modifier = modifier.fillMaxWidth(),
    )
}

/** A category's menu colour on More's first page (ForgeMenuHues). */
@Composable
private fun categoryTint(c: MoreCategory): Color = when (c) {
    MoreCategory.Analysis -> MenuTopic.coach.color()
    MoreCategory.HealthBody -> MenuTopic.heart.color()
    MoreCategory.Tools -> MenuHue.cyan.color()   // device blue is the device row's at the top of More
}

/**
 * A destination's menu colour (ForgeMenuHues): its topic, with an explicit hue where its category page already
 * carries that colour, so no page of More shows one hue twice.
 */
internal val MoreDest.menuHue: MenuHue
    get() = when (this) {
        // Analysis
        MoreDest.Momentum -> MenuHue.green           // goals yellow is the Goals row's on the same page
        MoreDest.Insights -> MenuTopic.coach.hue
        MoreDest.Scoring -> MenuHue.orange           // coach purple is Insights'
        MoreDest.Goals -> MenuTopic.goals.hue
        MoreDest.Journal -> MenuTopic.journal.hue
        MoreDest.Explore -> MenuTopic.neutral.hue
        MoreDest.Compare -> MenuHue.blue             // neutral gray is Explore's
        MoreDest.Fused -> MenuTopic.water.hue
        // Health and body
        MoreDest.Training, MoreDest.Workouts, MoreDest.Strength, MoreDest.TrainingLoad, MoreDest.WeekPlan,
        MoreDest.Routines, MoreDest.Exercises, MoreDest.Fitness, MoreDest.TrainingStudio, MoreDest.Race -> MenuTopic.training.hue
        MoreDest.Body, MoreDest.Weight, MoreDest.Muscles, MoreDest.Cycle -> MenuTopic.body.hue
        MoreDest.Food, MoreDest.EnergyDay -> MenuTopic.food.hue
        MoreDest.Energy -> MenuHue.yellow            // food green is Food's
        MoreDest.AgeLess -> MenuTopic.coach.hue
        MoreDest.RhythmAge -> MenuTopic.sleep.hue
        MoreDest.Biomarkers -> MenuHue.blue          // a lab value; heart red is the ECG's
        MoreDest.Stress, MoreDest.Mood -> MenuTopic.mind.hue
        MoreDest.BeatRhythm -> MenuHue.cyan          // heart red is the ECG's
        MoreDest.Ecg, MoreDest.Health, MoreDest.Vitals, MoreDest.Cardio, MoreDest.Charge,
        MoreDest.HeartDay -> MenuTopic.heart.hue
        MoreDest.Hydration -> MenuTopic.water.hue
        // Tools and the rest
        MoreDest.Live -> MenuTopic.heart.hue
        MoreDest.Breathe -> MenuTopic.mind.hue
        MoreDest.Settings -> MenuTopic.neutral.hue   // device blue is the device row's at the top of More
        MoreDest.Alarms, MoreDest.JetLag -> MenuTopic.sleep.hue
        MoreDest.WeeklyReport -> MenuTopic.journal.hue
        MoreDest.Devices -> MenuTopic.device.hue
        MoreDest.Coach -> MenuTopic.coach.hue
        MoreDest.Inbox, MoreDest.Trends, MoreDest.History, MoreDest.SourceChoice, MoreDest.Storage, MoreDest.Help,
        MoreDest.TestCentre, MoreDest.WhatIsRead, MoreDest.ArrangeToday, MoreDest.Status -> MenuTopic.neutral.hue
        MoreDest.Data, MoreDest.Backup -> MenuTopic.water.hue
        MoreDest.Achievements, MoreDest.StartWorkout -> MenuTopic.training.hue
        MoreDest.Strap, MoreDest.PowerSaving, MoreDest.DataSources, MoreDest.ExportAll, MoreDest.AddDevice,
        MoreDest.IntervalsICU, MoreDest.SelfHostedPush -> MenuTopic.device.hue
        MoreDest.Learned -> MenuTopic.coach.hue
        MoreDest.AppleHealth, MoreDest.DeleteAll -> MenuTopic.heart.hue
        MoreDest.YourData -> MenuTopic.journal.hue
        MoreDest.AddSleep -> MenuTopic.sleep.hue
        // Round B
        MoreDest.Extras -> MenuTopic.mind.hue
        MoreDest.DaySession, MoreDest.RunWalk, MoreDest.PlanPause, MoreDest.Speed,
        MoreDest.Heat, MoreDest.StrengthTest, MoreDest.NewRoutes, MoreDest.YearInSport -> MenuTopic.training.hue
        MoreDest.Ways, MoreDest.Sober -> MenuHue.teal
        MoreDest.PrivatePlaces -> MenuHue.pink
        MoreDest.MealPlan, MoreDest.ShoppingList -> MenuTopic.food.hue
        MoreDest.LabReport -> MenuHue.blue
        MoreDest.Medication -> MenuHue.cyan
        MoreDest.AgeSliders -> MenuTopic.coach.hue
        MoreDest.StrapHelp, MoreDest.Forgecore -> MenuTopic.device.hue
        MoreDest.BodyScan -> MenuTopic.body.hue
    }

@Composable
private fun destTint(d: MoreDest): Color = d.menuHue.color()

/** Opens one destination: Android's own screen for it, in the Forge frame. */
@Composable
internal fun MoreDestination(dest: MoreDest, viewModel: AppViewModel, onBack: () -> Unit, onOpen: (MoreDest) -> Unit) {
    if (dest.english != null) {
        ForgeNewPage(dest, viewModel, onBack, onOpen)
        return
    }
    val title = dest.pageTitle()
    // Goals is a Forge page of its own (the shared core's goals), not a classic screen in the frame.
    if (dest == MoreDest.Goals) {
        ForgeGoalsPage(onBack)
        return
    }
    if (dest == MoreDest.Body) {
        ForgeBodyPage(onBack, onOpenWeight = { onOpen(MoreDest.Weight) })
        return
    }
    if (dest == MoreDest.Weight) {
        ForgeWeightPage(onBack)
        return
    }
    if (dest == MoreDest.Journal) {
        JournalDestination(viewModel, onBack, onOpenInsights = { onOpen(MoreDest.Insights) })
        return
    }
    // The Health Monitor is gone (navigation round 2026-12-17): its vitals are the Health tab's, its live heart rate
    // Live readings, its sync the strap page and its fitness age AgeLess. A route that still names it lands on the tab.
    // The inbox is Today's (its bell): the search hands over there, as iOS's search opens `.forge(.inbox)`.
    if (dest == MoreDest.Inbox) {
        val select = LocalForgeTabSelect.current
        androidx.compose.runtime.LaunchedEffect(Unit) { onBack(); select(ForgeTab.Today); ForgeHelpRequest.target = "updates" }
        return
    }
    when (dest) {
        MoreDest.History -> { ForgeHistoryPage(title, onBack, onOpen); return }
        MoreDest.Data -> { ForgeDataPage(title, onBack, onOpen); return }
        MoreDest.Achievements -> { ForgeGoalsPage(onBack = onBack, initialPage = "badges"); return }
        else -> Unit
    }
    if (dest.settingsSub != null || dest.settingsPage != null) {
        ForgeSettings(viewModel, onClose = onBack, initialPage = dest.settingsPage, initialSub = dest.settingsSub)
        return
    }
    dest.opens?.let { target ->
        androidx.compose.runtime.LaunchedEffect(Unit) { onBack(); ForgeHelpRequest.target = target }
        return
    }
    // Recovery's page is Today's hero's, which opens it for a widget's tap too.
    if (dest == MoreDest.Charge) {
        val select = LocalForgeTabSelect.current
        androidx.compose.runtime.LaunchedEffect(Unit) {
            onBack(); select(ForgeTab.Today); com.noop.widget.ScoreNavigation.open.value = "charge"
        }
        return
    }
    dest.trainingPage?.let { page ->
        val select = LocalForgeTabSelect.current
        androidx.compose.runtime.LaunchedEffect(Unit) { onBack(); ForgeDesign.openTraining = page; select(ForgeTab.Training) }
        return
    }
    when (dest) {
        MoreDest.Trends -> {
            BoxWithConstraints(Modifier.fillMaxSize()) {
                ForgeTrendsScreen(WindowInsets.systemBars.asPaddingValues(), ForgeWidth.of(maxWidth), viewModel, onBack = onBack)
            }
            return
        }
        MoreDest.WeeklyReport -> {
            val select = LocalForgeTabSelect.current
            ForgeWeeklyReportPage(viewModel, onBack, onAsk = if (com.noop.ui.BottomBarStyleStore.coachEnabled) { prompt ->
                com.noop.ui.CoachHandoff.pendingPrompt = prompt; onBack(); select(ForgeTab.Coach)
            } else null)
            return
        }
        MoreDest.JetLag -> { ForgeJetLagPage(onBack = onBack); return }
        MoreDest.TrainingStudio, MoreDest.Race -> {
            val select = LocalForgeTabSelect.current
            val scope = androidx.compose.runtime.rememberCoroutineScope()
            val context = LocalContext.current
            com.noop.ui.forge.studio.StudioHomePage(dest == MoreDest.Race, title, onBack, onStartRoutine = { id ->
                scope.launch {
                    withContext(Dispatchers.IO) { com.noop.core.CoreRead.open(context); com.noop.core.CoreTraining.startDraft(listOf(id), TrainingStepPrefs.roundArgs(context)) }
                    onBack(); select(ForgeTab.Training)
                }
            }, onAsk = if (com.noop.ui.BottomBarStyleStore.coachEnabled) { prompt ->
                com.noop.ui.CoachHandoff.pendingPrompt = prompt; onBack(); select(ForgeTab.Coach)
            } else null, heartRate = { viewModel.bpm.value })
            return
        }
        MoreDest.Cycle -> { ForgePrivateGate(PrivateArea.cycle, onBack) { ForgeCyclePage(viewModel, onBack = onBack, startLogging = false) }; return }
        MoreDest.HeartDay -> { com.noop.ui.FullDayChartScreen(vm = viewModel, onBack = onBack); return }
        MoreDest.EnergyDay -> { ForgeEnergyDetailPage(onBack); return }
        else -> Unit
    }
    if (dest == MoreDest.Health) {
        val select = LocalForgeTabSelect.current
        androidx.compose.runtime.LaunchedEffect(Unit) { onBack(); select(ForgeTab.Health) }
        return
    }
    when (dest) {
        // iOS pushes the Training hub onto More's stack; Android shows its Training tab there with a way back.
        MoreDest.Training -> {
            Column(Modifier.fillMaxSize().statusBarsPadding()) {
                Box(Modifier.padding(horizontal = ForgeMetrics.screenPadding)) { PageTitle(null, onBack) }
                Box(Modifier.weight(1f)) { ForgeTrainingScreen(PaddingValues(0.dp), viewModel) }
            }
            return
        }
        MoreDest.Strength -> {
            val select = LocalForgeTabSelect.current
            val scope = androidx.compose.runtime.rememberCoroutineScope()
            val context = LocalContext.current
            // From More a start opens the session on the Training tab, as the Today card's Start does.
            ForgeStrengthHub(onBack, onStart = { id ->
                scope.launch {
                    withContext(Dispatchers.IO) { com.noop.core.CoreRead.open(context); com.noop.core.CoreTraining.startDraft(listOf(id), TrainingStepPrefs.roundArgs(context)) }
                    onBack(); select(ForgeTab.Training)
                }
            }, onOpenPlan = { onBack(); select(ForgeTab.Training) })
            return
        }
        MoreDest.Cardio -> { ForgeCardioPage(onBack); return }
        MoreDest.TrainingLoad -> { ForgeTrainingLoadPage(onBack); return }
        else -> Unit
    }
    if (dest == MoreDest.Ecg) {
        ForgeEcgPage(viewModel, onBack)
        return
    }
    if (dest == MoreDest.Coach) {
        ForgeCoachDestination(title, onBack, onOpen)
        return
    }
    if (dest == MoreDest.Food) {
        ForgeFoodPage(onBack, onOpenBody = { onOpen(MoreDest.Body) }, viewModel = viewModel)
        return
    }
    if (dest == MoreDest.Energy) {
        var detail by remember { mutableStateOf(false) }
        androidx.activity.compose.BackHandler(enabled = detail) { detail = false }
        if (detail) ForgeEnergyDetailPage(onBack = { detail = false }, fromPlan = true) else ForgeEnergyPlanPage(onBack, onDetail = { detail = true })
        return
    }
    if (dest == MoreDest.RhythmAge) {
        ForgeRhythmAgePage(onBack)
        return
    }
    if (dest == MoreDest.Vitals) {
        ForgeVitalsPage(viewModel, onBack)
        return
    }
    if (dest == MoreDest.AgeLess) {
        ForgeAgeLessPage(viewModel, onBack, onOpenRhythm = { onOpen(MoreDest.RhythmAge) })
        return
    }
    if (dest == MoreDest.Momentum) {
        var plan by remember { mutableStateOf(false) }
        var breakdown by remember { mutableStateOf(false) }
        androidx.activity.compose.BackHandler(enabled = plan) { plan = false }
        if (plan) ForgeCoachPlanPage(onBack = { plan = false })
        else ForgeMomentumPage(onBack, onDestination = { d ->
            when (d) {
                "goalJourney" -> onOpen(MoreDest.Goals)
                "liveSession" -> onOpen(MoreDest.Live)
                "plan" -> plan = true
                "chargeBreakdown" -> breakdown = true
            }
        })
        if (breakdown) ChargeBreakdownHost(viewModel, onDismiss = { breakdown = false })
        return
    }
    if (dest == MoreDest.Biomarkers) {
        ForgePrivateGate(PrivateArea.healthRecords, onBack) { Hosted(title, onBack) { LabBookScreen(viewModel) } }
        return
    }
    if (dest == MoreDest.Workouts && ForgeDesign.preview) {
        ForgeWorkoutsPage(viewModel, onBack)
        return
    }
    Hosted(title, onBack) {
        when (dest) {
            MoreDest.Insights -> InsightsHubScreen(viewModel)
            MoreDest.Scoring -> IntelligenceScreen(viewModel)
            MoreDest.Journal -> InsightsScreen(viewModel, onOpenInsightsHub = { onOpen(MoreDest.Insights) })
            MoreDest.Explore -> TrendsExploreScreen(viewModel)
            MoreDest.Mood -> {
                // The metric's own page inside All metrics, as Health's mood tile opens it.
                remember {
                    com.noop.ui.ExploreLaunch.pendingKey = "mood"
                    // With its name the page reads the measure as its tile does.
                    com.noop.ui.ExploreLaunch.pendingTitle = title
                }
                TrendsExploreScreen(viewModel)
            }
            MoreDest.Compare -> CompareScreen(viewModel)
            MoreDest.Fused -> FusedRecordRoute(viewModel)
            MoreDest.Stress -> {
                // The new design, with "Ask coach" handing the coach this page's read and opening the chat.
                val select = LocalForgeTabSelect.current
                StressScreen(viewModel, onBreathe = { onOpen(MoreDest.Breathe) }, forge = true,
                             onAskCoach = { title, summary ->
                                 com.noop.ui.CoachHandoff.pendingCard = title to summary; onBack(); select(ForgeTab.Coach)
                             })
            }
            MoreDest.BeatRhythm -> RhythmRoute(viewModel)
            MoreDest.Live -> LiveScreen(viewModel)
            MoreDest.Hydration -> com.noop.ui.HydrationScreen(viewModel)
            MoreDest.Breathe -> BreatheScreen(viewModel)
            MoreDest.Workouts -> WorkoutsScreen(viewModel)
            MoreDest.Alarms -> SmartAlarmScreen(viewModel)
            MoreDest.Health, MoreDest.Vitals, MoreDest.Settings, MoreDest.Goals, MoreDest.Momentum, MoreDest.AgeLess, MoreDest.RhythmAge, MoreDest.Energy, MoreDest.Food, MoreDest.Body, MoreDest.Weight, MoreDest.Coach, MoreDest.Ecg, MoreDest.Training,
            MoreDest.Strength, MoreDest.Cardio, MoreDest.TrainingLoad, MoreDest.Inbox,
            MoreDest.Charge, MoreDest.WeekPlan, MoreDest.Routines, MoreDest.Exercises, MoreDest.Muscles, MoreDest.Fitness, MoreDest.EnergyDay,
            MoreDest.HeartDay, MoreDest.Cycle, MoreDest.Trends, MoreDest.WeeklyReport, MoreDest.JetLag, MoreDest.TrainingStudio, MoreDest.Race, MoreDest.Devices,
            MoreDest.History, MoreDest.Data, MoreDest.Achievements, MoreDest.Strap, MoreDest.Learned, MoreDest.Help, MoreDest.DataSources,
            MoreDest.AppleHealth, MoreDest.SourceChoice, MoreDest.Backup, MoreDest.ExportAll, MoreDest.Storage, MoreDest.DeleteAll,
            MoreDest.YourData, MoreDest.PowerSaving, MoreDest.IntervalsICU, MoreDest.SelfHostedPush, MoreDest.TestCentre, MoreDest.WhatIsRead,
            MoreDest.ArrangeToday, MoreDest.AddSleep, MoreDest.StartWorkout, MoreDest.Status, MoreDest.AddDevice, MoreDest.Biomarkers,
            // Opened above ([ForgeNewPage]).
            MoreDest.Extras, MoreDest.DaySession, MoreDest.RunWalk, MoreDest.PlanPause, MoreDest.Speed, MoreDest.Heat, MoreDest.StrengthTest,
            MoreDest.Ways, MoreDest.PrivatePlaces, MoreDest.NewRoutes, MoreDest.YearInSport, MoreDest.MealPlan, MoreDest.ShoppingList, MoreDest.LabReport,
            MoreDest.Sober, MoreDest.Medication, MoreDest.AgeSliders, MoreDest.StrapHelp, MoreDest.Forgecore, MoreDest.BodyScan -> Unit
        }
    }
}

/** The coach chat with its history and plan book a tap away, as the chat header offers them on iOS. */
@Composable
internal fun ForgeCoachDestination(title: String, onBack: () -> Unit, onOpen: (MoreDest) -> Unit) {
    val vm = viewModel<CoachViewModel>()
    var sub by remember { mutableStateOf<String?>(null) }
    var draftId by remember { mutableStateOf<String?>(null) }
    androidx.activity.compose.BackHandler(enabled = sub != null) { sub = null }
    when (sub) {
        "history" -> ForgeCoachHistoryPage(onBack = { sub = null }, onPicked = { vm.showCoreConversation(); sub = null })
        "plan" -> ForgeCoachPlanPage(onBack = { sub = null })
        "goals" -> ForgeGoalsPage(onBack = { sub = null })
        "onboarding" -> GoalOnboardingPage(onClose = { sub = null })
        "reviewRoutine" -> RoutineReviewPage(onClose = { sub = null })
        "reviewWorkout" -> WorkoutReviewPage(onClose = { sub = null })
        "reviewGoal" -> draftId?.let { GoalDraftReviewPage(it, onClose = { sub = null }) }
        "settings" -> CoachSettingsPages(stringResource(R.string.coach_settings), { sub = null }, headPage = null)
        // As the iOS chat: only a way back up here; the plan book sits in the chat's own header row and the
        // history in its overflow menu.
        else -> Hosted("", onBack) {
            CoachScreen(vm, onGoalOnboarding = { sub = "onboarding" },
                        onReviewDraft = { kind, id -> if (kind == "goal") { draftId = id; sub = "reviewGoal" } else sub = "review" + kind.replaceFirstChar { it.uppercase() } }, onOpenSettings = { sub = "settings" }, onOpenPlan = { sub = "plan" },
                        onOpenHistory = { sub = "history" }, onOpenBreathe = { onOpen(MoreDest.Breathe) },
                        onOpenLive = { onOpen(MoreDest.Live) }, onOpenGoals = { sub = "goals" })
        }
    }
}

/** The last eight searches, newest first, kept on this phone as iOS keeps `forge.search.recent`. */
internal object SearchRecents {
    private const val KEY = "forge.search.recent"
    private fun prefs(context: android.content.Context) =
        context.getSharedPreferences(com.noop.ui.NoopPrefs.NAME, android.content.Context.MODE_PRIVATE)
    fun load(context: android.content.Context): List<String> =
        prefs(context).getString(KEY, "").orEmpty().split("|").filter { it.isNotBlank() }
    fun remember(context: android.content.Context, term: String) {
        val t = term.trim().takeIf { it.isNotEmpty() } ?: return
        val list = (listOf(t) + load(context).filterNot { it.equals(t, ignoreCase = true) }).take(8)
        prefs(context).edit().putString(KEY, list.joinToString("|")).apply()
    }
    fun clear(context: android.content.Context) { prefs(context).edit().remove(KEY).apply() }
}

@Composable
internal fun JournalNotificationDestination(viewModel: AppViewModel, close: () -> Unit) {
    ForgeSceneBackdrop(ForgeBackdrop.Sky) {
        ForgeOverlayHost {
            val more = rememberMoreNavigator()
            MoreOverlay(more, viewModel, onOpenSettings = close)
            JournalDestination(viewModel, close, showNotifications = true,
                               onOpenInsights = { more.push(MoreRoute.Dest(MoreDest.Insights)) })
        }
    }
}

@Composable
private fun JournalDestination(
    viewModel: AppViewModel,
    onBack: () -> Unit,
    showNotifications: Boolean = false,
    onOpenInsights: () -> Unit,
) {
    val title = stringResource(MoreDest.Journal.titleRes)
    // One journal page (navigation round 2026-12-17, as iOS): the day card and the reminder here, What works one tap
    // away, and the old journal page's experiments, effects, activity costs and caffeine behind its own row, without
    // a second day card.
    var experiments by remember { mutableStateOf(false) }
    BackHandler(enabled = experiments) { experiments = false }
    if (experiments) {
        Hosted(null, onBack = { experiments = false }) {
            com.noop.ui.InsightsScreen(viewModel, onOpenInsightsHub = onOpenInsights, journalHidden = true)
        }
    } else {
        Hosted(title, onBack) {
            ForgeJournalPage(viewModel, title, onBack, onWhatWorks = onOpenInsights,
                             onExperiments = { experiments = true }, showNotifications = showNotifications)
        }
    }
}
