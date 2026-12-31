package com.noop.ui.forge

import kotlinx.coroutines.withContext
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.NonCancellable
import com.noop.core.CorePrefs
import com.noop.core.StudioText
import com.noop.ingest.WhoopCsvExporter
import androidx.activity.result.contract.ActivityResultContracts
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.compose.material.icons.rounded.Animation
import androidx.compose.material.icons.rounded.Vibration
import androidx.compose.material.icons.rounded.Wallpaper
import androidx.compose.material.icons.automirrored.rounded.ShowChart
import androidx.compose.material.icons.rounded.Dashboard
import androidx.compose.material.icons.rounded.Palette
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
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.border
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
import androidx.compose.material.icons.rounded.AccessTime
import androidx.compose.material.icons.rounded.CalendarToday
import androidx.compose.material.icons.rounded.DirectionsRun
import androidx.compose.material.icons.rounded.Straighten
import androidx.compose.material.icons.rounded.Thermostat
import androidx.compose.material.icons.rounded.DeviceHub
import androidx.compose.material.icons.rounded.Speed
import androidx.compose.material.icons.rounded.Search
import com.noop.ui.Dumbbell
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
import androidx.compose.material.icons.rounded.SettingsInputAntenna
import androidx.compose.material.icons.rounded.Storage
import androidx.compose.material.icons.rounded.TouchApp
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Contrast
import androidx.compose.material.icons.rounded.Info
import androidx.compose.material.icons.rounded.Language
import androidx.compose.material.icons.rounded.Map
import androidx.compose.material.icons.rounded.Remove
import androidx.compose.material.icons.rounded.Tune
import androidx.compose.material.icons.rounded.UnfoldMore
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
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
import androidx.compose.foundation.selection.selectableGroup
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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.drawscope.clipRect
import com.noop.ui.LocalPoseStill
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
import com.noop.ui.BackgroundImageStore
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
import com.noop.ui.AccentColor
import com.noop.ui.AccentPrefs
import com.noop.ui.ChartStyle
import com.noop.ui.ChartStylePrefs
import com.noop.ui.AppLanguagePrefs
import com.noop.ui.AppearanceMode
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

// Settings › Language and units, Appearance, Today cards and the background.

/** A bundled theme's translated name; null for a registered one, which is named as its file writes it. */
internal val ForgeColorProfile.settingsLabelRes: Int?
    get() = when (this) {
        ForgeColorProfile.Colorful -> R.string.forge_ap_colorful
        ForgeColorProfile.Lumen -> R.string.forge_ap_lumen
        ForgeColorProfile.Anvil -> R.string.forge_ap_anvil
        else -> null
    }

/** The profile's name for the wearer (iOS `ForgeDesignPrefs.themeName`). */
@Composable
internal fun ForgeColorProfile.settingsLabel(): String = themeName(LocalContext.current, theme)

/** A theme's name for the wearer: a bundled one translated, with "adjusted" after it once it was changed in place. */
internal fun themeName(context: Context, theme: Theme): String {
    val name = shippedThemeName(context, theme)
    return if (ThemeRegistry.isAdjusted(theme.id)) StudioText.t("%@, adjusted", name) else name
}

/** The name without the word for a changed one (iOS `shippedName`). */
internal fun shippedThemeName(context: Context, theme: Theme): String =
    ForgeColorProfile.resolve(theme.id).takeIf { it.raw == theme.id }?.settingsLabelRes?.let(context::getString) ?: theme.name

