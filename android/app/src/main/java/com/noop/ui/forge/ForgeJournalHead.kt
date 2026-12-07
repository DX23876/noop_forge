package com.noop.ui.forge

import android.text.format.DateFormat
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.DirectionsWalk
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material.icons.rounded.ExpandLess
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.LocalFireDepartment
import androidx.compose.material.icons.rounded.Medication
import androidx.compose.material.icons.rounded.MoreHoriz
import androidx.compose.material.icons.rounded.Psychology
import androidx.compose.material.icons.rounded.Restaurant
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.CoreMath
import com.noop.ui.JournalCatalogItem
import com.noop.ui.JournalGroup
import com.noop.ui.Metrics
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale
import kotlin.math.roundToInt

// The journal's Forge pieces: the head with what is still open, a ring with one segment per question,
// the week as a strip of days that fill as they are answered, the round yes and no buttons, the fill
// from the day before with its undo notice, and the group blocks that fold once answered. Presentation
// only. The run of days and what the day before fills come from the core (`CoreMath.journalProgress`),
// the answers and their storage stay with the host and `JournalLogCard`.

/**
 * What the head reads beyond the shown day's own answers, all taken from stored native journal rows by
 * the host: the questions answered on each day of the week strip, every day carrying an answer (for the
 * run of days) and the answers of the day before the shown one (for "same as the day before").
 */
class JournalHeadData(
    val weekAnswered: Map<String, Set<String>> = emptyMap(),
    val answeredDays: Set<String> = emptySet(),
    val previousAnswers: Map<String, Boolean> = emptyMap(),
    val previousNumbers: Map<String, Double> = emptyMap(),
)

/** The group's colour: its icons, ring segments and lit answers carry it. Same tokens as the iOS tint. */
@Composable
internal fun journalGroupTint(group: JournalGroup): Color = when (group) {
    JournalGroup.Nutrition -> ForgeTokens.StrandPalette.metricAmber.resolve()
    JournalGroup.Supplements -> ForgeTokens.StrandPalette.metricPurple.resolve()
    JournalGroup.Lifestyle -> Forge.colors.charge
    JournalGroup.Health -> ForgeTokens.StrandPalette.metricRose.resolve()
    JournalGroup.Behaviour -> ForgeTokens.StrandPalette.metricCyan.resolve()
    JournalGroup.Other -> Forge.colors.textSecondary
}

internal fun journalGroupSymbol(group: JournalGroup): ImageVector = when (group) {
    JournalGroup.Nutrition -> Icons.Rounded.Restaurant
    JournalGroup.Supplements -> Icons.Rounded.Medication
    JournalGroup.Lifestyle -> Icons.AutoMirrored.Rounded.DirectionsWalk
    JournalGroup.Health -> Icons.Rounded.Favorite
    JournalGroup.Behaviour -> Icons.Rounded.Psychology
    JournalGroup.Other -> Icons.Rounded.MoreHoriz
}

/** A group's symbol in a soft disc of its colour; [lit] false greys it, for a question answered "no". */
@Composable
internal fun JournalGroupIcon(group: JournalGroup, lit: Boolean = true, size: Dp = 30.dp) {
    val tint = if (lit) journalGroupTint(group) else Forge.colors.textTertiary
    Box(
        Modifier.size(size).clip(CircleShape).background(tint.copy(alpha = 0.16f)),
        contentAlignment = Alignment.Center,
    ) {
        Icon(journalGroupSymbol(group), contentDescription = null, tint = tint, modifier = Modifier.size(size * 0.5f))
    }
}

/** One segment of [JournalDayRing]. */
internal class JournalRingSegment(val tint: Color, val answered: Boolean)

/** Up to this many questions each gets its own ring segment. */
private const val JOURNAL_RING_SEGMENT_LIMIT = 24

/** One ring around the day: a segment per shown question, lit in its group's colour once answered, grey for
 *  "no" (the caller passes the grey), faint while open. Past [JOURNAL_RING_SEGMENT_LIMIT] questions it is one
 *  continuous arc instead. */
