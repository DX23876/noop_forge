package com.noop.ui.forge

import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.ExpandMore
import androidx.compose.material.icons.rounded.Remove
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.noop.core.CoreGoals
import com.noop.core.StudioText
import kotlin.math.ceil
import kotlin.math.floor

/** To the next round [step] above or below [shown]. */
internal fun nextStep(shown: Double, step: Double, up: Boolean): Double =
    if (up) (floor(shown / step + 1e-6) + 1) * step else (ceil(shown / step - 1e-6) - 1) * step

/**
 * One question, one picture (iOS `GuidedPeriodGoalSetup.amountStep`): the target large with minus and plus, the last weeks with the
 * target as a line through them, and three levels to tap. [shown] writes a value without its unit, [words] with it;
 * [onType] gets a typed number in the unit shown, with true once the typing is over.
 *
 * Analysis migration required: no.
 */
@Composable
internal fun GoalAmountCard(value: Double, unitLine: String, amount: CoreGoals.Amount?, week: Boolean, level: Int, tint: Color, canDown: Boolean,
                            canUp: Boolean, shown: (Double) -> String, words: (Double) -> String, onStep: (Boolean) -> Unit,
                            onLevel: (Int, Double) -> Unit, decimals: Boolean, onType: (Double, Boolean) -> Unit) {
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(Modifier.fillMaxWidth().padding(vertical = 4.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                RoundStep(Icons.Rounded.Remove, StudioText.t("Less"), canDown, tint) { onStep(false) }
                Column(Modifier.weight(1f).semantics(mergeDescendants = true) {}, horizontalAlignment = Alignment.CenterHorizontally) {
                    TargetNumber(shown(value), decimals, onType)
                    Text(unitLine, style = Forge.type.subhead, color = Forge.colors.textSecondary, textAlign = TextAlign.Center)
                }
                RoundStep(Icons.Rounded.Add, StudioText.t("More"), canUp, tint) { onStep(true) }
            }
            if (amount != null && amount.history.isNotEmpty()) AmountHistory(amount, value, week, tint, words)
            val levels = listOfNotNull(amount?.easy, amount?.recommended, amount?.ambitious)
            if (levels.size == 3) {
                val names = listOf(StudioText.t("Easy"), StudioText.t("Recommended"), StudioText.t("Ambitious"))
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    levels.forEachIndexed { i, target ->
                        val on = level == i
                        Column(Modifier.weight(1f).clip(RoundedCornerShape(ForgeMetrics.groupedRadius))
                                .background(if (on) tint.copy(alpha = 0.2f) else Forge.colors.inset)
                                .clickable(role = Role.RadioButton) { onLevel(i, target) }
                                .semantics(mergeDescendants = true) { selected = on }
                                .padding(vertical = 12.dp, horizontal = 4.dp),
                            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text(names[i], style = Forge.type.caption, color = if (on) Forge.colors.text else Forge.colors.textSecondary, maxLines = 1)
                            Text(shown(target), style = Forge.type.headline, color = Forge.colors.text, maxLines = 1)
                        }
                    }
                }
            } else if (amount != null) {
                val period = if (week) StudioText.t("weeks") else StudioText.t("months")
                Text(StudioText.t("Not enough history yet to recommend a value. After two %@ Forge will suggest one.", period),
                     Modifier.fillMaxWidth(), style = Forge.type.footnote, color = Forge.colors.textSecondary, textAlign = TextAlign.Center)
            }
        }
    }
}

/** A typed number with comma or point; null while it is none (`GoalFormat.typed`). */
internal fun typedAmount(text: String, decimals: Boolean): Double? {
    var latin = text.trim().map { if (it.isDigit()) Character.digit(it, 10).digitToChar() else it }.joinToString("")
    // "1,500" or "1.500" is fifteen hundred where only whole numbers are asked for.
    if (!decimals && Regex("^[0-9]{1,3}([.,'’\\s][0-9]{3})+$").matches(latin)) latin = latin.filter { it in '0'..'9' }
    val value = latin.replace(',', '.').replace('٫', '.').toDoubleOrNull()?.takeIf { it.isFinite() && it > 0 } ?: return null
    return if (decimals) Math.round(value * 10) / 10.0 else Math.round(value).toDouble()
}

/** The large number; a tap turns it into a field, with the old number behind it until something is typed. */
@Composable
private fun TargetNumber(shown: String, decimals: Boolean, onType: (Double, Boolean) -> Unit) {
    var typing by remember { mutableStateOf(false) }
    var focused by remember { mutableStateOf(false) }
    var text by remember { mutableStateOf("") }
    val focus = remember { FocusRequester() }
    val keys = LocalFocusManager.current
    val style = forgeFigureStyle(56f).copy(fontWeight = FontWeight.Bold, color = Forge.colors.text, textAlign = TextAlign.Center)
    if (!typing) {
        Text(shown, style = style, maxLines = 1, softWrap = false, modifier = Modifier.clickable(role = Role.Button, onClickLabel = StudioText.t("Target value")) {
            text = ""
            typing = true
        })
        return
    }
    LaunchedEffect(Unit) { focus.requestFocus() }
    BasicTextField(text, { next ->
        if (next.length <= 7 && next.all { it.isDigit() || (decimals && (it == '.' || it == ',')) }) {
            text = next
            typedAmount(next, decimals)?.let { onType(it, false) }
        }
    }, Modifier.fillMaxWidth().focusRequester(focus).onFocusChanged {
        if (focused && !it.isFocused) {
            typedAmount(text, decimals)?.let { typed -> onType(typed, true) }
            typing = false
        }
        focused = it.isFocused
    }, singleLine = true, textStyle = style, cursorBrush = SolidColor(Forge.colors.text),
        keyboardOptions = KeyboardOptions(keyboardType = if (decimals) KeyboardType.Decimal else KeyboardType.Number, imeAction = ImeAction.Done),
        keyboardActions = KeyboardActions(onDone = { keys.clearFocus() }),
        decorationBox = { field ->
            Box(contentAlignment = Alignment.Center) {
                if (text.isEmpty()) Text(shown, style = style, color = Forge.colors.textTertiary, maxLines = 1, softWrap = false)
                field()
            }
        })
}

