package com.noop.ui.forge

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.ui.unit.sp
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Air
import androidx.compose.material.icons.rounded.Accessibility
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.Bolt
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.CompareArrows
import androidx.compose.material.icons.rounded.EmojiEvents
import androidx.compose.material.icons.rounded.Explore
import androidx.compose.material.icons.rounded.Flag
import androidx.compose.material.icons.rounded.MenuBook
import androidx.compose.material.icons.rounded.Science
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.ui.AppViewModel
import com.noop.ui.ProfileAvatar
import com.noop.ui.ProfileStore

/**
 * The page behind the profile photo, as iOS's `ForgeYouView` (owner, 2026-12-05): the personal things that have no
 * place in the five tabs, each as a tile, and Settings as one quiet row at the foot. A feature that lives in a tab is
 * not repeated here, so no screen has two homes. Every tile opens a page Android already has.
 */
@Composable
internal fun ForgeYouPage(viewModel: AppViewModel, onClose: () -> Unit, onSearch: (() -> Unit)? = null) {
    val context = LocalContext.current
    // The pages this one opens are siblings of its own overlay, not children of it: the overlay host draws only the
    // top page, so a page opened from inside this one would take this one out of the composition and close itself.
    val more = rememberMoreNavigator()
    var settings by rememberSaveable { mutableStateOf(false) }
    var profile by rememberSaveable { mutableStateOf(false) }
    var badges by rememberSaveable { mutableStateOf(false) }
    var battery by rememberSaveable { mutableStateOf(false) }
    // Read again whenever a page closes, so a photo or name changed in Settings shows at once.
    remember(settings, profile) { ProfileStore.from(context).name }

    ForgeOverlayPage(onDismiss = onClose) {
        YouContent(viewModel, onClose, onProfile = { profile = true }, onSettings = { settings = true },
                   onBadges = { badges = true }, onBattery = { battery = true }, onOpen = { more.push(MoreRoute.Dest(it)) })
    }
    MoreOverlay(more, viewModel, onOpenSettings = { settings = true })
    if (settings) ForgeOverlayPage(onDismiss = { settings = false }) {
        ForgeSettings(viewModel, onClose = { settings = false },
                      onSearch = onSearch?.let { search -> { settings = false; search() } })
    }
    if (profile) ForgeOverlayPage(onDismiss = { profile = false }) {
        ForgeSettings(viewModel, onClose = { profile = false }, initialPage = ForgeSettingsPage.Profile)
    }
    if (battery) ForgeOverlayPage(onDismiss = { battery = false }) {
        ForgeSceneBackdrop(ForgeBackdrop.Canvas) {
            ForgeStrapBatteryPage(viewModel, onBack = { battery = false }, onDevices = { battery = false; settings = true })
        }
    }
    if (badges) ForgeOverlayPage(onDismiss = { badges = false }) {
        ForgeSceneBackdrop(ForgeBackdrop.Canvas) { ForgeGoalsPage(onBack = { badges = false }, initialPage = "badges") }
    }
}

@Composable
private fun YouContent(viewModel: AppViewModel, onClose: () -> Unit, onProfile: () -> Unit, onSettings: () -> Unit,
                       onBadges: () -> Unit, onBattery: () -> Unit, onOpen: (MoreDest) -> Unit) {
    val colors = Forge.colors
    ForgeSceneBackdrop(ForgeBackdrop.Canvas) {
        Column(Modifier.fillMaxSize().statusBarsPadding().verticalScroll(rememberScrollState())
                   .padding(horizontal = ForgeMetrics.screenPadding, vertical = ForgeMetrics.space2),
               verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space5)) {
            YouTitleRow(onClose)
            // The photo large, so the page reads as the person's own; a tap opens the profile.
            Row(Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onProfile),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space4)) {
                ProfileAvatar(64.dp)
                Text(stringResource(R.string.forge_you_profile), style = Forge.type.headline.copy(fontWeight = FontWeight.SemiBold),
                     color = colors.text, modifier = Modifier.weight(1f))
                // The strap's runtime left beside its ring, as iOS's `ForgeYouStrapRuntime`: the battery page's own
                // estimate and wording, hidden while charging or before an estimate can be trusted.
                YouStrapRuntime(viewModel)
                TodayHeaderBattery(viewModel, onBattery)
            }
            Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                YouTile(YouItem.Journal, tall = true, Modifier.weight(1f)) { onOpen(MoreDest.Journal) }
                YouTile(YouItem.Goals, tall = true, Modifier.weight(1f)) { onOpen(MoreDest.Goals) }
            }
            // Everything else in one quiet grid, so the whole page fits one screen: progress first, then the records,
            // then the tools.
            YouItem.grid.chunked(4).forEach { rowItems ->
                Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                    rowItems.forEach { item ->
                        YouTile(item, tall = false, Modifier.weight(1f)) {
                            if (item == YouItem.Badges) onBadges() else onOpen(item.dest!!)
                        }
                    }
                }
            }
            Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp)).background(colors.surface.copy(alpha = 0.72f))
                    .clickable(role = Role.Button, onClick = onSettings).padding(horizontal = ForgeMetrics.space4, vertical = 14.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                Icon(Icons.Rounded.Settings, null, tint = colors.textSecondary, modifier = Modifier.size(20.dp))
                Text(stringResource(R.string.nav_settings), style = Forge.type.body, color = colors.text, modifier = Modifier.weight(1f))
                Icon(Icons.Rounded.ChevronRight, null, tint = colors.textTertiary, modifier = Modifier.size(18.dp))
            }
            Spacer(Modifier.size(ForgeMetrics.space4))
        }
    }
}

