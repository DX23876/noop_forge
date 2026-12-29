package com.noop.ui.forge

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.RadioButtonUnchecked
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.LifecycleResumeEffect
import com.noop.R
import com.noop.core.CoreMealPlan
import com.noop.core.CoreStudio.objects
import com.noop.core.CoreStudio.str
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import com.noop.ui.logicalDayNow
import kotlinx.coroutines.launch
import org.json.JSONObject

/**
 * What the planned meals of today and tomorrow need (iOS `ForgeShoppingListPage`), by kind of food and in the wearer's units. A tick
 * keeps until the list needs more of it.
 *
 * Analysis migration required: no.
 */
@Suppress("UNUSED_PARAMETER")
@Composable
internal fun ForgeShoppingListPage(viewModel: AppViewModel, onBack: () -> Unit, onOpen: (MoreDest) -> Unit) {
    val context = LocalContext.current; val view = LocalView.current
    val scope = rememberCoroutineScope()
    var phase by remember { mutableStateOf(MealPlanModel.Phase.Loading) }
    var list by remember { mutableStateOf<JSONObject?>(null) }
    // A tick that was not written: the line shows what the store holds, and the page says so.
    var notKept by remember { mutableStateOf(false) }

    suspend fun read() {
        val day = logicalDayNow()
        val answer = CoreMealPlan.shopping(context, day.toString(), day.plusDays(1).toString())
        answer.json?.let { list = it }
        phase = if (answer.json == null) MealPlanModel.Phase.Failed else MealPlanModel.Phase.Ready
    }
    fun tick(need: JSONObject) {
        scope.launch {
            val day = logicalDayNow()
            val answer = CoreMealPlan.tick(context, need.optString("id"), !need.optBoolean("ticked"), day.toString(), day.plusDays(1).toString())
            notKept = answer.json == null
            answer.json?.let { list = it; ForgeHaptic.SELECTION.play(view) }
        }
    }
    LifecycleResumeEffect(Unit) {
        scope.launch { read() }
        onPauseOrDispose { }
    }

    val needs = list?.optJSONArray("items").objects()
    val failed: @Composable () -> Unit = { ForgeCard(Modifier.fillMaxWidth()) { ForgeStateLine(ForgeShown.Failed { scope.launch { read() } }) } }
    ForgePlainPage(MoreDest.ShoppingList.pageTitle(), onBack) {
        if (needs.isEmpty()) {
            when (phase) {
                MealPlanModel.Phase.Loading -> ForgePageLoading(cards = 3)
                MealPlanModel.Phase.Failed -> failed()
                MealPlanModel.Phase.Ready -> ForgeCard(Modifier.fillMaxWidth(), contentPadding = ForgeMetrics.space4) {
                    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                        MealPicture(R.drawable.msg_mealplan_pot)
                        Text(StudioText.t("Nothing to buy. The list fills itself from the meals you plan."), style = Forge.type.body, color = Forge.colors.text)
                        if (pageReady("mealPlan")) ForgeTextAction(MoreDest.MealPlan.pageTitle(), tint = Forge.colors.nutritionInk) { onOpen(MoreDest.MealPlan) }
                    }
                }
            }
        } else {
            val headline = if (needs.all { it.optBoolean("ticked") }) StudioText.t("Everything is ticked.") else StudioText.t("For the meals planned today and tomorrow.")
            Text(headline, style = Forge.type.body, color = Forge.sceneInk.secondary)
            // In the order the core lists them.
            needs.groupBy { it.str("motif") }.forEach { (motif, group) -> ShoppingGroupCard(motif, group, ::tick) }
            if (notKept) MealNote(StudioText.t("This could not be saved. Try again."))
            if (phase == MealPlanModel.Phase.Failed) failed()
            list?.str("noteText")?.let { MealQuiet(it, Modifier.padding(horizontal = ForgeMetrics.space1)) }
        }
    }
}

/** One kind of food: its picture and name, and a line to tick for each thing. */
@Composable
private fun ShoppingGroupCard(motif: String?, needs: List<JSONObject>, onTick: (JSONObject) -> Unit) {
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        Row(Modifier.fillMaxWidth().padding(horizontal = ForgeMetrics.space4).padding(top = 14.dp, bottom = 6.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            FoodThumb(motif, 40.dp)
            Text(foodMotifName(motif), Modifier.weight(1f).semantics { heading() }, style = Forge.type.headline, color = Forge.colors.text)
        }
        needs.forEach { need ->
            val ticked = need.optBoolean("ticked")
            Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).toggleable(ticked, role = Role.Checkbox) { onTick(need) }
                    .padding(horizontal = ForgeMetrics.space4, vertical = ForgeMetrics.space2),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                Row(Modifier.widthIn(min = 40.dp), horizontalArrangement = Arrangement.Center) {
                    Icon(if (ticked) Icons.Rounded.CheckCircle else Icons.Rounded.RadioButtonUnchecked, contentDescription = null,
                         tint = if (ticked) Forge.colors.nutritionInk else Forge.colors.textTertiary, modifier = Modifier.size(24.dp))
                }
                Text(need.optString("name"), Modifier.weight(1f), style = Forge.type.body.copy(textDecoration = if (ticked) TextDecoration.LineThrough else null),
                     color = if (ticked) Forge.colors.textSecondary else Forge.colors.text)
                Text(need.optString("amount"), Modifier.widthIn(max = 160.dp), style = Forge.type.body, color = Forge.colors.textSecondary, textAlign = TextAlign.End)
            }
        }
        Row(Modifier.padding(bottom = ForgeMetrics.space2)) {}
    }
}

/** A food group's everyday name (iOS `FoodText.motif`). */
private fun foodMotifName(motif: String?): String = StudioText.t(when (motif) {
    "bread" -> "Bread"
    "grains" -> "Grains"
    "fruit" -> "Fruit"
    "vegetables" -> "Vegetables"
    "legumes" -> "Pulses and nuts"
    "dairy" -> "Dairy"
    "eggs" -> "Eggs"
    "fish" -> "Fish"
    "meat" -> "Red meat"
    "poultry" -> "Poultry"
    "sweets" -> "Sweets"
    "drinks" -> "Sweet drinks"
    "fats" -> "Oils and fats"
    "dishes" -> "Ready meals"
    else -> "Everything else"
})
