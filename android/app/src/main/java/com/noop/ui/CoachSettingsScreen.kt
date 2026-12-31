package com.noop.ui

import androidx.compose.runtime.LaunchedEffect
import androidx.compose.material3.Switch
import com.noop.R
import com.noop.ai.AiProvider
import com.noop.core.StudioText
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.ArrowDropDown
import androidx.compose.material.icons.rounded.Key
import androidx.compose.material.icons.rounded.Link
import androidx.compose.material.icons.rounded.Lock
import androidx.compose.material.icons.rounded.Psychology
import androidx.compose.material.icons.rounded.TrackChanges
import androidx.compose.material.icons.rounded.Tune
import androidx.compose.material.icons.rounded.Forum
import androidx.compose.material.icons.rounded.NotificationsActive
import androidx.compose.ui.graphics.vector.ImageVector
import com.noop.ui.forge.ForgeCard
import com.noop.ui.forge.ForgeMetrics
import com.noop.ui.forge.ForgePageLoading
import com.noop.ui.forge.ForgeTokens
import com.noop.ui.forge.HubDivider
import com.noop.ui.forge.HubRow
import com.noop.ui.forge.MenuHue
import androidx.compose.material.icons.rounded.GridView
import com.noop.ui.forge.MenuTopic
import com.noop.ui.forge.resolve
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import kotlinx.coroutines.launch
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle

/**
 * Which part of the coach settings a [CoachSettingsScreen] draws: the iOS hub of five pages, one of its pages
 * (COACH_CHAT_PLAN.md part C; Coaching is the Personality page), or all of it at once.
 */
enum class CoachSettingsSection { All, Hub, Connection, Coaching, Privacy, Chat, Contact }

/**
 * Coach settings, split out of [CoachScreen] so the coach tab is the conversation and nothing else
 * (#2243). Holds the three surfaces that used to sit above the transcript: the data-sharing consent,
 * the editable coach instructions, and the morning brief.
 *
 * Connection management (the provider pill and Disconnect) deliberately stays on [CoachScreen].
 * Disconnect is the only route back to the setup card, which is the only place a key can be typed,
 * and #2206 is the iOS version of what happens when that control is put somewhere the screen does
 * not render.
 *
 * The first-run setup card deliberately stays on [CoachScreen]. It is the only route to a working
 * coach, and someone who has not connected a provider arrives on the Coach tab, not here, so moving
 * it would leave that screen an empty chat with no way out.
 *
 * Reached by the strip on the coach page rather than from the More drawer: the drawer groups mirror
 * the iOS More list one-for-one, and this hangs off Coach on both platforms instead. Swift twin:
 * `CoachSettingsView`.
 */
