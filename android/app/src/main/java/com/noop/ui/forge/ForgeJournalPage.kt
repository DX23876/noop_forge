package com.noop.ui.forge

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.material.icons.rounded.Science
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.noop.R
import com.noop.ui.AppViewModel
import com.noop.ui.JournalBookState
import com.noop.ui.JournalCard
import com.noop.ui.JournalDayCard
import com.noop.ui.NoopType
import com.noop.ui.Palette
import com.noop.ui.journalName
import com.noop.ui.journalToday
import com.noop.ui.rememberJournalBookState

// The journal as its own page on Android (journal plan 2026-12-07, section G), as iOS's ForgeJournalView: the day in
// the journal's cards over a backdrop of its own, then the way to what went together and the reminder.
// Analysis migration required: no.

@Composable
internal fun ForgeJournalPage(
    viewModel: AppViewModel,
    title: String,
    onBack: () -> Unit,
    onWhatWorks: () -> Unit,
    onExperiments: (() -> Unit)? = null,
    showNotifications: Boolean = false,
) {
    val journal = rememberJournalBookState()
    var offset by remember { mutableIntStateOf(0) }
    // #656: honour a day the Today journal widget deep-linked to, within the days the page can still edit.
    val pendingDay by viewModel.pendingJournalDayOffset.collectAsStateWithLifecycle()
    LaunchedEffect(pendingDay) {
        pendingDay?.let { offset = it.toInt().coerceIn(0, JournalBookState.DAYS_BACK); viewModel.requestJournalDay(null) }
    }
    // #860 item 4: re-stamp today's journal day on every resume, so a page left open overnight moves to the new day.
    var dayKey by remember { mutableStateOf(journalToday()) }
    val lifecycleOwner = androidx.lifecycle.compose.LocalLifecycleOwner.current
    DisposableEffect(lifecycleOwner) {
        val observer = androidx.lifecycle.LifecycleEventObserver { _, event ->
            if (event == androidx.lifecycle.Lifecycle.Event.ON_RESUME) {
                val key = journalToday()
                if (key != dayKey) dayKey = key
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose { lifecycleOwner.lifecycle.removeObserver(observer) }
    }

    Box(Modifier.fillMaxSize()) {
        // A deep tint behind the page, cool at the top and fading into the canvas, so the cards rest on a colour of
        // the journal's own.
        Box(Modifier.fillMaxSize().background(Brush.verticalGradient(
            0f to Palette.metricCyan.copy(alpha = 0.16f), 0.45f to Palette.restColor.copy(alpha = 0.10f),
            0.85f to Color.Transparent)))
        val scroll = rememberScrollState()
        Column(Modifier.fillMaxSize().verticalScroll(scroll).padding(horizontal = 16.dp)
                .padding(bottom = 48.dp).widthIn(max = ForgeMetrics.maxContentWidth),
            verticalArrangement = Arrangement.spacedBy(12.dp)) {
            PageTitle(title, onBack)
            JournalDayCard(journal, offset, onDayOffset = { offset = it }, dayAnchor = dayKey)
            JournalCard(Modifier.clip(RoundedCornerShape(22.dp)).clickable(onClick = onWhatWorks)) { WhatWentTogether(journal) }
            SettingsShortcutTarget(scroll, showNotifications) { JournalNotificationsCard() }
            // The old journal page's experiments, effects and activity costs, now part of this one.
            onExperiments?.let { open ->
                JournalCard(Modifier.clip(RoundedCornerShape(22.dp)).clickable(onClick = open)) {
                    HealthLinkRow(Icons.Rounded.Science, Forge.colors.textSecondary,
                                  stringResource(R.string.f_journal_experiments), stringResource(R.string.f_journal_experiments_sub),
                                  open)
                }
            }
        }
        ForgeUndoBarHost(journal.undo, Modifier.align(Alignment.BottomCenter))
    }
}

/** The way to What works: a small drawn picture and one line on what the stored effects already say. */
@Composable
private fun WhatWentTogether(journal: JournalBookState) {
    val context = LocalContext.current
    val shown = journal.effects.filter { it.shown }.map { it.behaviourId }.toSet().size
    val next = journal.progress.firstOrNull()
    val line = when {
        shown > 0 -> context.resources.getQuantityString(R.plurals.jb_entries_went_together, shown, shown)
        next != null -> listOf(journalName(journal, next.behaviourId),
            context.resources.getQuantityString(R.plurals.jb_more_days_first_look, next.daysNeeded, next.daysNeeded)).joinToString(": ")
        else -> context.getString(R.string.jb_fills_in)
    }
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Box(Modifier.size(44.dp).clip(RoundedCornerShape(12.dp)).background(Palette.surfaceInset), contentAlignment = Alignment.Center) {
            Box(Modifier.size(26.dp).offset(x = (-6).dp).clip(CircleShape).background(Palette.metricPurple.copy(alpha = 0.22f)))
            Box(Modifier.size(26.dp).offset(x = 6.dp).clip(CircleShape).background(Palette.chargeColor.copy(alpha = 0.28f)))
            Icon(Icons.Rounded.AutoAwesome, contentDescription = null, tint = Palette.textPrimary, modifier = Modifier.size(14.dp))
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(stringResource(R.string.jb_what_went_together), style = NoopType.body, fontWeight = FontWeight.SemiBold,
                color = Palette.textPrimary)
            Text(line, style = NoopType.footnote, color = Palette.textSecondary)
        }
        Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = Palette.textTertiary, modifier = Modifier.size(18.dp))
    }
}