@Composable
internal fun JournalDayRing(segments: List<JournalRingSegment>, size: Dp = 76.dp) {
    val open = Forge.colors.divider
    val accent = Forge.colors.accent
    val done = segments.count { it.answered }
    val description = stringResource(R.string.journal_head_n_of_m, done, segments.size)
    Box(
        Modifier.size(size).clearAndSetSemantics { contentDescription = description },
        contentAlignment = Alignment.Center,
    ) {
        Canvas(Modifier.size(size)) {
            val stroke = 7.dp.toPx()
            val inset = stroke / 2f
            val arcSize = Size(this.size.width - stroke, this.size.height - stroke)
            val count = maxOf(1, segments.size)
            // A small gap between segments, none for a single one, narrower the more there are.
            val gap = if (segments.size > 1) minOf(0.012f, 0.3f / count) else 0f
            // Past a few dozen questions the segments shrink to a dashed hairline (a real store tracks 78), so the
            // ring shows one continuous share answered instead, as iOS's `JournalDayRing.segmentLimit`.
            if (segments.size > JOURNAL_RING_SEGMENT_LIMIT) {
                drawArc(open, -90f, 360f, false, Offset(inset, inset), arcSize, style = Stroke(width = stroke))
                if (done > 0) drawArc(accent, -90f, 360f * done / count, false, Offset(inset, inset), arcSize,
                                      style = Stroke(width = stroke, cap = StrokeCap.Round))
                return@Canvas
            }
            segments.forEachIndexed { index, segment ->
                val start = index.toFloat() / count + gap / 2f
                val end = (index + 1).toFloat() / count - gap / 2f
                drawArc(
                    color = if (segment.answered) segment.tint else open,
                    startAngle = -90f + 360f * start,
                    sweepAngle = 360f * maxOf(0f, end - start),
                    useCenter = false,
                    topLeft = Offset(inset, inset),
                    size = arcSize,
                    style = Stroke(width = stroke, cap = StrokeCap.Butt),
                )
            }
        }
        Text(listOf(done, segments.size).joinToString("/"), style = Forge.type.footnote, color = Forge.colors.textSecondary)
    }
}

/** One day of the week strip. [fraction] is the share of the shown questions that day answered. */
internal class JournalWeekDay(val offset: Long, val date: LocalDate, val fraction: Float)

/** The week as days in a row: weekday letter, the date in a ring that fills with the share answered. */
@Composable
internal fun JournalWeekStrip(days: List<JournalWeekDay>, selected: Long, onPick: (Long) -> Unit) {
    val locale = Locale.getDefault()
    val weekdayFormat = remember(locale) { DateTimeFormatter.ofPattern("EEEEE", locale) }
    val dayFormat = remember(locale) { DateTimeFormatter.ofPattern("d", locale) }
    val fullFormat = remember(locale) { DateTimeFormatter.ofLocalizedDate(FormatStyle.FULL).withLocale(locale) }
    Row(Modifier.fillMaxWidth()) {
        days.forEach { day ->
            val isSelected = day.offset == selected
            val percent = (day.fraction * 100f).roundToInt()
            val spoken = day.date.format(fullFormat) + ", " + stringResource(R.string.journal_head_percent, percent)
            Column(
                Modifier
                    .weight(1f)
                    .clickable { onPick(day.offset) }
                    .clearAndSetSemantics { contentDescription = spoken; this.selected = isSelected },
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Text(
                    day.date.format(weekdayFormat),
                    style = Forge.type.caption,
                    color = if (isSelected) Forge.colors.text else Forge.colors.textTertiary,
                )
                val track = Forge.colors.divider
                val fill = Forge.colors.accent
                Box(Modifier.size(36.dp), contentAlignment = Alignment.Center) {
                    Canvas(Modifier.size(36.dp)) {
                        val stroke = 3.dp.toPx()
                        val arcSize = Size(this.size.width - stroke, this.size.height - stroke)
                        drawArc(track, 0f, 360f, false, Offset(stroke / 2f, stroke / 2f), arcSize, style = Stroke(stroke))
                        if (day.fraction > 0f) {
                            drawArc(fill, -90f, 360f * day.fraction.coerceAtMost(1f), false,
                                Offset(stroke / 2f, stroke / 2f), arcSize, style = Stroke(stroke, cap = StrokeCap.Round))
                        }
                    }
                    Box(
                        Modifier.size(30.dp).clip(CircleShape)
                            .background(if (isSelected) Forge.colors.accent else Color.Transparent),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(
                            day.date.format(dayFormat),
                            style = Forge.type.footnote,
                            color = if (isSelected) Forge.colors.onAccent else Forge.colors.text,
                        )
                    }
                }
            }
        }
    }
}