@Composable
// `vm` is deliberately REQUIRED. The default `viewModel()` resolves against the NavBackStackEntry, so
// it would hand this destination its own CoachViewModel rather than the conversation's, which is the
// defect this screen shipped with: consent is held in memory and read by `send`, so a revoke made
// against a second instance persisted to storage and still left the conversation sending on the old
// one. The Forge settings pass the conversation's view model.
fun CoachSettingsScreen(vm: CoachViewModel, onOpenIdentity: (() -> Unit)? = null, onOpenMemory: (() -> Unit)? = null,
                        onOpenInfo: (() -> Unit)? = null, onOpenGoals: (() -> Unit)? = null,
                        onOpenToday: (() -> Unit)? = null,
                        section: CoachSettingsSection = CoachSettingsSection.All,
                        onOpenSection: ((CoachSettingsSection) -> Unit)? = null) {
    val context = LocalContext.current

    // The brief settings are read from prefs on show, the same as the coach page did before the
    // split: this screen can now be the first one to render them.
    androidx.compose.runtime.LaunchedEffect(Unit) { vm.loadBriefSettings(context) }

    val showDayCycleBackground = remember { NoopPrefs.showDayCycleBackground(context) }
    val skyBehindCards = remember { NoopPrefs.skyBehindCards(context) }

    ScreenScaffold(
        title = stringResource(when (section) {
            CoachSettingsSection.Connection -> R.string.fsp6_coach_conn
            CoachSettingsSection.Coaching -> R.string.fsp6_coach_coaching
            CoachSettingsSection.Privacy -> R.string.fsp6_coach_privacy
            else -> R.string.coach_settings
        }).let { fallback -> coachSectionTitle(section) ?: fallback },
        topBackground = screenBackdropSlot(showDayCycleBackground, skyBehindCards),
        fullBleedBackground = screenBackdropFullBleed(showDayCycleBackground, skyBehindCards),
    ) {
        // No unconfigured branch: the strip that reaches this screen is drawn inside CoachChat, which
        // only renders once a provider is connected, and nothing here can disconnect one (Disconnect
        // stays on the coach page). A "not connected yet" card would be unreachable, and the Swift twin
        // has no equivalent.
        Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
            when (section) {
                // The iOS hub (`CoachSettingsView`, configured): five rows, each its own page. Android's own
                // "Enable AI Coach" switch (the bottom-bar coach button) sits above them.
                CoachSettingsSection.Hub -> {
                    CoachFeatureCard(vm = vm)
                    if (!coachHasAccess(vm)) {
                        CoachBeforeAccess(vm, onOpenMemory)
                        return@Column
                    }
                    // The six pages of the iOS hub as one grouped card of Settings rows (icon tile, title, subtitle,
                    // chevron). Goal & Journey and the Today entry live elsewhere now, as on iOS.
                    val open = onOpenSection
                    val words = coachPageWords()
                    // While the coach is off there is nothing to connect or to tune: the switch comes first. What it
                    // remembers and what it may read stay in reach.
                    val on = BottomBarStyleStore.coachEnabled
                    ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius, contentPadding = 0.dp) {
                        var first = true
                        @Composable fun hubRow(icon: ImageVector, tint: Color, title: String, subtitle: String, onOpen: () -> Unit) {
                            if (!first) HubDivider(com.noop.ui.forge.MenuRowLabelInset)
                            first = false
                            HubRow(icon, tint, title, subtitle, onOpen)
                        }
                        fun w(k: String, fallback: String = "") = words[k] ?: fallback
                        // Symbols in their menu topics (ForgeMenuHues); no hue twice on this page.
                        if (on && open != null) hubRow(Icons.Rounded.Tune, MenuTopic.coach.color(),
                            w(CW.personality), w(CW.personalityDetail)) { open(CoachSettingsSection.Coaching) }
                        // coach purple is the personality's
                        if (on && open != null) hubRow(Icons.Rounded.Forum, MenuHue.teal.color(),
                            w(CW.chat), w(CW.chatDetail)) { open(CoachSettingsSection.Chat) }
                        // no topic of its own; alerts in red
                        if (on && open != null) hubRow(Icons.Rounded.NotificationsActive, MenuHue.red.color(),
                            w(CW.contact), w(CW.contactDetail)) { open(CoachSettingsSection.Contact) }
                        // coach purple is the personality's; what it keeps in mind
                        if (onOpenMemory != null) hubRow(Icons.Rounded.Psychology, MenuTopic.mind.color(),
                            w(CW.memory, stringResource(R.string.coach_memory)), w(CW.memoryDetail)) { onOpenMemory() }
                        if (open != null) hubRow(Icons.Rounded.Lock, MenuTopic.neutral.color(),
                            w(CW.privacy), w(CW.privacyDetail)) { open(CoachSettingsSection.Privacy) }
                        if (on && open != null) hubRow(Icons.Rounded.Link, MenuTopic.device.color(),
                            w(CW.connection), w(CW.connectionDetail)) { open(CoachSettingsSection.Connection) }
                        // Where the coach shows on Today is set with the rest of that page.
                        if (on && onOpenToday != null) hubRow(Icons.Rounded.GridView, MenuHue.orange.color(),
                            StudioText.t("Coach on Today"), "") { onOpenToday() }
                        // The Connection page hides with the rest; a stored key must not need the coach to be removed.
                        CoachStoredAccessRows(vm, on) { if (!first) HubDivider(com.noop.ui.forge.MenuRowLabelInset); first = false }
                    }
                }
                CoachSettingsSection.Connection -> {
                    val provider by vm.provider.collectAsStateWithLifecycle()
                    // Provider and key on this page too, as iOS's "Provider and model" page: a tap opens the same
                    // setup card the chat shows before a key exists, so a provider switch can be finished here with
                    // its own key instead of leaving one that belongs to the old provider and nothing to fix it with.
                    var changingProvider by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(false) }
                    if (changingProvider) CoachSetup(vm)
                    else CoachNavRow(com.noop.core.StudioText.t("Connect an AI service"), provider.displayName) {
                        changingProvider = true
                    }
                    if (provider == com.noop.ai.AiProvider.CHATGPT) {
                        NoopCard(padding = 14.dp) { ChatGptAccountSection(vm) }
                    }
                    CoachModelCard(vm = vm)
                    CoachProviderCapabilitiesCardAndroid()
                    CoachBackgroundModelsCard(vm = vm)
                    CoachDailyLimitCardAndroid()
                    CoachUsageCard(vm = vm)
                    OpenRouterBalanceCard(vm = vm)
                    CoachForgetKeyCard(vm = vm)
                }
                CoachSettingsSection.Coaching -> {
                    if (onOpenIdentity != null) CoachIdentityRow(vm, onOpenIdentity)
                    CoachSharedSettingsCards(vm = vm, part = CoachSharedPart.Coaching)
                    CoachLanguageCardAndroid()
                    CoachInstructions(vm = vm)
                }
                CoachSettingsSection.Chat -> CoachChatSettingsCardsAndroid(vm)
                CoachSettingsSection.Contact -> {
                    CoachSharedSettingsCards(vm = vm, part = CoachSharedPart.Contact)
                    MorningSuggestionSwitch()
                    MorningBriefCard(vm = vm)
                    CoachRemindersCard()
                }
                CoachSettingsSection.Privacy -> {
                    if (onOpenInfo != null) {
                        val info by vm.info.collectAsStateWithLifecycle()
                        androidx.compose.runtime.LaunchedEffect(Unit) { vm.loadInfo() }
                        info?.let { CoachNavRow(it.infoTitle, "", onOpenInfo) }
                    }
                    CoachSharedSettingsCards(vm = vm, part = CoachSharedPart.Privacy)
                    CoachVoicePhotoPrivacyCardAndroid()
                }
                CoachSettingsSection.All -> {
                    CoachFeatureCard(vm = vm)
                    CoachModelCard(vm = vm)
                    CoachBackgroundModelsCard(vm = vm)
                    if (onOpenIdentity != null) CoachIdentityRow(vm, onOpenIdentity)
                    if (onOpenGoals != null) CoachNavRow(stringResource(R.string.coach_goals_journey), stringResource(R.string.coach_goals_journey_subtitle), onOpenGoals)
                    if (onOpenMemory != null) CoachNavRow(stringResource(R.string.coach_memory), stringResource(R.string.coach_memory_subtitle), onOpenMemory)
                    CoachSharedSettingsCards(vm = vm)
                    CoachInstructions(vm = vm)
                    MorningSuggestionSwitch()
                    MorningBriefCard(vm = vm)
                    CoachRemindersCard()
                    CoachUsageCard(vm = vm)
                    if (onOpenInfo != null) {
                        val info by vm.info.collectAsStateWithLifecycle()
                        androidx.compose.runtime.LaunchedEffect(Unit) { vm.loadInfo() }
                        info?.let { CoachNavRow(it.infoTitle, "", onOpenInfo) }
                    }
                }
            }
        }
    }
}

