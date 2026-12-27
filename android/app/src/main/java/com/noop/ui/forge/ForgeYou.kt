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
import androidx.compose.material.icons.rounded.Bedtime
import androidx.compose.material.icons.rounded.Hotel
import androidx.compose.material.icons.rounded.Accessibility
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.Bolt
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.CompareArrows
import androidx.compose.material.icons.rounded.EmojiEvents
import androidx.compose.material.icons.rounded.Explore
import androidx.compose.material.icons.rounded.Flag
import androidx.compose.material.icons.automirrored.rounded.Help
import androidx.compose.material.icons.rounded.Folder
import androidx.compose.material.icons.rounded.MenuBook
import androidx.compose.material.icons.rounded.Science
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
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
import com.noop.ui.legibleOnWash

/**
 * The page behind the header's person, as iOS's `ForgeYouView` (usability round, 2026-12-26): the profile, the journal and
 * the goals as two tiles, then achievements, the strap, the stored data, what the app learned and help, as the rows both
 * phones share (`AppPages.list(.you)`). The gear at the top right opens Settings.
 */
@Composable
internal fun ForgeYouPage(viewModel: AppViewModel, onClose: () -> Unit, onSearch: (() -> Unit)? = null) {
    val context = LocalContext.current
    // The pages this one opens are siblings of its own overlay, not children of it: the overlay host draws only the
    // top page, so a page opened from inside this one would take this one out of the composition and close itself.
    val more = rememberMoreNavigator()
    var settings by rememberSaveable { mutableStateOf(false) }
    var profile by rememberSaveable { mutableStateOf(false) }
    var battery by rememberSaveable { mutableStateOf(false) }
    var finish by rememberSaveable { mutableStateOf(false) }
    // Read again whenever a page closes, so a photo or name changed in Settings shows at once.
    remember(settings, profile) { ProfileStore.from(context).name }

    ForgeOverlayPage(onDismiss = onClose) {
        YouContent(viewModel, onClose, onProfile = { profile = true }, onSettings = { settings = true },
                   onBattery = { battery = true }, onFinishSetup = { finish = true }, onOpen = { more.push(MoreRoute.Dest(it)) })
    }
    MoreOverlay(more, viewModel, onOpenSettings = { settings = true })
    if (settings) ForgeOverlayPage(onDismiss = { settings = false }) {
        ForgeSettings(viewModel, onClose = { settings = false },
                      onSearch = onSearch?.let { search -> { settings = false; search() } })
    }
    if (profile) ForgeOverlayPage(onDismiss = { profile = false }) {
        ForgeSettings(viewModel, onClose = { profile = false }, initialPage = ForgeSettingsPage.Profile)
    }
    if (finish) ForgeOverlayPage(onDismiss = { finish = false }) {
        ForgeSettings(viewModel, onClose = { finish = false }, initialSub = ForgeSettingsSub.FinishSetup)
    }
    if (battery) ForgeOverlayPage(onDismiss = { battery = false }) {
        ForgeSceneBackdrop(ForgeBackdrop.Canvas) {
            ForgeStrapBatteryPage(viewModel, onBack = { battery = false }, onDevices = { battery = false; more.push(MoreRoute.Dest(MoreDest.Strap)) })
        }
    }
}

@Composable
private fun YouContent(viewModel: AppViewModel, onClose: () -> Unit, onProfile: () -> Unit, onSettings: () -> Unit,
                       onBattery: () -> Unit, onFinishSetup: () -> Unit, onOpen: (MoreDest) -> Unit) {
    val colors = Forge.colors
    ForgeSceneBackdrop(ForgeBackdrop.Canvas) {
        Column(Modifier.fillMaxSize().statusBarsPadding().verticalScroll(rememberScrollState())
                   .padding(horizontal = ForgeMetrics.screenPadding, vertical = ForgeMetrics.space2),
               verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space5)) {
            YouTitleRow(onClose, onSettings)
            // The photo large, so the page reads as the person's own; a tap opens the profile.
            Row(Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onProfile),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space4)) {
                ProfileAvatar(64.dp)
                // The wearer's name once given, as iOS's header.
                Text(ProfileStore.from(LocalContext.current).name.ifBlank { stringResource(R.string.forge_you_profile) }, style = Forge.type.headline.copy(fontWeight = FontWeight.SemiBold),
                     color = colors.text, modifier = Modifier.weight(1f))
                // The strap's runtime left beside its ring, as iOS's `ForgeYouStrapRuntime`: the battery page's own
                // estimate and wording, hidden while charging or before an estimate can be trusted.
                YouStrapRuntime(viewModel)
                TodayHeaderBattery(viewModel, onBattery)
            }
            YouGroundFacts(viewModel, onAlarms = { onOpen(MoreDest.Alarms) })
            Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                YouTile(YouItem.Journal, tall = true, Modifier.weight(1f)) { onOpen(MoreDest.Journal) }
                YouTile(YouItem.Goals, tall = true, Modifier.weight(1f)) { onOpen(MoreDest.Goals) }
            }
            ForgeFinishSetupLine(onFinishSetup)
            rememberAppPages()?.lists?.get("you")?.let { ForgeAllInGroups(it, onOpen = onOpen) }
            Spacer(Modifier.size(ForgeMetrics.space4))
        }
    }
}