@Composable
private fun YouTitleRow(onClose: () -> Unit) {
    val colors = Forge.colors
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        Box(Modifier.size(44.dp).clip(RoundedCornerShape(50)).background(colors.surface.copy(alpha = 0.72f))
                .clickable(role = Role.Button, onClick = onClose), contentAlignment = Alignment.Center) {
            Icon(Icons.AutoMirrored.Rounded.ArrowBack, stringResource(R.string.forge_settings_back),
                 tint = colors.text, modifier = Modifier.size(22.dp))
        }
        Text(stringResource(R.string.forge_you_title), style = Forge.type.title2.copy(fontWeight = FontWeight.Bold), color = colors.text)
    }
}

/** One entry on the page: its words, its colour, its symbol and the page it opens (iOS's `ForgeYouItem`). */
private enum class YouItem(val titleRes: Int, val subRes: Int?, val icon: ImageVector, val dest: MoreDest?) {
    Journal(R.string.forge_more_journal, R.string.forge_you_journal_sub, Icons.Rounded.MenuBook, MoreDest.Journal),
    Goals(R.string.forge_you_my_goals, R.string.forge_you_goals_sub, Icons.Rounded.Flag, MoreDest.Goals),
    WhatWorks(R.string.forge_more_what_works, null, Icons.Rounded.AutoAwesome, MoreDest.Insights),
    Momentum(R.string.forge_momentum_title, null, Icons.Rounded.Bolt, MoreDest.Momentum),
    Badges(R.string.forge_you_achievements, null, Icons.Rounded.EmojiEvents, null),
    Explore(R.string.nav_explore, null, Icons.Rounded.Explore, MoreDest.Explore),
    Records(R.string.forge_log_health_records, null, Icons.Rounded.Science, MoreDest.Biomarkers),
    Body(R.string.forge_body_title, null, Icons.Rounded.Accessibility, MoreDest.Body),
    Breathe(R.string.nav_breathe, null, Icons.Rounded.Air, MoreDest.Breathe),
    Compare(R.string.nav_compare, null, Icons.Rounded.CompareArrows, MoreDest.Compare);

    /** Each entry's own colour, the one its symbol is drawn in, so tile and symbol belong together. */
    @Composable
    fun tint(): Color {
        val c = Forge.colors
        return when (this) {
            Journal -> c.effort
            Goals -> c.charge
            WhatWorks -> c.fat
            Momentum -> ForgeTokens.Color.systemOrange.resolve()
            Badges -> ForgeTokens.Color.systemYellow.resolve()
            Records -> c.protein
            Body -> ForgeTokens.Color.systemTeal.resolve()
            Breathe -> c.carbs
            Explore -> c.carbs
            Compare -> c.rest
        }
    }

    companion object {
        /** The small tiles, in reading order: progress, records, tools. */
        val grid = listOf(WhatWorks, Momentum, Badges, Explore, Records, Body, Breathe, Compare)
    }
}

/** A tile: the item's symbol, its name and, on the two large tiles, one line of what it holds, with a wash of its colour. */
@Composable
private fun YouTile(item: YouItem, tall: Boolean, modifier: Modifier, onClick: () -> Unit) {
    val colors = Forge.colors
    val tint = item.tint()
    val shape = RoundedCornerShape(if (tall) 24.dp else 20.dp)
    Box(modifier.clip(shape).background(colors.surface.copy(alpha = 0.72f))
            .background(Brush.verticalGradient(listOf(tint.copy(alpha = 0.16f), tint.copy(alpha = 0.02f))))
            .clickable(role = Role.Button, onClick = onClick)) {
        if (tall) {
            Column(Modifier.fillMaxWidth().heightIn(min = 190.dp).padding(ForgeMetrics.space4), verticalArrangement = Arrangement.SpaceBetween) {
                Icon(item.icon, null, tint = tint, modifier = Modifier.size(56.dp))
                Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                    Text(stringResource(item.titleRes), style = Forge.type.headline.copy(fontWeight = FontWeight.SemiBold),
                         color = colors.text, maxLines = 1)
                    Text(item.subRes?.let { stringResource(it) } ?: "", style = Forge.type.caption, color = colors.textSecondary,
                         minLines = 2, maxLines = 2)
                }
            }
        } else {
            Column(Modifier.fillMaxWidth().padding(horizontal = 2.dp, vertical = ForgeMetrics.space4),
                   horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Icon(item.icon, null, tint = tint, modifier = Modifier.size(36.dp))
                // Hyphenated, so a long German word breaks at a syllable ("Gesundheits-akte") and not before its last letter.
                Text(stringResource(item.titleRes), style = Forge.type.caption.copy(fontWeight = FontWeight.SemiBold, fontSize = 11.sp,
                     hyphens = androidx.compose.ui.text.style.Hyphens.Auto,
                     lineBreak = androidx.compose.ui.text.style.LineBreak.Paragraph),
                     color = colors.text, textAlign = TextAlign.Center, minLines = 2, maxLines = 2)
            }
        }
    }
}

@Composable
private fun YouStrapRuntime(viewModel: AppViewModel) {
    val live by viewModel.live.collectAsState()
    val hours = rememberStrapHoursLeft(viewModel, rememberBatterySamples(viewModel))
    runtimeLeftText(live.charging == true, hours)?.let {
        Text(it, style = Forge.type.footnote.copy(fontWeight = FontWeight.Medium), color = Forge.colors.textSecondary, maxLines = 1)
    }
}