@Composable
internal fun LanguageUnitsSection(context: Context, change: (() -> Unit) -> Unit) {
    val language = AppLanguagePrefs.selected(context)
    val scope = rememberCoroutineScope()
    val systemDefault = stringResource(R.string.settings_language_system)
    SettingsCard(title = stringResource(R.string.settings_language), blurb = null) {
        SettingRow(StudioText.t("App language")) {
            MenuPicker(if (language == AppLanguage.SYSTEM) systemDefault else language.autonym, AppLanguage.entries.toList(),
                       label = { if (it == AppLanguage.SYSTEM) systemDefault else it.autonym },
                       onSelect = { option ->
                           if (option != language) {
                               // Every string switches at once by recreating the activity, as the classic row does.
                               scope.launch {
                                   withContext(NonCancellable) { AppLanguagePrefs.set(context, option) }
                                   context.hostingActivity()?.recreate()
                               }
                           }
                       })
        }
        // The three scores keep WHOOP's English names unless the wearer asks for the app language's words
        // (`ScoreNames`); offered where the language has them written.
        if (com.noop.ui.ScoreNames.translatedHere()) {
            RowDivider()
            var named by remember { mutableStateOf(com.noop.ui.ScoreNames.inAppLanguage(context)) }
            ToggleRow(stringResource(R.string.score_names_in_my_language), stringResource(R.string.score_names_in_my_language_detail),
                      checked = named, onChange = { on ->
                          named = on
                          scope.launch {
                              withContext(NonCancellable) { com.noop.ui.ScoreNames.set(context, on) }
                              context.hostingActivity()?.recreate()
                          }
                      })
        }
        RowDivider()
        val clock = ClockPrefs.preference(context)
        val clockLabel: @Composable (ClockFormatPreference) -> String = {
            when (it) {
                ClockFormatPreference.TWELVE_HOUR -> stringResource(R.string.l10n_settings_screen_12_hour_41c18ba0)
                ClockFormatPreference.TWENTY_FOUR_HOUR -> stringResource(R.string.l10n_settings_screen_24_hour_18e86819)
                else -> systemDefault
            }
        }
        SettingsChoiceRow(
            stringResource(R.string.l10n_settings_screen_clock_04f6b3ea), Icons.Rounded.AccessTime,
            listOf(ClockFormatPreference.SYSTEM, ClockFormatPreference.TWELVE_HOUR, ClockFormatPreference.TWENTY_FOUR_HOUR),
            clock, clockLabel, tint = MenuTopic.device.color(),
        ) {
            change { ClockPrefs.setPreference(context, it) }
            // The core writes times too (a letter, "last seen at"), so it learns the choice at once.
            scope.launch { withContext(NonCancellable) { AppLanguagePrefs.applyToCore(context) } }
        }
        RowDivider()
        // The first day of the week (iOS `TrainingWeekStart`): training, the weekly review and the week strips follow it.
        val weekLabel: @Composable (Boolean) -> String = { stringResource(if (it) R.string.fsp4_sunday else R.string.fsp4_monday) }
        SettingsChoiceRow(
            stringResource(R.string.fsp4_week_start), Icons.Rounded.CalendarToday,
            listOf(false, true),
            // no topic of its own; a free hue for the calendar
            WeekStartPrefs.sundayFirst(context), weekLabel, tint = MenuHue.yellow.color(),
            caption = stringResource(R.string.fsp4_week_start_note),
        ) { change { WeekStartPrefs.set(context, it) } }
    }
    SettingsCard(title = stringResource(R.string.l10n_settings_screen_units_12748281),
                 blurb = stringResource(R.string.forge_settings_units_blurb)) {
        val bodyLabel: @Composable (UnitSystem) -> String = {
            stringResource(if (it == UnitSystem.METRIC) R.string.onboarding_metric else R.string.onboarding_imperial)
        }
        SettingsChoiceRow(
            stringResource(R.string.units_body_measurements), Icons.Rounded.Straighten,
            listOf(UnitSystem.METRIC, UnitSystem.IMPERIAL),
            UnitPrefs.system(context), bodyLabel, tint = MenuTopic.body.color(),
        ) { change { NoopPrefs.setUnitSystem(context, it) } }
        RowDivider()
        TrainingWeightUnitRow()
        RowDivider()
        val distanceLabel: @Composable (UnitSystem) -> String = {
            stringResource(if (it == UnitSystem.METRIC) R.string.units_kilometres else R.string.units_miles)
        }
        SettingsChoiceRow(
            stringResource(R.string.units_exercise_distance_pace), Icons.Rounded.DirectionsRun,
            listOf(UnitSystem.METRIC, UnitSystem.IMPERIAL),
            UnitPrefs.distanceSystem(context), distanceLabel, tint = MenuTopic.training.color(),
        ) { change { NoopPrefs.setDistanceUnitSystem(context, it) } }
        RowDivider()
        // Unset follows the body measurements, which is what the first choice says.
        val temperatureRaw = NoopPrefs.of(context).getString(NoopPrefs.KEY_TEMPERATURE_UNIT, null)
            ?.takeIf { raw -> TemperatureUnit.entries.any { it.raw == raw } } ?: ""
        val temperatureLabel: @Composable (String) -> String = {
            when (it) {
                TemperatureUnit.CELSIUS.raw -> "°C"
                TemperatureUnit.FAHRENHEIT.raw -> "°F"
                else -> stringResource(R.string.units_follow_body)
            }
        }
        SettingsChoiceRow(
            stringResource(R.string.l10n_settings_screen_temperature_0a9062a9), Icons.Rounded.Thermostat,
            listOf("", TemperatureUnit.CELSIUS.raw, TemperatureUnit.FAHRENHEIT.raw),
            // no topic of its own; warmth in a free hue
            temperatureRaw, temperatureLabel, tint = MenuHue.red.color(),
        ) { change { NoopPrefs.setTemperatureUnit(context, TemperatureUnit.fromRaw(it)) } }
        RowDivider()
        val skinLabel: @Composable (SkinTempDisplay.Kind) -> String = {
            stringResource(if (it == SkinTempDisplay.Kind.ABSOLUTE) R.string.l10n_settings_screen_temperature_0a9062a9
                           else R.string.skin_temp_vs_baseline)
        }
        SettingsChoiceRow(
            stringResource(R.string.l10n_settings_screen_skin_temperature_fc103030), Icons.Rounded.TouchApp,
            listOf(SkinTempDisplay.Kind.ABSOLUTE, SkinTempDisplay.Kind.DEVIATION),
            // body pink is the measurements'; skin temperature is read through the night
            UnitPrefs.skinTempPreferred(context), skinLabel, tint = MenuTopic.sleep.color(),
        ) { change { NoopPrefs.setSkinTempDisplay(context, it) } }
        RowDivider()
        val effortLabel: @Composable (EffortScale) -> String = { if (it == EffortScale.HUNDRED) "0–100" else "0–21" }
        SettingsChoiceRow(
            stringResource(R.string.l10n_settings_screen_effort_scale_81afa9ef), Icons.Rounded.Speed,
            listOf(EffortScale.HUNDRED, EffortScale.WHOOP),
            // training orange is distance's; how a score is shown is the coach's subject
            UnitPrefs.effortScale(context), effortLabel, tint = MenuTopic.coach.color(),
        ) { change { UnitPrefs.setEffortScale(context, it) } }
    }
}

