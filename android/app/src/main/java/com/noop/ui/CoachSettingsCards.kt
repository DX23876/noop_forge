package com.noop.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.NorthEast
import androidx.compose.material.icons.rounded.NorthWest
import androidx.compose.material.icons.rounded.SouthEast
import androidx.compose.material.icons.rounded.SouthWest
import androidx.compose.material.icons.rounded.UnfoldMore
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.noop.R
import com.noop.core.CoreCoach
import com.noop.core.StudioText
import org.json.JSONObject

/** The stored access-mode id for the deep-insights level (an id, never shown). */
private const val ACCESS_DEEP_INSIGHTS = "deepInsights"

/**
 * Which part of [CoachSharedSettingsCards] to draw: the coaching cards, the privacy cards, or all of them. Coaching
 * is the Personality page; Contact holds the proactive level ("When the coach gets in touch").
 */
internal enum class CoachSharedPart { All, Coaching, Privacy, Contact }

/**
 * The coaching and data-access cards of the iOS coach settings (`CoachSettingsView`'s Coaching and Privacy & data
 * pages): coaching style, reply length, proactive messages, emoji, the privacy level and
 * each data-access purpose. Every value lives in the shared coach; every label comes from the iOS catalogue.
 */
@Composable
internal fun CoachSharedSettingsCards(vm: CoachViewModel, part: CoachSharedPart = CoachSharedPart.All) {
    val settings by vm.coachSettings.collectAsStateWithLifecycle()
    LaunchedEffect(Unit) { vm.loadCoachSettings() }
    val s = settings ?: return
    fun set(key: String, value: Any) = vm.updateCoachSettings(JSONObject().put(key, value))
    val l = s.labels

    // Quick presets (`presetBar`): one tap sets style, voice, emoji, proactive messages and reply length.
    val coaching = part == CoachSharedPart.All || part == CoachSharedPart.Coaching
    val privacy = part == CoachSharedPart.All || part == CoachSharedPart.Privacy
    val contact = part == CoachSharedPart.All || part == CoachSharedPart.Contact
    if (coaching && s.presets.isNotEmpty()) NoopCard(padding = 14.dp, tint = Palette.chargeColor) {
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(l["presets"].orEmpty(), style = NoopType.subhead, color = Palette.textPrimary)
            Text(l["presetsDetail"].orEmpty(), style = NoopType.footnote, color = Palette.textSecondary)
            s.presets.forEach { p ->
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).clickable { set("preset", p.id) }
                        .padding(vertical = 4.dp)) {
                    Text(p.label, style = NoopType.subhead, color = Palette.textPrimary)
                    Text(p.detail, style = NoopType.footnote, color = Palette.textSecondary)
                }
            }
        }
    }
    if (coaching) ChoiceCard(uiString(R.string.coach_settings_style), s.personas, s.persona) { set("persona", it) }
    if (coaching) ChoiceCard(uiString(R.string.coach_settings_length), s.verbosities, s.verbosity) { set("verbosity", it) }
    if (contact) ChoiceCard(uiString(R.string.coach_settings_proactive), s.proactives, s.proactive) { set("proactive", it) }
    if (contact) Text(StudioText.t("The coach only reaches out on a real milestone or a run of missed sessions — never chatter. Each message uses your provider (and your tokens)."),
                      style = NoopType.caption, color = Palette.textTertiary)
    // The weekly look at a followed Training Studio plan, offered with normal check-ins as on the iPhone.
    if (contact && s.proactive == "normal") NoopCard(padding = 14.dp, tint = Palette.chargeColor) {
        ToggleRow(l["studio"].orEmpty(), l["studioDetail"], s.studioReview) { set("studioReview", it) }
    }
    // The daily letters (`dailyLettersBar`): morning once the night is scored, never before its time; evening at
    // wind-down with one journal question, in the wind-down reminder's place.
    if (contact) NoopCard(padding = 14.dp, tint = Palette.chargeColor) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            ToggleRow(l["morningLetter"].orEmpty(), l["morningLetterDetail"], s.morningLetter) {
                set("morningLetter", it)
            }
            if (s.morningLetter) Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text(l["notBefore"].orEmpty(), style = NoopType.footnote, color = Palette.textTertiary,
                     modifier = Modifier.weight(1f))
                TimeChip(s.letterEarliest, l["notBefore"].orEmpty()) { set("letterEarliest", it) }
            }
            ToggleRow(l["eveningLetter"].orEmpty(), l["eveningLetterDetail"], s.eveningLetter) {
                set("eveningLetter", it)
            }
            if ((s.morningLetter || s.eveningLetter) && s.letterLengths.isNotEmpty()) {
                Text(l["letterLength"].orEmpty(), style = NoopType.subhead, color = Palette.textPrimary)
                Segmented(s.letterLengths, s.letterLength) { set("letterLength", it) }
            }
        }
    }
    if (coaching) NoopCard(padding = 14.dp, tint = Palette.chargeColor) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            ToggleRow(uiString(R.string.coach_settings_emoji),
                      StudioText.t(if (s.emoji) "On: the coach may use the odd, well-placed emoji." else "Off: replies are plain text only."),
                      s.emoji) { set("emoji", it) }
        }
    }
    if (privacy) CoachDataLevelCards(vm, s)
}

