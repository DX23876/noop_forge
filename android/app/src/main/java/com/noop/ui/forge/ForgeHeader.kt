package com.noop.ui.forge

import android.text.format.DateFormat
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.PriorityHigh
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.customActions
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Person
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.SubcomposeLayout
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.CoreCoach
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import com.noop.ui.CoachIdentityAvatar
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext

/*
 * Fork (DX23876), usability round 2026-12-26: the tabs' header, one component, with what it says ([ForgeHeaderContent])
 * apart from how it is drawn ([ForgeTabHeader]), so a theme can draw the same content its own way. iOS's twin is
 * `ForgeLargeHeader`.
 */

/**
 * What a tab's header says and does. The buttons are the same on every tab: the bell while something is new, search, plus,
 * the coach and the person.
 */
internal class ForgeHeaderContent(
    val title: String,
    /** The page and the day the coach is asked about; null hides the coach. */
    val page: CoachPage?,
    /** The date under the title; null where the page names it itself (Nutrition's day row on an earlier day). */
    val date: LocalDate? = com.noop.ui.logicalDayNow(),
    /** Only Today's header: the days before and after, the wearer's status and the bell. */
    val days: Days? = null,
    val onProfile: () -> Unit,
) {
    class Days(val isToday: Boolean, val unread: Int, val onInbox: () -> Unit, val onPick: () -> Unit,
               val onPrevious: () -> Unit, val onNext: (() -> Unit)?)
}

/** Opens the strap's battery page over whatever is open. Provided by `ForgeRoot`. */
internal val LocalForgeOpenBattery = androidx.compose.runtime.staticCompositionLocalOf<() -> Unit> { {} }

/**
 * How a tab's header is drawn (owner, 2026-12-30): one row. The title with the date under it, and on Today the wearer's
 * status beside the date, always there so it is not forgotten; then the round buttons, the coach among them. The strap
 * marks the person's button only when it needs the wearer, and its page has the battery in words. Nothing is cut at large
 * text: the status keeps its symbol, then takes a line of its own.
 */
@Composable
internal fun ForgeTabHeader(content: ForgeHeaderContent, viewModel: AppViewModel?) {
    val shadow = if (Forge.sceneInk.dark) Shadow(Color.Black.copy(alpha = 0.55f), Offset(0f, 1f), 8f) else null  // theme-ok: drop shadow
    Row(Modifier.fillMaxWidth().padding(top = ForgeMetrics.space4, bottom = ForgeMetrics.space2), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(content.title, style = forgeHeaderTitleStyle().copy(shadow = shadow), color = Forge.sceneInk.text,
                 maxLines = 2, overflow = TextOverflow.Ellipsis, modifier = Modifier.semantics { heading() })
            if (content.days?.isToday == true) ForgeFirstThatFits(Modifier.fillMaxWidth(), listOf(
                { HeaderFacts { HeaderDate(content, shadow); ForgeStatusChip() } },
                { HeaderFacts { HeaderDate(content, shadow); ForgeStatusChip(symbolOnly = true) } },
                { Column { HeaderDate(content, shadow); ForgeStatusChip() } },
            )) else HeaderDate(content, shadow)
        }
        // The bell only while something is unread (calm round, 2026-12-18, as iOS); the inbox stays in "All in Today".
        content.days?.takeIf { it.unread > 0 }?.let { ForgeHeaderBellButton(it.unread, it.onInbox) }
        rememberOpenSearch()?.let { ForgeHeaderButton(Icons.Rounded.Search, stringResource(R.string.forge_more_search), onClick = it) }
        ForgeHeaderButton(Icons.Rounded.Add, stringResource(R.string.forge_log_add_entry), prominent = true) {
            com.noop.NoopTrace.plusSheetBegan()
            ForgeLogRequest.pending = true
        }
        content.page?.let { ForgeHeaderCoach(it) }
        // A person, not a gear (owner, 2026-12-26): the page behind it is about the wearer, and the gear stands on that
        // page. Moved out by the touch target's own margin, so the circle ends on the cards' edge.
        val battery = viewModel?.let { rememberHeaderBattery(it) }
        val marked = battery != null && (battery.row == StrapRow.Disconnected || (battery.pct != null && battery.pct <= 20.0 && !battery.charging))
        val you = stringResource(R.string.forge_you_title)
        Box(Modifier.offset(x = (HEADER_TARGET - HEADER_CIRCLE) / 2)) {
            ForgeHeaderButton(Icons.Rounded.Person, if (marked) you + ". " + battery!!.label else you,
                              hint = StudioText.t("Your strap, your data, goals and settings"), onClick = content.onProfile)
            // An exclamation mark, so the colour is not what says it.
            if (marked) Box(Modifier.align(Alignment.TopEnd).offset(x = 0.dp, y = 3.dp).size(15.dp)
                                .background(forgeWarning(or = com.noop.ui.Palette.metricAmber), CircleShape)
                                .border(1.5.dp, Forge.colors.canvas, CircleShape), contentAlignment = Alignment.Center) {
                Icon(Icons.Rounded.PriorityHigh, contentDescription = null, tint = Forge.colors.canvas, modifier = Modifier.size(10.dp))
            }
        }
    }
}

@Composable
private fun HeaderFacts(facts: @Composable () -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) { facts() }
}