/**
 * What OpenRouter reports for this key (`openRouterBalanceBar`): the one service whose account answers a chat key.
 * Asked on a tap only, so opening the page never spends a request.
 */
@Composable
private fun OpenRouterBalanceCard(vm: CoachViewModel) {
    val context = LocalContext.current
    val provider by vm.provider.collectAsStateWithLifecycle()
    val keyVersion by vm.keyVersion.collectAsStateWithLifecycle()
    val hasKey = remember(keyVersion, provider) { vm.hasKey(context) }
    if (provider != AiProvider.OPENROUTER || !hasKey) return
    val balance by vm.openRouterBalance.collectAsStateWithLifecycle()
    val checking = balance?.second?.isEmpty() == true
    NoopCard(padding = 14.dp, tint = Palette.chargeColor) {
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(StudioText.t("Check OpenRouter balance"), style = NoopType.subhead,
                 color = if (checking) Palette.textTertiary else Palette.accent,
                 modifier = Modifier.clip(RoundedCornerShape(50))
                     .clickable(enabled = !checking, role = androidx.compose.ui.semantics.Role.Button) { vm.checkOpenRouterBalance(context) }
                     .padding(vertical = 4.dp))
            balance?.let { (ok, line) ->
                Text(if (checking) StudioText.t("Checking…") else line, style = NoopType.footnote,
                     color = if (ok || checking) Palette.textSecondary else Palette.statusCritical)
                if (ok) Text(StudioText.t("Lifetime for this key, straight from OpenRouter — not a weekly or monthly figure."),
                             style = NoopType.caption, color = Palette.textSecondary)
            }
        }
    }
}

/**
 * "Forget saved key" (`CoachSettingsView`, Connection & model): deletes the stored key after a confirmation, which is
 * not Disconnect. Android keeps one key at a time, bound to its provider, so iOS's "Forget every provider's key" is
 * this same action here.
 */
@Composable
private fun CoachForgetKeyCard(vm: CoachViewModel) {
    val context = LocalContext.current
    val keyVersion by vm.keyVersion.collectAsStateWithLifecycle()
    val provider by vm.provider.collectAsStateWithLifecycle()
    var ask by remember { mutableStateOf(false) }
    val hasKey = remember(keyVersion) { vm.hasKey(context) }
    // ChatGPT has Sign out in its own card instead: there is no pasted key to forget.
    if (!hasKey || provider == com.noop.ai.AiProvider.CUSTOM || provider == com.noop.ai.AiProvider.CHATGPT) return
    NoopCard(padding = 14.dp, tint = Palette.chargeColor) {
        Text(stringResource(R.string.fsp6_coach_forget_key), style = NoopType.subhead, color = Palette.statusCritical,
             modifier = Modifier.fillMaxWidth().clickable { ask = true })
    }
    if (ask) ForgetKeyDialog(vm, provider) { ask = false }
}