@Composable
private fun RoundStep(icon: ImageVector, label: String, enabled: Boolean, tint: Color, onClick: () -> Unit) {
    Box(Modifier.size(52.dp).alpha(if (enabled) 1f else 0.4f).clip(CircleShape).background(tint.copy(alpha = 0.15f))
            .clickable(enabled = enabled, role = Role.Button, onClickLabel = label, onClick = onClick),
        contentAlignment = Alignment.Center) {
        Icon(icon, contentDescription = label, tint = tint, modifier = Modifier.size(24.dp))
    }
}

/** The last finished weeks or months as columns, the target as a line through them: how often it would have been reached. */
@Composable
private fun AmountHistory(amount: CoreGoals.Amount, target: Double, week: Boolean, tint: Color, words: (Double) -> String) {
    val values = amount.history
    val top = maxOf(target * 1.2, values.max(), 0.0001)
    val hits = values.count { it >= target - 1e-9 }
    val tall = 104.dp
    Column(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, horizontalAlignment = Alignment.CenterHorizontally,
           verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Box(Modifier.fillMaxWidth().height(tall), contentAlignment = Alignment.BottomStart) {
            Row(Modifier.fillMaxWidth().fillMaxHeight(), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.Bottom) {
                values.forEach { v ->
                    Box(Modifier.weight(1f).height((tall * (v / top).toFloat()).coerceAtLeast(4.dp)).clip(RoundedCornerShape(ForgeMetrics.space1))
                            .background(if (v >= target - 1e-9) tint else Forge.colors.textTertiary.copy(alpha = 0.3f)))
                }
            }
            Box(Modifier.offset(y = -tall * (target / top).toFloat()).fillMaxWidth().height(1.5.dp).background(Forge.colors.text))
        }
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(StudioText.t("Reached in %lld of your last %lld", hits, values.size), style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold),
                 color = Forge.colors.text, textAlign = TextAlign.Center)
            amount.usual?.let {
                val period = if (week) StudioText.t("weeks") else StudioText.t("months")
                Text(StudioText.t("Your last %lld %@: usually %@", values.size, period, words(it)), style = Forge.type.caption,
                     color = Forge.colors.textSecondary, textAlign = TextAlign.Center)
            }
        }
    }
}

/** Which of the minute goals: the one chosen, its line, and a menu with the others. [kinds] are id, name and line. */
@Composable
internal fun MinuteKindRow(kinds: List<Triple<String, String, String>>, metric: String, tint: Color, onPick: (String) -> Unit) {
    var open by remember { mutableStateOf(false) }
    val current = kinds.firstOrNull { it.first == metric } ?: return
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(StudioText.t("Which minutes count?"), Modifier.weight(1f), style = Forge.type.footnote, color = Forge.colors.text)
            Box {
                Row(Modifier.clickable(role = Role.DropdownList) { open = true }.padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(current.second, style = Forge.type.subhead, color = tint)
                    Icon(Icons.Rounded.ExpandMore, contentDescription = null, tint = tint, modifier = Modifier.size(20.dp))
                }
                DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
                    kinds.forEach { (id, name, _) ->
                        DropdownMenuItem(text = { Text(name, style = Forge.type.body, color = Forge.colors.text) },
                                         onClick = { open = false; if (id != metric) onPick(id) })
                    }
                }
            }
        }
        Text(current.third, style = Forge.type.caption, color = Forge.colors.textSecondary)
    }
}

/** The sports that count, as chips; none chosen means all of them. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun GoalSportChips(choices: List<Pair<String, String>>, chosen: List<String>, tint: Color, onChange: (List<String>) -> Unit) {
    var typing by remember { mutableStateOf(false) }
    var text by remember { mutableStateOf("") }
    Column(Modifier.fillMaxWidth().animateContentSize(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(StudioText.t("Which sports count?"), style = Forge.type.footnote, color = Forge.colors.text)
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            SportChip(StudioText.t("All sports"), chosen.isEmpty(), tint) { onChange(emptyList()) }
            choices.forEach { (id, name) ->
                val on = id in chosen
                SportChip(name, on, tint) { onChange(if (on) chosen - id else chosen + id) }
            }
            SportChip(StudioText.t("Other…"), false, tint) { typing = true }
        }
        if (typing) {
            OutlinedTextField(text, { text = it }, Modifier.fillMaxWidth(), singleLine = true, placeholder = { Text(StudioText.t("Sport, e.g. Running")) },
                              keyboardActions = KeyboardActions(onAny = {
                                  val typed = text.split(",").map { it.trim() }.filter { it.isNotEmpty() && it !in chosen }
                                  typing = false
                                  text = ""
                                  if (typed.isNotEmpty()) onChange(chosen + typed)
                              }))
        }
    }
}

@Composable
private fun SportChip(title: String, on: Boolean, tint: Color, onClick: () -> Unit) {
    Text(title, style = Forge.type.footnote.copy(fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal),
         color = if (on) Forge.colors.text else Forge.colors.textSecondary,
         modifier = Modifier.clip(CircleShape).background(if (on) tint.copy(alpha = 0.2f) else Forge.colors.inset)
             .clickable(role = Role.Checkbox, onClick = onClick).semantics { selected = on }.padding(horizontal = 12.dp, vertical = 8.dp))
}