/** The round yes and no buttons of a question row. Tapping the lit one again is the caller's "clear". */
@Composable
internal fun JournalAnswerButtons(answer: Boolean?, tint: Color, onAnswer: (Boolean) -> Unit) {
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        AnswerButton(false, answer == false, Forge.colors.textTertiary, onAnswer)
        AnswerButton(true, answer == true, tint, onAnswer)
    }
}

@Composable
private fun AnswerButton(value: Boolean, lit: Boolean, fill: Color, onAnswer: (Boolean) -> Unit) {
    val label = stringResource(if (value) R.string.journal_head_yes else R.string.journal_head_no)
    Box(
        Modifier
            .size(40.dp)
            .clip(CircleShape)
            .background(if (lit) fill else Forge.colors.inset)
            .clickable { onAnswer(value) }
            .clearAndSetSemantics { contentDescription = label; this.selected = lit },
        contentAlignment = Alignment.Center,
    ) {
        Icon(
            if (value) Icons.Rounded.Check else Icons.Rounded.Close,
            contentDescription = null,
            tint = if (lit) Forge.colors.surface else Forge.colors.textSecondary,
            modifier = Modifier.size(18.dp),
        )
    }
}

/** The short notice after "same as the day before", with a way back. */
@Composable
internal fun JournalUndoToast(label: String, onUndo: () -> Unit, modifier: Modifier = Modifier) {
    Row(
        modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .clip(RoundedCornerShape(50))
            .background(Forge.colors.inset)
            .padding(horizontal = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(label, style = Forge.type.footnote, color = Forge.colors.text, modifier = Modifier.weight(1f))
        Text(
            stringResource(R.string.l10n_sleep_screen_undo_39fc7212),
            style = Forge.type.footnote,
            color = Forge.colors.accent,
            modifier = Modifier.clickable(onClick = onUndo).padding(start = 12.dp, top = 12.dp, bottom = 12.dp),
        )
    }
}

/** "Today, 6 December", "Yesterday, …", "Tomorrow, …" or the weekday for older days. */
@Composable
internal fun journalDayLine(dayOffset: Long): String {
    val locale = Locale.getDefault()
    val date = LocalDate.now().minusDays(dayOffset)
    val pattern = remember(locale) { DateFormat.getBestDateTimePattern(locale, "MMMMd") }
    val day = date.format(DateTimeFormatter.ofPattern(pattern, locale))
    return when (dayOffset) {
        -1L -> stringResource(R.string.journal_head_tomorrow, day)
        0L -> stringResource(R.string.journal_head_today, day)
        1L -> stringResource(R.string.journal_head_yesterday, day)
        else -> date.format(DateTimeFormatter.ofPattern("EEEE", locale)) + ", " + day
    }
}

private class HeadLoaded(val progress: CoreMath.JournalProgress?)

/**
 * The Forge head: the day line, how many questions are open, the run of days, Edit, the ring, the week
 * strip and "same as the day before". [onFill] gets the answers and numbers the core says the day before
 * can fill into the open questions.
 */
@Composable
internal fun ForgeJournalHead(
    items: List<JournalCatalogItem>,
    answers: Map<String, Boolean>,
    numericAnswers: Map<String, Double>,
    dayOffset: Long,
    onDayOffset: (Long) -> Unit,
    data: JournalHeadData,
    weekOffsets: List<Long>,
    onEdit: () -> Unit,
    onFill: (Map<String, Boolean>, Map<String, Double>) -> Unit,
) {
    val tracked = remember(items) { items.map { it.canonical } }
    val todayKey = LocalDate.now().toString()
    fun answered(q: String) = answers[q] != null || numericAnswers[q] != null
    val left = tracked.count { !answered(it) }

    // The core counts the run of days and what the day before fills; null from it means no core, so no
    // run is shown and the fill button stays off. Off the main thread: it is a call across the bridge.
    val loaded by produceState<HeadLoaded?>(
        null, tracked, todayKey, data.answeredDays, answers, numericAnswers, data.previousAnswers, data.previousNumbers,
    ) {
        value = HeadLoaded(withContext(Dispatchers.Default) {
            CoreMath.journalProgress(
                tracked, todayKey, data.answeredDays, answers, numericAnswers,
                data.previousAnswers, data.previousNumbers,
            )
        })
    }
    val progress = loaded?.progress
    val run = progress?.streak ?: 0
    val fillCount = (progress?.fillAnswers?.size ?: 0) + (progress?.fillNumbers?.size ?: 0)

    Column(verticalArrangement = Arrangement.spacedBy(Metrics.gap)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Metrics.gap)) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(journalDayLine(dayOffset), style = Forge.type.footnote, color = Forge.colors.textSecondary)
                Text(
                    when {
                        tracked.isEmpty() -> stringResource(R.string.journal_head_nothing_tracked)
                        left == 0 -> stringResource(R.string.journal_head_all_done)
                        else -> pluralStringResource(R.plurals.journal_head_left, left, left)
                    },
                    style = Forge.type.heroNumber,
                    color = Forge.colors.text,
                )
                if (run >= 2) {
                    val streakColor = Forge.colors.effort
                    Row(
                        Modifier
                            .heightIn(min = 26.dp)
                            .clip(RoundedCornerShape(50))
                            .background(streakColor.copy(alpha = 0.14f))
                            .padding(horizontal = 10.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        Icon(Icons.Rounded.LocalFireDepartment, contentDescription = null, tint = streakColor, modifier = Modifier.size(14.dp))
                        Text(stringResource(R.string.journal_head_streak, run), style = Forge.type.caption, color = streakColor)
                    }
                }
            }
            Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(
                    stringResource(R.string.l10n_today_screen_edit_5301648d),
                    style = Forge.type.footnote,
                    color = Forge.colors.accent,
                    modifier = Modifier.clickable(onClick = onEdit).padding(vertical = 4.dp),
                )
                if (items.isNotEmpty()) {
                    val grey = Forge.colors.textTertiary
                    val segments = items.map { item ->
                        JournalRingSegment(
                            tint = if (answers[item.canonical] == false) grey else journalGroupTint(item.group),
                            answered = answered(item.canonical),
                        )
                    }
                    JournalDayRing(segments)
                }
            }
        }

        val today = LocalDate.now()
        JournalWeekStrip(
            days = weekOffsets.map { offset ->
                val date = today.minusDays(offset)
                val doneOn = data.weekAnswered[date.toString()].orEmpty()
                // A plain share of the shown questions answered that day, for the ring only.
                val share = if (tracked.isEmpty()) 0f else tracked.count { it in doneOn }.toFloat() / tracked.size
                JournalWeekDay(offset, date, share)
            },
            selected = dayOffset,
            onPick = onDayOffset,
        )

        // Shown once the core has answered: with a count when the day before can fill something, switched
        // off when the core is absent (nothing to count with), hidden when there is nothing to fill.
        if (loaded != null && (progress == null || fillCount > 0)) {
            val enabled = progress != null
            Row(
                Modifier
                    .fillMaxWidth()
                    .heightIn(min = 48.dp)
                    .clip(RoundedCornerShape(50))
                    .background(Forge.colors.inset)
                    .let { if (enabled) it.clickable { onFill(progress!!.fillAnswers, progress.fillNumbers) } else it },
                horizontalArrangement = Arrangement.Center,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                val ink = if (enabled) Forge.colors.text else Forge.colors.textTertiary
                Icon(Icons.Rounded.ContentCopy, contentDescription = null, tint = ink, modifier = Modifier.size(16.dp))
                Spacer(Modifier.width(8.dp))
                Text(stringResource(R.string.journal_head_same_as_before), style = Forge.type.footnote, color = ink)
                if (enabled) {
                    Spacer(Modifier.width(8.dp))
                    Text(fillCount.toString(), style = Forge.type.footnote, color = Forge.colors.textSecondary)
                }
            }
        }
    }
}