/** Whether a service is connected, or something of one is still stored while the coach is off (iOS `settingsContent`). */
@Composable
private fun coachHasAccess(vm: CoachViewModel): Boolean {
    val context = LocalContext.current
    val keyVersion by vm.keyVersion.collectAsStateWithLifecycle()
    val provider by vm.provider.collectAsStateWithLifecycle()
    val customConnected by vm.customConnected.collectAsStateWithLifecycle()
    val on = BottomBarStyleStore.coachEnabled
    return remember(keyVersion, provider, customConnected, on) {
        vm.isConfigured(context) || removableAccess(on, com.noop.ai.AiKeyStore.hasKey(context),
                                                    com.noop.ai.AiKeyStore.readChatGpt(context) != null).isNotEmpty()
    }
}

/**
 * The page while no service is connected, in the iPhone's order: the way to connect one (only while the coach is on),
 * what it may read, and that nothing leaves the phone before that. What it once remembered stays in reach, to delete it.
 */
@Composable
private fun CoachBeforeAccess(vm: CoachViewModel, onOpenMemory: (() -> Unit)?) {
    val on = BottomBarStyleStore.coachEnabled
    val provider by vm.provider.collectAsStateWithLifecycle()
    // Its own privacy sentence stands at the end of the setup card.
    if (on) CoachSetup(vm)
    CoachReadPreviewCard(vm)
    if (!on) PrivacyNote(provider, connected = false)
    if (onOpenMemory != null) {
        val words = coachPageWords()
        ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius, contentPadding = 0.dp) {
            HubRow(Icons.Rounded.Psychology, MenuTopic.mind.color(),
                   words[CW.memory] ?: stringResource(R.string.coach_memory), words[CW.memoryDetail].orEmpty()) { onOpenMemory() }
        }
    }
}

/** What is stored on the phone and can be taken back while the coach is off: a pasted key, a ChatGPT sign-in, or both. */
internal enum class CoachStoredAccess { ForgetKey, SignOut }

/** The rows for it. While the coach is on there are none: the Connection page holds the same actions. */
internal fun removableAccess(coachOn: Boolean, hasPastedKey: Boolean, hasChatGpt: Boolean): List<CoachStoredAccess> =
    if (coachOn) emptyList() else listOfNotNull(
        CoachStoredAccess.ForgetKey.takeIf { hasPastedKey }, CoachStoredAccess.SignOut.takeIf { hasChatGpt })

/** [removableAccess] as rows of the Coach page, beside Memory and Privacy (iOS `storedAccessRows`). */
@Composable
private fun CoachStoredAccessRows(vm: CoachViewModel, coachOn: Boolean, divider: @Composable () -> Unit) {
    val context = LocalContext.current
    val keyVersion by vm.keyVersion.collectAsStateWithLifecycle()
    val provider by vm.provider.collectAsStateWithLifecycle()
    var ask by remember { mutableStateOf(false) }
    var askSignOut by remember { mutableStateOf(false) }
    val access = remember(keyVersion, coachOn) {
        removableAccess(coachOn, com.noop.ai.AiKeyStore.hasKey(context), com.noop.ai.AiKeyStore.readChatGpt(context) != null)
    }
    // The key may belong to another provider than the one selected now, so the question names its own.
    val owner = remember(keyVersion, provider) { com.noop.ai.AiKeyStore.keyOwner(context) ?: provider }
    for (item in access) {
        divider()
        when (item) {
            CoachStoredAccess.ForgetKey ->
                StoredAccessRow(stringResource(R.string.fsp6_coach_forget_key), Palette.statusCritical, null) { ask = true }
            CoachStoredAccess.SignOut ->
                StoredAccessRow(stringResource(R.string.chatgpt_account_header), com.noop.ui.forge.Forge.colors.text,
                                stringResource(R.string.chatgpt_sign_out)) { askSignOut = true }
        }
    }
    if (ask) ForgetKeyDialog(vm, owner) { ask = false }
    if (askSignOut) SignOutOfChatGptDialog(vm) { askSignOut = false }
}