/**
 * The training log's own unit (iOS `trainingWeightUnitRow`): a gym with pound plates and a scale in kilograms go
 * together. Unset, it follows the unit system above.
 */
@Composable
private fun TrainingWeightUnitRow() {
    val context = LocalContext.current
    val stored = rememberCorePrefs()
    val unit = stored.string(CorePrefs.WEIGHT_UNIT) ?: if (TrainingStepPrefs.pounds(context)) "pounds" else "kilograms"
    SettingsChoiceRow(
        StudioText.t("Weights in training"), Icons.Rounded.Dumbbell, listOf("kilograms", "pounds"), unit,
        { stringResource(if (it == "pounds") R.string.forge_st_lb else R.string.forge_st_kg) }, tint = MenuHue.brown.color(),
        caption = StudioText.t("Your saved workouts stay the same."),
    ) { stored.write(context, CorePrefs.WEIGHT_UNIT, it) }
}

/**
 * iOS's `ThemePreset`: a one-tap bundle of accent, chart colours, sky and card transparency. Nothing is stored; the
 * name shown is the first recipe the live settings match, or Custom. A null [chart] leaves the chart colours alone
 * (Apple Health's own palette has no Android counterpart) and matches whatever they are.
 */
internal enum class ThemePresetChoice(val labelRes: Int, val accent: String, val chart: ChartStyle?, val sky: Boolean, val opacity: Int) {
    Health(R.string.fsp4_preset_health, "systemBlue", null, false, 100),
    Mint(R.string.forge_ap_mint, "mint", ChartStyle.TITANIUM, true, 100),
    Ocean(R.string.fsp4_preset_ocean, "whoopBlue", ChartStyle.TITANIUM, true, 100),
    Classic(R.string.forge_ap_classic, "whoopBlue", ChartStyle.CLASSIC, true, 100),
    Midnight(R.string.fsp4_preset_midnight, "mint", ChartStyle.TITANIUM, false, 100),
    Frosted(R.string.fsp4_preset_frosted, "mint", ChartStyle.TITANIUM, true, 85);

    companion object {
        fun matching(accent: String, chart: ChartStyle, sky: Boolean, opacity: Int): ThemePresetChoice? =
            entries.firstOrNull { it.accent == accent && (it.chart == null || it.chart == chart) && it.sky == sky && it.opacity == opacity }
    }
}