/**
 * Two quiet facts the sleep advice rests on, under the head, as iOS's `ForgeYouGroundFacts`: the sleep need and
 * tonight's bedtime, each with where it comes from. Both read existing sources and compute nothing: the need is the
 * wind-down store's (the one the Sleep tab states), the bedtime counts it back from tomorrow's wake as the Sleep tab's
 * tonight card does. The bedtime opens Alarms, where the wake time is set.
 */
@Composable
private fun YouGroundFacts(viewModel: AppViewModel, onAlarms: () -> Unit) {
    val context = LocalContext.current
    val colors = Forge.colors
    val wind = remember { com.noop.alarm.WindDownStore.from(context) }
    val wakeSet = remember { com.noop.alarm.SmartAlarmStore.from(context).hasSetWakeTime }
    val need = wind.sleepNeedMinutes
    val bed = rememberTomorrowWake(viewModel).minusMinutes(need.toLong())
    val clock = rememberClockFormatter()
    Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        YouFact(Icons.Rounded.Bedtime, stringResource(R.string.forge_you_sleep_need),
                durationWords(need),
                stringResource(if (wind.hasLearnedSleepNeed) R.string.forge_you_learned else R.string.forge_you_starting_value),
                colors.rest, Modifier.weight(1f), onClick = null)
        YouFact(Icons.Rounded.Hotel, stringResource(R.string.forge_you_bedtime), bed.format(clock),
                stringResource(if (wakeSet) R.string.forge_you_from_wake else R.string.forge_you_starting_value),
                colors.rest, Modifier.weight(1f), onClick = onAlarms)
    }
}

@Composable
private fun YouFact(icon: ImageVector, label: String, value: String, source: String, tint: Color, modifier: Modifier,
                    onClick: (() -> Unit)?) {
    val colors = Forge.colors
    val shape = RoundedCornerShape(ForgeMetrics.lRadius)
    Row(modifier.clip(shape).background(forgeCardSurface())
            .then(if (onClick != null) Modifier.clickable(role = Role.Button, onClick = onClick) else Modifier)
            .padding(horizontal = ForgeMetrics.space3, vertical = ForgeMetrics.space2),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        Box(Modifier.size(30.dp).clip(RoundedCornerShape(50)).background(tint.copy(alpha = 0.15f)), contentAlignment = Alignment.Center) {
            Icon(icon, null, tint = tint.legibleOnWash(0.15f), modifier = Modifier.size(16.dp))
        }
        Column {
            Text(label, style = Forge.type.caption, color = colors.textSecondary, maxLines = 2)
            Text(value, style = Forge.type.headline.copy(fontWeight = FontWeight.SemiBold), color = colors.text, maxLines = 1)
            Text(source, style = Forge.type.caption.copy(fontSize = ForgeDisplaySize.caption2), color = colors.textTertiary, maxLines = 2)
        }
    }
}

