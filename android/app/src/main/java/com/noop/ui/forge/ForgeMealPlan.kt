package com.noop.ui.forge

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.LifecycleResumeEffect
import com.noop.core.CoreStudio.str
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** What stands above the plan's page. */
private sealed interface MealPlanSheet {
    data class Dish(val id: String) : MealPlanSheet
    data class Other(val id: String) : MealPlanSheet
    data object LeaveOut : MealPlanSheet
}

/**
 * The plan for what the day still leaves (iOS `ForgeMealPlanPage`, core `MealPlanBook`): today and tomorrow, each meal with its dish,
 * what the wearer leaves out, and the way to the shopping list. Nothing here is logged without a tap.
 *
 * Analysis migration required: no.
 */
@Suppress("UNUSED_PARAMETER")
@Composable
internal fun ForgeMealPlanPage(viewModel: AppViewModel, onBack: () -> Unit, onOpen: (MoreDest) -> Unit) {
    val context = LocalContext.current; val view = LocalView.current
    val scope = rememberCoroutineScope()
    val model = remember { MealPlanModel(context.applicationContext) }
    var sheet by remember { mutableStateOf<MealPlanSheet?>(null) }
    var goalSettings by remember { mutableStateOf(false) }
    var goalSetup by remember { mutableStateOf(false) }

    LifecycleResumeEffect(model) {
        scope.launch { model.open() }
        onPauseOrDispose { }
    }
    // Left open past the change of day, the page would say it could not be read.
    LaunchedEffect(model) {
        while (true) {
            delay(30_000)
            if (model.isOfAnotherDay) model.open()
        }
    }

    // A goal set there counts here at once.
    if (goalSetup) {
        val done = { goalSetup = false; scope.launch { model.open() }; Unit }
        BackHandler(onBack = done)
        ForgeFoodSetupPage(onDone = done)
        return
    }
    if (goalSettings) {
        val done = { goalSettings = false; scope.launch { model.open() }; Unit }
        BackHandler(onBack = done)
        ForgeFoodDataPage(onBack = done, onSetup = { goalSettings = false; goalSetup = true })
        return
    }

    ForgePlainPage(MoreDest.MealPlan.pageTitle(), onBack) {
        ForgeSegmented(listOf(StudioText.t("Today"), StudioText.t("Tomorrow")), if (model.tomorrow) 1 else 0, Modifier.fillMaxWidth()) { model.show(it == 1) }
        val day = model.day
        val failed: @Composable () -> Unit = {
            ForgeCard(Modifier.fillMaxWidth()) { ForgeStateLine(ForgeShown.Failed { scope.launch { model.open() } }) }
        }
        if (day != null) {
            MealPlanDayCard(model, day, onPlan = { slots -> scope.launch { model.make(slots) } }, onSetGoal = { goalSettings = true },
                            onLeaveOut = { sheet = MealPlanSheet.LeaveOut })
            // What was read before stays; that it could not be read again stands under it.
            if (model.phase == MealPlanModel.Phase.Failed) failed()
            model.items.forEach { item ->
                val id = item.optString("id")
                MealPlanItemCard(model, item, onOpenDish = { sheet = MealPlanSheet.Dish(id) }, onOtherDish = { sheet = MealPlanSheet.Other(id) },
                                 onEat = { scope.launch { if (model.eat(id)) ForgeHaptic.SUCCESS.play(view) } },
                                 onNotEaten = { scope.launch { model.notEaten(item) } }, onRemove = { scope.launch { model.remove(id) } })
            }
            val shopping = pageReady("shoppingList") && model.hasShopping
            ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
                val leftOut = model.leftOut.diets.filter { it.on }.map { it.text } + model.leftOut.foods
                MealPlanLinkRow(StudioText.t("What you leave out"), if (leftOut.isEmpty()) StudioText.t("Nothing so far") else leftOut.joinToString(", ")) {
                    sheet = MealPlanSheet.LeaveOut
                }
                if (shopping) {
                    HubDivider(ForgeMetrics.space4)
                    MealPlanLinkRow(MoreDest.ShoppingList.pageTitle(), StudioText.t("What the planned meals need")) { onOpen(MoreDest.ShoppingList) }
                }
            }
            // Which own dishes were left out, how far the figures can be trusted, allergies, and where the values come from.
            Column(Modifier.padding(horizontal = ForgeMetrics.space1), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                day.str("unknownText")?.let { MealQuiet(it) }
                model.notes.forEach { MealQuiet(it) }
                MealQuiet(StudioText.t("Source: German Nutrient Database (BLS 4.0), Max Rubner-Institut, CC BY 4.0."))
            }
        } else if (model.phase == MealPlanModel.Phase.Loading) {
            ForgePageLoading(cards = 3)
        } else {
            failed()
        }
    }

    when (val shown = sheet) {
        is MealPlanSheet.Dish -> MealDishSheet(model, shown.id) { sheet = null }
        is MealPlanSheet.Other -> MealOtherDishesSheet(model, shown.id) { sheet = null }
        MealPlanSheet.LeaveOut -> MealLeaveOutSheet(model) { sheet = null; scope.launch { model.read() } }
        null -> Unit
    }
}