/** A row that acts instead of opening a page: no chevron, the action in the warning colour. */
@Composable
private fun StoredAccessRow(title: String, titleColor: Color, action: String?, onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth().heightIn(min = 56.dp)
            .clickable(role = androidx.compose.ui.semantics.Role.Button, onClick = onClick)
            .padding(horizontal = ForgeMetrics.space4, vertical = ForgeMetrics.space3),
        horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3), verticalAlignment = Alignment.CenterVertically) {
        com.noop.ui.forge.ForgeMenuIcon(Icons.Rounded.Key, MenuTopic.device.color(), com.noop.ui.forge.SettingsGlyphSize)
        Text(title, style = com.noop.ui.forge.Forge.type.body, color = titleColor, modifier = Modifier.weight(1f))
        if (action != null) Text(action, style = com.noop.ui.forge.Forge.type.body, color = Palette.statusCritical)
    }
}

/** Asks before the one stored key goes. [onForget] is what goes with it: Disconnect deletes the key here too, so the
 * chat's menu asks the same question. */
@Composable
internal fun ForgetKeyDialog(vm: CoachViewModel, owner: AiProvider, onForget: (() -> Unit)? = null, onClose: () -> Unit) {
    val context = LocalContext.current
    androidx.compose.material3.AlertDialog(
        onDismissRequest = onClose,
        title = { Text(stringResource(R.string.fsp6_coach_forget_title, owner.displayName)) },
        text = { Text(StudioText.t("The key is deleted from this phone. You'll need to paste it again to reconnect.")) },
        confirmButton = {
            androidx.compose.material3.TextButton(onClick = { onClose(); if (onForget != null) onForget() else vm.clearKey(context) }) {
                Text(stringResource(R.string.fsp6_coach_forget_confirm), color = Palette.statusCritical)
            }
        },
        dismissButton = {
            androidx.compose.material3.TextButton(onClick = onClose) { Text(stringResource(R.string.forge_cancel)) }
        },
    )
}

@Composable
private fun CatalogueSwitch(label: String, checked: Boolean, onChange: (Boolean) -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(label, modifier = Modifier.weight(1f), style = NoopType.footnote, color = Palette.textPrimary)
        Switch(checked = checked, onCheckedChange = onChange)
    }
}

@Composable
internal fun NewModelNotice(vm: CoachViewModel) {
    val catalogue by vm.catalogue.collectAsStateWithLifecycle()
    val additions = catalogue.additions
    if (additions.isEmpty()) return
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(stringResource(R.string.coach_new_models, additions.take(3).joinToString()),
             modifier = Modifier.weight(1f), style = NoopType.footnote, color = Palette.accent)
        TextButton(onClick = vm::dismissNewModels) { Text(stringResource(R.string.forge_hint_dismiss)) }
    }
}

@Composable
private fun CoachModelCard(vm: CoachViewModel) {
    val context = LocalContext.current
    val provider by vm.provider.collectAsStateWithLifecycle()
    val model by vm.model.collectAsStateWithLifecycle()
    val catalogue by vm.catalogue.collectAsStateWithLifecycle()
    val refreshingModels by vm.refreshingModels.collectAsStateWithLifecycle(initialValue = false)

    NoopCard(padding = 14.dp, tint = Palette.chargeColor) {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    uiString(R.string.l10n_coach_screen_provider_displayname_model_8b39f761, provider.displayName, model),
                    style = NoopType.subhead, color = Palette.textPrimary,
                    modifier = Modifier.weight(1f),
                )
                RefreshModelsButton(
                    refreshing = refreshingModels,
                    enabled = vm.isConfigured(context),
                    onClick = vm::refreshModels,
                )
            }
            if (provider != AiProvider.CUSTOM) {
                LaunchedEffect(provider) { vm.checkModels() }
                CatalogueSwitch(stringResource(R.string.coach_check_models), catalogue.daily, vm::setDaily)
                // Within the model's own line only (owner decision 2026-12-21): a newer Terra replaces Terra, never Astra.
                CatalogueSwitch(stringResource(R.string.coach_follow_model_line), catalogue.follow, vm::setFollow)
                Text(stringResource(R.string.coach_follow_model_line_note), style = NoopType.footnote, color = Palette.textSecondary)
                NewModelNotice(vm)
            }
            ModelPicker(
                models = catalogue.models,
                selected = model,
                onSelect = vm::selectModel,
                acceptsModel = { id -> id.isNotBlank() },
            )
            // "Test connection" (`connectionTestRow`): one tiny request in the coach's own format.
            val settings by vm.coachSettings.collectAsStateWithLifecycle()
            val test by vm.connectionTest.collectAsStateWithLifecycle()
            val labels = settings?.labels.orEmpty()
            if (labels["test"] != null) {
                val running = test?.second?.isEmpty() == true
                Text(labels["test"].orEmpty(), style = NoopType.subhead, color = if (running) Palette.textTertiary else Palette.accent,
                     modifier = Modifier.clip(RoundedCornerShape(50)).clickable(enabled = !running) { vm.testConnection(context) }
                         .padding(vertical = 4.dp))
                test?.let { (ok, line) ->
                    Text(if (running) labels["testing"].orEmpty() else line, style = NoopType.footnote,
                         color = when { running -> Palette.textTertiary; ok -> Palette.statusPositive; else -> Palette.statusCritical })
                }
            }
        }
    }
}

