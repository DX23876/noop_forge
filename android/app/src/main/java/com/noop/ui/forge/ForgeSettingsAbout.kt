package com.noop.ui.forge

import kotlinx.coroutines.withContext
import kotlinx.coroutines.Dispatchers
import com.noop.ingest.WhoopCsvExporter
import androidx.activity.result.contract.ActivityResultContracts
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.compose.material.icons.rounded.Dashboard
import androidx.compose.runtime.CompositionLocalProvider
import com.noop.ui.LightTokens
import com.noop.ui.DarkTokens
import com.noop.ui.PaletteTokens
import com.noop.ui.HostedPalette
import com.noop.ui.LocalHostedChrome
import com.noop.ui.HostedChrome
import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.net.Uri
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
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
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.DeviceHub
import androidx.compose.material.icons.rounded.Speed
import androidx.compose.material.icons.rounded.BarChart
import androidx.compose.material.icons.rounded.MedicalServices
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.FitnessCenter
import androidx.compose.material.icons.rounded.TrackChanges
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.automirrored.rounded.Help
import androidx.compose.material.icons.rounded.AccountCircle
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.Battery5Bar
import androidx.compose.material.icons.rounded.Functions
import androidx.compose.material.icons.rounded.NotificationsActive
import androidx.compose.material.icons.rounded.School
import androidx.compose.material.icons.rounded.Science
import androidx.compose.material.icons.rounded.Upload
import androidx.compose.material.icons.rounded.SettingsInputAntenna
import androidx.compose.material.icons.rounded.Storage
import androidx.compose.material.icons.rounded.TouchApp
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Code
import androidx.compose.material.icons.rounded.Description
import androidx.compose.material.icons.rounded.HelpOutline
import androidx.compose.material.icons.rounded.ListAlt
import androidx.compose.material.icons.rounded.LocalCafe
import androidx.compose.material.icons.rounded.Sync
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Contrast
import androidx.compose.material.icons.rounded.Info
import androidx.compose.material.icons.rounded.Language
import androidx.compose.material.icons.rounded.Map
import androidx.compose.material.icons.rounded.Remove
import androidx.compose.material.icons.rounded.Tune
import androidx.compose.material.icons.rounded.Verified
import androidx.compose.material.icons.rounded.Warning
import androidx.compose.material.icons.rounded.UnfoldMore
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.foundation.selection.selectable
import androidx.compose.material.icons.rounded.Check
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.noop.BuildConfig
import com.noop.BuildIdentity
import com.noop.R
import android.widget.Toast
import androidx.lifecycle.viewmodel.compose.viewModel
import com.noop.analytics.ClockFormatPreference
import com.noop.analytics.DayCycleMode
import com.noop.analytics.SkinTempDisplay
import com.noop.ble.PuffinExperiment
import com.noop.core.CoreShadow
import com.noop.push.SelfHostedPushScreen
import com.noop.ui.AppViewModel
import com.noop.ui.CardAppearance
import com.noop.ui.CoachSettingsScreen
import com.noop.ui.CoachViewModel
import com.noop.ui.DataSourcesScreen
import com.noop.ui.HealthConnectWeightSync
import com.noop.ui.HowNoopWorksScreen
import com.noop.ui.HrvWindow
import com.noop.ui.NotificationsSettingsScreen
import com.noop.ui.Palette
import com.noop.ui.ScoringGuideScreen
import com.noop.ui.StepsCalibrationScreen
import com.noop.ui.TemperatureUnit
import com.noop.ui.TestCentreScreen
import com.noop.ui.WhatsNewSheet
import com.noop.ui.waistCmStep
import com.noop.ui.waistInchesStep
import com.noop.ui.AppLanguage
import com.noop.ui.AppLanguagePrefs
import com.noop.ui.AppearanceMode
import com.noop.core.StudioText
import androidx.compose.material.icons.rounded.Bed
import androidx.compose.material.icons.rounded.Bedtime
import com.noop.ui.AppearancePrefs
import com.noop.ui.ClockPrefs
import com.noop.ui.EffortScale
import com.noop.ui.NoopPrefs
import com.noop.ui.ProfileStore
import com.noop.ui.UnitFormatter
import com.noop.ui.UnitPrefs
import com.noop.ui.UnitSystem
import com.noop.update.UpdateCheck
import com.noop.update.UpdateWatch
import kotlin.math.roundToInt
import kotlinx.coroutines.launch