/** A choice from a menu: the current one in the accent, the options under it (iOS's `.pickerStyle(.menu)`). */
@Composable
internal fun <T> MenuPicker(current: String, options: List<T>, label: @Composable (T) -> String, onSelect: (T) -> Unit) {
    MenuPicker(true, current, options, label, onSelect)
}

@Composable
internal fun <T> MenuPicker(enabled: Boolean, current: String, options: List<T>, label: @Composable (T) -> String, onSelect: (T) -> Unit) {
    var open by remember(enabled) { mutableStateOf(false) }
    Box {
        Text(current, style = Forge.type.body, color = if (enabled) Forge.colors.accent else Forge.colors.textTertiary,
             modifier = Modifier.clickable(enabled = enabled, role = Role.Button) { open = true }.padding(vertical = 8.dp))
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            options.forEach { option -> DropdownMenuItem(text = { Text(label(option)) }, onClick = { open = false; onSelect(option) }) }
        }
    }
}

/** The parts of the Appearance page, each a folded row with the choice in force (iOS `appearanceParts`). */
internal enum class AppearancePart { LightDark, Rings, Icon, Background, Charts, Motion, Vibration, More }

/**
 * Settings › Appearance (iOS `appearanceParts`): one row per part with the choice in force, opened where it is changed.
 * The theme has its own page, the only place it is chosen. [open] holds the names of the open parts.
 */
@Composable
internal fun AppearanceSection(change: (() -> Unit) -> Unit, open: Set<String>, onToggle: (String) -> Unit,
                               workoutRunning: Boolean = false, onOpenThemes: () -> Unit = {}) {
    val context = LocalContext.current
    @Composable
    fun part(part: AppearancePart, icon: ImageVector, hue: MenuHue, title: String, value: String?,
             content: @Composable ColumnScope.() -> Unit) =
        SettingsFold(icon, hue.color(), title, value, part.name in open, { onToggle(part.name) }, content)

    SettingsCard(title = null, blurb = null) {
        TileLinkRow(Icons.Rounded.Palette, MenuHue.cyan.color(), stringResource(R.string.l10n_settings_screen_theme_a797e309), null,
                    value = ForgeColorProfile.current.settingsLabel(), onClick = onOpenThemes)
        RowDivider()
        // A theme made for one appearance forces it, and says so here.
        val mode = stringResource(when (ForgeColorProfile.current.theme.scheme) {
            ThemeScheme.LIGHT -> R.string.tl_always_light
            ThemeScheme.DARK -> R.string.tl_always_dark
            ThemeScheme.SYSTEM -> when (AppearancePrefs.mode) {
                AppearanceMode.LIGHT -> R.string.settings_theme_light
                AppearanceMode.DARK -> R.string.settings_theme_dark
                AppearanceMode.SYSTEM -> R.string.fsw4_system
            }
        })
        part(AppearancePart.LightDark, Icons.Rounded.Contrast, MenuHue.yellow, StudioText.t("Light and dark"), mode) {
            AppearanceModeChoices { change { AppearancePrefs.set(context, it) } }
        }
        RowDivider()
        part(AppearancePart.Rings, Icons.Rounded.TrackChanges, MenuHue.green, stringResource(R.string.forge_ap_score_rings),
             stringResource(ringStyleLabel(ScoreRingStyle.choice))) { ScoreRingTiles(change) }
        RowDivider()
        AppIconPart(AppearancePart.Icon.name in open, { onToggle(AppearancePart.Icon.name) }, workoutRunning)
    }
    if (pageReady("figure")) ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) { FigureExtraRow() }
    SettingsCard(title = null, blurb = null) {
        val background = StudioText.t(when {
            BackgroundImageStore.hasImage && BackgroundImageStore.enabled -> "Your photo"
            ForgeBackground.dayCycle -> "Sky"
            else -> "No picture"
        })
        part(AppearancePart.Background, Icons.Rounded.Wallpaper, MenuHue.teal, StudioText.t("Background"), background) { BackgroundRows() }
        RowDivider()
        part(AppearancePart.Charts, Icons.AutoMirrored.Rounded.ShowChart, MenuHue.orange, stringResource(R.string.forge_ch_cards_title),
             chartStyleLabel(ChartStylePrefs.style)) { ChartRows(change) }
        RowDivider()
        val quiet = NoopPrefs.quietMotion(context)
        part(AppearancePart.Motion, Icons.Rounded.Animation, MenuHue.mint, stringResource(R.string.forge_ap_motion),
             StudioText.t(if (quiet) "Reduced" else "Normal")) { MotionRows(quiet, change) }
        RowDivider()
        var level by remember { mutableStateOf(ForgeHapticLevel.current(context)) }
        part(AppearancePart.Vibration, Icons.Rounded.Vibration, MenuHue.blue, StudioText.t("Vibration when you tap"),
             StudioText.t(vibrationWord(level))) { VibrationRows(level) { level = it } }
        RowDivider()
        part(AppearancePart.More, Icons.Rounded.Tune, MenuHue.purple, StudioText.t("More"), null) { MoreRows(change) }
    }
}

