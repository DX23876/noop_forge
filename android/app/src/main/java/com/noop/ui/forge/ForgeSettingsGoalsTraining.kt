package com.noop.ui.forge

import com.noop.ui.WristChannelShortcut
import com.noop.notif.ActivitySuggestionNotifier
import android.content.Context
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import com.noop.R
import androidx.compose.material.icons.Icons
import com.noop.ui.Dumbbell
import androidx.compose.material.icons.automirrored.rounded.DirectionsWalk
import androidx.compose.material.icons.automirrored.rounded.Help
import androidx.compose.material.icons.automirrored.rounded.VolumeUp
import androidx.compose.material.icons.rounded.ArrowCircleDown
import androidx.compose.material.icons.rounded.Cable
import androidx.compose.material.icons.rounded.Exposure
import androidx.compose.material.icons.rounded.GraphicEq
import androidx.compose.material.icons.rounded.Layers
import androidx.compose.material.icons.rounded.LightMode
import androidx.compose.material.icons.rounded.LocalFireDepartment
import androidx.compose.material.icons.rounded.NotificationsActive
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.Scale
import androidx.compose.material.icons.rounded.School
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material.icons.rounded.Shield
import androidx.compose.material.icons.rounded.Speed
import androidx.compose.material.icons.rounded.Timer
import androidx.compose.material.icons.rounded.TouchApp
import androidx.compose.material.icons.rounded.Vibration
import androidx.compose.material.icons.rounded.Whatshot
import androidx.compose.ui.graphics.vector.ImageVector
import com.noop.core.CorePrefs
import com.noop.core.StudioText
import com.noop.ui.NoopPrefs
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import java.time.DayOfWeek
import java.time.format.TextStyle
import java.util.Locale

/**
 * Fork (DX23876), Android parity plan 2.3: Settings › Goals as iOS has it (`GoalsSettingsView`): how many goals,
 * the rest days, the daily step goal, the goal notifications and the motivation switch. The values live in the
 * shared core's settings ([CorePrefs]), where goals and Momentum read them, as Apple's UserDefaults do.
 */
@Composable
internal fun GoalsSettingsSection(viewModel: com.noop.ui.AppViewModel, scroll: ScrollState, target: NotificationTarget?) {
    val context = LocalContext.current
    val stored = rememberCorePrefs()
    val streaks by viewModel.streaks.collectAsState()
    if (!stored.loaded) { ForgePageLoading(4); return }
    val longTerm = stored.int(CorePrefs.LONG_TERM_LIMIT, 5)
    val period = stored.int(CorePrefs.PERIOD_LIMIT, 6)
    val stepGoal = stored.int(CorePrefs.STEP_GOAL, 0)
    val motivation = stored.bool(CorePrefs.MOTIVATION, true)
    val invite = !stored.bool(CorePrefs.INVITE_DISMISSED, false)
    val restDays = stored.ints(CorePrefs.REST_WEEKDAYS)
    fun save(key: String, value: Any) = stored.write(context, key, value)

    SettingsCard(stringResource(R.string.forge_sg_how_many), stringResource(R.string.forge_sg_limit_note)) {
        SettingRow(stringResource(R.string.forge_sg_long_term_limit, longTerm)) {
            Stepper("", onMinus = { if (longTerm > 1) save(CorePrefs.LONG_TERM_LIMIT, longTerm - 1) },
                    onPlus = { if (longTerm < 10) save(CorePrefs.LONG_TERM_LIMIT, longTerm + 1) })
        }
        RowDivider()
        SettingRow(stringResource(R.string.forge_sg_period_limit, period)) {
            Stepper("", onMinus = { if (period > 1) save(CorePrefs.PERIOD_LIMIT, period - 1) },
                    onPlus = { if (period < 12) save(CorePrefs.PERIOD_LIMIT, period + 1) })
        }
    }
    SettingsCard(stringResource(R.string.forge_sg_rest_days), stringResource(R.string.forge_sg_rest_days_note)) {
        RestDaysPicker(context, restDays) { days -> save(CorePrefs.REST_WEEKDAYS, days.sorted()) }
    }
    SettingsCard(stringResource(R.string.forge_sg_step_goal), stringResource(R.string.forge_sg_step_goal_note)) {
        SettingRow(if (stepGoal > 0) stringResource(R.string.forge_sg_steps, stepGoal) else stringResource(R.string.forge_sg_not_set)) {
            Stepper("", onMinus = { save(CorePrefs.STEP_GOAL, (stepGoal - 500).coerceAtLeast(0)) },
                    onPlus = { save(CorePrefs.STEP_GOAL, (stepGoal + 500).coerceAtMost(30_000)) })
        }
    }
    SettingsShortcutTarget(scroll, target == NotificationTarget.Goals) { GoalNotificationsCard() }
    val longestText = if (streaks.longest == 1) stringResource(R.string.forge_sg_longest_one)
                      else stringResource(R.string.forge_sg_longest_n, streaks.longest)
    SettingsCard(stringResource(R.string.forge_sg_motivation), longestText) {
        ToggleRow(stringResource(R.string.forge_sg_motivation_switch), stringResource(R.string.forge_sg_motivation_note),
                  motivation) { on -> save(CorePrefs.MOTIVATION, on) }
        RowDivider()
        // Day streak (#569): consecutive days with a Charge score, beside the switch as on iOS.
        SettingRow(stringResource(R.string.forge_sg_streak)) {
            Text(if (streaks.current == 1) stringResource(R.string.forge_sg_streak_one)
                 else stringResource(R.string.forge_sg_streak_n, streaks.current),
                 style = Forge.type.footnote, color = Forge.colors.accent)
        }
    }
    SettingsCard(null, null) {
        ToggleRow(stringResource(R.string.forge_sg_invite), null, invite) { on ->
            save(CorePrefs.INVITE_DISMISSED, !on)
        }
        RowDivider()
        GoalsWeekRowSetting()
        RowDivider()
        LinkRow(stringResource(R.string.forge_sg_explainer), null) {
            // The goals page shows the explainer again the next time it opens.
            save(CorePrefs.INTRO_SEEN, false)
        }
    }
}