/**
 * One choice for what the coach may read, from Off to Expert (`dataLevelBar`). Off is the sharing switch turned off;
 * every other step turns sharing on with that level's areas. The areas themselves stay adjustable one by one behind
 * "Fine-tune access", under what the access is used for (`dataAccessSubpage`).
 */
@Composable
private fun CoachDataLevelCards(vm: CoachViewModel, s: CoreCoach.CoachSettings) {
    val context = androidx.compose.ui.platform.LocalContext.current
    val consent by vm.consent.collectAsStateWithLifecycle()
    var menu by androidx.compose.runtime.remember { androidx.compose.runtime.mutableStateOf(false) }
    var fineTune by androidx.compose.runtime.saveable.rememberSaveable { androidx.compose.runtime.mutableStateOf(false) }
    val off = StudioText.t("Off")
    val title = StudioText.t("What the coach may read")
    val chosen = if (consent) s.accessModes.firstOrNull { it.id == s.accessMode }?.label.orEmpty() else off
    NoopCard(padding = 14.dp, tint = Palette.chargeColor) {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(Modifier.fillMaxWidth().heightIn(min = 48.dp)
                    .clickable(role = androidx.compose.ui.semantics.Role.Button) { menu = true },
                verticalAlignment = Alignment.CenterVertically) {
                Text(title, style = NoopType.subhead, color = Palette.textPrimary, modifier = Modifier.weight(1f))
                Box {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(chosen, style = NoopType.subhead, color = Palette.accent)
                        androidx.compose.material3.Icon(androidx.compose.material.icons.Icons.Rounded.UnfoldMore,
                                                        contentDescription = null, tint = Palette.accent)
                    }
                    androidx.compose.material3.DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                        androidx.compose.material3.DropdownMenuItem(text = { Text(off) },
                            onClick = { menu = false; vm.setConsent(context, false) })
                        s.accessModes.forEach { mode ->
                            androidx.compose.material3.DropdownMenuItem(text = { Text(mode.label) }, onClick = {
                                menu = false
                                fineTune = mode.id == "expert"
                                vm.setConsent(context, true)
                                vm.updateCoachSettings(JSONObject().put("accessMode", mode.id))
                            })
                        }
                    }
                }
            }
            val access = if (!consent) StudioText.t("Off: the coach answers generally and sends none of your metrics.")
                else when (s.accessMode) {
                    "essentials" -> StudioText.t("Core health, workouts, planning and memory.")
                    "personal" -> StudioText.t("Adds stress, ordinary logs and personal patterns.")
                    ACCESS_DEEP_INSIGHTS -> StudioText.t("Adds compact long-term trends; sensitive journal data stays off.")
                    else -> StudioText.t("Custom access choices. Sensitive journal data needs its own extra switch.")
                }
            Text(
                access,
                style = NoopType.footnote, color = Palette.textSecondary,
            )
        }
    }
    if (!consent) return
    NoopCard(padding = 14.dp, tint = Palette.chargeColor) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(StudioText.t("How this access is used"), style = NoopType.subhead, color = Palette.textPrimary)
            Text(StudioText.t("Before each answer, Forge checks your question and the privacy level below on this device. It selects only the relevant local summary, permitted tool result or approved text-memory match — for example a recent recovery trend for a recovery question."),
                 style = NoopType.footnote, color = Palette.textSecondary)
            Text(StudioText.t("Your provider cannot browse your database, request a new permission, or receive raw sensor streams. Nomic searches approved text locally; it never receives numerical health histories. Long-term questions use compact aggregates only when Deep insights is allowed. Sensitive journal answers always need their own separate switch."),
                 style = NoopType.footnote, color = Palette.textSecondary)
            if (!fineTune && s.accessMode != "expert") androidx.compose.material3.TextButton(onClick = { fineTune = true }) {
                Text(StudioText.t("Fine-tune access"), color = Palette.accent)
            } else s.purposes.forEach { p ->
                ToggleRow(p.label, p.detail, p.on) { vm.updateCoachSettings(JSONObject().put("purpose", p.id).put("on", it)) }
            }
        }
    }
}