/** The preset, the accent and the coloured icons: what few people change. */
@Composable
private fun ColumnScope.MoreRows(change: (() -> Unit) -> Unit) {
    val context = LocalContext.current
    // Recipes of accent, chart colours, sky and card transparency, derived from the live settings, so changing any of
    // them turns the name into Custom.
    val matching = ThemePresetChoice.matching(ForgeAccent.raw, ChartStylePrefs.style, ForgeBackground.dayCycle,
                                              (CardAppearance.opacity * 100).roundToInt())
    SettingRow(stringResource(R.string.fsp4_preset), StudioText.t("Sets accent, charts, background and cards in one go.")) {
        MenuPicker(stringResource(matching?.labelRes ?: R.string.forge_ap_custom), ThemePresetChoice.entries.toList(),
                   label = { stringResource(it.labelRes) },
                   onSelect = { p ->
                       change {
                           ForgeAccent.set(context, p.accent)
                           p.chart?.let { ChartStylePrefs.set(context, it) }
                           ForgeBackground.setDayCycle(context, p.sky)
                           ForgeBackground.setCardOpacity(context, p.opacity)
                       }
                   })
    }
    // iOS shows the accent choice only for a theme without its own accent (Colorful); the calm ones bring theirs.
    if (ForgeColorProfile.current.theme.followsWearerAccent) {
        RowDivider()
        val accents = listOf("systemBlue", "mint", "whoopBlue", "custom")
        val accentLabel: @Composable (String) -> String = { stringResource(when (it) {
            "mint" -> R.string.forge_ap_mint
            "whoopBlue" -> R.string.forge_ap_whoop_blue
            "custom" -> R.string.forge_ap_custom
            else -> R.string.forge_ap_system_blue
        }) }
        SettingRow(stringResource(R.string.forge_ap_accent)) {
            val chosen = ForgeAccent.raw.takeIf { it in accents } ?: "systemBlue"
            MenuPicker(accentLabel(chosen), accents, label = accentLabel, onSelect = { change { ForgeAccent.set(context, it) } })
        }
        // The colour itself, only while the accent is Custom (iOS shows its colour well then).
        if (ForgeAccent.raw == "custom") {
            RowDivider()
            SettingRow(stringResource(R.string.fsp4_custom_colour)) {
                Box(Modifier.size(28.dp).background(Forge.colors.accent, CircleShape)
                        .border(ForgeMetrics.hairline, Forge.colors.border, CircleShape))
            }
            ForgeColorWell(AccentPrefs.customHex) { hex -> change { AccentPrefs.setCustomHex(context, hex) } }
        }
    }
    RowDivider()
    ToggleRow(stringResource(R.string.forge_ap_coloured_icons),
              StudioText.t("Each menu symbol in the colour of its topic. Off makes them all blue."), ForgeIconColors.enabled) { on ->
        change { ForgeIconColors.set(context, on) }
    }
}

@Composable
private fun chartStyleLabel(style: ChartStyle): String = stringResource(when (style) {
    ChartStyle.SIGNATURE -> R.string.forge_ch_signature
    ChartStyle.TITANIUM -> R.string.forge_ch_titanium
    ChartStyle.CLASSIC -> R.string.forge_ch_classic
    ChartStyle.HEALTH -> R.string.forge_ch_health
    ChartStyle.AURORA -> R.string.forge_ch_aurora
    ChartStyle.SUNSET -> R.string.forge_ch_sunset
    ChartStyle.FOREST -> R.string.forge_ch_forest
})