/** The seven weekdays as round toggles (iOS `RestDaysPicker`), in the week order set under Language & Units. */
@Composable
internal fun RestDaysPicker(context: Context, selected: Set<Int>, onChange: (Set<Int>) -> Unit) {
    val sundayFirst = NoopPrefs.of(context).getString("training.weekStartsOn", null) == "sunday"
    // Calendar weekday numbers as Apple stores them: 1 = Sunday … 7 = Saturday.
    val order = if (sundayFirst) listOf(1, 2, 3, 4, 5, 6, 7) else listOf(2, 3, 4, 5, 6, 7, 1)
    val colors = Forge.colors
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
        order.forEach { weekday ->
            val day = DayOfWeek.of(if (weekday == 1) 7 else weekday - 1)
            val on = weekday in selected
            Box(Modifier.size(40.dp).background(if (on) colors.accentFill else colors.inset, CircleShape)
                    .clickable(role = Role.Checkbox) { onChange(if (on) selected - weekday else selected + weekday) },
                contentAlignment = Alignment.Center) {
                // Two letters as iOS draws them ("Mo Di Mi ..."), not the one-letter narrow names that repeat (M D M D F S S).
                Text(day.getDisplayName(TextStyle.SHORT_STANDALONE, Locale.getDefault()).take(2), style = Forge.type.footnote,
                     color = if (on) colors.onAccentFixed else colors.text)
            }
        }
    }
}

/** A kind of equipment with a weight step of its own: its key in [TrainingStepPrefs], name and symbol. */
private class WeightStepKind(val key: String, val name: String, val icon: ImageVector, val hue: MenuHue)

/**
 * Fork (DX23876), Android parity plan 2.3: Settings › Training as iOS has it (`trainingCard`, `guidedTrainingCard`),
 * limited to what Android's training uses: the weight unit, a new exercise's sets and
 * rest, per-set effort, the rest timer, the exercise media and workout suggestions.
 */
