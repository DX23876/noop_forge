package com.noop.ui.forge

import android.content.Context
import android.text.format.DateFormat
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.analytics.ClockFormat
import com.noop.core.CoreAnswer
import com.noop.core.StudioText
import com.noop.ui.ClockPrefs
import com.noop.ui.Palette
import com.noop.ui.TimeChip
import com.noop.ui.legibleOnWash
import com.noop.ui.legibleText
import java.text.NumberFormat
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter
import java.util.Currency
import java.util.Locale
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject

/*
 * What the private pages (sober counter, medication plan) share: the sheet that saves, the chips, the row with a day and a time, and
 * how this phone writes dates and money. They decide nothing.
 * Analysis migration required: no. Presentation only.
 */

internal fun JSONArray?.jsonItems(): List<JSONObject> = this?.let { a -> List(a.length()) { a.getJSONObject(it) } }.orEmpty()
internal fun JSONObject.jsonNumber(key: String): Double? = if (has(key) && !isNull(key)) optDouble(key).takeIf { it.isFinite() } else null
internal fun JSONObject.jsonLong(key: String): Long? = if (has(key) && !isNull(key)) optLong(key) else null

/** Why something was not saved, in the core's words where it has some; null once it was. */
internal fun CoreAnswer.problem(): String? =
    if (ok) null else refusalText ?: StudioText.t("This could not be saved. Your entry is still here, try again.")

/**
 * A sheet that saves: its name, "Cancel", the one button, and the refusal above the fields it is about. It stays open with everything
 * in it until [onSave] answers without a problem.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun PrivateSheet(title: String, onDismiss: () -> Unit, act: String? = StudioText.t("Save"), enabled: Boolean = true, onSave: suspend () -> String? = { null },
                          leave: String = StudioText.t("Cancel"),
                          content: @Composable ColumnScope.() -> Unit) {
    val scope = rememberCoroutineScope()
    var saving by remember { mutableStateOf(false) }
    var problem by remember { mutableStateOf<String?>(null) }
    ModalBottomSheet(onDismissRequest = onDismiss, containerColor = Forge.colors.canvas, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        Column(Modifier.fillMaxWidth().forgeSheetGlow().imePadding().navigationBarsPadding().padding(horizontal = ForgeMetrics.gutter)) {
            Text(title, Modifier.semantics { heading() }, style = Forge.type.title2, color = Forge.colors.text)
            Column(Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()).padding(vertical = ForgeMetrics.space4),
                   verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space4)) {
                problem?.let { MarkedNote(it, warning = true) }
                content()
            }
            Row(Modifier.fillMaxWidth().padding(bottom = ForgeMetrics.space3), horizontalArrangement = Arrangement.End, verticalAlignment = Alignment.CenterVertically) {
                TextButton(onClick = onDismiss) { Text(leave, color = Forge.colors.textSecondary) }
                if (saving) CircularProgressIndicator(Modifier.padding(horizontal = ForgeMetrics.space4).size(20.dp), color = Forge.colors.accent, strokeWidth = 2.dp)
                else if (act != null) TextButton(enabled = enabled, onClick = {
                    saving = true
                    scope.launch {
                        problem = onSave()
                        saving = false
                        if (problem == null) onDismiss()
                    }
                }) { Text(act, fontWeight = FontWeight.SemiBold, color = if (enabled) Forge.colors.accent.legibleText() else Forge.colors.textTertiary) }
            }
        }
    }
}

/** A part of a sheet: what it asks, the fields, and a line under them. */
@Composable
internal fun PrivatePart(title: String?, foot: String? = null, content: @Composable ColumnScope.() -> Unit) {
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        title?.let { Text(it, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text) }
        content()
        foot?.let { Text(it, style = Forge.type.footnote, color = Forge.colors.textSecondary) }
    }
}

/** One answer of several: a word in a capsule, filled once it is chosen. */
@Composable
internal fun PrivateChip(title: String, isOn: Boolean, onClick: () -> Unit) {
    val tint = Forge.colors.accent
    Text(title, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = if (isOn) tint.legibleOnWash(0.18f) else Forge.colors.text,
         modifier = Modifier.clip(RoundedCornerShape(50)).background(if (isOn) tint.copy(alpha = 0.18f) else Forge.colors.inset)
             .selectable(isOn, role = Role.Button, onClick = onClick).heightIn(min = 48.dp).padding(horizontal = 14.dp, vertical = 14.dp))
}