/** The label of the undo notice after a fill of [count] answers. */
@Composable
internal fun journalFilledLabel(count: Int): String = pluralStringResource(R.plurals.journal_head_filled, count, count)

/**
 * A group under its coloured symbol. Once every question in it is answered it folds to one line with its
 * icons, until it is opened again ([unfolded]); an open finished group shows a fold control.
 * [numericField] draws a numeric question's control; yes/no questions get the round answer buttons.
 */
@Composable
internal fun ForgeJournalGroupBlock(
    group: JournalGroup,
    items: List<JournalCatalogItem>,
    answers: Map<String, Boolean>,
    numericAnswers: Map<String, Double>,
    unfolded: Boolean,
    onUnfold: () -> Unit,
    onFold: () -> Unit,
    onAnswer: (String, Boolean) -> Unit,
    numericField: @Composable (JournalCatalogItem) -> Unit,
) {
    if (items.isEmpty()) return
    val finished = items.all { answers[it.canonical] != null || numericAnswers[it.canonical] != null }
    if (finished && !unfolded) {
        val spoken = stringResource(R.string.journal_head_group_open, group.title, items.size)
        Row(
            Modifier
                .fillMaxWidth()
                .heightIn(min = 44.dp)
                .clickable(onClick = onUnfold)
                .clearAndSetSemantics { contentDescription = spoken },
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Text(group.title, style = Forge.type.subhead, color = Forge.colors.text, modifier = Modifier.weight(1f))
            items.take(5).forEach { JournalGroupIcon(group, lit = answers[it.canonical] != false, size = 22.dp) }
            if (items.size > 5) {
                Text("+" + (items.size - 5), style = Forge.type.caption, color = Forge.colors.textTertiary)
            }
            Box(Modifier.size(20.dp).clip(CircleShape).background(ForgeTokens.StrandPalette.statusPositive.resolve()), contentAlignment = Alignment.Center) {
                Icon(Icons.Rounded.Check, contentDescription = null, tint = Forge.colors.surface, modifier = Modifier.size(12.dp))
            }
        }
    } else {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(group.title, style = Forge.type.subhead, color = Forge.colors.text, modifier = Modifier.weight(1f))
                if (finished) {
                    val foldLabel = stringResource(R.string.journal_head_fold, group.title)
                    Icon(
                        Icons.Rounded.ExpandLess,
                        contentDescription = foldLabel,
                        tint = Forge.colors.textTertiary,
                        modifier = Modifier.size(28.dp).clickable(onClick = onFold).padding(4.dp),
                    )
                }
            }
            items.forEach { item ->
                Row(
                    Modifier.fillMaxWidth().heightIn(min = 48.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    JournalGroupIcon(item.group, lit = answers[item.canonical] != false)
                    // display = rename ?? canonical; question text is data, not a UI literal.
                    Text(item.display, style = Forge.type.body, color = Forge.colors.text, modifier = Modifier.weight(1f))
                    if (item.kind.isNumeric) {
                        numericField(item)
                    } else {
                        JournalAnswerButtons(answers[item.canonical], journalGroupTint(item.group)) { onAnswer(item.canonical, it) }
                    }
                }
            }
        }
    }
}