@Composable
internal fun TrainingSettingsSection(
    viewModel: com.noop.ui.AppViewModel,
    scroll: ScrollState,
    fromStrapActions: Boolean,
    onOpenMedia: () -> Unit,
    onOpenEquipment: () -> Unit,
    onOpenStrength: (ForgeSettingsSub) -> Unit,
    onOpenDonation: () -> Unit,
    onOpenUnits: () -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val prefs = remember { NoopPrefs.of(context) }
    val stored = rememberCorePrefs()
    if (!stored.loaded) { ForgePageLoading(4); return }
    val effort = stored.string(CorePrefs.EFFORT_SCALE) ?: "rpe"
    // Unset, the unit follows the app's unit system (iOS `resolveWeightUnit`), as the logger and the step do.
    val unit = stored.string(CorePrefs.WEIGHT_UNIT) ?: if (TrainingStepPrefs.pounds(context)) "pounds" else "kilograms"
    val sets = stored.int(CorePrefs.NEW_EXERCISE_SETS, 3)
    val rest = stored.int(CorePrefs.DEFAULT_REST, prefs.getInt(CorePrefs.DEFAULT_REST, 120))
    val warmupRest = stored.int(CorePrefs.WARMUP_REST, 60)
    var restPause by remember { mutableStateOf(TrainingStepPrefs.restPauseSeconds(context)) }
    var weightStepKg by remember(unit) { mutableStateOf(TrainingStepPrefs.weightIncrementKg(context, unit == "pounds")) }
    var guidedTraining by remember { mutableStateOf(com.noop.ui.LiveSessionPrefs.enabled(context)) }
    var feedback by remember { mutableStateOf(RestTimerPrefs.feedback(context)) }
    var sound by remember { mutableStateOf(RestTimerPrefs.sound(context)) }
    var vibration by remember { mutableStateOf(RestTimerPrefs.haptics(context)) }
    var early by remember { mutableStateOf(RestTimerPrefs.early(context)) }
    var keepOn by remember { mutableStateOf(RestTimerPrefs.keepScreenOn(context)) }
    var workoutView by remember { mutableStateOf(prefs.getString(WORKOUT_LAYOUT, "list") ?: "list") }
    var media by remember { mutableStateOf(prefs.getString("training.mediaPresentation", "large") ?: "large") }
    var suggestions by remember { mutableStateOf(NoopPrefs.autoDetectWorkouts(context)) }
    val activityPrefs = remember { NoopPrefs.of(context) }
    var walks by remember { mutableStateOf(activityPrefs.getBoolean(com.noop.core.CoreActivity.KEY_WALKS, true)) }
    var level by remember { mutableStateOf(activityPrefs.getString(com.noop.core.CoreActivity.KEY_LEVEL, "balanced") ?: "balanced") }
    var notify by remember { mutableStateOf(activityPrefs.getBoolean(com.noop.core.CoreActivity.KEY_NOTIFY, true)) }

    // iOS `trainingGroups`: one titled card per group, every row with its symbol; a setting that is not plain by its name
    // says in one sentence what it does, the longer explanation behind the info symbol.
    val effortIds = listOf("off", "rir", "rpe")
    val effortLabels = listOf(stringResource(R.string.forge_st_off), StudioText.t("Reps left"), StudioText.t("1 to 10"))
    // The step of the minus and plus buttons for dumbbells, machines and cables (iOS "Weight step"); a pound
    // wearer picks from pounds, and the choice is stored in kilograms under the key for that unit.
    val pounds = unit == "pounds"
    val system = if (pounds) com.noop.ui.UnitSystem.IMPERIAL else com.noop.ui.UnitSystem.METRIC
    val stepChoices = if (pounds) TrainingStepPrefs.poundChoicesKg else TrainingStepPrefs.kilogramChoices
    val stepLabels = stepChoices.map { TrainingStepPrefs.label(it, system) }
    SettingsCard(stringResource(R.string.forge_st_logging), null) {
        SettingsChoiceRow(stringResource(R.string.forge_st_set_effort), Icons.Rounded.Speed, effortIds, effort,
                          label = { effortLabels[effortIds.indexOf(it).coerceAtLeast(0)] }, tint = MenuTopic.training.color(),
                          caption = StudioText.t("Asks after each set how hard it was."),
                          info = StudioText.t("“Reps left” (RIR) counts how many more you could have done, “1 to 10” (RPE) rates how hard the set was. Off hides the question and keeps the ratings you already logged.")) {
            stored.write(context, CorePrefs.EFFORT_SCALE, it)
        }
        RowDivider()
        SessionRatingRow()
        RowDivider()
        SettingRow(stringResource(R.string.fsp1_weight_step), StudioText.t("How much each tap on − and + changes a weight."),
                   icon = Icons.Rounded.Exposure, hue = MenuHue.green, info = stringResource(R.string.fsp1_weight_step_note)) {
            val current = stepChoices.indexOfFirst { kotlin.math.abs(it - weightStepKg) < 1e-6 }.coerceAtLeast(0)
            MenuPicker(stepLabels[current], stepLabels.indices.toList(), label = { stepLabels[it] }) { i ->
                weightStepKg = stepChoices[i]
                TrainingStepPrefs.setWeightIncrementKg(context, stepChoices[i], pounds)
            }
        }
        // One step per kind of equipment (iOS `trainingWeightStepsRows`); "As above" leaves the kind on the step above.
        var kindSteps by remember(unit) { mutableStateOf(TrainingStepPrefs.kindStepsKg(context, pounds)) }
        val asAbove = StudioText.t("As above")
        listOf(WeightStepKind("dumbbellKg", StudioText.t("Dumbbells"), Icons.Rounded.Dumbbell, MenuHue.indigo),
               WeightStepKind("machineKg", StudioText.t("Machines"), Icons.Rounded.Settings, MenuHue.blue),
               WeightStepKind("kettlebellKg", StudioText.t("Kettlebells"), Icons.Rounded.Scale, MenuHue.brown),
               WeightStepKind("cableKg", StudioText.t("Cables"), Icons.Rounded.Cable, MenuHue.teal)).forEach { kind ->
            RowDivider()
            SettingRow(kind.name, icon = kind.icon, hue = kind.hue) {
                val own = kindSteps[kind.key]?.let { kg -> stepChoices.indexOfFirst { kotlin.math.abs(it - kg) < 1e-6 } } ?: -1
                MenuPicker(stepLabels.getOrNull(own) ?: asAbove, listOf(-1) + stepLabels.indices,
                           label = { stepLabels.getOrNull(it) ?: asAbove }) { i ->
                    kindSteps = TrainingStepPrefs.setKindStepKg(context, kind.key, stepChoices.getOrNull(i), pounds)
                }
            }
        }
        RowDivider()
        SettingRow(stringResource(R.string.forge_st_new_sets, sets), StudioText.t("Ready when you add an exercise."),
                   icon = Icons.Rounded.Layers, hue = MenuHue.purple) {
            Stepper("", onMinus = { if (sets > 1) stored.write(context, CorePrefs.NEW_EXERCISE_SETS, sets - 1) },
                    onPlus = { if (sets < 6) stored.write(context, CorePrefs.NEW_EXERCISE_SETS, sets + 1) })
        }
        RowDivider()
        // The unit has its one place with the other units; people look for it here too.
        TileLinkRow(Icons.Rounded.Scale, MenuHue.pink.color(), stringResource(R.string.forge_st_weight_unit), null,
                    value = stringResource(if (pounds) R.string.forge_st_lb else R.string.forge_st_kg), onClick = onOpenUnits)
    }
    SettingsCard(stringResource(R.string.forge_st_rest_times), null) {
        SettingRow(stringResource(R.string.forge_st_default_rest, rest), icon = Icons.Rounded.Timer, hue = MenuHue.orange) {
            Stepper("", onMinus = { stored.write(context, CorePrefs.DEFAULT_REST, (rest - 15).coerceAtLeast(0)) },
                    onPlus = { stored.write(context, CorePrefs.DEFAULT_REST, (rest + 15).coerceAtMost(600)) })
        }
        RowDivider()
        SettingRow(stringResource(R.string.forge_st_warmup_rest, warmupRest), icon = Icons.Rounded.LocalFireDepartment,
                   hue = MenuHue.red) {
            Stepper("", onMinus = { stored.write(context, CorePrefs.WARMUP_REST, (warmupRest - 15).coerceAtLeast(0)) },
                    onPlus = { stored.write(context, CorePrefs.WARMUP_REST, (warmupRest + 15).coerceAtMost(300)) })
        }
        RowDivider()
        SettingRow(stringResource(R.string.fsp1_rest_pause, restPause), StudioText.t("The short breath inside one hard set."),
                   icon = Icons.Rounded.Pause, hue = MenuHue.mint) {
            Stepper("", onMinus = { val v = (restPause - 5).coerceAtLeast(5); restPause = v; TrainingStepPrefs.setRestPauseSeconds(context, v) },
                    onPlus = { val v = (restPause + 5).coerceAtMost(60); restPause = v; TrainingStepPrefs.setRestPauseSeconds(context, v) })
        }
        RowDivider()
        TileLinkRow(Icons.Rounded.Timer, MenuHue.teal.color(), stringResource(R.string.strength_rest_timer), null) {
            onOpenStrength(ForgeSettingsSub.RestTimer)
        }
        RowDivider()
        TileLinkRow(Icons.Rounded.Whatshot, MenuHue.yellow.color(), stringResource(R.string.strength_warmup_steps), null) {
            onOpenStrength(ForgeSettingsSub.WarmupSteps)
        }
    }
    val timerEnds = stringResource(R.string.forge_st_timer_ends)
    val timerNote = stringResource(R.string.forge_st_timer_note)
    SettingsCard(timerEnds, null, headerAction = { ExplainerInfoButton(timerEnds, timerNote) {} }) {
        ToggleRow(stringResource(R.string.forge_st_show_notification), StudioText.t("Notifies you when rest or a timed set ends"),
                  feedback, icon = Icons.Rounded.NotificationsActive, hue = MenuHue.red) {
            feedback = it; prefs.edit().putBoolean(RestTimerPrefs.FEEDBACK, it).apply()
        }
        RowDivider()
        ToggleRow(stringResource(R.string.forge_st_sound), null, sound, enabled = feedback,
                  icon = Icons.AutoMirrored.Rounded.VolumeUp, hue = MenuHue.pink) {
            sound = it; prefs.edit().putBoolean(RestTimerPrefs.SOUND, it).apply()
        }
        RowDivider()
        ToggleRow(stringResource(R.string.forge_st_vibration),
                  StudioText.t("Vibrates when you complete a set and, with the notification on, when a timer ends"), vibration,
                  icon = Icons.Rounded.Vibration, hue = MenuHue.blue) {
            vibration = it; prefs.edit().putBoolean(RestTimerPrefs.HAPTICS, it).apply()
        }
        RowDivider()
        // The iPhone buzzes the strap itself five seconds early. Here the notice comes early and the strap follows it when
        // the row under it is on, so the switch keeps the name of what it does.
        ToggleRow(stringResource(R.string.forge_st_notify_early), null, early, icon = Icons.Rounded.GraphicEq, hue = MenuHue.cyan) {
            early = it
            prefs.edit().putBoolean(RestTimerPrefs.EARLY, it).apply()
        }
        if (feedback) WristChannelShortcut(RestNotification.channelId(sound, vibration, RestRules.sound))
    }
    val viewIds = listOf("focus", "list", "compact")
    val viewLabels = listOf(stringResource(R.string.forge_wl_focus_short), stringResource(R.string.forge_wl_list_short),
                            stringResource(R.string.forge_wl_compact))
    val mediaIds = listOf("large", "small", "hidden")
    val mediaLabels = listOf(stringResource(R.string.forge_st_media_large), stringResource(R.string.forge_st_media_small),
                             stringResource(R.string.forge_st_media_hidden))
    var detail by remember { mutableStateOf<com.noop.core.CoreWorkoutDetail.Page?>(null) }
    LaunchedEffect(Unit) {
        detail = core(context) { com.noop.core.CoreWorkoutDetail.page(prefs.getString(com.noop.core.CoreWorkoutDetail.KEY, null), null) }
    }
    SettingsShortcutTarget(scroll, fromStrapActions) {
        var doubleTap by remember { mutableStateOf(RestTimerPrefs.strapDoubleTap(context)) }
        SettingsCard(stringResource(R.string.forge_st_during), null) {
            ToggleRow(stringResource(R.string.forge_tap_setting), StudioText.t("One buzz confirms it. A quick second tap is ignored."),
                      doubleTap, icon = Icons.Rounded.TouchApp, hue = MenuHue.blue) {
                doubleTap = it
                prefs.edit().putBoolean(RestTimerPrefs.STRAP_DOUBLE_TAP, it).apply()
            }
            RowDivider()
            ToggleRow(stringResource(R.string.forge_st_keep_screen),
                      StudioText.t("Uses more battery and leaves the unlocked screen visible."), keepOn,
                      icon = Icons.Rounded.LightMode, hue = MenuHue.yellow) {
                keepOn = it; prefs.edit().putBoolean(RestTimerPrefs.KEEP_SCREEN_ON, it).apply()
            }
            detail?.let { d ->
                RowDivider()
                SettingsPreviewTiles(d.menu, d.levels.map { it.key }, d.level,
                    label = { key -> d.levels.first { it.key == key }.title },
                    info = d.levels.joinToString("\n") { it.title + ": " + it.line },
                    onSelect = { key ->
                        prefs.edit().putString(com.noop.core.CoreWorkoutDetail.KEY, key).apply()
                        detail = d.copy(level = key)
                    }) { key ->
                    LayoutPreview(when (key) {
                        "guided" -> listOf(46)
                        "normal" -> listOf(14, 14, 14)
                        else -> listOf(8, 8, 8, 8, 8)
                    })
                }
            }
            RowDivider()
            SettingsPreviewTiles(stringResource(R.string.forge_wl_view), viewIds, workoutView,
                label = { viewLabels[viewIds.indexOf(it)] },
                onSelect = {
                    workoutView = it
                    prefs.edit().putString(WORKOUT_LAYOUT, it).apply()
                }) { id ->
                LayoutPreview(when (id) {
                    "focus" -> listOf(40, 8, 8)
                    "list" -> listOf(14, 14, 14)
                    else -> listOf(7, 7, 7, 7, 7)
                })
            }
            RowDivider()
            SettingsPreviewTiles(stringResource(R.string.forge_st_media), mediaIds, media,
                label = { mediaLabels[mediaIds.indexOf(it)] },
                onSelect = {
                    media = it
                    prefs.edit().putString("training.mediaPresentation", it).apply()
                }) { id ->
                LayoutPreview(when (id) {
                    "large" -> listOf(36, 10, 10)
                    "small" -> listOf(16, 14, 14)
                    else -> listOf(12, 12)
                })
            }
            RowDivider()
            TileLinkRow(Icons.Rounded.ArrowCircleDown, MenuHue.teal.color(), stringResource(R.string.forge_st_manage_media), null,
                        onClick = onOpenMedia)
            RowDivider()
            TileLinkRow(Icons.Rounded.Dumbbell, MenuHue.orange.color(), stringResource(R.string.fsp1_equipment_title), null,
                        onClick = onOpenEquipment)
            RowDivider()
            TileLinkRow(Icons.Rounded.Scale, MenuHue.green.color(), stringResource(R.string.strength_owned_weights), null) {
                onOpenStrength(ForgeSettingsSub.OwnedWeights)
            }
        }
    }
    SettingsCard(StudioText.t("Around a workout"), null) {
        // Live Sessions (beta): the start button on Today, in the coach and in More (iOS "Guided training").
        ToggleRow(stringResource(R.string.fsp1_guided_switch), StudioText.t("The strap buzzes when you leave your heart-rate range."),
                  guidedTraining, info = stringResource(R.string.fsp1_guided_note), icon = Icons.Rounded.Shield, hue = MenuHue.green) { on ->
            guidedTraining = on
            com.noop.ui.LiveSessionPrefs.setEnabled(context, on)
        }
        RowDivider()
        ToggleRow(stringResource(R.string.forge_st_suggestions),
                  StudioText.t("Asks after a sync what you were doing. Nothing is saved until you answer."), suggestions,
                  info = stringResource(R.string.forge_st_suggestions_note), icon = Icons.AutoMirrored.Rounded.DirectionsWalk,
                  hue = MenuHue.orange) { on ->
            suggestions = on
            NoopPrefs.setAutoDetectWorkouts(context, on)
            scope.launch(Dispatchers.IO) { ActivitySuggestionState.reload(context) }
        }
        if (suggestions) {
            // Activity detection's own choices (decision 2026-10-31); a WHOOP 4.0 counts no steps.
            // Off the main thread: it asks the core's registry (`runBlocking`), which waits behind the core's work.
            val noSteps by androidx.compose.runtime.produceState(false) {
                value = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { activeStrapCountsNoSteps(context) }
            }
            RowDivider()
            ToggleRow(stringResource(R.string.forge_st_detect_walks),
                      if (noSteps) stringResource(R.string.forge_st_no_steps) else StudioText.t("Asks about walks as well."),
                      walks && !noSteps, enabled = !noSteps, icon = Icons.AutoMirrored.Rounded.DirectionsWalk, hue = MenuHue.teal) { on ->
                walks = on
                activityPrefs.edit().putBoolean(com.noop.core.CoreActivity.KEY_WALKS, on).apply()
            }
            RowDivider()
            val levelIds = listOf("more", "balanced", "onlyClear")
            val levelLabels = listOf(stringResource(R.string.forge_st_level_more),
                stringResource(R.string.forge_st_level_balanced), stringResource(R.string.forge_st_level_clear))
            SettingRow(stringResource(R.string.forge_st_ask_level), icon = Icons.AutoMirrored.Rounded.Help, hue = MenuHue.indigo) {
                MenuPicker(levelLabels[levelIds.indexOf(level).coerceAtLeast(0)], levelLabels.indices.toList(), label = { levelLabels[it] }) { i ->
                    level = levelIds[i]
                    activityPrefs.edit().putString(com.noop.core.CoreActivity.KEY_LEVEL, level).apply()
                }
            }
            RowDivider()
            ToggleRow(stringResource(R.string.forge_st_notify), stringResource(R.string.forge_st_notify_note), notify,
                      icon = Icons.Rounded.NotificationsActive, hue = MenuHue.red) { on ->
                notify = on
                activityPrefs.edit().putBoolean(com.noop.core.CoreActivity.KEY_NOTIFY, on).apply()
            }
            if (notify) WristChannelShortcut(ActivitySuggestionNotifier.CHANNEL_ID)
        }
        RowDivider()
        // The donation page, reached from the sport settings because that is where the ticks apply. Named for what
        // it does for the wearer, not for the data it moves.
        TileLinkRow(Icons.Rounded.School, MenuHue.brown.color(), stringResource(R.string.fsp1_help_teach),
                    StudioText.t("Send short recordings of how you move, so Forge learns to recognise sports. Off until you tick a sport."),
                    onClick = onOpenDonation)
    }
}

