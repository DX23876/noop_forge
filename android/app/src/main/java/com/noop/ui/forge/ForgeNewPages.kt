package com.noop.ui.forge

import androidx.compose.runtime.Composable
import com.noop.ui.AppViewModel

/**
 * The pages of round B, each in the file of its package, opened like every other page ([MoreDestination]). A page may show a page
 * under it by itself; anything that has a [MoreDest] opens through `onOpen`.
 *
 * Analysis migration required: no. Navigation only.
 */
@Composable
internal fun ForgeNewPage(dest: MoreDest, viewModel: AppViewModel, onBack: () -> Unit, onOpen: (MoreDest) -> Unit) {
    when (dest) {
        MoreDest.Extras -> ForgeExtrasPage(viewModel, onBack, onOpen)
        MoreDest.Programmes -> ForgeProgrammesPage(viewModel, onBack, onOpen)
        MoreDest.MovementCheck -> ForgeMovementCheckPage(viewModel, onBack, onOpen)
        MoreDest.DaySession -> ForgeDaySessionPage(viewModel, onBack, onOpen)
        MoreDest.RunWalk -> ForgeRunWalkPage(viewModel, onBack, onOpen)
        MoreDest.PlanPause -> ForgePlanPausePage(viewModel, onBack, onOpen)
        MoreDest.Speed -> ForgeSpeedPage(viewModel, onBack, onOpen)
        MoreDest.Heat -> ForgeHeatPage(viewModel, onBack, onOpen)
        MoreDest.StrengthTest -> ForgeStrengthTestPage(viewModel, onBack, onOpen)
        MoreDest.Ways -> ForgeWaysPage(viewModel, onBack, onOpen)
        MoreDest.PlanRoute -> ForgePlanRoutePage(viewModel, onBack, onOpen)
        MoreDest.PrivatePlaces -> ForgePrivatePlacesPage(viewModel, onBack, onOpen)
        MoreDest.NewRoutes -> ForgeNewRoutesPage(viewModel, onBack, onOpen)
        MoreDest.YearInSport -> ForgeYearInSportPage(viewModel, onBack, onOpen)
        MoreDest.MealPlan -> ForgeMealPlanPage(viewModel, onBack, onOpen)
        MoreDest.ShoppingList -> ForgeShoppingListPage(viewModel, onBack, onOpen)
        MoreDest.LabReport -> ForgeLabReportPage(viewModel, onBack, onOpen)
        MoreDest.Sober -> ForgeSwitchedPage(PrivateArea.sober, viewModel, onBack, onOpen) { ForgeSoberPage(viewModel, onBack, onOpen) }
        MoreDest.Medication -> ForgeSwitchedPage(PrivateArea.medication, viewModel, onBack, onOpen) { ForgeMedicationPage(viewModel, onBack, onOpen) }
        MoreDest.AgeSliders -> ForgeAgeSlidersPage(viewModel, onBack, onOpen)
        MoreDest.StrapHelp -> ForgeStrapHelpPage(viewModel, onBack, onOpen)
        MoreDest.Forgecore -> ForgeDayBatteryPage(viewModel, onBack, onOpen)
        MoreDest.BodyScan -> ForgeSwitchedPage(PrivateArea.bodyScan, viewModel, onBack, onOpen) { ForgeBodyScanPage(viewModel, onBack, onOpen) }
        MoreDest.RecordDay -> ForgeRecordDayPage(viewModel, onBack, onOpen)
        MoreDest.SkillLadders -> ForgeSkillLaddersPage(viewModel, onBack, onOpen)
        MoreDest.RepCounter -> ForgeRepCounterPage(viewModel, onBack, onOpen)
        else -> Unit
    }
}