/** The name of the energy readout. A name, never translated. */
private const val FORGECORE_NAME = "Core Battery"

// Settings › Help, Lab and About.

private const val SOURCE_URL = "https://github.com/DX23876/noop_forge"

/** The fork's optional donation page, opened in the browser (iOS `ProjectLinks.support`); the app never contacts it. */
private const val SUPPORT_URL = "https://ko-fi.com/dx23876"

@Composable
internal fun HelpSection(viewModel: AppViewModel, onOpen: (ForgeSettingsSub) -> Unit) {
    val context = LocalContext.current
    SettingsCard(title = stringResource(R.string.forge_settings_guides), blurb = null) {
        TileLinkRow(Icons.Rounded.Map, MenuTopic.journal.color(), stringResource(R.string.forge_help_title), null) {
            onOpen(ForgeSettingsSub.HowItWorks)
        }
        RowDivider()
        // A guide too, but the Quick guide holds brown on this page; indigo is free (as iOS).
        TileLinkRow(Icons.Rounded.HelpOutline, MenuHue.indigo.color(),
                stringResource(R.string.l10n_settings_screen_how_noop_works_3396b27a), null) {
            onOpen(ForgeSettingsSub.HowNoopWorks)
        }
        RowDivider()
        TileLinkRow(Icons.Rounded.BarChart, MenuTopic.coach.color(),
                stringResource(R.string.l10n_settings_screen_how_your_scores_work_21a0e2be),
                null) {
            onOpen(ForgeSettingsSub.ScoringGuide)
        }
        RowDivider()
        TileLinkRow(Icons.Rounded.ListAlt, MenuTopic.device.color(),
                MoreDest.WhatIsRead.pageTitle(),
                StudioText.t("WHOOP 4.0 compared with 5.0 and MG.")) {
            onOpen(ForgeSettingsSub.Limitations)
        }
    }
    // iOS `testCentreCard`: one row into the Test Centre. Sharing the strap log stays here too (Android-only, A-08).
    SettingsCard(title = stringResource(R.string.nav_test_centre), blurb = null) {
        LinkRow(stringResource(R.string.fsp6_help_open_tc), null) { onOpen(ForgeSettingsSub.TestCentre) }
        RowDivider()
        LinkRow(stringResource(R.string.forge_strap_log_share), stringResource(R.string.forge_strap_log_detail),
                busy = viewModel.strapLog.isBuilding) {
            viewModel.shareStrapLog(context)
        }
        com.noop.ui.LogBuildStatus(viewModel.strapLog)
    }
    // iOS `rawSensorDiagnosticsCard` (HLP-06): the last 24 hours of decoded sensor streams as one CSV, read-only.
    val scope = rememberCoroutineScope()
    var exporting by remember { mutableStateOf(false) }
    SettingsCard(title = StudioText.t("Sensor data"), blurb = null) {
        LinkRow(stringResource(R.string.l10n_settings_screen_export_raw_sensor_data_csv_a171b81e),
                StudioText.t("What the sensors measured in the last 24 hours, as one table."), busy = exporting) {
            exporting = true
            scope.launch {
                runCatching { com.noop.ingest.RawSensorExport.export(context, viewModel.repo, viewModel.activeStrapId) }
                exporting = false
            }
        }
    }
    // iOS "This iPhone": what a bug report should say about the phone, to read and to copy.
    SettingsCard(title = StudioText.t("This phone"), blurb = null) {
        TileLinkRow(Icons.Rounded.MedicalServices, MenuTopic.heart.color(), stringResource(R.string.forge_help_bug_details),
                StudioText.t("Your phone, its Android version and what may stop Forge in the background.")) {
            onOpen(ForgeSettingsSub.PhoneDetails)
        }
    }
}