/** The seven chart colour styles (generated from the Swift palette, `ChartStyleTable`) and the trend chart style. Display only. */
@Composable
private fun ColumnScope.ChartRows(change: (() -> Unit) -> Unit) {
    val context = LocalContext.current
    SettingRow(stringResource(R.string.forge_ch_colours)) {
        MenuPicker(chartStyleLabel(ChartStylePrefs.style), ChartStyle.entries.toList(), label = { chartStyleLabel(it) },
                   onSelect = { change { ChartStylePrefs.set(context, it) } })
    }
    RowDivider()
    var trend by remember { mutableStateOf(com.noop.ui.UnitPrefs.trendChartStyle(context)) }
    val trendLabel: @Composable (com.noop.ui.TrendChartStyle) -> String = {
        stringResource(if (it == com.noop.ui.TrendChartStyle.BAR) R.string.settings_trend_bars else R.string.settings_trend_line)
    }
    SettingRow(stringResource(R.string.forge_ch_trend)) {
        MenuPicker(trendLabel(trend), com.noop.ui.TrendChartStyle.entries.toList(), label = trendLabel,
                   onSelect = { s -> trend = s; change { com.noop.ui.UnitPrefs.setTrendChartStyle(context, s) } })
    }
}

/** What moves on screen. The first switch holds everything still, so the two below wait while it is on. */
@Composable
private fun ColumnScope.MotionRows(quiet: Boolean, change: (() -> Unit) -> Unit) {
    val context = LocalContext.current
    ToggleRow(stringResource(R.string.forge_ap_reduce_motion), StudioText.t("Everything on screen stands still. Saves battery."), quiet) { on ->
        change { NoopPrefs.setQuietMotion(context, on) }
    }
    RowDivider()
    // The living rings lean as the phone moves (iOS `heroMovementToggle`); off, they keep their own slow movement.
    ToggleRow(StudioText.t("Rings lean with your phone"), StudioText.t("Only for rings that move."),
              com.noop.ui.OrganicMotion.reactsToMovement(context),
              enabled = !quiet && ScoreRingStyle.current == ScoreRingStyle.Organic) { on ->
        change { com.noop.ui.OrganicMotion.setReactsToMovement(context, on) }
    }
    RowDivider()
    // The coach button's slow pulse (iOS `CoachTilePrefs.breathingKey`).
    ToggleRow(stringResource(R.string.fsp4_coach_animation), StudioText.t("The coach tile on Today pulses gently."),
              CoachBreathPrefs.enabled(context), enabled = !quiet) { on -> change { CoachBreathPrefs.set(context, on) } }
}

private fun vibrationWord(level: ForgeHapticLevel): String = when (level.ordinal) { 0 -> "Off"; 1 -> "Subtle"; else -> "Full" }

/**
 * How strongly the phone answers a touch (iOS `VibrationChoice`). A choice is felt at once and "Try it" plays the same few
 * words again; the strap's alarms and buzzes are not touched by it, and Android's own touch feedback setting stays above it.
 */
@Composable
private fun ColumnScope.VibrationRows(level: ForgeHapticLevel, onPick: (ForgeHapticLevel) -> Unit) {
    val context = LocalContext.current
    val view = androidx.compose.ui.platform.LocalView.current
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    // A hold that takes, three ticks and a landing: at Subtle the ticks stay out.
    fun sample() {
        scope.launch {
            for ((pause, haptic) in listOf(0L to ForgeHaptic.ENGAGE, 180L to ForgeHaptic.TICK, 90L to ForgeHaptic.TICK,
                                           90L to ForgeHaptic.TICK, 200L to ForgeHaptic.COMMIT)) {
                kotlinx.coroutines.delay(pause)
                haptic.play(view)
            }
        }
    }
    Text(StudioText.t("How this phone answers a touch. Subtle leaves out the small ticks while you drag. The alarms and buzzes of your strap stay as they are."),
         style = Forge.type.footnote, color = Forge.colors.textSecondary)
    ForgeSegmented(ForgeHapticLevel.entries.map { StudioText.t(vibrationWord(it)) }, level.ordinal) { i ->
        ForgeHapticLevel.set(context, ForgeHapticLevel.entries[i])
        onPick(ForgeHapticLevel.entries[i])
        sample()
    }
    if (level != ForgeHapticLevel.OFF) ActionRow(null, StudioText.t("Try it")) { sample() }
}