/** The day: on Today it opens the calendar and a swipe to the right the day before, as iOS's `ForgeTodayDate`. */
@Composable
private fun HeaderDate(content: ForgeHeaderContent, shadow: Shadow?) {
    val date = content.date ?: return
    val locale = Locale.getDefault()
    val text = date.format(DateTimeFormatter.ofPattern(DateFormat.getBestDateTimePattern(locale, "EEEMMMd"), locale))
    val style = Forge.type.footnote.copy(fontWeight = FontWeight.Medium, shadow = shadow)
    val days = content.days
    if (days == null) {
        Text(text, style = style, color = Forge.sceneInk.secondary, maxLines = 1)
        return
    }
    val previous = stringResource(R.string.forge_previous_day)
    val onPrevious by rememberUpdatedState(days.onPrevious)
    Row(verticalAlignment = Alignment.CenterVertically) {
        Row(Modifier.clickable(role = Role.Button, onClick = days.onPick)
                .pointerInput(Unit) {
                    var moved = 0f
                    detectHorizontalDragGestures(onDragStart = { moved = 0f }, onDragEnd = { if (moved > 40.dp.toPx()) onPrevious() }) { _, by -> moved += by }
                }
                .semantics { customActions = listOf(CustomAccessibilityAction(previous) { days.onPrevious(); true }) }
                .heightIn(min = 28.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(text, style = style, color = Forge.sceneInk.secondary, maxLines = 1)
            Icon(Icons.Rounded.KeyboardArrowDown, contentDescription = null, tint = Forge.sceneInk.secondary, modifier = Modifier.size(16.dp))
        }
        days.onNext?.let { next ->
            Box(Modifier.size(width = 36.dp, height = 28.dp).clickable(role = Role.Button, onClick = next), contentAlignment = Alignment.Center) {
                Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, contentDescription = stringResource(R.string.forge_next_day),
                     tint = Forge.sceneInk.secondary, modifier = Modifier.size(20.dp))
            }
        }
    }
}

/** "5m", "3h", "2d", for a line that has little room (iOS `StrapBatteryCopy.shortAgo`). */
internal fun shortAgo(seconds: Long): String {
    val minutes = maxOf(0, seconds) / 60
    return when { minutes < 1 -> "<1m"; minutes < 60 -> "${minutes}m"; minutes < 1440 -> "${minutes / 60}h"; else -> "${minutes / 1440}d" }
}

/** The coach's own face as one of the header's round buttons (iOS `ForgeCoachButton`). */
@Composable
private fun ForgeHeaderCoach(page: CoachPage) {
    val open = LocalForgeOpenCoach.current ?: return
    // A brief or a nudge can arrive while a page is open, so the dot is read again every minute.
    val unseen by produceState(false) {
        while (true) {
            value = withContext(Dispatchers.IO) { CoreCoach.unseen() }
            delay(60_000)
        }
    }
    // The coach's identity (Svea, Marv, a symbol or the wearer's own photo), read once; Svea until it is known.
    val identity by produceState<CoreCoach.Identity?>(null) { value = withContext(Dispatchers.IO) { CoreCoach.identity() } }
    val name = stringResource(R.string.nav_coach)
    val spoken = if (unseen) name + ", " + com.noop.core.StudioText.t("New message from the coach") else name
    Box(Modifier.size(width = HEADER_TARGET, height = ForgeMetrics.minHitTarget).clickable(role = Role.Button) { open(page) }
            .semantics { contentDescription = spoken }, contentAlignment = Alignment.Center) {
        Box {
            CoachIdentityAvatar(identity, HEADER_CIRCLE)
            if (unseen) Box(Modifier.align(Alignment.TopEnd).offset(x = 1.dp, y = (-1).dp).size(9.dp)
                                .border(1.5.dp, Forge.colors.canvas, CircleShape).background(Forge.colors.accent, CircleShape))
        }
    }
}

/** One of the header's round buttons: a symbol on the glass circle, its glyph in the accent for the plus. */
@Composable
internal fun ForgeHeaderButton(icon: ImageVector, label: String, modifier: Modifier = Modifier, prominent: Boolean = false,
                               hint: String? = null, onClick: () -> Unit) {
    Box(modifier.size(width = HEADER_TARGET, height = ForgeMetrics.minHitTarget).clickable(role = Role.Button, onClickLabel = hint, onClick = onClick)
            .semantics { contentDescription = label },
        contentAlignment = Alignment.Center) {
        HeaderCircle {
            Icon(icon, contentDescription = null, tint = if (prominent) Forge.colors.appAccent else Forge.colors.text,
                 modifier = Modifier.size(if (prominent) HEADER_GLYPH + 2.dp else HEADER_GLYPH))
        }
    }
}

/** The first of [choices] that fits the width on one line, else the last (iOS `ViewThatFits(in: .horizontal)`). */
@Composable
internal fun ForgeFirstThatFits(modifier: Modifier, choices: List<@Composable () -> Unit>) {
    SubcomposeLayout(modifier) { constraints ->
        val loose = constraints.copy(minWidth = 0, minHeight = 0)
        var index = 0
        var parts = subcompose(0, choices[0])
        while (index < choices.lastIndex && parts.sumOf { it.maxIntrinsicWidth(Constraints.Infinity) } > constraints.maxWidth) {
            index += 1
            parts = subcompose(index, choices[index])
        }
        val placed = parts.map { it.measure(loose) }
        val height = (placed.sumOf { it.height }).coerceIn(constraints.minHeight, constraints.maxHeight)
        layout(constraints.maxWidth, height) {
            var y = (height - placed.sumOf { it.height }) / 2
            placed.forEach { it.placeRelative(0, y); y += it.height }
        }
    }
}

/** The theme editor's small preview of a tab's header, with sample values: no strap, no coach. */
@Composable
internal fun TabHeader(title: String, onProfile: () -> Unit, showsDate: Boolean = true) =
    ForgeTabHeader(ForgeHeaderContent(title, page = null, date = if (showsDate) com.noop.ui.logicalDayNow() else null, onProfile = onProfile), viewModel = null)