/** What the strap log's head says about this phone, as lines to read and one button to copy them. */
@Composable
internal fun PhoneDetailsPage(title: String, onBack: () -> Unit) {
    val context = LocalContext.current
    val clipboard = androidx.compose.ui.platform.LocalClipboardManager.current
    val lines by androidx.compose.runtime.produceState<List<String>?>(null) {
        // The storage line walks the cache folders.
        value = withContext(Dispatchers.IO) { runCatching { com.noop.testcentre.AndroidDiagnostics.summaryLines(context) }.getOrDefault(emptyList()) }
    }
    SettingsColumn {
        PageTitle(title, onBack)
        Text(StudioText.t("Attach this to a bug report."), style = Forge.type.subhead, color = Forge.colors.textSecondary)
        lines?.takeIf { it.isNotEmpty() }?.let { read ->
            SettingsCard(title = null, blurb = null) {
                androidx.compose.foundation.text.selection.SelectionContainer {
                    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                        read.forEach { Text(it, style = Forge.type.footnote, color = Forge.colors.textSecondary) }
                    }
                }
            }
            com.noop.ui.NoopButton(text = StudioText.t("Copy"), leadingIcon = Icons.Rounded.ContentCopy, fullWidth = true, onClick = {
                clipboard.setText(androidx.compose.ui.text.AnnotatedString(read.joinToString("\n")))
            })
        }
    }
}