/** "Show Coach on Today" and its avatar switch (`coachVisibilityBar`); shown while the coach is switched on. */
@Composable
internal fun CoachTodayCard(vm: CoachViewModel) {
    val settings by vm.coachSettings.collectAsStateWithLifecycle()
    val s = settings ?: return
    val context = androidx.compose.ui.platform.LocalContext.current
    if (!BottomBarStyleStore.coachEnabled) return
    var shown by androidx.compose.runtime.remember { androidx.compose.runtime.mutableStateOf(CoachTodayPrefs.shown(context)) }
    var avatar by androidx.compose.runtime.remember { androidx.compose.runtime.mutableStateOf(CoachTodayPrefs.avatar(context)) }
    NoopCard(padding = 14.dp, tint = Palette.chargeColor) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            ToggleRow(s.labels["today"].orEmpty(), s.labels["todayDetail"], shown) { shown = it; CoachTodayPrefs.setShown(context, it) }
            if (shown) ToggleRow(s.labels["todayAvatar"].orEmpty(), s.labels["todayAvatarDetail"], avatar) {
                avatar = it; CoachTodayPrefs.setAvatar(context, it)
            }
        }
    }
    if (shown) CoachEntryCard(s.labels)
}

/**
 * "Coach entry" (`coachEntryBar`): the banner and the floating button, each on its own, and while the button shows,
 * its corner (`buttonPlacementControls`: four icons, none lit once it was dragged) and the lock.
 */
@Composable
private fun CoachEntryCard(labels: Map<String, String>) {
    val context = androidx.compose.ui.platform.LocalContext.current
    CoachTodayPrefs.version // read, so a change made here draws the card again
    val floating = CoachTodayPrefs.floating(context)
    val corner = CoachTodayPrefs.corner(context)
    NoopCard(padding = 14.dp, tint = Palette.chargeColor) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(labels["entry"].orEmpty(), style = NoopType.subhead, color = Palette.textPrimary)
            ToggleRow(labels["banner"].orEmpty(), labels["bannerDetail"], CoachTodayPrefs.banner(context)) {
                CoachTodayPrefs.setBanner(context, it)
            }
            ToggleRow(labels["floating"].orEmpty(), labels["floatingDetail"], floating) {
                CoachTodayPrefs.setFloating(context, it)
            }
            if (floating) {
                Overline(labels["position"].orEmpty())
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    CoachTodayPrefs.corners.forEach { c ->
                        val on = c == corner
                        Box(
                            Modifier.weight(1f).clip(RoundedCornerShape(10.dp))
                                .background(if (on) solidButton().fill else Palette.surfaceInset)
                                .clickable { CoachTodayPrefs.setCorner(context, c) }
                                .heightIn(min = 48.dp)
                                .semantics { this.selected = on },
                            contentAlignment = Alignment.Center,
                        ) {
                            androidx.compose.material3.Icon(cornerIcon(c), contentDescription = labels["corner.$c"],
                                tint = if (on) solidButton().ink else Palette.textSecondary)
                        }
                    }
                }
                val cornerKey = if (corner == "custom") "dragged" else "pinned.$corner"
                Text(labels[cornerKey].orEmpty(), style = NoopType.footnote, color = Palette.textSecondary)
                ToggleRow(labels["lock"].orEmpty(), labels["lockDetail"], CoachTodayPrefs.locked(context)) {
                    CoachTodayPrefs.setLocked(context, it)
                }
            }
        }
    }
}

private fun cornerIcon(corner: String) = when (corner) {
    "topLeading" -> androidx.compose.material.icons.Icons.Rounded.NorthWest
    "topTrailing" -> androidx.compose.material.icons.Icons.Rounded.NorthEast
    "bottomLeading" -> androidx.compose.material.icons.Icons.Rounded.SouthWest
    else -> androidx.compose.material.icons.Icons.Rounded.SouthEast
}