/**
 * The training steps Settings sets and the plan builder and the timers read: the step of a weight button (kilograms and
 * pounds each keep their own, as on Apple, both stored in kilograms) and the rest after a rest-pause set. Plain
 * preferences, since no core call reads them.
 */
internal object TrainingStepPrefs {
    const val WEIGHT_STEP_KG = "training.weightIncrementKg"
    const val WEIGHT_STEP_LB = "training.weightIncrementLbKg"
    /** Steps per kind of equipment, the core's `WeightSteps` as JSON, one value per unit (iOS `weightStepsKey`). */
    private const val KIND_STEPS_KG = "training.weightSteps"
    private const val KIND_STEPS_LB = "training.weightSteps.imperial"
    const val REST_PAUSE = "training.restPauseSeconds"
    private const val DEFAULT_REST_PAUSE = 20

    /** The steps offered for kilograms, and for pounds (1, 2.5, 5 and 10 lb) in kilograms. */
    val kilogramChoices = listOf(0.5, 1.0, 1.25, 2.0, 2.5, 5.0)
    val poundChoicesKg = listOf(1.0, 2.5, 5.0, 10.0).map { it / com.noop.ui.UnitFormatter.POUNDS_PER_KILOGRAM }

    /**
     * Whether lifts are in pounds: Training's own choice, else the app's unit system (iOS `resolveWeightUnit`, the
     * rule `strengthUnits()` follows). An imperial phone with no Training choice is a pound gym.
     */
    fun pounds(context: Context): Boolean = when (NoopPrefs.of(context).getString(CorePrefs.WEIGHT_UNIT, null)) {
        "pounds" -> true
        "kilograms" -> false
        else -> com.noop.ui.UnitPrefs.system(context) == com.noop.ui.UnitSystem.IMPERIAL
    }

