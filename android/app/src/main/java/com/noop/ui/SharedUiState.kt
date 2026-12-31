package com.noop.ui

import android.app.Application
import com.noop.core.CoreSportName
import com.noop.core.CoreTile
import com.noop.ui.forge.ArrangementReset
import com.noop.ui.forge.CoachBreathPrefs
import com.noop.ui.forge.ForgeAccent
import com.noop.ui.forge.ForgeBackground
import com.noop.ui.forge.ForgeCorePrefs
import com.noop.ui.forge.ForgeDesign
import com.noop.ui.forge.ForgeHelpRequest
import com.noop.ui.forge.ForgeIconColors
import com.noop.ui.forge.ForgeLogRequest
import com.noop.ui.forge.ForgeTabCache
import com.noop.ui.forge.FreeTab
import com.noop.ui.forge.KeptRest
import com.noop.ui.forge.MomentumDoneToday
import com.noop.ui.forge.MomentumRequest
import com.noop.ui.forge.MomentumSwipeHintState
import com.noop.ui.forge.ProjectSharingState
import com.noop.ui.forge.ShakeReportSwitch
import com.noop.ui.forge.SleepArrival
import com.noop.ui.forge.StrengthStarts
import com.noop.ui.forge.TabBarHabits
import com.noop.ui.forge.ThemeRegistry
import com.noop.ui.forge.TodayHeaderPref
import com.noop.ui.forge.TodayScoreOrderPref
import com.noop.ui.forge.UserFontStore
import com.noop.ui.forge.UserThemeStore
import com.noop.ui.forge.ForgeExtras
import com.noop.ui.forge.ProgrammeAsked
import com.noop.ui.forge.ForgeOffers
import com.noop.ui.forge.PlannedRoutes
import com.noop.ui.forge.PrivateLock
import com.noop.ui.forge.RegionShelf
import com.noop.ui.forge.WeekStartPrefs
import com.noop.ui.forge.ForgecoreReading
import com.noop.ui.forge.TodayFigure
import com.noop.ui.forge.RecordDayState
import com.noop.core.RecordAttempts

/**
 * Creates the Compose state that whole-app objects hold, once, before anything is drawn.
 *
 * An `object` is made on first use. When a background thread uses it first while a screen is being composed, its state
 * is newer than what that composition can see, and reading it ends the app: "Reading a state that was created after the
 * snapshot was taken" (2026-12-23, `CoreSportName`, the first start on Today). Made here, in `Application.onCreate`, no
 * composition is older than any of them. `Tools/test_shared_ui_state.py` fails for an object that holds state and is
 * missing below.
 *
 * Analysis migration required: no.
 */
object SharedUiState {
    /** Kept, so that no optimiser takes the first use away. */
    @Volatile
    private var made: List<Any> = emptyList()

    /** Main thread, before any work of the app's own starts. Creates and reads no file but the preferences. */
    fun prepare(app: Application) {
        made = listOf(
            BottomBarStyleStore, ChartStylePrefs, AppearancePrefs, AccentPrefs, OnboardingAmbience, CardAppearance,
            ProfileAvatarStore, Palette, PowerSaveMonitor, QuietMotionMonitor, CoachTodayPrefs, BackgroundImageStore,
            ForgeCorePrefs, ForgeTabCache, WeekStartPrefs, CoachBreathPrefs, MomentumRequest, ForgeDesign, ForgeAccent,
            SleepArrival, ForgeIconColors, ProjectSharingState, ShakeReportSwitch, ForgeLogRequest, ForgeHelpRequest, ForgeBackground,
            CoreTile, CoreSportName, ThemeRegistry, UserThemeStore, UserFontStore, TodayHeaderPref, TodayScoreOrderPref, FreeTab, TabBarHabits,
            ArrangementReset, ForgeExtras, ForgeOffers, com.noop.ui.forge.SetupAgain, ProgrammeAsked, PrivateLock, RegionShelf, PlannedRoutes, ForgecoreReading, TodayFigure,
            RecordDayState, RecordAttempts, KeptRest, StrengthStarts,
            MomentumDoneToday.state(app), MomentumSwipeHintState.state(app),
        )
        UpdateStore.prepare(app)
    }
}
