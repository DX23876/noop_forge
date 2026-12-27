package com.noop.ui.forge

import android.text.format.DateFormat
import androidx.compose.foundation.background
import androidx.compose.foundation.border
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
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Battery2Bar
import androidx.compose.material.icons.rounded.Battery4Bar
import androidx.compose.material.icons.rounded.BatteryFull
import androidx.compose.material.icons.rounded.BluetoothDisabled
import androidx.compose.material.icons.rounded.Bolt
import androidx.compose.material.icons.rounded.CalendarMonth
import androidx.compose.material.icons.rounded.MoreHoriz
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
import androidx.compose.ui.semantics.clearAndSetSemantics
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
import kotlin.math.roundToInt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext

/*
 * Fork (DX23876), usability round 2026-12-26: the tabs' header, one component, with what it says ([ForgeHeaderContent])
 * apart from how it is drawn ([ForgeTabHeader]), so a theme can draw the same content its own way. iOS's twin is
 * `ForgeLargeHeader`.
 */

/**
 * What a tab's header says and does. The buttons are the same on every tab: the bell while something is new, search, plus
 * and the person; the coach stands in the second row under its name.
 */
internal class ForgeHeaderContent(
    val title: String,
    /** The page and the day the coach is asked about; null hides the coach. */
    val page: CoachPage?,
    /** The date of the second row; null where the page names it itself (Nutrition's day row on an earlier day). */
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

/** Opens the strap's page over the tabs, from the battery in a header. Provided by `ForgeRoot`. */
internal val LocalForgeOpenStrap = androidx.compose.runtime.staticCompositionLocalOf<() -> Unit> { {} }

/**
 * How a tab's header is drawn: the title with the buttons, then a quiet line with the date, the status, the strap's battery
 * in words and the coach. Nothing is cut at large text: the title takes a second line and the coach a line of its own.
 */
@Composable
internal fun ForgeTabHeader(content: ForgeHeaderContent, viewModel: AppViewModel?) {
    val shadow = if (Forge.sceneInk.dark) Shadow(Color.Black.copy(alpha = 0.55f), Offset(0f, 1f), 8f) else null  // theme-ok: drop shadow
    Column(Modifier.fillMaxWidth().padding(top = ForgeMetrics.space4)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(content.title, style = forgeHeaderTitleStyle().copy(shadow = shadow), color = Forge.sceneInk.text,
                 maxLines = 2, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f).semantics { heading() })
            // The bell only while something is unread (calm round, 2026-12-18, as iOS); the inbox stays in "All in Today".
            content.days?.takeIf { it.unread > 0 }?.let { ForgeHeaderBellButton(it.unread, it.onInbox) }
            rememberOpenSearch()?.let { ForgeHeaderButton(Icons.Rounded.Search, stringResource(R.string.forge_more_search), onClick = it) }
            ForgeHeaderButton(Icons.Rounded.Add, stringResource(R.string.forge_log_add_entry), prominent = true) {
                com.noop.NoopTrace.plusSheetBegan()
                ForgeLogRequest.pending = true
            }
            // A person, not a gear (owner, 2026-12-26): the page behind it is about the wearer, and the gear stands on that
            // page. Moved out by the touch target's own margin, so the circle ends on the cards' edge.
            ForgeHeaderButton(Icons.Rounded.Person, stringResource(R.string.forge_you_title),
                              Modifier.offset(x = (ForgeMetrics.minHitTarget - HEADER_CIRCLE) / 2),
                              hint = StudioText.t("Your strap, your data, goals and settings"), onClick = content.onProfile)
        }
        val coach: @Composable () -> Unit = { content.page?.let { ForgeHeaderCoach(it) } }
        val facts: @Composable (Boolean) -> Unit = { runtime -> HeaderFacts(content, shadow, viewModel, runtime) }
        ForgeFirstThatFits(Modifier.fillMaxWidth().heightIn(min = 40.dp), listOf(
            { HeaderLine(facts = { facts(true) }, coach) },
            { HeaderLine(facts = { facts(false) }, coach) },
            { Column { HeaderLine(facts = { facts(false) }) {}; coach() } },
            // The largest text sizes: the date, then the rest, each on a line of its own.
            {
                Column {
                    HeaderDate(content, shadow)
                    HeaderLine(facts = {
                        if (content.days?.isToday == true) ForgeStatusChip()
                        viewModel?.let { ForgeHeaderBattery(it, showsRuntime = false, shadow, alone = content.date == null) }
                    }) {}
                    coach()
                }
            },
        ))
    }
}

@Composable
private fun HeaderLine(facts: @Composable () -> Unit, coach: @Composable () -> Unit) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) { facts() }
        coach()
    }
}

@Composable
private fun HeaderFacts(content: ForgeHeaderContent, shadow: Shadow?, viewModel: AppViewModel?, runtime: Boolean) {
    HeaderDate(content, shadow)
    if (content.days?.isToday == true) ForgeStatusChip()
    viewModel?.let { ForgeHeaderBattery(it, runtime, shadow, alone = content.date == null) }
}

/** The day: on Today the arrows turn it and the date opens the calendar, as iOS's `ForgeTodayDate`. */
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
    Row(verticalAlignment = Alignment.CenterVertically) {
        DayArrow(Icons.AutoMirrored.Rounded.KeyboardArrowLeft, stringResource(R.string.forge_previous_day), days.onPrevious)
        Row(Modifier.clickable(role = Role.Button, onClick = days.onPick).heightIn(min = 40.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(text, style = style, color = Forge.sceneInk.secondary, maxLines = 1)
            Icon(Icons.Rounded.CalendarMonth, contentDescription = null, tint = Forge.sceneInk.secondary, modifier = Modifier.size(14.dp))
        }
        days.onNext?.let { DayArrow(Icons.AutoMirrored.Rounded.KeyboardArrowRight, stringResource(R.string.forge_next_day), it) }
    }
}

