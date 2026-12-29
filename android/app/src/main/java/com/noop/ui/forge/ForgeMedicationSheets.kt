package com.noop.ui.forge

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.RemoveCircleOutline
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.noop.core.CoreStudio.str
import com.noop.core.StudioText
import com.noop.ui.Palette
import com.noop.ui.TimeChip
import com.noop.ui.legibleText
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneOffset
import java.time.format.TextStyle
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject

/*
 * The sheets of the medication page, as on the iPhone (`MedicationSheets.swift`).
 * Analysis migration required: no. Presentation only.
 */

/** One medicine: its name, its times, its days. Everything else is there and not asked for. [onSave] and [onDelete] answer with the problem. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun MedicationEditor(medication: JSONObject?, onDismiss: () -> Unit, onDelete: suspend (String) -> String?, onSave: suspend (JSONObject) -> String?) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    fun ints(key: String): List<Int>? = medication?.optJSONArray(key)?.let { a -> List(a.length()) { a.getInt(it) } }
    var name by remember { mutableStateOf(medication?.str("name").orEmpty()) }
    var note by remember { mutableStateOf(medication?.str("note").orEmpty()) }
    var times by remember { mutableStateOf(ints("times") ?: listOf(8 * 60)) }
    var weekdays by remember { mutableStateOf((ints("weekdays") ?: (1..7).toList()).toSet()) }
    var start by remember { mutableStateOf(medication?.str("startDay")?.let(LocalDate::parse) ?: LocalDate.now()) }
    var end by remember { mutableStateOf(medication?.str("endDay")?.let(LocalDate::parse)) }
    var remind by remember { mutableStateOf(medication?.optBoolean("remind") ?: true) }
    var asksDelete by remember { mutableStateOf(false) }
    var problem by remember { mutableStateOf<String?>(null) }

    PrivateSheet(StudioText.t(if (medication == null) "Add a medicine" else "Change"), onDismiss, enabled = name.isNotBlank(), onSave = {
        val entry = JSONObject().put("name", name).put("note", note.ifBlank { null } ?: JSONObject.NULL).put("times", JSONArray(times)).put("weekdays", JSONArray(weekdays.sorted()))
            .put("startDay", start.toString()).put("endDay", end?.toString() ?: JSONObject.NULL).put("remind", remind)
        medication?.str("id")?.let { entry.put("id", it) }
        onSave(entry)
    }) {
        problem?.let { MarkedNote(it, warning = true) }
        Field(StudioText.t("Name"), name, "") { name = it }
        PrivatePart(StudioText.t("Times")) {
            times.forEachIndexed { i, minute ->
                Row(Modifier.fillMaxWidth().heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(StudioText.t("Time"), Modifier.weight(1f), style = Forge.type.body, color = Forge.colors.text)
                    TimeChip(minute, StudioText.t("Time")) { picked -> times = times.toMutableList().also { it[i] = picked } }
                    if (times.size > 1) IconButton(onClick = { times = times.filterIndexed { j, _ -> j != i } }) {
                        Icon(Icons.Rounded.RemoveCircleOutline, StudioText.t("Remove this time"), tint = Forge.colors.textSecondary)
                    }
                }
            }
            ForgeTextAction(StudioText.t("Add a time")) { times = times + 20 * 60 }
        }
        PrivatePart(StudioText.t("Days")) {
            FlowRow(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                weekOrder(context).forEach { day ->
                    val full = weekdayName(context, day, TextStyle.FULL_STANDALONE)
                    Row(Modifier.semantics { contentDescription = full }) {
                        PrivateChip(weekdayName(context, day, TextStyle.SHORT_STANDALONE), day in weekdays) { weekdays = if (day in weekdays) weekdays - day else weekdays + day }
                    }
                }
            }
        }
        PrivatePart(null, foot = StudioText.t("The reminder never says which medicine it is about.")) {
            ForgeToggleRow(StudioText.t("Remind me"), null, remind) { remind = it }
        }
        PrivatePart(null) {
            PrivateDay(StudioText.t("From"), start) { start = it }
            ForgeToggleRow(StudioText.t("It ends on a day"), null, end != null) { on -> end = if (on) maxOf(start, LocalDate.now()) else null }
            end?.let { last -> PrivateDay(StudioText.t("Last day"), last) { end = it } }
        }
        Field(StudioText.t("Note"), note, "") { note = it }
        if (medication != null) ForgeTextAction(StudioText.t("Delete this medicine"), tint = Palette.statusCritical) { asksDelete = true }
    }
    if (asksDelete) PrivateQuestion(StudioText.t("Delete this medicine?"), StudioText.t("Its times and ticks are gone for good. What it wrote in your journal stays there."),
                                    StudioText.t("Delete"), destructive = true, onDismiss = { asksDelete = false }) {
        scope.launch {
            problem = onDelete(medication?.str("id").orEmpty())
            if (problem == null) onDismiss()
        }
    }
}

/** The journal's medicines, each with a time, and the ones that are wanted chosen. */
@Composable
internal fun MedicationTakeOver(words: JSONObject, onDismiss: () -> Unit, onTake: suspend (JSONObject, JSONObject) -> String?) {
    val items = remember { words.optJSONArray("items").jsonItems() }
    var left by remember { mutableStateOf(emptySet<String>()) }
    var times by remember { mutableStateOf(emptyMap<String, Int>()) }
    fun time(found: JSONObject): Int = times[found.getString("behaviourId")] ?: found.optInt("minute", 8 * 60)
    PrivateSheet(words.getString("title"), onDismiss, act = StudioText.t("Add"), enabled = items.any { it.getJSONObject("found").getString("behaviourId") !in left }, onSave = {
        // One after the other; the first that is not saved is said, and those before it stay in the list.
        items.map { it.getJSONObject("found") }.filter { it.getString("behaviourId") !in left }.firstNotNullOfOrNull { found ->
            onTake(found, JSONObject().put("name", found.getString("name")).put("note", found.str("amountText") ?: JSONObject.NULL).put("times", JSONArray(listOf(time(found)))))
        }
    }) {
        ForgeQuietText(words.getString("text"))
        items.forEach { item ->
            val found = item.getJSONObject("found")
            val id = found.getString("behaviourId")
            val wanted = id !in left
            PrivatePart(null, foot = item.str("noTimeText")?.takeIf { wanted }) {
                ForgeToggleRow(listOfNotNull(found.getString("name"), found.str("amountText")).joinToString(", "), item.getString("daysText"), wanted) { left = if (it) left - id else left + id }
                if (wanted) Row(Modifier.fillMaxWidth().heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(StudioText.t("Time"), Modifier.weight(1f), style = Forge.type.body, color = Forge.colors.text)
                    TimeChip(time(found), StudioText.t("Time")) { times = times + (id to it) }
                }
            }
        }
    }
}

/** A day that may lie ahead, opening its picker. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun PrivateDay(label: String, day: LocalDate, onChange: (LocalDate) -> Unit) {
    val context = LocalContext.current
    var picks by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(label, Modifier.weight(1f), style = Forge.type.body, color = Forge.colors.text)
        Text(PrivateFormat.day(context, day), style = Forge.type.bodyNumber, color = Forge.colors.accent.legibleText(),
             modifier = Modifier.clip(RoundedCornerShape(ForgeMetrics.space2)).background(Forge.colors.inset).clickable(role = Role.Button) { picks = true }
                 .padding(horizontal = 12.dp, vertical = 8.dp))
    }
    if (picks) {
        val state = rememberDatePickerState(initialSelectedDateMillis = day.atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli())
        DatePickerDialog(onDismissRequest = { picks = false }, confirmButton = {
            TextButton(onClick = {
                state.selectedDateMillis?.let { onChange(Instant.ofEpochMilli(it).atZone(ZoneOffset.UTC).toLocalDate()) }
                picks = false
            }) { Text(StudioText.t("Save")) }
        }, dismissButton = { TextButton(onClick = { picks = false }) { Text(StudioText.t("Cancel")) } }) { DatePicker(state = state) }
    }
}