@Composable
private fun YouTitleRow(onClose: () -> Unit, onSettings: () -> Unit) {
    val colors = Forge.colors
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        Box(Modifier.size(44.dp).clip(RoundedCornerShape(50)).background(colors.surface.copy(alpha = 0.72f))
                .clickable(role = Role.Button, onClick = onClose), contentAlignment = Alignment.Center) {
            Icon(Icons.AutoMirrored.Rounded.ArrowBack, stringResource(R.string.forge_settings_back),
                 tint = colors.text, modifier = Modifier.size(22.dp))
        }
        Text(stringResource(R.string.forge_you_title), style = Forge.type.title2.copy(fontWeight = FontWeight.Bold), color = colors.text,
             modifier = Modifier.weight(1f))
        val label = stringResource(R.string.nav_settings)
        Box(Modifier.size(48.dp).clip(RoundedCornerShape(50)).clickable(role = Role.Button, onClick = onSettings), contentAlignment = Alignment.Center) {
            Icon(Icons.Rounded.Settings, label, tint = colors.text, modifier = Modifier.size(24.dp))
        }
    }
}

/** One of the two large tiles (iOS's `ForgeYouItem`): the journal and the goals, each in its menu topic. */
private enum class YouItem(val titleRes: Int, val subRes: Int?, val icon: ImageVector, val topic: MenuTopic) {
    Journal(R.string.forge_more_journal, R.string.forge_you_journal_sub, Icons.Rounded.MenuBook, MenuTopic.journal),
    Goals(R.string.forge_you_my_goals, R.string.forge_you_goals_sub, Icons.Rounded.Flag, MenuTopic.goals);

    /** The symbol's tile colour: its topic's hue (the menu-colour rule of 2026-12-18). */
    @Composable
    fun tint(): Color = topic.symbol()
}

/** A tile: the item's symbol, its name and, on the two large tiles, one line of what it holds, with a wash of its colour. */
@Composable
private fun YouTile(item: YouItem, tall: Boolean, modifier: Modifier, onClick: () -> Unit) {
    val colors = Forge.colors
    val tint = item.tint()
    val shape = RoundedCornerShape(if (tall) ForgeMetrics.featureRadius else ForgeMetrics.sheetRadius)
    // Neutral, the colour on the symbol only (calm-chrome round, 2026-12-14, as iOS).
    Box(modifier.clip(shape).background(forgeCardSurface())
            .clickable(role = Role.Button, onClick = onClick)) {
        if (tall) {
            Column(Modifier.fillMaxWidth().heightIn(min = 190.dp).padding(ForgeMetrics.space4), verticalArrangement = Arrangement.SpaceBetween) {
                // A larger tile of the menu rows' shape (ForgeMenuIcon), the card's own symbol.
                ForgeMenuIcon(item.icon, tint, 52.dp)
                Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                    Text(stringResource(item.titleRes), style = Forge.type.headline.copy(fontWeight = FontWeight.SemiBold),
                         color = colors.text, maxLines = 2)
                    Text(item.subRes?.let { stringResource(it) } ?: "", style = Forge.type.caption, color = colors.textSecondary,
                         minLines = 2, maxLines = 2)
                }
            }
        } else {
            Column(Modifier.fillMaxWidth().padding(horizontal = 2.dp, vertical = ForgeMetrics.space4),
                   horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                ForgeMenuIcon(item.icon, tint, 36.dp)
                // Hyphenated, so a long German word breaks at a syllable ("Gesundheits-akte") and not before its last letter.
                Text(stringResource(item.titleRes), style = Forge.type.caption.copy(fontWeight = FontWeight.SemiBold, fontSize = ForgeDisplaySize.caption2,
                     hyphens = androidx.compose.ui.text.style.Hyphens.Auto,
                     lineBreak = androidx.compose.ui.text.style.LineBreak.Paragraph),
                     color = colors.text, textAlign = TextAlign.Center, minLines = 2, maxLines = 2)
                // What is behind the tile, in a few grey words (iOS's small-tile subtitle).
                item.subRes?.let {
                    Text(stringResource(it), style = Forge.type.caption.copy(fontSize = ForgeDisplaySize.tiny, lineHeight = 12.sp),
                         color = colors.textSecondary, textAlign = TextAlign.Center, minLines = 2, maxLines = 2)
                }
            }
        }
    }
}

@Composable
private fun YouStrapRuntime(viewModel: AppViewModel) {
    val charging = rememberLive(viewModel) { it.charging == true }
    val hours = rememberStrapHoursLeft(viewModel, rememberBatterySamples(viewModel))
    runtimeLeftText(charging, hours)?.let {
        Text(it, style = Forge.type.footnote.copy(fontWeight = FontWeight.Medium), color = Forge.colors.textSecondary, maxLines = 1)
    }
}