@Composable
private fun DayArrow(icon: ImageVector, label: String, onClick: () -> Unit) {
    Box(Modifier.size(width = 32.dp, height = 40.dp).clickable(role = Role.Button, onClick = onClick), contentAlignment = Alignment.CenterStart) {
        Icon(icon, contentDescription = label, tint = Forge.sceneInk.secondary, modifier = Modifier.size(22.dp))
    }
}

/**
 * The strap in a few quiet words (owner, 2026-12-26), in place of the ring that stood in the header: the level with its
 * bolt while it charges, what is left in days or hours, whether data is being fetched and when it last was. A low battery
 * takes the warning colour, but nothing is said by colour alone. A tap opens the strap's page. Nothing for a device whose charge the app does not know. Which arm is drawn is [StrapRowStatus]'s, so a
 * level that outlived the link is not shown. [alone]: nothing stands beside it, so a strap without a link is said in
 * words, not by its symbol alone.
 */
@Composable
private fun ForgeHeaderBattery(viewModel: AppViewModel, showsRuntime: Boolean, shadow: Shadow?, alone: Boolean) {
    val battery = rememberHeaderBattery(viewModel) ?: return
    val open = LocalForgeOpenStrap.current
    val pct = battery.pct
    val hours = if (showsRuntime) rememberStrapHoursLeft(viewModel, rememberBatterySamples(viewModel)) else null
    // The minutes count on while nothing else changes.
    val now by produceState(System.currentTimeMillis() / 1000) { while (true) { delay(60_000); value = System.currentTimeMillis() / 1000 } }
    val sync = if (battery.syncing) StudioText.t("Fetching data")
               else battery.syncedAt?.let { StudioText.t("Synced %@ ago", shortAgo(maxOf(now, it) - it)) }
    val text = listOfNotNull(pct?.let { stringResource(R.string.forge_percent, it.roundToInt()) },
                             if (showsRuntime && pct != null) runtimeLeftText(battery.charging, hours) else null, sync)
        .joinToString(" · ").ifEmpty { if (alone && battery.row == StrapRow.Disconnected) StudioText.t("Not connected") else null }
    val low = pct != null && pct <= 20.0 && !battery.charging
    val tint = if (low) ForgeTokens.StrandPalette.statusWarningForeground.resolve() else Forge.sceneInk.secondary
    val icon = when {
        battery.charging -> Icons.Rounded.Bolt
        battery.row == StrapRow.Disconnected -> Icons.Rounded.BluetoothDisabled
        pct == null -> Icons.Rounded.MoreHoriz
        pct <= 20 -> Icons.Rounded.Battery2Bar
        pct <= 60 -> Icons.Rounded.Battery4Bar
        else -> Icons.Rounded.BatteryFull
    }
    Row(Modifier.clickable(role = Role.Button, onClick = open).heightIn(min = 40.dp)
            .clearAndSetSemantics { role = Role.Button; contentDescription = listOfNotNull(battery.label, sync).joinToString(". ") },
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
        Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(14.dp))
        text?.let { Text(it, style = Forge.type.footnote.copy(fontWeight = FontWeight.Medium, shadow = shadow), color = tint, maxLines = 1) }
    }
}

/** "5m", "3h", "2d", for a line that has little room (iOS `StrapBatteryCopy.shortAgo`). */
internal fun shortAgo(seconds: Long): String {
    val minutes = maxOf(0, seconds) / 60
    return when { minutes < 1 -> "<1m"; minutes < 60 -> "${minutes}m"; minutes < 1440 -> "${minutes / 60}h"; else -> "${minutes / 1440}d" }
}

/** The coach's own face with its name beside it: a portrait alone among the symbols did not say what it opens (iOS). */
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
    val colors = Forge.colors
    Box(Modifier.heightIn(min = 44.dp).clickable(role = Role.Button) { open(page) }, contentAlignment = Alignment.CenterEnd) {
        Row(Modifier.background(colors.heroFill, CircleShape).border(1.dp, colors.heroBorder, CircleShape)
                .padding(start = 4.dp, end = 10.dp, top = 4.dp, bottom = 4.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Box {
                CoachIdentityAvatar(identity, 22.dp)
                if (unseen) Box(Modifier.align(Alignment.TopEnd).offset(x = 3.dp, y = (-3).dp).size(9.dp)
                                    .border(1.5.dp, colors.canvas, CircleShape).background(colors.accent, CircleShape))
            }
            Text(stringResource(R.string.nav_coach), style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = colors.text, maxLines = 1)
        }
    }
}

/** One of the header's round buttons: a symbol on the glass circle, its glyph in the accent for the plus. */
@Composable
internal fun ForgeHeaderButton(icon: ImageVector, label: String, modifier: Modifier = Modifier, prominent: Boolean = false,
                               hint: String? = null, onClick: () -> Unit) {
    Box(modifier.size(ForgeMetrics.minHitTarget).clickable(role = Role.Button, onClickLabel = hint, onClick = onClick)
            .semantics { contentDescription = label },
        contentAlignment = Alignment.Center) {
        HeaderCircle {
            Icon(icon, contentDescription = null, tint = if (prominent) Forge.colors.accent else Forge.colors.text,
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
