package com.noop.ui.forge

import androidx.annotation.DrawableRes
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.CoreStudio.dbl
import com.noop.core.CoreStudio.str
import com.noop.core.CoreStudio.strings
import com.noop.core.StudioText
import org.json.JSONObject

/** The one thing to do on the page, in Nutrition's solid sand (iOS `MealMainButton`). Every other button stays quiet. */
@Composable
internal fun MealMainButton(title: String, busy: Boolean = false, onClick: () -> Unit) {
    val shape = RoundedCornerShape(ForgeMetrics.buttonRadius)
    Box(Modifier.fillMaxWidth().heightIn(min = 48.dp).alpha(if (busy) 0.6f else 1f).clip(shape).background(Forge.colors.nutritionAccent)
            .clickable(enabled = !busy, role = Role.Button, onClick = onClick).padding(horizontal = 20.dp, vertical = ForgeMetrics.space2),
        contentAlignment = Alignment.Center) {
        Text(title, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.onNutritionAccent, textAlign = TextAlign.Center)
    }
}

/** A dish's still life or a page's picture; decorative. */
@Composable
internal fun MealPicture(@DrawableRes res: Int, height: Int = 150) {
    Image(painterResource(res), contentDescription = null, contentScale = ContentScale.Crop,
          modifier = Modifier.fillMaxWidth().height(height.dp).clip(RoundedCornerShape(ForgeMetrics.innerRadius)))
}

/** Something that needs the wearer's eye (iOS `MealNote`): a dish that is gone, one that holds something left out, a change not made. */
@Composable
internal fun MealNote(text: String) = MarkedNote(text, warning = true)

/**
 * Eaten and planned against the day's goal (iOS `MealPlanBar`). A day above its goal fills the bar and a line marks where the goal
 * lies: no warning colour, one day decides nothing.
 */
@Composable
private fun MealPlanBar(eaten: Double, planned: Double, goal: Double) {
    val full = maxOf(goal, eaten + planned, 1.0)
    val ink = Forge.colors.nutritionInk; val mark = Forge.colors.text
    Box(Modifier.fillMaxWidth().height(10.dp).clearAndSetSemantics {}.clip(RoundedCornerShape(50)).background(Forge.colors.inset).drawBehind {
        val one = (eaten / full).toFloat() * size.width; val two = (planned / full).toFloat() * size.width
        drawRect(ink, size = Size(one, size.height))
        drawRect(ink.copy(alpha = 0.4f), topLeft = Offset(one, 0f), size = Size(two, size.height))
        if (eaten + planned > goal) {
            val at = (goal / full).toFloat() * size.width
            drawRect(mark, topLeft = Offset(at - 1.dp.toPx(), 0f), size = Size(2.dp.toPx(), size.height))
        }
    })
}

/**
 * How the day stands (iOS `MealPlanDayCard`): what is eaten and planned against the goal, the day's own sentence and the one step that
 * helps now. Every state of the core has its own way on.
 */
@Composable
internal fun MealPlanDayCard(model: MealPlanModel, day: JSONObject, onPlan: (List<String>?) -> Unit, onSetGoal: () -> Unit, onLeaveOut: () -> Unit) {
    val state = day.optString("state")
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = ForgeMetrics.space4) {
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            if (state == "empty") MealPicture(R.drawable.msg_mealplan_fridge)
            // Told calmly where no plan is made at all: no figures beside a fasting day or a missing goal.
            val goal = day.dbl("goalKcal")
            if (goal != null && state != "fastingDay") MealPlanFigures(day, goal)
            Text(day.optString("stateText"), style = Forge.type.body, color = Forge.colors.text)
            if (state == "empty") MealQuiet(StudioText.t("Forge picks dishes that fill what your goal leaves. Your own dishes come first."))
            day.str("liftedText")?.let { MealQuiet(it) }
            val tint = Forge.colors.nutritionInk
            when (state) {
                "empty" -> MealMainButton(StudioText.t("Plan it"), model.busy) { onPlan(null) }
                "nothingSuits" -> ForgeCardButtons(StudioText.t("What you leave out"), tint = tint, onFirst = onLeaveOut)
                "noGoal" -> MealMainButton(StudioText.t("Set a goal"), onClick = onSetGoal)
                "noFoodTable" -> ForgeCardButtons(StudioText.t("Try again"), tint = tint, busy = model.busy, onFirst = { onPlan(null) })
                "dayOver", "mealsEaten" -> Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                    val meals = day.optJSONArray("pickable").strings()
                    if (meals.isNotEmpty()) ForgeCardButtons(mealName(meals[0]), meals.getOrNull(1)?.let { mealName(it) }, tint = tint, busy = model.busy,
                                                            onSecond = { onPlan(listOf(meals[1])) }, onFirst = { onPlan(listOf(meals[0])) })
                    if (!model.tomorrow) MealMainButton(StudioText.t("Plan tomorrow")) { model.show(tomorrow = true) }
                }
                else -> if (day.optBoolean("replans")) ForgeCardButtons(StudioText.t("Plan again"), tint = tint, busy = model.busy, onFirst = { onPlan(null) })
            }
            model.sameText?.let { MealQuiet(it) }
            model.refusal?.takeIf { it.item == null }?.let { MealNote(it.text) }
        }
    }
}

@Composable
internal fun MealQuiet(text: String, modifier: Modifier = Modifier) = Text(text, modifier, style = Forge.type.footnote, color = Forge.colors.textSecondary)