@Composable
internal fun LabSection(viewModel: AppViewModel, onOpen: (ForgeSettingsSub) -> Unit) {
    val context = LocalContext.current
    // iOS `labGroups`: the page's note first, then one group per feature, its switch on the card and what it does as
    // the footer under it, as iOS Settings lists independent switches.
    // The redesign's switch stood here until 2026-11-20. It is gone, not hidden: the design ships to everyone and the
    // screens under it are not maintained any more, so a way back only produces reports from pages nobody is looking at
    // (`ForgeDesign.retireTheOldDesign`). iOS order: the personal stress baseline (display only, one home since
    // 2026-11-25: Calculations no longer carries it), the training-based VO2max, strength in Effort, AgeLess, the daily rhythm.
    Text(stringResource(R.string.fsp6_lab_blurb), style = Forge.type.footnote, color = Forge.colors.textSecondary,
         modifier = Modifier.padding(horizontal = ForgeMetrics.space4))
    var stressBaseline by remember { mutableStateOf(com.noop.ui.NoopPrefs.stressPersonalBaseline(context)) }
    SettingsCard(title = null, blurb = stringResource(R.string.forge_lab_stress_baseline_note)) {
        ToggleRow(stringResource(R.string.forge_lab_stress_baseline), null, stressBaseline) { on ->
            stressBaseline = on; com.noop.ui.NoopPrefs.setStressPersonalBaseline(context, on)
        }
    }
    var exerciseVO2max by remember { mutableStateOf(com.noop.core.CoreFeatures.exerciseVO2max(context)) }
    SettingsCard(title = null, blurb = stringResource(R.string.forge_lab_xvo2_detail)) {
        ToggleRow(stringResource(R.string.forge_lab_xvo2), null, exerciseVO2max) {
            exerciseVO2max = it
            com.noop.core.CoreFeatures.setExerciseVO2max(context, it)
        }
    }
    // #2438: rated strength sessions add to Effort, as iOS's Lab switch; the flip rescores the whole history.
    var strengthEffort by remember { mutableStateOf(com.noop.core.CoreFeatures.effortStrengthBonus(context)) }
    SettingsCard(title = null, blurb = stringResource(R.string.forge_lab_strength_effort_detail)) {
        ToggleRow(stringResource(R.string.forge_lab_strength_effort), null, strengthEffort) {
            strengthEffort = it
            viewModel.setEffortStrengthBonus(it)
        }
    }
    // Lab "Experimental devices" (decision 13, 2026-12-17), as on iOS: the add-device assistant offers the experimental
    // brands only while this is on.
    var experimentalDevices by remember { mutableStateOf(com.noop.ui.NoopPrefs.labExperimentalDevices(context)) }
    SettingsCard(title = null, blurb = stringResource(R.string.f_lab_experimental_devices_detail)) {
        ToggleRow(stringResource(R.string.f_lab_experimental_devices), null, experimentalDevices) {
            experimentalDevices = it
            com.noop.ui.NoopPrefs.setLabExperimentalDevices(context, it)
        }
    }
    // Lab "Forgecore", as on iOS: on until somebody turns it off. Its name is the same in every language.
    if (pageReady("forgecore")) SettingsCard(title = null, blurb = com.noop.core.StudioText.t(
        "Your energy for today as a battery from 0 to 100, worked out from your sleep, recovery, pulse and stress. It is an estimate and counts in no score. It stands under the rings on Today.")) {
        ToggleRow(FORGECORE_NAME, null, ForgeExtras.isOn(context, ForgeExtras.FORGECORE)) { ForgeExtras.set(context, ForgeExtras.FORGECORE, it) }
    }
    // Lab "Estimate Effort between watch readings", as on iOS, for a wearable read from Health Connect. The core fills
    // the gaps from the movement it stored; the flip rescores the history with unchanged days reused.
    var watchEffortFill by remember { mutableStateOf(com.noop.core.CoreFeatures.watchEffortFill(context)) }
    SettingsCard(title = null, blurb = StudioText.t("A watch measures your pulse every few minutes, mostly while your wrist is still, so short climbs and walks can fall between two readings. Forge estimates those minutes from the watch's movement. Effort then counts them as estimated. Never feeds Charge or the illness check.")) {
        ToggleRow(StudioText.t("Estimate Effort between watch readings"), null, watchEffortFill) {
            watchEffortFill = it
            viewModel.setWatchEffortFill(it)
        }
    }
    // Self-hosted push, from Data and backup (decision 13): a default-off export to a server the wearer owns.
    SettingsCard(title = null, blurb = null) {
        TileLinkRow(Icons.Rounded.Upload, MenuTopic.water.color(), stringResource(R.string.nav_self_hosted_push),
                    stringResource(R.string.push_settings_row_detail)) { onOpen(ForgeSettingsSub.SelfHostedPush) }
    }
    // Lab "Blood oxygen on a WHOOP 4.0" (#2945), as on iOS: the 4.0's candidate, marked unconfirmed, never exported.
    var whoop4Spo2 by remember { mutableStateOf(com.noop.ui.NoopPrefs.whoop4Spo2Candidate(context)) }
    SettingsCard(title = null, blurb = stringResource(R.string.forge_lab_whoop4_spo2_detail)) {
        ToggleRow(stringResource(R.string.forge_lab_whoop4_spo2), null, whoop4Spo2) {
            whoop4Spo2 = it
            viewModel.setWhoop4Spo2Candidate(it)
        }
    }
    // Lab "Sleep stages (test)", as on iOS: the one place for how a night is found and sorted. "Sleep start" stood under
    // Calculations before, as V1, V2 and V3. A flip of the recipe restages the whole history; the recorded streams and
    // corrected bed and wake times stay.
    val experiment = remember { com.noop.ble.PuffinExperiment.from(context) }
    var sleepRecipe by remember { mutableStateOf(experiment.sleepStagingRecipe) }
    var sleepStart by remember { mutableStateOf(experiment.sleepStagerMethod) }
    val stagesTitle = stringResource(R.string.forge_lab_sleep_recipe)
    val stagesInfo = StudioText.t("Which method sorts your night into light, deep, REM and awake. Switching recalculates all nights; your recorded data and your sleep corrections stay.")
    SettingsCard(title = stagesTitle, blurb = null, headerAction = { ExplainerInfoButton(stagesTitle, stagesInfo) {} }) {
        val starts = mapOf("v3" to StudioText.t("Current"), "v2" to StudioText.t("Previous"), "v1" to StudioText.t("Classic"))
        SettingRow(StudioText.t("Sleep start"), icon = Icons.Rounded.Bedtime, hue = MenuHue.indigo,
                   info = StudioText.t("Current waits a little longer before it counts you as asleep. Previous starts the night a little sooner. Classic is the original method with its own stages. Switching recalculates recent nights.")) {
            MenuPicker(starts.getValue(sleepStart), listOf("v3", "v2", "v1"), label = { starts.getValue(it) }, onSelect = { method ->
                sleepStart = method
                viewModel.setSleepStagerMethod(method)
            })
        }
        RowDivider()
        val names = mapOf(
            "standard" to stringResource(R.string.forge_lab_sleep_recipe_standard),
            "restless" to stringResource(R.string.forge_lab_sleep_recipe_restless),
            "trained" to stringResource(R.string.forge_lab_sleep_recipe_trained))
        val explanations = mapOf(
            "standard" to stringResource(R.string.forge_lab_sleep_recipe_standard_detail),
            "restless" to stringResource(R.string.forge_lab_sleep_recipe_restless_detail),
            "trained" to stringResource(R.string.forge_lab_sleep_recipe_trained_detail))
        SettingRow(StudioText.t("Method"), icon = Icons.Rounded.Bed, hue = MenuHue.purple) {
            MenuPicker(names.getValue(sleepRecipe),
                       com.noop.ble.PuffinExperiment.SLEEP_RECIPES,
                       label = { names.getValue(it) }, onSelect = { recipe ->
                           sleepRecipe = recipe
                           viewModel.setSleepStagingRecipe(recipe)
                       })
        }
        // What the chosen recipe does, in plain words, under the menu as on iOS.
        Text(explanations.getValue(sleepRecipe), style = Forge.type.footnote, color = Forge.colors.textSecondary,
             modifier = Modifier.padding(bottom = ForgeMetrics.space2))
    }
    // The Lab pass of the shared core, as on iOS: off by default, scored at the next analysis. AgeLess left Lab on
    // 2026-11-28 and is always on.
    var rhythm by remember { mutableStateOf(com.noop.core.CoreFeatures.rhythmAge(context)) }
    SettingsCard(title = null, blurb = stringResource(R.string.forge_lab_rhythm_detail)) {
        ToggleRow(stringResource(R.string.forge_lab_rhythm), null, rhythm) {
            rhythm = it
            com.noop.core.CoreFeatures.setRhythmAge(context, it)
        }
    }
    RhythmCard(viewModel, onOpen)
    // Parity plan 1.3: the check that the classic screens' rows and the core's agree. Since Android has no Room store
    // the classic rows come from the core as well (CORE-ONLY-PLAN), so the switch is gone.
    SettingsCard(title = null, blurb = null) {
        val scope = rememberCoroutineScope()
        var comparison by remember { mutableStateOf<String?>(null) }
        val same = stringResource(R.string.forge_lab_compare_same)
        val unavailable = stringResource(R.string.forge_lab_compare_none)
        val res = LocalContext.current.resources
        TextButton(onClick = {
            scope.launch {
                // The daily rows first, then the workout list: one count over both, naming the first difference.
                val days = viewModel.compareDailyRowsWithCore()
                val workouts = viewModel.compareWorkoutsWithCore()
                val found = if (days == null || workouts == null) null
                    else days.map { listOf(it.day, it.field, it.room, it.core) } +
                         workouts.map { listOf(it.session, it.field, it.room, it.core) }
                comparison = when {
                    found == null -> unavailable
                    found.isEmpty() -> same
                    else -> found.first().let { (where, field, room, core) ->
                        res.getString(R.string.forge_lab_compare_diff, found.size,
                                      res.getString(R.string.forge_join_dot, where,
                                                    res.getString(R.string.forge_join_arrow, res.getString(R.string.forge_join_space, field, room), core)))
                    }
                }
            }
        }) { Text(stringResource(R.string.forge_lab_compare)) }
        comparison?.let { Text(it, style = Forge.type.caption, color = Forge.colors.textSecondary) }
    }
}