/**
 * The switch for the morning suggestion on Today (`morningSuggestionBar`), kept by the shared coach under iOS's
 * `coach.morningSuggestion` key, with its words from the core.
 */
@Composable
private fun MorningSuggestionSwitch() {
    val context = LocalContext.current
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    val scale = androidx.compose.runtime.remember { UnitPrefs.effortScale(context).raw }
    var card by androidx.compose.runtime.remember { androidx.compose.runtime.mutableStateOf<com.noop.core.CoreCoach.Morning?>(null) }
    androidx.compose.runtime.LaunchedEffect(Unit) {
        card = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { com.noop.core.CoreCoach.morning(scale) }
    }
    val c = card ?: return
    NoopCard(padding = 14.dp, tint = Palette.chargeColor) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(c.labels["setting"].orEmpty(), style = NoopType.subhead, color = Palette.textPrimary)
                Text(c.labels["note"].orEmpty(), style = NoopType.footnote, color = Palette.textTertiary)
            }
            androidx.compose.material3.Switch(
                checked = c.on,
                onCheckedChange = { on ->
                    scope.launch {
                        card = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                            com.noop.core.CoreCoach.morning(scale, "set", on = on)
                        } ?: card
                    }
                },
            )
        }
    }
}

/**
 * K5: the scheduled morning-brief notification settings, an enable switch, a time-of-day chip, and
 * an explicit "Generate now" action. Mirrors the daily-debug-export settings row shape
 * ([DebugExportScheduler]) and the Swift twin's `morningBriefBar`.
 */
@Composable
private fun MorningBriefCard(vm: CoachViewModel) {
    // The morning letter takes the scheduled brief's place, so its switch is not offered while the letter is on
    // (iOS shows `morningBriefBar` only then too).
    val shared by vm.coachSettings.collectAsStateWithLifecycle()
    if (shared?.morningLetter != false) return
    val context = LocalContext.current
    val enabled by vm.briefEnabled.collectAsStateWithLifecycle()
    val minutes by vm.briefMinutes.collectAsStateWithLifecycle()
    val generating by vm.briefGenerating.collectAsStateWithLifecycle()
    val status by vm.briefStatus.collectAsStateWithLifecycle()

    NoopCard(padding = 14.dp, tint = Palette.chargeColor) {
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(stringResource(R.string.coach_morning_brief), style = NoopType.subhead, color = Palette.textPrimary)
                    Text(
                        if (enabled)
                            StudioText.t("On: today's brief is generated in the background and waiting when you open Coach.")
                        else stringResource(R.string.coach_morning_brief_off),
                        style = NoopType.footnote, color = Palette.textTertiary,
                    )
                }
                androidx.compose.material3.Switch(
                    checked = enabled,
                    onCheckedChange = { vm.setBriefEnabled(context, it) },
                )
            }
            if (enabled) {
                if (NoopPrefs.coachEnabled(context)) WristChannelShortcut(CoachBriefScheduler.CHANNEL_ID)
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(stringResource(R.string.coach_morning_brief_time), style = NoopType.subhead, color = Palette.textPrimary, modifier = Modifier.weight(1f))
                    TimeChip(
                        minutes = minutes,
                        accessibilityLabel = stringResource(R.string.coach_morning_brief_time),
                        onPicked = { vm.setBriefMinutes(context, it) },
                    )
                }
                Text(
                    stringResource(R.string.coach_morning_brief_best_effort),
                    style = NoopType.caption, color = Palette.textTertiary,
                )
                if (!androidx.core.app.NotificationManagerCompat.from(context).areNotificationsEnabled()) {
                    Text(StudioText.t("Notifications are off for NOOP Forge, so a scheduled brief could not be delivered. Turn them on in Settings."),
                         style = NoopType.footnote, color = Palette.statusCritical)
                }
                CoachPrimaryButton(
                    label = if (generating) stringResource(R.string.coach_generating) else stringResource(R.string.coach_generate_now),
                    enabled = !generating,
                    onClick = { vm.generateBriefNow(context) },
                )
                if (status != null) {
                    Text(status.orEmpty(), style = NoopType.footnote, color = Palette.textTertiary)
                }
            }
        }
    }
}

/**
 * The wearer's own instructions, added to the shared coach's built-in ones (`CoachOwnInstructions` in the core).
 * Collapsed by default; expanding reveals a multi-line field bound to the view model (edits are stored by the core
 * and take effect on the next message) plus a control that removes them.
 */
