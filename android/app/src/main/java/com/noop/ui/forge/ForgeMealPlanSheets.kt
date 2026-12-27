package com.noop.ui.forge

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Remove
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.noop.core.CoreStudio.dbl
import com.noop.core.CoreStudio.objects
import com.noop.core.CoreStudio.str
import com.noop.core.CoreStudio.strings
import com.noop.core.StudioText
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import org.json.JSONObject

/** A sheet above the plan: its title with the word that closes it, and what it holds. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun MealSheet(title: String, close: String, onDismiss: () -> Unit, onClose: () -> Unit = onDismiss, content: @Composable ColumnScope.() -> Unit) {
    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
                     containerColor = Forge.colors.canvas) {
        Column(Modifier.fillMaxWidth().forgeSheetGlow().imePadding().verticalScroll(rememberScrollState())
                   .padding(horizontal = ForgeMetrics.space5).padding(bottom = ForgeMetrics.space8),
               verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space4)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(title, Modifier.weight(1f).semantics { heading() }, style = Forge.type.title2, color = Forge.colors.text)
                TextButton(onClick = onClose) { Text(close, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.nutritionInk) }
            }
            content()
        }
    }
}

@Composable
private fun MealBlock(title: String?, content: @Composable ColumnScope.() -> Unit) = ForgeCard(Modifier.fillMaxWidth(), contentPadding = ForgeMetrics.space4) {
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        title?.let { Text(it, Modifier.semantics { heading() }, style = Forge.type.headline, color = Forge.colors.text) }
        content()
    }
}

/**
 * A planned dish opened (iOS `MealDishSheet`): how much of it, what goes in, how it is made, and the way to take it off the plan. The
 * amounts follow the portions and the wearer's units.
 */
@Composable
internal fun MealDishSheet(model: MealPlanModel, id: String, onDismiss: () -> Unit) {
    val scope = rememberCoroutineScope()
    val item = model.items.firstOrNull { it.optString("id") == id }
    val dish = item?.optJSONObject("dish")
    // The meal is gone from the plan, or its dish is: nothing is left to show here.
    LaunchedEffect(dish == null) { if (dish == null) onDismiss() }
    if (item == null || dish == null) return
    MealSheet(mealName(item.optString("slot")), StudioText.t("Done"), onDismiss) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            foodMotifDrawable(dish.str("motif"))?.let { MealPicture(it, 160) }
            Text(dish.optString("name"), Modifier.semantics { heading() }, style = Forge.type.title1, color = Forge.colors.text)
            Text(listOfNotNull(dish.str("sourceText"), dish.str("minutesText")).joinToString(" · "), style = Forge.type.body, color = Forge.colors.textSecondary)
        }
        MealBlock(null) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                Text(dish.optString("servingsText"), Modifier.weight(1f), style = Forge.type.headline, color = Forge.colors.text)
                val servings = dish.dbl("servings") ?: 1.0
                StepButton(Icons.Rounded.Remove, StudioText.t("A quarter portion less"), servings > 0.25) { scope.launch { model.stepServings(item, -0.25) } }
                StepButton(Icons.Rounded.Add, StudioText.t("A quarter portion more"), servings < 10) { scope.launch { model.stepServings(item, 0.25) } }
            }
            Text(StudioText.t("%@ kcal · %@ g protein", kcalText(dish.dbl("kcal")), gramsText(dish.dbl("proteinG"))), style = Forge.type.body, color = Forge.colors.text)
            MealQuiet(StudioText.t("%@ g carbs · %@ g fat", gramsText(dish.dbl("carbsG")), gramsText(dish.dbl("fatG"))))
            model.refusal?.takeIf { it.item == id }?.let { MealNote(it.text) }
        }
        MealBlock(StudioText.t("Ingredients")) {
            dish.optJSONArray("ingredients").objects().forEach { one ->
                Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                    Text(one.optString("name"), Modifier.weight(1f).alignByBaseline(), style = Forge.type.body, color = Forge.colors.text)
                    Text(one.optString("amount"), Modifier.widthIn(max = 160.dp).alignByBaseline(), style = Forge.type.body, color = Forge.colors.textSecondary,
                         textAlign = TextAlign.End)
                }
            }
        }
        val steps = dish.optJSONArray("steps").strings()
        if (steps.isNotEmpty()) MealBlock(StudioText.t("How to make it")) {
            steps.forEachIndexed { i, step ->
                Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                    Text((i + 1).toString(), Modifier.widthIn(min = 16.dp).alignByBaseline(), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.nutritionInk)
                    Text(step, Modifier.weight(1f).alignByBaseline(), style = Forge.type.body, color = Forge.colors.text)
                }
            }
        }
        Box(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(enabled = !model.busy, role = Role.Button) { scope.launch { model.remove(id) } },
            contentAlignment = Alignment.Center) {
            Text(StudioText.t("Take it off the plan"), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = ForgeTokens.Color.systemRed.resolve())
        }
    }
}

@Composable
private fun StepButton(icon: ImageVector, label: String, enabled: Boolean, onClick: () -> Unit) {
    IconButton(onClick = onClick, enabled = enabled) {
        Box(Modifier.size(36.dp).clip(CircleShape).background(Forge.colors.inset), contentAlignment = Alignment.Center) {
            Icon(icon, label, tint = if (enabled) Forge.colors.text else Forge.colors.textTertiary, modifier = Modifier.size(20.dp))
        }
    }
}