/** The light, dark and split system previews, as on iOS. */
@Composable
internal fun AppearanceModeChoices(onSelect: (AppearanceMode) -> Unit) {
    val title = stringResource(R.string.l10n_settings_screen_theme_a797e309)
    val modes = listOf(AppearanceMode.SYSTEM, AppearanceMode.LIGHT, AppearanceMode.DARK)
    val label: @Composable (AppearanceMode) -> String = { stringResource(when (it) {
        AppearanceMode.LIGHT -> R.string.settings_theme_light
        AppearanceMode.DARK -> R.string.settings_theme_dark
        AppearanceMode.SYSTEM -> R.string.fsw4_system
    }) }
    if (!ForgeDesign.preview) {
        SettingRow(title) { MenuPicker(label(AppearancePrefs.mode), modes, label, onSelect) }
        return
    }

    val colors = Forge.colors
    val shape = RoundedCornerShape(ForgeMetrics.space4)
    Column(Modifier.fillMaxWidth().padding(vertical = ForgeMetrics.space1),
           verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        // A theme made for one appearance forces it (Ember light, Lumen dark), as [forgeDark] draws it: the tiles show
        // the forced one and cannot be chosen while it lasts (iOS `SettingsView+Appearance`).
        val forced = when (ForgeColorProfile.current.theme.scheme) {
            ThemeScheme.LIGHT -> AppearanceMode.LIGHT
            ThemeScheme.DARK -> AppearanceMode.DARK
            ThemeScheme.SYSTEM -> null
        }
        Row(Modifier.fillMaxWidth().selectableGroup().then(if (forced != null) Modifier.alpha(0.55f) else Modifier),
            horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            for (mode in modes) {
                val selected = mode == (forced ?: AppearancePrefs.mode)
                Column(
                    Modifier.weight(1f).clip(shape).background(colors.inset)
                        .then(if (selected) Modifier.border(ForgeMetrics.hairline, colors.accent, shape) else Modifier)
                        .selectable(selected, enabled = forced == null, role = Role.RadioButton, onClick = { onSelect(mode) })
                        .padding(ForgeMetrics.space2),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2),
                ) {
                    // Today in light, in dark, or in both halves for "as the phone".
                    Box {
                        if (mode != AppearanceMode.DARK) TodayPreviewTile(place = 0, dark = false)
                        if (mode != AppearanceMode.LIGHT) {
                            TodayPreviewTile(place = 1, dark = true, modifier = if (mode == AppearanceMode.DARK) Modifier else
                                Modifier.drawWithContent { clipRect(left = size.width / 2) { this@drawWithContent.drawContent() } })
                        }
                    }
                    Text(label(mode), style = Forge.type.footnote,
                         color = if (selected) colors.text else colors.textSecondary)
                }
            }
        }
    }
}

/** A ring kind's name (iOS `ScoreRingStyle.label`); null is the setting's "From the theme". */
internal fun ringStyleLabel(style: ScoreRingStyle?): Int = when (style) {
    null -> R.string.forge_ap_rings_from_theme
    ScoreRingStyle.Organic -> R.string.forge_ap_living
    ScoreRingStyle.Classic -> R.string.forge_ap_classic
    ScoreRingStyle.Colored -> R.string.forge_ap_colored
    ScoreRingStyle.Neon -> R.string.forge_ap_neon
    ScoreRingStyle.Segments -> R.string.forge_ap_segments
    ScoreRingStyle.Dial -> R.string.forge_ap_fine_line
    ScoreRingStyle.Gauge -> R.string.forge_ap_gauge
    ScoreRingStyle.Level -> R.string.forge_ap_level
    ScoreRingStyle.Figure -> R.string.forge_ap_no_ring
}

/** The ring styles as tiles with the real ring, "From the theme" first (iOS `scoreRingTiles`). */
@Composable
private fun ScoreRingTiles(change: (() -> Unit) -> Unit) {
    val context = LocalContext.current
    val choice = ScoreRingStyle.choice
    val score = TodayPreviewFacts.current(context).charge ?: 72.0
    PictureTiles(listOf<ScoreRingStyle?>(null) + ScoreRingStyle.entries, selected = { it == choice }, tint = Forge.colors.accent,
                 label = { stringResource(ringStyleLabel(it)) }, onSelect = { change { ScoreRingStyle.set(context, it) } }) { kind ->
        val drawn = ScoreRingStyle.resolve(kind, ThemeRingStyle.active.style)
        CompositionLocalProvider(LocalPicturedRings provides ThemeRingStyle.active.copy(style = drawn), LocalPoseStill provides true) {
            OrganicRing(score, Forge.colors.chargeRing(score), 64.dp, OrganicMetric.Charge)
        }
    }
}

