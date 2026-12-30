package com.noop.ui.forge

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.noop.core.ChartFigure
import com.noop.core.ChartReference
import com.noop.core.CoreTrainingReports
import com.noop.core.StudioText
import com.noop.ui.NoopPrefs
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.TextStyle
import java.util.Locale

/**
 * A lane's load over time with a span switch, as iOS's `LoadHistoryChart`: the week by days, four or twelve weeks by
 * weeks. The usual week lies behind the bars on the weekly spans only, once the core has one; a day has no usual.
 * [figure] null: the lane's figures mean nothing outside the app (cardio), so the axis and the reading carry none.
 */
@Composable
internal fun LoadHistoryCard(bars: CoreTrainingReports.LoadBars, lane: TrainingLane, title: String, figure: ((Double) -> String)?) {
    // The iPhone opens on four weeks.
    var span by rememberSaveable { mutableIntStateOf(1) }
    val shown = when (span) { 0 -> bars.week; 1 -> bars.fourWeeks; else -> bars.twelveWeeks }
    if (shown.isEmpty()) return
    val usual = bars.usual.takeIf { span != 0 }
    val tint = lane.color
    val grid = Forge.colors.inset
    val partly = StudioText.t("Partly unmeasured")
    fun label(day: String): String {
        val date = LocalDate.parse(day)
        return if (span == 0) date.dayOfWeek.getDisplayName(TextStyle.SHORT, Locale.getDefault())
               else date.format(DateTimeFormatter.ofPattern(android.text.format.DateFormat.getBestDateTimePattern(Locale.getDefault(), "dM"), Locale.getDefault()))
    }
    val peak = maxOf(shown.maxOf { it.value ?: 0.0 }, usual?.upper ?: 0.0).coerceAtLeast(1.0)
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            Text(title, style = Forge.type.headline, color = Forge.colors.text)
            ForgeSegmented(listOf(StudioText.t("7D"), StudioText.t("4W"), StudioText.t("12W")), span, Modifier.fillMaxWidth()) { span = it }
            val reading = { i: Int -> shown.getOrNull(i)?.let { bar ->
                val value = bar.value
                if (value == null) null
                else ChartReading(figure?.invoke(value).orEmpty(), label(bar.start), if (bar.containsUnknown) partly else null)
            } }
            val spoken = shown.mapNotNull { it.value }
            ReadableChart(shown.size, reading, tint, listOf(span, shown), rest = shown.indexOfLast { it.isSelected && it.value != null }) { read ->
                Canvas(read.fillMaxWidth().height(ForgeMetrics.chartHeight)
                           .spokenChart(title, spoken, ChartFigure.Number(),
                                        usual?.let { ChartReference.USUAL to (it.lower + it.upper) / 2 })) {
                    fun y(value: Double) = size.height * (1f - (value / peak).toFloat())
                    val slot = size.width / shown.size
                    val radius = CornerRadius(minOf(4.dp.toPx(), slot * 0.2f))
                    drawLine(grid, Offset(0f, size.height), Offset(size.width, size.height), ForgeMetrics.hairline.toPx())
                    usual?.let { drawRect(tint.copy(alpha = 0.14f), Offset(0f, y(it.upper)), Size(size.width, y(it.lower) - y(it.upper))) }
                    shown.forEachIndexed { i, bar ->
                        val value = bar.value ?: return@forEachIndexed
                        val shade = when { bar.isSelected -> 1f; bar.containsUnknown -> 0.35f; else -> 0.6f }
                        drawRoundRect(tint.copy(alpha = shade), Offset(slot * i + slot * 0.19f, y(value)),
                                      Size(slot * 0.62f, size.height - y(value)), radius)
                    }
                }
            }
            Row(Modifier.fillMaxWidth()) {
                shown.forEachIndexed { i, bar ->
                    // Twelve dates do not fit side by side; every third keeps the scale readable.
                    val said = if (shown.size <= 7 || i % 3 == 2) label(bar.start) else ""
                    Text(said, Modifier.weight(1f), style = Forge.type.caption, color = Forge.colors.textSecondary,
                         textAlign = TextAlign.Center, maxLines = 1, softWrap = false)
                }
            }
            LoadLegend(listOfNotNull(tint to title,
                                     if (usual != null) tint.copy(alpha = 0.3f) to StudioText.t("Your usual week") else null,
                                     if (shown.any { it.containsUnknown }) tint.copy(alpha = 0.35f) to partly else null))
            if (span != 0 && usual == null) ReportNote(StudioText.t("Your usual range appears after eight complete weeks."))
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun LoadLegend(items: List<Pair<Color, String>>) {
    FlowRow(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space4)) {
        items.forEach { (color, text) ->
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                Box(Modifier.size(8.dp).background(color, CircleShape))
                Text(text, style = Forge.type.caption, color = Forge.colors.textSecondary)
            }
        }
    }
}

// MARK: - Ask coach

/** Whether "Ask coach" may stand on a page: the coach is on, agreed to and may read every one of [purposes]. */
@Composable
internal fun rememberMayAskCoach(vararg purposes: String): Boolean {
    val context = LocalContext.current
    val key = remember { purposes.toList() }
    val may by produceState(false, key) {
        value = core(context) {
            NoopPrefs.coachEnabled(context) && com.noop.ai.AiKeyStore.readConsent(context) &&
                com.noop.core.CoreCoach.cardAllowed(*key.toTypedArray())
        } == true
    }
    return may
}

/** Hands [card] to the coach with [questions] and opens it; nothing is written or sent before the wearer asks. */
internal fun handToCoach(card: CoreTrainingReports.CoachCard, questions: List<String> = card.questions, open: (ForgeTab) -> Unit) {
    com.noop.ui.CoachHandoff.pendingCard = card.title to card.summary
    com.noop.ui.CoachHandoff.pendingCardQuestions = questions
    open(ForgeTab.Coach)
}

/** "Ask coach" for a page's title row, null while the coach may not be asked or the page has nothing to say. */
internal fun askCoachButton(card: CoreTrainingReports.CoachCard?, may: Boolean, open: (ForgeTab) -> Unit): (@Composable () -> Unit)? {
    if (card == null || !may) return null
    return { com.noop.ui.VitalAskCoach(card.title) { handToCoach(card, open = open) } }
}