/** Other dishes for one planned meal (iOS `MealOtherDishesSheet`), the best one first, each in the portion that suits the rest of the day. */
@Composable
internal fun MealOtherDishesSheet(model: MealPlanModel, id: String, onDismiss: () -> Unit) {
    val scope = rememberCoroutineScope()
    var phase by remember { mutableStateOf(MealPlanModel.Phase.Loading) }
    var dishes by remember { mutableStateOf<List<JSONObject>>(emptyList()) }
    var reads by remember { mutableIntStateOf(0) }
    LaunchedEffect(id, reads) {
        phase = MealPlanModel.Phase.Loading
        val found = model.alternatives(id)
        dishes = found ?: emptyList()
        phase = if (found == null) MealPlanModel.Phase.Failed else MealPlanModel.Phase.Ready
    }
    MealSheet(StudioText.t("Another dish"), StudioText.t("Cancel"), onDismiss) {
        if (phase == MealPlanModel.Phase.Ready && dishes.isNotEmpty()) ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
            dishes.forEachIndexed { i, dish ->
                if (i > 0) HubDivider(84.dp)
                Row(Modifier.fillMaxWidth().clickable(enabled = !model.busy, role = Role.Button) { scope.launch { model.swap(id, dish); onDismiss() } }
                        .padding(horizontal = ForgeMetrics.space4, vertical = ForgeMetrics.space3),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                    FoodThumb(dish.str("motif"), 56.dp)
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                        Text(dish.optString("name"), style = Forge.type.headline, color = Forge.colors.text)
                        MealQuiet(mealFacts(dish))
                        if (dish.str("source") != "recipe") MealQuiet(dish.optString("sourceText"))
                    }
                }
            }
        } else ForgeCard(Modifier.fillMaxWidth(), contentPadding = ForgeMetrics.space4) {
            ForgeStateLine(when (phase) {
                MealPlanModel.Phase.Loading -> ForgeShown.Loading(4)
                MealPlanModel.Phase.Failed -> ForgeShown.Failed { reads++ }
                MealPlanModel.Phase.Ready -> ForgeShown.Empty(StudioText.t("No other dish suits this meal and what you leave out."))
            })
        }
    }
}

/**
 * What the wearer does not eat (iOS `MealLeaveOutSheet`): the usual groups and single foods in their own words. A word no food goes by
 * is said, since it leaves nothing out. Kept on this phone.
 */
@Composable
internal fun MealLeaveOutSheet(model: MealPlanModel, onDismiss: () -> Unit) {
    val scope = rememberCoroutineScope()
    var word by remember { mutableStateOf("") }
    val left = model.leftOut
    // The word stays in the field until it is kept.
    suspend fun keepWord(): Boolean {
        val typed = word.trim()
        if (typed.isEmpty()) return true
        val now = model.leftOut
        if (typed in now.foods) { word = ""; return true }
        return model.leaveOut(now.diets, now.foods + typed).also { if (it) word = "" }
    }
    // A word typed but not added yet counts too: leaving it unsaid could put it on somebody's plate.
    fun finish() { scope.launch { if (keepWord()) onDismiss() } }

    MealSheet(StudioText.t("What you leave out"), StudioText.t("Done"), onDismiss, onClose = ::finish) {
        ForgeCard(Modifier.fillMaxWidth(), contentPadding = ForgeMetrics.space4) {
            left.diets.forEach { diet ->
                ForgeToggleRow(diet.text, null, diet.on) { on ->
                    scope.launch(Dispatchers.Main.immediate) { model.leaveOut(model.leftOut.diets.map { if (it.id == diet.id) it.copy(on = on) else it }, model.leftOut.foods) }
                }
            }
        }
        left.planText?.let { MealQuiet(it) }
        MealBlock(StudioText.t("Single foods")) {
            left.foods.forEach { food ->
                Column {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(food, Modifier.weight(1f), style = Forge.type.body, color = Forge.colors.text)
                        IconButton(onClick = { scope.launch(Dispatchers.Main.immediate) { model.leaveOut(model.leftOut.diets, model.leftOut.foods - food) } }) {
                            Icon(Icons.Rounded.Close, StudioText.t("Remove %@", food), tint = Forge.colors.textSecondary)
                        }
                    }
                    left.unmatched[food]?.let { MealNote(it) }
                }
            }
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                OutlinedTextField(word, { word = it }, Modifier.weight(1f), singleLine = true,
                                  placeholder = { Text(StudioText.t("A food, for example mushrooms")) },
                                  keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
                                  keyboardActions = KeyboardActions(onDone = { scope.launch { keepWord() } }))
                TextButton(onClick = { scope.launch { keepWord() } }, enabled = word.isNotBlank()) {
                    Text(StudioText.t("Add"), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.nutritionInk)
                }
            }
        }
        model.refusal?.takeIf { it.item == null }?.let { MealNote(it.text) }
        if (left.allergyText.isNotEmpty()) MealQuiet(left.allergyText)
        MealQuiet(StudioText.t("This stays on your phone."))
    }
}