/** "1,850 of 2,300 kcal", the bar and what of it is eaten and what is planned. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun MealPlanFigures(day: JSONObject, goal: Double) {
    val eaten = day.optJSONObject("eaten") ?: JSONObject(); val planned = day.optJSONObject("planned") ?: JSONObject()
    val eatenKcal = eaten.dbl("kcal") ?: 0.0; val plannedKcal = planned.dbl("kcal") ?: 0.0
    Column(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(kcalText(eatenKcal + plannedKcal), Modifier.alignByBaseline(), style = forgeFigureStyle(34f), color = Forge.colors.text)
            Text(StudioText.t("of %@ kcal", kcalText(goal)), Modifier.alignByBaseline(), style = Forge.type.body, color = Forge.colors.textSecondary)
        }
        MealPlanBar(eatenKcal, plannedKcal, goal)
        MealQuiet(StudioText.t("%@ kcal eaten, %@ kcal planned", kcalText(eatenKcal), kcalText(plannedKcal)))
        val protein = day.dbl("goalProteinG") ?: 0.0
        if (protein > 0) MealQuiet(StudioText.t("Protein: %@ of %@ g", wholeGrams((eaten.dbl("proteinG") ?: 0.0) + (planned.dbl("proteinG") ?: 0.0)), wholeGrams(protein)))
    }
}

private fun wholeGrams(value: Double): String = gramsText(Math.rint(value))

/** "1 portion · 540 kcal · 32 g protein", the same on the card, in the dish and among the other dishes (iOS `MealPlanFacts`). */
internal fun mealFacts(dish: JSONObject): String =
    dish.optString("servingsText") + " · " + StudioText.t("%@ kcal · %@ g protein", kcalText(dish.dbl("kcal")), gramsText(dish.dbl("proteinG")))

/**
 * One planned meal (iOS `MealPlanItemCard`): what it is, when, and the tap that logs it. The dish itself opens with a tap on its
 * picture and name.
 */
@Composable
internal fun MealPlanItemCard(model: MealPlanModel, item: JSONObject, onOpenDish: () -> Unit, onOtherDish: () -> Unit, onEat: () -> Unit,
                              onNotEaten: () -> Unit, onRemove: () -> Unit) {
    val id = item.optString("id"); val meal = mealName(item.optString("slot")); val name = item.optString("name")
    val tint = Forge.colors.nutritionInk
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = ForgeMetrics.space4) {
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            if (item.optBoolean("eaten")) {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                    Icon(Icons.Rounded.Check, contentDescription = null, tint = tint, modifier = Modifier.size(28.dp).padding(2.dp))
                    Column(Modifier.weight(1f).semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        MealQuiet(StudioText.t("%@, eaten", meal))
                        Text(name, style = Forge.type.body, color = Forge.colors.text)
                    }
                    Box(Modifier.heightIn(min = 48.dp).clickable(enabled = !model.busy, role = Role.Button,
                                                                 onClickLabel = StudioText.t("Takes the meal out of your food log"), onClick = onNotEaten)
                            .padding(horizontal = ForgeMetrics.space2), contentAlignment = Alignment.Center) {
                        Text(StudioText.t("Undo"), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = tint)
                    }
                }
            } else {
                val dish = item.optJSONObject("dish")
                Row(Modifier.fillMaxWidth().then(if (dish == null) Modifier else Modifier.clickable(role = Role.Button,
                        onClickLabel = StudioText.t("Shows the ingredients and the steps"), onClick = onOpenDish)).semantics(mergeDescendants = true) {},
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    FoodThumb(dish?.str("motif"), 64.dp)
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                        MealQuiet(StudioText.t("%@, around %@", meal, item.optString("timeText")))
                        Text(name, style = Forge.type.headline, color = Forge.colors.text)
                        dish?.let { MealQuiet(mealFacts(it)) }
                    }
                    if (dish != null) Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, contentDescription = null, tint = Forge.colors.textTertiary)
                }
                item.str("goneText")?.let { MealNote(it) }
                item.str("conflictText")?.let { MealNote(it) }
                val other = StudioText.t("Another dish"); val ate = StudioText.t("Ate it")
                when {
                    dish == null -> ForgeCardButtons(other, StudioText.t("Remove"), tint = tint, busy = model.busy, onSecond = onRemove, onFirst = onOtherDish)
                    model.tomorrow -> ForgeCardButtons(other, tint = tint, busy = model.busy, onFirst = onOtherDish)
                    item.str("conflict") == "holds" -> ForgeCardButtons(other, ate, tint = tint, busy = model.busy, onSecond = onEat, onFirst = onOtherDish)
                    model.nextId == id -> Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                        MealMainButton(ate, model.busy, onEat)
                        Box(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(enabled = !model.busy, role = Role.Button, onClick = onOtherDish),
                            contentAlignment = Alignment.Center) {
                            Text(other, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = tint)
                        }
                    }
                    else -> ForgeCardButtons(ate, other, tint = tint, busy = model.busy, onSecond = onOtherDish, onFirst = onEat)
                }
            }
            model.refusal?.takeIf { it.item == id }?.let { MealNote(it.text) }
        }
    }
}

/** A row that leads on (iOS `MealPlanRowLabel`): its name, what stands behind it and the arrow. */
@Composable
internal fun MealPlanLinkRow(title: String, detail: String, onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = ForgeMetrics.space4, vertical = ForgeMetrics.space3),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
            MealQuiet(detail)
        }
        Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, contentDescription = null, tint = Forge.colors.textTertiary)
    }
}