    /** The step in force for the weight unit in force, in kilograms: 2.5 kg, or 5 lb, until one is picked. */
    fun weightIncrementKg(context: Context, pounds: Boolean = TrainingStepPrefs.pounds(context)): Double =
        storedStepKg(context, pounds) ?: if (pounds) 5.0 / com.noop.ui.UnitFormatter.POUNDS_PER_KILOGRAM else 2.5

    /** The step stored for one unit, in kilograms, or null while none was picked. */
    fun storedStepKg(context: Context, pounds: Boolean): Double? =
        NoopPrefs.of(context).getString(if (pounds) WEIGHT_STEP_LB else WEIGHT_STEP_KG, null)?.toDoubleOrNull()?.takeIf { it > 0 }

    /**
     * What the core needs to resolve a set's weight step by the iPhone's rule (`training.coach.afterSet`), as stored:
     * Training's unit choice and the app's unit system, the step and the plate calculator's plates kept per unit. The
     * core picks the unit and the defaults; Kotlin only reads.
     */
    fun coreArgs(context: Context): org.json.JSONObject {
        val prefs = NoopPrefs.of(context)
        val system = if (com.noop.ui.UnitPrefs.system(context) == com.noop.ui.UnitSystem.IMPERIAL) "imperial" else "metric"
        return org.json.JSONObject().apply {
            prefs.getString(CorePrefs.WEIGHT_UNIT, null)?.let { put("unit", it) }
            put("system", system)
            storedStepKg(context, pounds = false)?.let { put("stepKg", it) }
            storedStepKg(context, pounds = true)?.let { put("stepLbKg", it) }
            prefs.getString(PLATES_KG, null)?.let { put("platesKg", it) }
            prefs.getString(PLATES_LB, null)?.let { put("platesLbKg", it) }
            prefs.getString(KIND_STEPS_KG, null)?.let { put("weightSteps", it) }
            prefs.getString(KIND_STEPS_LB, null)?.let { put("weightStepsImperial", it) }
        }
    }