@Composable
private fun CoachInstructions(vm: CoachViewModel) {
    val context = LocalContext.current
    val prompt by vm.systemPrompt.collectAsStateWithLifecycle()
    val hasCustom by vm.hasCustomPrompt.collectAsStateWithLifecycle()
    androidx.compose.runtime.LaunchedEffect(Unit) { vm.loadSystemPrompt() }
    var expanded by remember { mutableStateOf(false) }

    val headerInteraction = remember { MutableInteractionSource() }
    // Read outside the semantics block: uiString is @Composable and that lambda is not a
    // composable scope. Routing through resources rather than literals also keeps the i18n audit
    // green, which the plain (non --ci) run does not check.
    val collapseLabel = uiString(R.string.l10n_coach_settings_screen_collapse_coach_instructions_0933974a)
    val editLabel = uiString(R.string.l10n_coach_settings_screen_edit_coach_instructions_63a38c3a)
    NoopCard(padding = 14.dp, tint = Palette.chargeColor) {
        Column(verticalArrangement = Arrangement.spacedBy(if (expanded) 10.dp else 0.dp)) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(10.dp))
                    .liquidPress(headerInteraction)
                    .clickable(interactionSource = headerInteraction, indication = null) { expanded = !expanded }
                    .semantics {
                        contentDescription = if (expanded)
                            collapseLabel else editLabel
                    },
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(uiString(R.string.l10n_coach_screen_coach_instructions_28a07975), style = NoopType.subhead, color = Palette.textPrimary)
                    Text(
                        if (hasCustom) StudioText.t("Your own instructions go along with every message.")
                        else StudioText.t("Add your own wishes for how the coach talks and what it looks at."),
                        style = NoopType.footnote, color = Palette.textTertiary,
                    )
                }
                Icon(
                    Icons.Filled.ArrowDropDown,
                    contentDescription = null,
                    tint = Palette.textTertiary,
                    modifier = Modifier.size(20.dp),
                )
            }

            if (expanded) {
                Text(
                    StudioText.t("They come on top of the built-in instructions. The rules for your safety and your data always apply."),
                    style = NoopType.footnote, color = Palette.textSecondary,
                )
                OutlinedTextField(
                    value = prompt,
                    placeholder = {
                        Text(StudioText.t("For example: Keep it short. I am training for a half marathon."),
                             style = NoopType.body, color = Palette.textTertiary)
                    },
                    onValueChange = { vm.setSystemPrompt(context, it) },
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 140.dp, max = 260.dp)
                        .semantics { contentDescription = uiString(R.string.l10n_coach_screen_coach_instructions_editor_b8f3ad31) },
                    textStyle = NoopType.body,
                    singleLine = false,
                    colors = coachFieldColors(),
                    shape = RoundedCornerShape(14.dp),
                )
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                    TextButton(
                        onClick = { vm.resetSystemPrompt(context) },
                        enabled = hasCustom,
                    ) {
                        Text(
                            StudioText.t("Remove my instructions"),
                            style = NoopType.footnote,
                            color = if (hasCustom) Palette.accent else Palette.textTertiary,
                        )
                    }
                }
            }
        }
    }
}

/** The way into the coach's identity, as the iOS Coaching page's "Coach identity" row, with its avatar. */
@Composable
private fun CoachIdentityRow(vm: CoachViewModel, onOpen: () -> Unit) {
    val identity by vm.identity.collectAsStateWithLifecycle()
    androidx.compose.runtime.LaunchedEffect(Unit) { vm.loadCoachName() }
    NoopCard(padding = 14.dp, tint = Palette.chargeColor) {
        Row(
            Modifier.fillMaxWidth().clickable(onClick = onOpen),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            CoachIdentityAvatar(identity, 40.dp)
            Column(Modifier.weight(1f)) {
                Text(stringResource(R.string.coach_identity), style = NoopType.headline, color = Palette.textPrimary)
                identity?.name?.let { Text(it, style = NoopType.footnote, color = Palette.textSecondary) }
            }
            Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, contentDescription = null, tint = Palette.textTertiary)
        }
    }
}

/** A row into one of the coach's own pages, in the shape of the identity row. */
@Composable
private fun CoachNavRow(title: String, subtitle: String, onOpen: () -> Unit) {
    NoopCard(padding = 14.dp, tint = Palette.chargeColor) {
        Row(Modifier.fillMaxWidth().clickable(onClick = onOpen), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(title, style = NoopType.headline, color = Palette.textPrimary)
                if (subtitle.isNotEmpty()) Text(subtitle, style = NoopType.footnote, color = Palette.textSecondary)
            }
            Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, contentDescription = null, tint = Palette.textTertiary)
        }
    }
}


/**
 * The daily check-in (`checkInBar`: a reminder at a fixed time or at the learned wake time) and plan reminders
 * (`planReminderBar`: at the time set for an agreed session). Both are local notifications with no provider call;
 * switching one on asks for the notification permission where Android needs it.
 */