/**
 * The iOS "Cards on Today" card: water gates the water card, its page and hydration goals; the journal switch gates
 * the journal card. Its Dashboard card is above it.
 */
@Composable
internal fun TodayCardsSection(change: (() -> Unit) -> Unit, onOpenNotifications: () -> Unit) {
    val context = LocalContext.current
    if (ForgeDesign.preview) {
        TodayHeaderChoice()
        FreeTabChoice()
    }
    SettingsCard(title = null, blurb = stringResource(R.string.fsw8_today_footer)) {
        ToggleRow(stringResource(R.string.forge_settings_water), stringResource(R.string.forge_settings_water_detail),
                  NoopPrefs.hydrationTracking(context)) { on -> change { NoopPrefs.setHydrationTracking(context, on) } }
        RowDivider()
        ToggleRow(stringResource(R.string.forge_settings_journal_card), stringResource(R.string.forge_settings_journal_card_detail),
                  NoopPrefs.journalReminderEnabled(context)) { on -> change { NoopPrefs.setJournalReminderEnabled(context, on) } }
        RowDivider()
        // The reminders have their one place with every other notice.
        LinkRow(stringResource(R.string.journal_reminders), null, onClick = onOpenNotifications)
    }
    // The coach's entry on Today (banner, floating button, its corner), moved here from the coach settings as on iOS.
    if (com.noop.ui.NoopPrefs.coachEnabled(context)) {
        com.noop.ui.CoachTodayCard(vm = androidx.lifecycle.viewmodel.compose.viewModel<com.noop.ui.CoachViewModel>())
    }
    if (ForgeDesign.preview) ArrangementResetCard()
}

/** What stands behind the cards, and how much of it they let through (iOS `backgroundRows`). */
@Composable
private fun ColumnScope.BackgroundRows() {
    val context = LocalContext.current
    ToggleRow(stringResource(R.string.forge_settings_day_sky),
              StudioText.t("A sky that follows the time of day. Off gives a plain background."), ForgeBackground.dayCycle) {
        ForgeBackground.setDayCycle(context, it)
    }
    if (ForgeBackground.dayCycle) {
        RowDivider()
        SettingsPreviewTiles(StudioText.t("Motif"), SceneMotif.entries.toList(), ForgeBackground.motif, label = { motif ->
            when (motif) {
                SceneMotif.Alps -> StudioText.t("Alps")
                SceneMotif.Coast -> StudioText.t("Coast")
                SceneMotif.Meadow -> StudioText.t("Meadow")
            }
        }, onSelect = { ForgeBackground.setMotif(context, it) }) { motif ->
            androidx.compose.foundation.Image(androidx.compose.ui.res.painterResource(DayCycleScene.drawable(12, motif)), contentDescription = null,
                contentScale = androidx.compose.ui.layout.ContentScale.Crop, modifier = Modifier.fillMaxSize())
        }
        RowDivider()
        ToggleRow(stringResource(R.string.forge_settings_sky_behind_cards), StudioText.t("Carries the sky down behind every card."),
                  ForgeBackground.behindCards) { ForgeBackground.setBehindCards(context, it) }
    }
    RowDivider()
    // The one control for see-through cards: 0 % is a solid card.
    val clear = 100 - (CardAppearance.opacity * 100).roundToInt()
    Column {
        val name = stringResource(R.string.forge_settings_card_transparency)
        SettingRow(name, StudioText.t("Left is solid, right is clear.")) {
            Text(stringResource(R.string.forge_percent, clear), style = Forge.type.bodyNumber, color = Forge.colors.textSecondary)
        }
        Slider(value = clear.toFloat(), valueRange = 0f..100f, modifier = Modifier.semantics { contentDescription = name },
               onValueChange = { ForgeBackground.setCardOpacity(context, 100 - it.roundToInt()) },
               colors = SliderDefaults.colors(thumbColor = Forge.colors.accent, activeTrackColor = Forge.colors.accent))
    }
    RowDivider()
    Column(Modifier.fillMaxWidth()) { BackgroundPhotoControls() }
}

internal fun Context.hostingActivity(): Activity? {
    var current: Context = this
    while (current is ContextWrapper) {
        if (current is Activity) return current
        current = current.baseContext
    }
    return null
}