    /**
     * The same for the core to keep (`training.round.settings`), with the training places. Every key is named, so one the
     * wearer cleared here is cleared there; an older copy in the core cannot outlive it.
     */
    fun roundArgs(context: Context): org.json.JSONObject = coreArgs(context).apply {
        listOf("unit", "stepKg", "stepLbKg", "platesKg", "platesLbKg", "weightSteps", "weightStepsImperial").forEach { if (!has(it)) put(it, org.json.JSONObject.NULL) }
        put("profiles", NoopPrefs.of(context).getString(EQUIPMENT_PROFILES, null) ?: org.json.JSONObject.NULL)
    }

    /** Where "Available equipment" keeps the places and today's one. */
    const val EQUIPMENT_PROFILES = "training.equipmentProfiles"

    /** The plate calculator's plates per unit (`ForgePlateCalculator`, iOS `platePairsKey`), in kilograms. */
    private const val PLATES_KG = "training.plateCalculator.available"
    private const val PLATES_LB = "training.plateCalculator.availableLbKg"

    fun setWeightIncrementKg(context: Context, kilograms: Double, pounds: Boolean) {
        NoopPrefs.of(context).edit().putString(if (pounds) WEIGHT_STEP_LB else WEIGHT_STEP_KG, kilograms.toString()).apply()
    }