/** "Enable AI Coach" (`coachFeatureBar`): off hides the coach and its check-ins; chats and data stay saved. */
@Composable
internal fun CoachFeatureCard(vm: CoachViewModel) {
    val settings by vm.coachSettings.collectAsStateWithLifecycle()
    LaunchedEffect(Unit) { vm.loadCoachSettings() }
    val s = settings ?: return
    val context = androidx.compose.ui.platform.LocalContext.current
    val on = BottomBarStyleStore.coachEnabled
    NoopCard(padding = 14.dp, tint = Palette.chargeColor) {
        ToggleRow(s.labels["feature"].orEmpty(), s.labels[if (on) "featureOn" else "featureOff"], on) {
            vm.setCoachFeature(context, it)
        }
    }
}

/**
 * The background models per role (`backgroundModelsSection`): chat summaries, card analyses and the closer look,
 * each empty to fall back as on iOS. A model name is saved when the field loses focus or Done is pressed.
 */
@Composable
internal fun CoachBackgroundModelsCard(vm: CoachViewModel) {
    val settings by vm.coachSettings.collectAsStateWithLifecycle()
    val s = settings ?: return
    val l = s.labels
    NoopCard(padding = 14.dp, tint = Palette.chargeColor) {
        Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(l["models"].orEmpty(), style = NoopType.subhead, color = Palette.textPrimary)
                Text(l["modelsDetail"].orEmpty(), style = NoopType.footnote, color = Palette.textSecondary)
            }
            RoleModelField(l["summary"], l["summaryDetail"], s.memoryModel, null) {
                vm.updateCoachSettings(JSONObject().put("memoryModel", it))
            }
            RoleModelField(l["card"], l["cardDetail"], s.cardModel, null) {
                vm.updateCoachSettings(JSONObject().put("cardModel", it))
            }
            RoleModelField(l["deep"], l["deepDetail"], s.deepModel, l["deepOff"]) {
                vm.updateCoachSettings(JSONObject().put("deepModel", it))
            }
            s.backgroundFailure?.let { Text(it, style = NoopType.footnote, color = Palette.textTertiary) }
        }
    }
}

@Composable
private fun RoleModelField(title: String?, caption: String?, value: String, emptyLabel: String?, onSave: (String) -> Unit) {
    var draft by androidx.compose.runtime.saveable.rememberSaveable(value) { androidx.compose.runtime.mutableStateOf(value) }
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(title.orEmpty(), style = NoopType.subhead, color = Palette.textPrimary)
        Text(caption.orEmpty(), style = NoopType.footnote, color = Palette.textSecondary)
        androidx.compose.material3.OutlinedTextField(
            value = draft, onValueChange = { draft = it }, singleLine = true, colors = noopFieldColors(),
            placeholder = emptyLabel?.let { { Text(it, color = Palette.textTertiary) } },
            keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(imeAction = androidx.compose.ui.text.input.ImeAction.Done),
            keyboardActions = androidx.compose.foundation.text.KeyboardActions(onDone = { if (draft != value) onSave(draft.trim()) }),
            modifier = Modifier.fillMaxWidth().onFocusChanged { if (!it.isFocused && draft != value) onSave(draft.trim()) },
        )
    }
}

/** What the questions cost (`tokenUsageBar`, `cumulativeUsageBar`), shown once a question was counted. */
@Composable
internal fun CoachUsageCard(vm: CoachViewModel) {
    val settings by vm.coachSettings.collectAsStateWithLifecycle()
    val s = settings ?: return
    if (s.usage.isEmpty()) return
    NoopCard(padding = 14.dp, tint = Palette.chargeColor) {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(s.labels["usage"].orEmpty(), style = NoopType.subhead, color = Palette.textPrimary)
            s.usage.forEach { u ->
                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(u.title, style = NoopType.caption, color = Palette.textTertiary)
                    Text(u.line, style = NoopType.footnote, color = Palette.textSecondary)
                    u.detail?.let { Text(it, style = NoopType.footnote, color = Palette.textTertiary) }
                }
            }
            Text(s.labels["usageNote"].orEmpty(), style = NoopType.caption, color = Palette.textSecondary)
        }
    }
}

/** A segmented choice with the selected option's one-line explanation under it. */
@Composable
private fun ChoiceCard(title: String, choices: List<CoreCoach.Choice>, selected: String, onPick: (String) -> Unit) {
    NoopCard(padding = 14.dp, tint = Palette.chargeColor) {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Overline(title)
            Segmented(choices, selected, onPick)
            choices.firstOrNull { it.id == selected }?.detail?.takeIf { it.isNotEmpty() }?.let {
                Text(it, style = NoopType.footnote, color = Palette.textSecondary)
            }
        }
    }
}