@Composable
private fun CoachRemindersCard() {
    val context = LocalContext.current
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    var checkIn by remember { mutableStateOf(CoachReminders.checkIn(context)) }
    var planOn by remember { mutableStateOf(CoachReminders.planRemindersEnabled(context)) }
    var info by remember { mutableStateOf<com.noop.core.CoreCoach.CheckIn?>(null) }
    var read by remember { mutableStateOf(false) }
    val permission = androidx.activity.compose.rememberLauncherForActivityResult(
        androidx.activity.result.contract.ActivityResultContracts.RequestPermission()) {}
    fun askPermission() {
        if (android.os.Build.VERSION.SDK_INT >= 33 &&
            androidx.core.content.ContextCompat.checkSelfPermission(context, android.Manifest.permission.POST_NOTIFICATIONS) !=
            android.content.pm.PackageManager.PERMISSION_GRANTED) {
            permission.launch(android.Manifest.permission.POST_NOTIFICATIONS)
        }
    }
    androidx.compose.runtime.LaunchedEffect(checkIn.timeMinutes, checkIn.afterWake) {
        info = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
            com.noop.core.CoreRead.open(context); com.noop.core.CoreCoach.checkIn(checkIn.timeMinutes)
        }
        read = true
    }
    // Every card of "When the coach gets in touch" waits for the coach to start: this last one says so for the page.
    if (info == null && !read) ForgePageLoading()
    val l = info?.labels ?: return
    fun save(next: CoachReminders.CheckIn) {
        val learned = next.copy(wakeMinutes = info?.wakeMinutes ?: next.wakeMinutes)
        checkIn = learned
        CoachReminders.setCheckIn(context, learned, l["notifTitle"], l["notifBody"])
    }
    val notificationsOff = !androidx.core.app.NotificationManagerCompat.from(context).areNotificationsEnabled()

    NoopCard(padding = 14.dp, tint = Palette.chargeColor) {
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(l["title"].orEmpty(), style = NoopType.subhead, color = Palette.textPrimary)
                    Text(l[if (checkIn.enabled) "on" else "off"].orEmpty(), style = NoopType.footnote, color = Palette.textTertiary)
                }
                androidx.compose.material3.Switch(checked = checkIn.enabled, onCheckedChange = {
                    if (it) askPermission()
                    save(checkIn.copy(enabled = it))
                })
            }
            if (checkIn.enabled) {
                Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(Palette.surfaceInset).padding(3.dp)) {
                    listOf(false to l["fixed"], true to l["wake"]).forEach { (wake, label) ->
                        val selected = checkIn.afterWake == wake
                        Text(label.orEmpty(), style = NoopType.footnote,
                             color = if (selected) Palette.textPrimary else Palette.textSecondary,
                             textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                             modifier = Modifier.weight(1f).clip(RoundedCornerShape(10.dp))
                                 .background(if (selected) Palette.surfaceOverlay else Color.Transparent)
                                 .clickable { save(checkIn.copy(afterWake = wake)) }.padding(vertical = 7.dp))
                    }
                }
                if (checkIn.afterWake) {
                    Text(l["wakeReadout"].orEmpty(), style = NoopType.footnote, color = Palette.textTertiary)
                } else {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(l["time"].orEmpty(), style = NoopType.subhead, color = Palette.textPrimary, modifier = Modifier.weight(1f))
                        TimeChip(minutes = checkIn.timeMinutes, accessibilityLabel = l["time"].orEmpty(),
                                 onPicked = { save(checkIn.copy(timeMinutes = it)) })
                    }
                }
                if (notificationsOff) Text(l["denied"].orEmpty(), style = NoopType.footnote, color = Palette.statusCritical)
            }
        }
    }
    NoopCard(padding = 14.dp, tint = Palette.chargeColor) {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(l["planTitle"].orEmpty(), style = NoopType.subhead, color = Palette.textPrimary)
                    Text((if (planOn) l["planOn"] else l["planOff"]).orEmpty(), style = NoopType.footnote, color = Palette.textTertiary)
                }
                androidx.compose.material3.Switch(checked = planOn, onCheckedChange = { on ->
                    if (on) askPermission()
                    planOn = on
                    val scale = UnitPrefs.effortScale(context).raw
                    scope.launch(kotlinx.coroutines.Dispatchers.IO) { CoachReminders.setPlanReminders(context, on, scale) }
                })
            }
            if (planOn && notificationsOff) Text(l["planDenied"].orEmpty(), style = NoopType.footnote, color = Palette.statusCritical)
            if ((planOn || checkIn.enabled) && NoopPrefs.coachEnabled(context)) WristChannelShortcut(CoachReminders.CHANNEL_ID)
        }
    }
}