    /** The steps chosen per kind of equipment, in kilograms; a kind that is missing uses the weight step. */
    fun kindStepsKg(context: Context, pounds: Boolean): Map<String, Double> {
        val raw = NoopPrefs.of(context).getString(if (pounds) KIND_STEPS_LB else KIND_STEPS_KG, null) ?: return emptyMap()
        val json = runCatching { org.json.JSONObject(raw) }.getOrNull() ?: return emptyMap()
        return json.keys().asSequence().associateWith { json.optDouble(it) }.filterValues { it > 0 }
    }

    /** Stores one kind's step, or takes it away with null, and answers with all of them. */
    fun setKindStepKg(context: Context, kind: String, kilograms: Double?, pounds: Boolean): Map<String, Double> {
        val steps = kindStepsKg(context, pounds).toMutableMap()
        if (kilograms == null) steps.remove(kind) else steps[kind] = kilograms
        NoopPrefs.of(context).edit()
            .putString(if (pounds) KIND_STEPS_LB else KIND_STEPS_KG, org.json.JSONObject(steps.toMap()).toString()).apply()
        return steps
    }

    fun restPauseSeconds(context: Context): Int =
        NoopPrefs.of(context).getInt(REST_PAUSE, DEFAULT_REST_PAUSE).takeIf { it > 0 } ?: DEFAULT_REST_PAUSE

    fun setRestPauseSeconds(context: Context, seconds: Int) {
        NoopPrefs.of(context).edit().putInt(REST_PAUSE, seconds.coerceIn(5, 60)).apply()
    }

    /** A step as the picker shows it: the figure in the unit's own numbers, half a pound at the finest ("2.5 kg", "5 lb"). */
    fun label(kilograms: Double, system: com.noop.ui.UnitSystem): String {
        val shown = if (system == com.noop.ui.UnitSystem.IMPERIAL) com.noop.ui.UnitFormatter.kgToPounds(kilograms) else kilograms
        val format = java.text.NumberFormat.getNumberInstance(Locale.getDefault()).apply {
            maximumFractionDigits = if (system == com.noop.ui.UnitSystem.IMPERIAL) 1 else 2
        }
        return "${format.format(shown)} ${com.noop.ui.UnitFormatter.massUnit(system)}"
    }
}