/** The answers beside each other as far as they fit, none or one of them chosen. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun PrivateChips(choices: List<Pair<String, String>>, chosen: String?, onChange: (String?) -> Unit) =
    FlowRow(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        choices.forEach { (id, text) -> PrivateChip(text, chosen == id) { onChange(if (chosen == id) null else id) } }
    }

/** A day and a time that lie behind now, each opening its own picker. */
@Composable
internal fun PrivateMoment(label: String, at: Long, onChange: (Long) -> Unit) {
    val context = LocalContext.current
    val moment = Instant.ofEpochSecond(at).atZone(ZoneId.systemDefault())
    var picks by remember { mutableStateOf(false) }
    val set: (ZonedDateTime) -> Unit = { onChange(minOf(it.toEpochSecond(), System.currentTimeMillis() / 1000)) }
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2), verticalAlignment = Alignment.CenterVertically) {
        Text(label, Modifier.weight(1f), style = Forge.type.body, color = Forge.colors.text)
        Text(PrivateFormat.day(context, at), style = Forge.type.bodyNumber, color = Forge.colors.accent.legibleText(),
             modifier = Modifier.clip(RoundedCornerShape(ForgeMetrics.space2)).background(Forge.colors.inset).clickable(role = Role.Button) { picks = true }
                 .padding(horizontal = 12.dp, vertical = 8.dp))
        TimeChip(moment.hour * 60 + moment.minute, label) { set(moment.toLocalDate().atTime(it / 60, it % 60).atZone(moment.zone)) }
    }
    if (picks) ForgeDayPicker(moment.toLocalDate(), onPick = { set(it.atTime(moment.toLocalTime()).atZone(moment.zone)) }, onDismiss = { picks = false })
}

/** A question before something that ends or goes for good. */
@Composable
internal fun PrivateQuestion(title: String, text: String?, yes: String, destructive: Boolean = false, onDismiss: () -> Unit, onYes: () -> Unit) = AlertDialog(
    onDismissRequest = onDismiss, containerColor = Forge.colors.surface,
    title = { Text(title, style = Forge.type.title2, color = Forge.colors.text) },
    text = text?.let { { Text(it, style = Forge.type.subhead, color = Forge.colors.textSecondary) } },
    confirmButton = { TextButton(onClick = { onDismiss(); onYes() }) { Text(yes, color = if (destructive) Palette.statusCritical else Forge.colors.accent.legibleText()) } },
    dismissButton = { TextButton(onClick = onDismiss) { Text(StudioText.t("Cancel"), color = Forge.colors.textSecondary) } })

/** One thing to do in a list of them. */
@Composable
internal fun PrivateRow(icon: ImageVector, title: String, tint: Color = Forge.colors.text, onClick: () -> Unit) =
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Button, onClick = onClick).padding(horizontal = ForgeMetrics.space4, vertical = ForgeMetrics.space3),
        horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3), verticalAlignment = Alignment.CenterVertically) {
        Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(22.dp))
        Text(title, Modifier.weight(1f), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = tint)
    }

/** The heading of a part of a private page. */
@Composable
internal fun PrivateHeading(text: String) =
    Text(text, Modifier.semantics { heading() }, style = Forge.type.headline, color = Forge.colors.text)

/** Dates, times and money as this phone writes them. */
internal object PrivateFormat {
    private fun locale(context: Context): Locale = context.resources.configuration.locales[0]

    fun day(context: Context, date: LocalDate, month: String = "MMM"): String {
        val skeleton = "d$month" + if (date.year == LocalDate.now().year) "" else "yyyy"
        return date.format(DateTimeFormatter.ofPattern(DateFormat.getBestDateTimePattern(locale(context), skeleton), locale(context)))
    }

    fun day(context: Context, at: Long, month: String = "MMM"): String = day(context, Instant.ofEpochSecond(at).atZone(ZoneId.systemDefault()).toLocalDate(), month)

    fun time(context: Context, minute: Int): String = LocalTime.of((minute / 60) % 24, minute % 60)
        .format(DateTimeFormatter.ofPattern(ClockFormat.hourMinutePattern(ClockPrefs.uses24Hour(context)), locale(context)))

    fun moment(context: Context, at: Long): String {
        val moment = Instant.ofEpochSecond(at).atZone(ZoneId.systemDefault())
        return day(context, moment.toLocalDate(), "MMMM") + ", " + time(context, moment.hour * 60 + moment.minute)
    }

    fun money(context: Context, amount: Double, currency: String?): String = NumberFormat.getCurrencyInstance(locale(context)).apply {
        maximumFractionDigits = 0
        runCatching { this.currency = Currency.getInstance(currency ?: here()) }
    }.format(amount)

    /** The currency of the phone's region, for an amount the wearer is about to enter. */
    fun here(): String = runCatching { Currency.getInstance(Locale.getDefault()).currencyCode }.getOrNull() ?: "EUR"

    fun number(context: Context, value: Double): String = NumberFormat.getNumberInstance(locale(context)).apply { maximumFractionDigits = 2; isGroupingUsed = false }.format(value)

    /** A number as somebody types it, with a comma or a point. */
    fun parse(text: String): Double? = text.trim().replace(',', '.').toDoubleOrNull()?.takeIf { it.isFinite() && it >= 0 }
}