@Composable
internal fun AboutSection(onOpen: (ForgeSettingsSub) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var checking by remember { mutableStateOf(false) }
    var result by remember { mutableStateOf<UpdateCheck.Result?>(null) }
    var automatic by remember { mutableStateOf(UpdateWatch.isEnabled(context)) }
    val colors = Forge.colors
    fun open(url: String) = context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
    // iOS `aboutCard` (unslop 2026-12-18): the page already says About, so the card has no head or blurb; What's new,
    // the update check and the links are rows of one kind, each with a plain symbol in the secondary colour.
    SettingsCard(title = null, blurb = null) {
        // The name with the version pill. The flavour names (a testing build is "NOOP Forge Staging") can be long, so
        // the name gives way before the pill.
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            Text(stringResource(R.string.app_name), style = Forge.type.title2, color = colors.text,
                 modifier = Modifier.weight(1f, fill = false))
            ForgeBadgePill(stringResource(R.string.fsp6_about_pill, BuildConfig.VERSION_NAME), ForgeBadgeTone.Neutral)
        }
        // A testing build also says, in words, which day it is from (`BuildAgeLine`, 2026-12-19).
        rememberTestingBuildAge()?.let { BuildAgeLine(it) }
        // Which build this is (#47): the commit and date of the testing build, to read back beside a strap log.
        BuildIdentity.stamp?.let { stamp ->
            androidx.compose.foundation.text.selection.SelectionContainer {
                Text(stamp, style = Forge.type.footnote, color = colors.textTertiary)
            }
        }
        RowDivider()
        // journal brown is the acknowledgements'; what the app newly does, in the coach's purple
        GlyphLinkRow(Icons.Rounded.AutoAwesome, stringResource(R.string.l10n_settings_screen_what_s_new_4d8dc5fe), null,
                     tint = MenuTopic.coach.color()) {
            onOpen(ForgeSettingsSub.WhatsNew)
        }
        RowDivider()
        GlyphLinkRow(Icons.Rounded.Description, stringResource(R.string.forge_provider_acknowledgements),
                     stringResource(R.string.fsp6_ack_detail), tint = MenuTopic.journal.color()) {
            onOpen(ForgeSettingsSub.Acknowledgements)
        }
        RowDivider()
        // What was checked against a sleep lab and what was not (iOS: the row under Acknowledgements).
        GlyphLinkRow(Icons.Rounded.Verified, stringResource(R.string.w2_accuracy_title),
                     stringResource(R.string.w2_accuracy_settings_detail), tint = MenuTopic.sleep.color()) {
            onOpen(ForgeSettingsSub.Accuracy)
        }
        RowDivider()
        // Check for updates: a single, user-initiated read of GitHub's public releases API. What the last check found
        // is the row's second line, as on iOS.
        GlyphLinkRow(
            Icons.Rounded.Sync, stringResource(R.string.l10n_settings_screen_check_for_updates_736b9062),
            when (val r = result) {
                is UpdateCheck.Result.UpToDate -> stringResource(R.string.l10n_settings_screen_you_re_on_the_latest_r_027a82be, r.version)
                UpdateCheck.Result.Failed -> stringResource(R.string.l10n_settings_screen_couldn_t_check_try_again_b3c885d9)
                else -> if (checking) stringResource(R.string.l10n_settings_screen_checking_820d6004) else null
            },
            detailColor = if (result == UpdateCheck.Result.Failed) ForgeTokens.StrandPalette.statusWarningForeground.resolve()
                          else null,
            busy = checking, trailing = false, tint = MenuTopic.device.color(),
        ) {
            checking = true; result = null
            scope.launch { result = UpdateCheck.check(BuildConfig.VERSION_NAME); checking = false }
        }
        RowDivider()
        // #1659: the automatic half. Its line is the page's one word on what the check sends (the second paragraph
        // that repeated it for the manual check is gone, as on iOS).
        ToggleRow(stringResource(R.string.l10n_settings_screen_check_automatically_7cd229d2),
                  
                  StudioText.t("Once a day Forge asks GitHub for the newest version number and leaves a note in your Inbox. It never installs anything."), automatic) {
            automatic = it; UpdateWatch.setEnabled(context, it)
        }
        // An update is available: what is new, with a download straight to the release.
        (result as? UpdateCheck.Result.Available)?.let { available ->
            Column(Modifier.fillMaxWidth().background(colors.inset, RoundedCornerShape(ForgeMetrics.innerRadius)).padding(ForgeMetrics.space3),
                   verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(stringResource(R.string.forge_settings_update_available, available.version), style = Forge.type.body,
                         color = colors.text, modifier = Modifier.weight(1f))
                    TextButton(onClick = { open(available.url) }) {
                        Text(stringResource(R.string.l10n_settings_screen_download_a479c9c3), color = colors.accent)
                    }
                }
                if (available.notes.isNotEmpty()) {
                    Column(Modifier.fillMaxWidth().heightIn(max = 150.dp).verticalScroll(rememberScrollState())) {
                        Text(available.notes, style = Forge.type.footnote, color = colors.textSecondary)
                    }
                }
            }
        }
        RowDivider()
        GlyphLinkRow(Icons.Rounded.Code, stringResource(R.string.l10n_settings_screen_project_home_source_994627c1),
                     stringResource(R.string.l10n_settings_screen_github_code_releases_issues_and_the_50b41e25),
                     external = true, tint = MenuHue.teal.color()) { open(SOURCE_URL) } // journal brown is taken; the code's integrations hue
        RowDivider()
        // Optional donation link (Ko-fi): a plain browser link, no request from the app (iOS `ProjectLinks.support`).
        GlyphLinkRow(Icons.Rounded.LocalCafe, stringResource(R.string.fsp6_about_support),
                     stringResource(R.string.fsp6_about_support_detail), external = true,
                     tint = MenuHue.orange.color()) { open(SUPPORT_URL) } // no topic; a free hue for the coffee
        Text(StudioText.t("Forge is an independent project for your WHOOP, not the WHOOP app. Your data stays on this device unless you send something yourself."), style = Forge.type.subhead, color = colors.textSecondary)
        // The medical disclaimer, on the inset with a warning mark as iOS draws it.
        Row(Modifier.fillMaxWidth().background(colors.inset, RoundedCornerShape(ForgeMetrics.innerRadius)).padding(ForgeMetrics.space3),
            horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            Icon(Icons.Rounded.Warning, contentDescription = null, modifier = Modifier.size(16.dp),
                 tint = ForgeTokens.StrandPalette.statusWarningForeground.resolve())
            Text(StudioText.t("Forge is not a medical device. It is for information only and does not diagnose or treat anything. For medical advice, talk to a doctor."),
                 style = Forge.type.footnote, color = colors.textSecondary)
        }
        RowDivider()
        Text(stringResource(R.string.fsp6_about_built_on), style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold),
             color = colors.textSecondary)
        for ((repo, note) in listOf("johnmiddleton12/my-whoop" to StudioText.t("For the WHOOP 4.0"),
                                    "b-nnett/goose" to StudioText.t("For the WHOOP 5.0"))) {
            Column {
                Text(repo, style = Forge.type.footnote, color = colors.text)
                Text(note, style = Forge.type.footnote, color = colors.textSecondary)
            }
        }
        Text(StudioText.t("These two projects found out how the straps talk to a phone. Thank you."),
             style = Forge.type.footnote, color = colors.textSecondary)
    }
}