@Composable
internal fun Segmented(choices: List<CoreCoach.Choice>, selected: String, onPick: (String) -> Unit) {
    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(Palette.surfaceInset).padding(3.dp)) {
        choices.forEach { c ->
            val on = c.id == selected
            Box(
                Modifier.weight(1f).clip(RoundedCornerShape(10.dp))
                    .background(if (on) Palette.surfaceRaised else Color.Transparent)
                    .clickable { onPick(c.id) }
                    .padding(vertical = 8.dp, horizontal = 4.dp)
                    .semantics { this.selected = on },
                contentAlignment = Alignment.Center,
            ) {
                Text(c.label, style = NoopType.subhead, textAlign = TextAlign.Center, maxLines = 2,
                     color = if (on) Palette.textPrimary else Palette.textSecondary)
            }
        }
    }
}

@Composable
internal fun ToggleRow(title: String, detail: String?, checked: Boolean, onChange: (Boolean) -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, style = NoopType.subhead, color = Palette.textPrimary)
            if (!detail.isNullOrEmpty()) Text(detail, style = NoopType.footnote, color = Palette.textSecondary)
        }
        Switch(checked = checked, onCheckedChange = onChange)
    }
}

/**
 * What the coach may read, before a service is connected (iOS `readPreviewCard`): the choice of what may be read comes
 * before the choice of provider. Choosing a level only stores it; sharing itself stays off until it is switched on.
 */
@Composable
internal fun CoachReadPreviewCard(vm: CoachViewModel) {
    val s = vm.coachSettings.collectAsStateWithLifecycle().value
    androidx.compose.runtime.LaunchedEffect(Unit) { vm.loadCoachSettings() }
    val preview = s?.preview ?: return
    var menu by androidx.compose.runtime.remember { androidx.compose.runtime.mutableStateOf(false) }
    val choices = s.accessModes.filter { it.id != "expert" || preview.mode == "expert" }
    NoopCard(padding = 14.dp) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(StudioText.t("What the coach may read"), style = NoopType.headline, color = Palette.textPrimary)
            com.noop.ui.forge.LargeTextPair(Modifier.heightIn(min = 48.dp)
                    .clickable(role = androidx.compose.ui.semantics.Role.Button) { menu = true },
                leading = { Text(StudioText.t("Privacy level"), style = NoopType.subhead, color = Palette.textSecondary) }, trailing = {
                Box {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(choices.firstOrNull { it.id == preview.mode }?.label.orEmpty(),
                             style = NoopType.subhead, color = Palette.accent)
                        androidx.compose.material3.Icon(androidx.compose.material.icons.Icons.Rounded.UnfoldMore,
                                                        contentDescription = null, tint = Palette.accent)
                    }
                    androidx.compose.material3.DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                        choices.forEach { mode ->
                            androidx.compose.material3.DropdownMenuItem(text = { Text(mode.label) }, onClick = {
                                menu = false
                                vm.updateCoachSettings(JSONObject().put("accessMode", mode.id))
                            })
                        }
                    }
                }
            })
            PreviewList(StudioText.t("Goes along when you ask"), preview.granted, granted = true)
            PreviewList(StudioText.t("Not at this level"), preview.withheld, granted = false)
            PreviewList(StudioText.t("Never goes along"),
                        listOf(StudioText.t("Raw sensor readings"), StudioText.t("Browsing your database")), granted = false)
            Text(StudioText.t("Opening this page sends nothing. Health data goes along only after you connect and turn on sharing under Privacy & data."),
                 style = NoopType.footnote, color = Palette.textSecondary)
        }
    }
}

@Composable
private fun PreviewList(title: String, items: List<String>, granted: Boolean) {
    if (items.isEmpty()) return
    Column(Modifier.semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(title, style = NoopType.footnote, color = Palette.textSecondary)
        items.forEach { item ->
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                androidx.compose.material3.Icon(
                    if (granted) androidx.compose.material.icons.Icons.Rounded.Check
                    else androidx.compose.material.icons.Icons.Rounded.Close,
                    contentDescription = null, tint = if (granted) Palette.statusPositive else Palette.textTertiary,
                    modifier = Modifier.size(16.dp))
                Text(item, style = NoopType.subhead, color = if (granted) Palette.textPrimary else Palette.textSecondary)
            }
        }
    }
}
