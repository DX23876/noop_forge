package com.noop.ui.forge

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Bedtime
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.DirectionsRun
import androidx.compose.material.icons.rounded.DirectionsWalk
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.MonitorHeart
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Replay
import androidx.compose.material.icons.rounded.Warning
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.StudioText
import com.noop.ui.LegibleText
import com.noop.ui.LocalPoseStill
import kotlin.math.roundToInt
import org.json.JSONObject

/** Which part of the editor is open: the form, or the font list for one of the three roles. */
private enum class FontRole { Titles, Numbers, Text }

/**
 * The editor for one of the wearer's own themes, or for a bundled one changed in place (iOS `SettingsThemeEditor`): name, light or dark, the colours (and one
 * reset back to the theme's own), the score rings' kind, colours and thickness, three fonts, corners, page margin, the
 * card style, section labels, how charts and sleep stages are drawn and the page glow, under a live preview of the theme being edited ([ThemeDraftPreview],
 * Today, Sleep or Training). The preview draws the draft by itself, so the app keeps its theme while the editor is
 * open; Cancel throws the draft away. A theme that follows the phone is edited in both appearances, each with its own
 * colours, and goes on following it. Save has the core check the theme, stores it and chooses it.
 */
@Composable
internal fun ThemeEditorPage(session: ThemeEditorSession, onClose: () -> Unit, onSaved: () -> Unit) {
    val context = LocalContext.current
    val focus = LocalFocusManager.current
    val prefersDark = Forge.colors.dark
    // The appearance first shown and, for a theme that follows the phone, the other one, as the editor opened.
    val opened = remember(session) {
        val shown = ThemeDraft.of(session.theme, prefersDark)
        val twin = if (session.theme.scheme == ThemeScheme.SYSTEM) ThemeDraft.of(session.theme, !prefersDark) else null
        shown to twin
    }
    var draft by remember(session) { mutableStateOf(opened.first) }
    /** The appearance not shown, as it is now; null for a theme that is always light or dark. */
    var other by remember(session) { mutableStateOf(opened.second) }
    var followsPhone by remember(session) { mutableStateOf(opened.second != null) }
    /** The accent of each appearance (true: dark) as it was when the switch took it away, so the switch brings it back. */
    val keptAccent = remember(session) { mutableMapOf<Boolean, String>() }
    var confirmsReset by remember { mutableStateOf(false) }
    val isBuiltIn = ThemeRegistry.isBundled(session.theme.id)
    fun openedOf(dark: Boolean) = opened.second?.takeIf { it.dark == dark } ?: opened.first
    /** The shown appearance as the editor opened with it. */
    val original = openedOf(draft.dark)
    /** [side] with its own accent, or without one. Both appearances have one or neither, each in its own colour. */
    fun withOwnAccent(side: ThemeDraft, on: Boolean): ThemeDraft {
        if (on == (side.accent != null)) return side
        if (!on) side.accent?.let { keptAccent[side.dark] = it }
        return side.copy(accent = if (on) keptAccent[side.dark] ?: openedOf(side.dark).accent ?: "#17A2E6" else null)
    }
    var pendingCheck by remember { mutableStateOf<ThemeCheck?>(null) }
    var confirmsDiscard by remember { mutableStateOf(false) }
    var saveError by remember { mutableStateOf<String?>(null) }
    var picking by remember { mutableStateOf<FontRole?>(null) }
    var openWell by remember { mutableStateOf<String?>(null) }
    var previewKind by remember { mutableStateOf(ThemePreviewKind.Today) }
    // Held above the font list, so Back from it returns to the same place in the editor, as a pushed page does on iOS.
    val scroll = rememberScrollState()

    fun edited(): JSONObject = JSONObject(session.source.toString()).also {
        val twin = other
        if (followsPhone && twin != null) ThemeDraft.applySides(it, listOf(draft to original, twin to openedOf(twin.dark)))
        else draft.apply(it, original, fixesAppearance = opened.second != null)
    }
    /** Shows the other appearance of a theme that follows the phone; what belongs to neither goes along. */
    fun show(dark: Boolean) {
        if (dark == draft.dark) return
        val next = other
        if (next == null) { draft = draft.copy(dark = dark); return }
        val shown = draft
        draft = next.withShared(shown)
        other = shown
    }
    val preview = remember(draft, followsPhone, UserFontStore.revision) { ThemeFileCodec.decode(edited()) ?: session.theme }
    val isEdited = draft != original || (opened.second != null && (!followsPhone || other?.let { it.coloursDiffer(openedOf(it.dark)) } == true))
    val hasChanges = session.isNew || isEdited

    fun cancel() {
        focus.clearFocus()
        if (isEdited) confirmsDiscard = true else onClose()
    }

    fun commit(check: ThemeCheck): String? {
        UserThemeStore.store(context, check)?.let { return it }
        val id = check.theme?.id ?: return context.getString(R.string.tl_not_saved)
        // Saving the theme in use chooses nothing new: the wearer's own ring setting stands unless its rings changed.
        val keepsRings = ForgeColorProfile.selectedId == id && draft.ringStyle == original.ringStyle
        pendingCheck = null
        onClose()
        UserThemeStore.select(context, id, adoptsRings = !keepsRings, isSaved = true)
        onSaved()
        return null
    }

    fun save() {
        focus.clearFocus()
        val check = UserThemeStore.check(context, edited())
        if (check.canStore && check.warnings.isEmpty()) saveError = commit(check) else pendingCheck = check
    }

    val role = picking
    if (role != null) {
        val current = when (role) {
            FontRole.Titles -> draft.titleFamily
            FontRole.Numbers -> draft.figureFamily
            FontRole.Text -> draft.textFamily
        }
        ThemeFontPickerPage(
            title = stringResource(when (role) {
                FontRole.Titles -> R.string.tl_titles
                FontRole.Numbers -> R.string.tl_numbers
                FontRole.Text -> R.string.tl_text
            }),
            selection = current,
            onSelect = { family ->
                draft = when (role) {
                    FontRole.Titles -> draft.copy(titleFamily = family)
                    FontRole.Numbers -> draft.copy(figureFamily = family)
                    FontRole.Text -> draft.copy(textFamily = family)
                }
            },
            onRemoveFamily = { family ->
                // A family removed in the list: every role that named it draws the system face.
                val k = UserFontStore.familyKey(family)
                fun keep(f: String) = if (UserFontStore.familyKey(f) == k) ThemeCatalog.FAMILY_SYSTEM else f
                draft = draft.copy(titleFamily = keep(draft.titleFamily), figureFamily = keep(draft.figureFamily),
                                   textFamily = keep(draft.textFamily))
            },
            onBack = { picking = null },
        )
        return
    }

    BackHandler { cancel() }
    val colors = Forge.colors
    Column(Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding().imePadding()) {
        Row(Modifier.fillMaxWidth().padding(horizontal = ForgeMetrics.space2), verticalAlignment = Alignment.CenterVertically) {
            TextButton(onClick = ::cancel) { Text(stringResource(R.string.tl_cancel), color = colors.accent) }
            Text(if (isBuiltIn) StudioText.t("Adjust theme") else stringResource(if (session.isNew) R.string.tl_new_theme else R.string.tl_edit_theme),
                 style = Forge.type.headline, color = Forge.sceneInk.text, textAlign = TextAlign.Center,
                 maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
            val canSave = hasChanges && draft.name.isNotBlank()
            TextButton(onClick = ::save, enabled = canSave) {
                Text(stringResource(R.string.tl_save), color = if (canSave) colors.accent else colors.textTertiary,
                     style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold))
            }
        }
        // The page drawn in the draft at about a third of the screen, so it stays whole above the form, and the page
        // choice under it (iOS `previewArea`).
        Column(Modifier.fillMaxWidth().padding(horizontal = ForgeMetrics.space4).padding(top = ForgeMetrics.space2),
               horizontalAlignment = Alignment.CenterHorizontally,
               verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            ThemeDraftPreview(preview, draft.dark, previewKind, themePreviewHeight(LocalConfiguration.current.screenHeightDp.dp))
            Segmented(ThemePreviewKind.entries, previewKind, label = { stringResource(it.titleRes) },
                      onSelect = { previewKind = it })
        }
        // At rest the first row stands below the fade, whole.
        Column(Modifier.weight(1f).fadesUnderPreview().verticalScroll(scroll).padding(horizontal = ForgeMetrics.gutterDetail)
                   .widthIn(max = ForgeMetrics.maxContentWidth).padding(vertical = ForgeMetrics.space4),
               verticalArrangement = Arrangement.spacedBy(ForgeMetrics.cardGapDetail(ForgeMetrics.gap))) {
            val note = if (!followsPhone) null
                       else if (draft.dark) StudioText.t("You are editing the colours of the dark version. The light one keeps its own.")
                       else StudioText.t("You are editing the colours of the light version. The dark one keeps its own.")
            SettingsCard(title = stringResource(R.string.tl_group_theme), blurb = note) {
                SettingRow(stringResource(R.string.forge_library_name)) {
                    if (isBuiltIn) Text(shippedThemeName(context, session.theme), style = Forge.type.body, color = colors.textSecondary)
                    else OutlinedTextField(draft.name, { draft = draft.copy(name = it.take(40)) }, singleLine = true,
                                      textStyle = Forge.type.body.copy(textAlign = TextAlign.End), colors = forgeFieldColors(),
                                      modifier = Modifier.widthIn(max = 220.dp))
                }
                RowDivider()
                if (opened.second != null) {
                    ToggleRow(StudioText.t("Changes with your phone"),
                              StudioText.t("Off, the theme always stays in the version you are editing."), followsPhone) { followsPhone = it }
                    RowDivider()
                }
                SettingRow(if (followsPhone) StudioText.t("Version to edit") else stringResource(R.string.tl_light_or_dark)) {
                    Segmented(listOf(false, true), draft.dark,
                              label = { stringResource(if (it) R.string.tl_dark else R.string.tl_light) },
                              onSelect = ::show)
                }
                if (isBuiltIn && ThemeRegistry.isAdjusted(session.theme.id)) {
                    RowDivider()
                    Row(Modifier.fillMaxWidth().heightIn(min = ForgeMetrics.minHitTarget)
                            .clickable(role = Role.Button) { focus.clearFocus(); confirmsReset = true },
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                        Icon(Icons.Rounded.Replay, contentDescription = null, tint = colors.accent, modifier = Modifier.size(20.dp))
                        Text(StudioText.t("Reset to original"), style = Forge.type.body, color = colors.accent)
                    }
                }
            }

            fun toggleWell(id: String) { focus.clearFocus(); openWell = if (openWell == id) null else id }
            SettingsCard(title = stringResource(R.string.tl_colours), blurb = stringResource(R.string.tl_colours_info)) {
                ToggleRow(stringResource(R.string.tl_own_accent), stringResource(R.string.tl_own_accent_info), draft.accent != null) { on ->
                    draft = withOwnAccent(draft, on)
                    other = other?.let { withOwnAccent(it, on) }
                }
                draft.accent?.let { a ->
                    RowDivider()
                    ColourRow("accent", stringResource(R.string.forge_ap_accent), a, openWell, ::toggleWell) { draft = draft.copy(accent = it) }
                }
                RowDivider()
                ColourRow("canvas", stringResource(R.string.tl_background), draft.canvas, openWell, ::toggleWell) { draft = draft.copy(canvas = it) }
                RowDivider()
                ColourRow("surface", stringResource(R.string.tl_card), draft.surface, openWell, ::toggleWell) { draft = draft.copy(surface = it) }
                RowDivider()
                TextColourRow("primary", stringResource(R.string.tl_main_text), draft.primaryText, draft, openWell, ::toggleWell) { draft = draft.copy(primaryText = it) }
                RowDivider()
                TextColourRow("secondary", stringResource(R.string.tl_second_text), draft.secondaryText, draft, openWell, ::toggleWell) { draft = draft.copy(secondaryText = it) }
                RowDivider()
                TextColourRow("tertiary", stringResource(R.string.tl_quiet_text), draft.tertiaryText, draft, openWell, ::toggleWell) { draft = draft.copy(tertiaryText = it) }
                RowDivider()
                // Every colour back to the theme's the editor opened with (the scores and the glow's too); nothing else.
                val canReset = draft.coloursDiffer(original)
                Row(Modifier.fillMaxWidth().heightIn(min = ForgeMetrics.minHitTarget)
                        .clickable(enabled = canReset, role = Role.Button) {
                            openWell = null
                            draft = draft.withColours(original)
                            // The switches both appearances share go along; the other one's colours stay.
                            other = other?.let { withOwnAccent(it.withOwnRings(draft.ringsAreOwn), draft.accent != null) }
                        },
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                    val tint = if (canReset) colors.accent else colors.textTertiary
                    Icon(Icons.Rounded.Replay, contentDescription = null, tint = tint, modifier = Modifier.size(20.dp))
                    Text(stringResource(R.string.tl_reset_colours), style = Forge.type.body, color = tint)
                }
            }
            // The score rings: their kind, their colours and their thickness.
            SettingsCard(title = stringResource(R.string.forge_ap_score_rings),
                         blurb = StudioText.t("A low Recovery keeps its warning colour, so you still notice it.")) {
                RingKindTiles(draft, preview.ring) { focus.clearFocus(); draft = draft.copy(ringStyle = it) }
                RowDivider()
                ColourRow("charge", stringResource(R.string.tl_charge), draft.charge, openWell, ::toggleWell) { draft = draft.copy(charge = it) }
                RowDivider()
                ColourRow("effort", stringResource(R.string.tl_effort), draft.effort, openWell, ::toggleWell) { draft = draft.copy(effort = it) }
                RowDivider()
                ColourRow("rest", stringResource(R.string.tl_rest), draft.rest, openWell, ::toggleWell) { draft = draft.copy(rest = it) }
                RowDivider()
                ToggleRow(StudioText.t("Own ring colours"), StudioText.t("Off, each ring has the colour of its value. On, only the rings change."),
                          draft.ringsAreOwn) { on -> draft = draft.withOwnRings(on); other = other?.withOwnRings(on) }
                draft.ringCharge?.let { c ->
                    RowDivider()
                    ColourRow("ringCharge", StudioText.t("Recovery ring"), c, openWell, ::toggleWell) { draft = draft.copy(ringCharge = it) }
                }
                draft.ringEffort?.let { c ->
                    RowDivider()
                    ColourRow("ringEffort", StudioText.t("Strain ring"), c, openWell, ::toggleWell) { draft = draft.copy(ringEffort = it) }
                }
                draft.ringRest?.let { c ->
                    RowDivider()
                    ColourRow("ringRest", StudioText.t("Sleep ring"), c, openWell, ::toggleWell) { draft = draft.copy(ringRest = it) }
                }
                // Only for a kind drawn as a line: the one picked, else the wearer's own, which such a theme leaves standing.
                if (ScoreRingStyle.resolve(draft.ringStyle ?: ScoreRingStyle.choice, null).hasThickness) {
                    RowDivider()
                    SliderRow(stringResource(R.string.tl_ring_thickness), draft.ringThickness, ThemeLimits.ringThickness,
                              stringResource(R.string.tl_thin), stringResource(R.string.tl_thick),
                              perUnit = 10) { draft = draft.copy(ringThickness = it) }
                }
            }
            // How every chart draws its line; each picture shows the whole choice, so thickness, dot and grid are seen as they change.
            SettingsCard(title = StudioText.t("Charts"), blurb = null) {
                Column(Modifier.padding(vertical = ForgeMetrics.space1), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                    Text(StudioText.t("Line colour"), style = Forge.type.body, color = colors.text)
                    PictureTiles(ThemeLineInk.entries, selected = { it == draft.chartLine }, tint = colors.accent, columns = 2,
                                 label = { StudioText.t(if (it == ThemeLineInk.DATA) "Of what it shows" else "Like the text") },
                                 onSelect = { focus.clearFocus(); draft = draft.copy(chartLine = it) }) { ink -> ChartPicture(draft, ink) }
                }
                RowDivider()
                SliderRow(StudioText.t("Line thickness"), draft.chartLineWidth, ThemeLimits.chartLineWidth,
                          stringResource(R.string.tl_thin), stringResource(R.string.tl_thick), perUnit = 2) { draft = draft.copy(chartLineWidth = it) }
                RowDivider()
                ToggleRow(StudioText.t("Dot on the newest value"), null, draft.chartDot) { draft = draft.copy(chartDot = it) }
                RowDivider()
                ToggleRow(StudioText.t("Grid lines"), null, draft.chartGrid) { draft = draft.copy(chartGrid = it) }
            }
            SettingsCard(title = StudioText.t("Sleep stages"), blurb = StudioText.t("Height and pattern show the stages without their colours too.")) {
                Column(Modifier.padding(vertical = ForgeMetrics.space1), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                    Text(StudioText.t("Told apart by"), style = Forge.type.body, color = colors.text)
                    PictureTiles(ThemeStageMark.entries, selected = { it == draft.stageMark }, tint = colors.accent, height = 40.dp,
                                 label = {
                                     StudioText.t(when (it) {
                                         ThemeStageMark.PLAIN -> "Colour"
                                         ThemeStageMark.HEIGHT -> "With height"
                                         ThemeStageMark.PATTERN -> "With pattern"
                                     })
                                 },
                                 onSelect = { focus.clearFocus(); draft = draft.copy(stageMark = it) }) { mark -> StagesPicture(mark) }
                }
            }
            SettingsCard(title = stringResource(R.string.tl_fonts), blurb = null) {
                FontRow(stringResource(R.string.tl_titles), themeFontDisplayName(draft.titleFamily)) { focus.clearFocus(); picking = FontRole.Titles }
                RowDivider()
                FontRow(stringResource(R.string.tl_numbers), themeFontDisplayName(draft.figureFamily)) { focus.clearFocus(); picking = FontRole.Numbers }
                RowDivider()
                FontRow(stringResource(R.string.tl_text), themeFontDisplayName(draft.textFamily)) { focus.clearFocus(); picking = FontRole.Text }
            }
            SettingsCard(title = stringResource(R.string.tl_shape), blurb = null) {
                SliderRow(stringResource(R.string.tl_corner_rounding), draft.cornerRadius, ThemeLimits.radius,
                          stringResource(R.string.tl_square), stringResource(R.string.tl_rounded)) { draft = draft.copy(cornerRadius = it) }
                RowDivider()
                SliderRow(stringResource(R.string.tl_page_margin), draft.pageMargin, ThemeLimits.spacing,
                          stringResource(R.string.tl_narrow), stringResource(R.string.tl_wide)) { draft = draft.copy(pageMargin = it) }
                RowDivider()
                // Three ready looks for every card; a theme with its own card shows none chosen and keeps it.
                Column(Modifier.padding(vertical = ForgeMetrics.space1), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                    Text(stringResource(R.string.tl_card_style), style = Forge.type.body, color = colors.text)
                    Segmented(ThemeDraft.CARD_PRESETS, draft.cardStyle, label = { stringResource(cardStyleLabel(it)) },
                              onSelect = { draft = draft.copy(cardStyle = it) })
                }
                RowDivider()
                // A theme that ships never writes its titles in capitals ([ForgeTheme.sectionLabel]).
                if (!isBuiltIn) {
                    ToggleRow(stringResource(R.string.tl_caps_labels), null, draft.uppercaseLabels) { draft = draft.copy(uppercaseLabels = it) }
                    RowDivider()
                }
                ToggleRow(stringResource(R.string.tl_page_glow), stringResource(R.string.tl_page_glow_info), draft.glowOn) { draft = draft.copy(glowOn = it) }
                if (draft.glowOn) {
                    RowDivider()
                    ColourRow("glow", stringResource(R.string.tl_glow_colour), draft.glowColor, openWell, ::toggleWell) { draft = draft.copy(glowColor = it) }
                }
            }
        }
    }

    if (confirmsDiscard) {
        AlertDialog(
            onDismissRequest = { confirmsDiscard = false },
            title = { Text(stringResource(R.string.tl_discard_question)) },
            confirmButton = {
                TextButton(onClick = { confirmsDiscard = false; onClose() }) {
                    Text(stringResource(R.string.tl_discard), color = ForgeTokens.Color.systemRed.resolve())
                }
            },
            dismissButton = { TextButton(onClick = { confirmsDiscard = false }) { Text(stringResource(R.string.tl_keep_editing)) } },
        )
    }
    if (confirmsReset) {
        ThemeResetDialog(onDismiss = { confirmsReset = false }) {
            confirmsReset = false
            onClose()
            UserThemeStore.resetAdjustment(context, session.theme.id)
        }
    }
    pendingCheck?.let { check ->
        ThemeIssuesSheet(stringResource(R.string.tl_save_theme), check, stringResource(R.string.tl_save_anyway),
                         onDismiss = { pendingCheck = null }) { commit(check) }
    }
    saveError?.let { text ->
        AlertDialog(
            onDismissRequest = { saveError = null },
            title = { Text(stringResource(R.string.tl_was_not_saved)) },
            text = { Text(text) },
            confirmButton = { TextButton(onClick = { saveError = null }) { Text(stringResource(R.string.forge_library_ok)) } },
        )
    }
}

/** The rows fade out under the preview: a hard edge cut them through the middle of their words (iOS the same). */
private fun Modifier.fadesUnderPreview(): Modifier =
    graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }.drawWithContent {
        drawContent()
        val fade = ForgeMetrics.space4.toPx()
        drawRect(Brush.verticalGradient(0f to Color.Transparent, 1f to Color.Black, endY = fade),  // theme-ok: alpha mask, not a drawn colour
                 size = Size(size.width, fade), blendMode = BlendMode.DstIn)
    }

/** A card preset's name. */
private fun cardStyleLabel(preset: String?): Int = when (preset) {
    "outlined" -> R.string.tl_card_outlined
    "glass" -> R.string.tl_card_glass
    else -> R.string.tl_card_flat
}

/**
 * The kinds a theme can bring: every one but the coloured rings, whose colours are fixed and would ignore the theme's.
 * The first choice names none and leaves the rings to the wearer's own setting.
 */
internal val EDITOR_RING_KINDS: List<ScoreRingStyle?> = listOf<ScoreRingStyle?>(null) + ScoreRingStyle.entries.filter { it != ScoreRingStyle.Colored }

/** The ring kinds, each pictured by the real ring in the draft's Charge colour, ends and thickness ([rings]). */
@Composable
private fun RingKindTiles(draft: ThemeDraft, rings: ThemeRingStyle, onSelect: (ScoreRingStyle?) -> Unit) {
    val tint = hexColor(draft.ringCharge ?: draft.charge, Forge.colors.charge)
    Column(Modifier.padding(vertical = ForgeMetrics.space1), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        Text(stringResource(R.string.tl_ring_style), style = Forge.type.body, color = Forge.colors.text)
        PictureTiles(EDITOR_RING_KINDS, selected = { it == draft.ringStyle }, tint = Forge.colors.accent,
                     label = { stringResource(it?.let(::ringStyleLabel) ?: R.string.tl_ring_your_choice) }, onSelect = onSelect) { kind ->
            CompositionLocalProvider(LocalPicturedRings provides rings.copy(style = kind), LocalPoseStill provides true) {
                OrganicRing(72.0, tint, 64.dp, OrganicMetric.Charge)
            }
        }
    }
}

/** A week's line as the draft draws it with [ink] (iOS `ThemeChartPicture`). */
@Composable
private fun ChartPicture(draft: ThemeDraft, ink: ThemeLineInk) {
    val tint = hexColor(draft.rest, Forge.colors.rest)
    val line = if (ink == ThemeLineInk.NEUTRAL) Forge.colors.text else tint
    val grid = Forge.colors.textTertiary.copy(alpha = 0.4f)
    Canvas(Modifier.fillMaxSize().padding(6.dp)) {
        if (draft.chartGrid) repeat(3) { i ->
            drawLine(grid, Offset(0f, size.height * i / 2), Offset(size.width, size.height * i / 2), 1.dp.toPx())
        }
        val points = CHART_SAMPLE.mapIndexed { i, v -> Offset(size.width * i / (CHART_SAMPLE.size - 1), size.height * (1 - v)) }
        drawPath(monotonePath(points), line, style = Stroke(draft.chartLineWidth.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
        if (draft.chartDot) drawCircle(tint, 4.dp.toPx(), points.last())
    }
}

private val CHART_SAMPLE = listOf(0.35f, 0.55f, 0.4f, 0.7f, 0.5f, 0.62f, 0.85f)

/** A piece of a night as [mark] draws its stages (iOS `ThemeStagesPicture`). */
@Composable
private fun StagesPicture(mark: ThemeStageMark) {
    val colors = Forge.colors
    Row(Modifier.fillMaxWidth().height(28.dp), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
        listOf(ThemeStage.LIGHT to colors.sleepLight, ThemeStage.DEEP to colors.sleepDeep, ThemeStage.LIGHT to colors.sleepLight,
               ThemeStage.REM to colors.sleepRem, ThemeStage.AWAKE to colors.sleepAwake).forEach { (stage, color) ->
            ThemeStageBlock(stage, color, Modifier.weight(1f).fillMaxHeight(), mark = mark)
        }
    }
}

/** A font role and the family it draws, at the row's end before the chevron (iOS `SettingsLinkLabel` with a value). */
@Composable
private fun FontRow(title: String, family: String, onClick: () -> Unit) {
    val colors = Forge.colors
    Row(Modifier.fillMaxWidth().heightIn(min = ForgeMetrics.minHitTarget).clickable(role = Role.Button, onClick = onClick)
            .padding(vertical = ForgeMetrics.space2),
        verticalAlignment = Alignment.CenterVertically) {
        Text(title, style = Forge.type.body, color = colors.text)
        Spacer(Modifier.width(ForgeMetrics.space2))
        Text(family, style = Forge.type.body, color = colors.textSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis,
             textAlign = TextAlign.End, modifier = Modifier.weight(1f))
        Spacer(Modifier.width(ForgeMetrics.space2))
        Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = colors.textTertiary, modifier = Modifier.size(18.dp))
    }
}

/** A colour of the draft: its name and swatch; a tap opens the colour well under it (one at a time). */
@Composable
private fun ColourRow(id: String, title: String, hex: String, open: String?, toggle: (String) -> Unit, onChange: (String) -> Unit) {
    Column {
        Row(Modifier.fillMaxWidth().heightIn(min = ForgeMetrics.minHitTarget).clickable { toggle(id) },
            verticalAlignment = Alignment.CenterVertically) {
            Text(title, style = Forge.type.body, color = Forge.colors.text, modifier = Modifier.weight(1f))
            Box(Modifier.size(28.dp).background(hexColor(hex, Forge.colors.inset), CircleShape)
                    .border(ForgeMetrics.hairline, Forge.colors.border, CircleShape))
        }
        if (open == id) {
            // The well writes opaque colours; a translucent text colour keeps its own opacity.
            val alpha = hex.removePrefix("#").takeIf { it.length == 8 }?.takeLast(2).orEmpty()
            key(id) { ForgeColorWell(hex.take(7)) { rgb -> onChange(rgb + alpha) } }
        }
    }
}

/** A text colour with its readability: a warning under it when it falls short on the background or the card. */
@Composable
private fun TextColourRow(id: String, title: String, hex: String, draft: ThemeDraft, open: String?, toggle: (String) -> Unit,
                          onChange: (String) -> Unit) {
    val onCanvas = ThemeContrast.ratio(hex, draft.canvas)
    val onCard = ThemeContrast.ratio(hex, draft.surface)
    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
        ColourRow(id, title, hex, open, toggle, onChange)
        if (minOf(onCanvas, onCard) < ThemeContrast.MINIMUM) {
            Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space1), verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier.padding(bottom = ForgeMetrics.space1)) {
                Icon(Icons.Rounded.Warning, null, tint = ForgeTokens.StrandPalette.statusWarningForeground.resolve(),
                     modifier = Modifier.size(14.dp))
                Text(stringResource(if (onCard < onCanvas) R.string.tl_hard_cards else R.string.tl_hard_background),
                     style = Forge.type.footnote, color = Forge.colors.textSecondary)
            }
        }
    }
}

/** A slider between two words, in whole steps, or in [perUnit] steps to one (10: tenths). */
@Composable
private fun SliderRow(title: String, value: Float, range: ClosedFloatingPointRange<Float>, low: String, high: String,
                      perUnit: Int = 1, onChange: (Float) -> Unit) {
    Column(Modifier.padding(vertical = ForgeMetrics.space1), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
        Text(title, style = Forge.type.body, color = Forge.colors.text)
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            Text(low, style = Forge.type.footnote, color = Forge.colors.textSecondary)
            Slider(value = value.coerceIn(range), onValueChange = { onChange(Math.round(it * perUnit) / perUnit.toFloat()) }, valueRange = range,
                   steps = ((range.endInclusive - range.start) * perUnit).roundToInt() - 1, modifier = Modifier.weight(1f),
                   colors = SliderDefaults.colors(thumbColor = Forge.colors.accent, activeTrackColor = Forge.colors.accent))
            Text(high, style = Forge.type.footnote, color = Forge.colors.textSecondary)
        }
    }
}

/** The pages the editor's preview can show (iOS `ThemePreviewKind`), each with its tab's glow and colour. */
internal enum class ThemePreviewKind(val tab: ForgeTab, val titleRes: Int) {
    Today(ForgeTab.Today, R.string.nav_today),
    Sleep(ForgeTab.Sleep, R.string.nav_sleep),
    Training(ForgeTab.Training, R.string.forge_training),
}

/** The preview's height for a screen [screenHeight] tall (iOS `SettingsThemeEditor.previewHeight`): about a third. */
internal fun themePreviewHeight(screenHeight: Dp): Dp = (screenHeight * 0.34f).coerceIn(190.dp, 320.dp)

/** The page's size: an ordinary phone's, as on iOS (`ThemePreviewPage.size`). */
private val PAGE_WIDTH = 390.dp
private val PAGE_HEIGHT = 700.dp
private val SCREEN_CORNER = 44.dp
/** The status bar's room above the header, and the gesture bar's below the tab bar. */
private val PAGE_TOP = 40.dp
private val PAGE_BOTTOM = 16.dp

/**
 * The editor's and the importer's live preview (iOS `ThemeDraftPreview`): a phone page of the app drawn by the app's
 * own components ([TabHeader], [ScoreSlot] with the score rings, [ForgeCard], [SectionHeader], [ForgeTodayTile] with
 * its line, the page glow, [ForgeTabBar]) with fixed sample values, shrunk to [height].
 *
 * The page is composed, measured and drawn while [ForgeColorProfile.current] is [theme]
 * ([ForgeColorProfile.drawingPreview]), so every token those components read is the draft's and the app keeps its
 * own theme. It holds still ([LocalPoseStill]): the rings stand settled and no frame loop runs, and each change of the
 * draft composes it afresh. Touches stop at the preview.
 */
@Composable
internal fun ThemeDraftPreview(theme: Theme, dark: Boolean, kind: ThemePreviewKind = ThemePreviewKind.Today,
                               height: Dp = 300.dp,
                               /** The rings the page draws: a theme's own whatever the wearer's setting is. */
                               rings: ThemeRingStyle = theme.ring,
                               header: ThemeHeaderScores = (theme.header ?: ThemeHeader()).scores,
                               facts: TodayPreviewFacts = TodayPreviewFacts.current(LocalContext.current),
                               /** How much of the page is drawn, from the top; the whole page has its tab bar. */
                               pageHeight: Dp = PAGE_HEIGHT) {
    val description = stringResource(R.string.tl_preview)
    val shrink = height / pageHeight
    val shape = RoundedCornerShape(if (pageHeight < PAGE_HEIGHT) 10.dp else SCREEN_CORNER * shrink)
    val config = LocalConfiguration.current
    // The page's own screen, so a glow sized by the screen's height (`ForgePageGlow`) fits the page.
    val pageConfig = remember(config) {
        android.content.res.Configuration(config).apply {
            screenWidthDp = PAGE_WIDTH.value.toInt(); screenHeightDp = PAGE_HEIGHT.value.toInt()
        }
    }
    Box(Modifier.size(PAGE_WIDTH * shrink, height).clip(shape).border(ForgeMetrics.hairline, Forge.colors.border, shape)
            .clearAndSetSemantics { contentDescription = description }) {
        Box(Modifier
                .layout { measurable, _ ->
                    val placeable = ForgeColorProfile.drawingPreview(theme) {
                        measurable.measure(Constraints.fixed(PAGE_WIDTH.roundToPx(), pageHeight.roundToPx()))
                    }
                    layout((placeable.width * shrink).roundToInt(), (placeable.height * shrink).roundToInt()) {
                        placeable.placeWithLayer(0, 0) {
                            scaleX = shrink; scaleY = shrink; transformOrigin = TransformOrigin(0f, 0f)
                        }
                    }
                }
                .drawWithContent { ForgeColorProfile.drawingPreview(theme) { drawContent() } }) {
            key(theme, dark, kind, header, facts, rings) {
                PreviewScope(theme) {
                    CompositionLocalProvider(LocalPoseStill provides true, LocalConfiguration provides pageConfig,
                                             LocalForgeTab provides kind.tab, LocalSceneInk provides null,
                                             LocalSceneGlass provides null, LocalForgeLoading provides false,
                                             // The rings the draft brings, whatever the wearer's own setting is.
                                             LocalPicturedRings provides rings) {
                        ForgeTheme(dark) { PreviewPage(kind, header, facts, showsTabBar = pageHeight >= PAGE_HEIGHT) }
                    }
                }
            }
        }
        // The page's buttons are pictures here.
        Box(Modifier.matchParentSize().pointerInput(Unit) {
            awaitPointerEventScope {
                while (true) awaitPointerEvent(PointerEventPass.Initial).changes.forEach { it.consume() }
            }
        })
    }
}

/** Composes [content] with [theme] as the theme drawn now; what it reads later is read in the layout and draw passes. */
@Composable
private fun PreviewScope(theme: Theme, content: @Composable () -> Unit) {
    val saved = ForgeColorProfile.beginPreview(theme)
    content()
    ForgeColorProfile.endPreview(saved)
}

/** One page with sample values: the backdrop, the header, the page's cards and the tab bar. */
@Composable
private fun PreviewPage(kind: ThemePreviewKind, header: ThemeHeaderScores, facts: TodayPreviewFacts, showsTabBar: Boolean) {
    val colors = Forge.colors
    val today = kind == ThemePreviewKind.Today
    Box(Modifier.fillMaxSize().background(colors.canvas)) {
        // The plain page backdrop (`ForgeSceneBackdrop` without a photo or sky): the glow and a theme's atmosphere.
        ForgePageGlow(tab = kind.tab)
        if (ForgeColorProfile.current.theme.drawsAtmosphere) EmberAtmosphere()
        Column(Modifier.fillMaxSize().padding(top = PAGE_TOP)
                   .padding(horizontal = if (today) ForgeMetrics.gutterToday else ForgeMetrics.gutter),
               verticalArrangement = Arrangement.spacedBy(
                   if (today) ForgeMetrics.cardGapDetail(ForgeMetrics.gap) else ForgeMetrics.cardGapTab(ForgeMetrics.gap))) {
            TabHeader(stringResource(kind.titleRes), onProfile = {}, showsDate = false)
            when (kind) {
                ThemePreviewKind.Today -> PreviewToday(header, facts)
                ThemePreviewKind.Sleep -> PreviewSleep()
                ThemePreviewKind.Training -> PreviewTraining()
            }
        }
        if (showsTabBar) ForgeTabBar(kind.tab, onSelect = {}, modifier = Modifier.align(Alignment.BottomCenter)
            .padding(horizontal = ForgeMetrics.screenPadding).padding(top = 8.dp, bottom = 8.dp + PAGE_BOTTOM))
    }
}

/** Today with the wearer's own figures ([TodayPreviewFacts]), its header in the way [header] sets the scores. */
@Composable
private fun PreviewToday(header: ThemeHeaderScores, facts: TodayPreviewFacts) {
    val colors = Forge.colors
    val purple = previewPurple()
    ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.heroRadius, glass = !ringsOnFlatCard(), contentPadding = 0.dp) {
        Box(Modifier.fillMaxWidth().padding(horizontal = HeroRingLayout.horizontalPadding,
                                            vertical = HeroRingLayout.verticalPadding)) {
            ForgeTodayHero(header, listOf(
                HeroScore(com.noop.core.CoreRead.Metric.Charge, OrganicMetric.Charge, R.string.forge_charge, facts.charge,
                          facts.charge?.let { colors.chargeRing(it) } ?: colors.charge,
                          band = facts.charge?.let { stringResource(chargeBandWord(it)) }, usual = facts.words.charge),
                HeroScore(com.noop.core.CoreRead.Metric.Effort, OrganicMetric.Effort, R.string.forge_effort, facts.effort, colors.effort,
                          format = rememberEffortFormat(), usual = facts.words.effort),
                HeroScore(com.noop.core.CoreRead.Metric.Rest, OrganicMetric.Rest, R.string.forge_rest, facts.rest, colors.rest,
                          band = facts.rest?.let { stringResource(RestWord.of(it)) }, usual = facts.words.rest)),
                facts.words, loading = false, onHold = null) {}
        }
    }
    PreviewTiles(
        { ForgeTodayTile(Icons.Rounded.MonitorHeart, purple, stringResource(R.string.forge_hrv),
                         facts.hrv.last().roundToInt().toString(), "ms", null, "", dense = false, modifier = it, trend = facts.hrv) },
        { ForgeTodayTile(Icons.Rounded.Favorite, colors.heart, stringResource(R.string.forge_rhr_long),
                         facts.restingHr.last().roundToInt().toString(), "bpm", null, "", dense = false, modifier = it,
                         trend = facts.restingHr) },
    )
    PreviewTextCard(R.string.forge_charge, R.string.tl_ready, R.string.forge_qa_start_workout, colors.accent, colors.onAccent)
}

@Composable
private fun PreviewSleep() {
    val colors = Forge.colors
    val purple = previewPurple()
    PreviewRingCard(R.string.forge_rest, 84.0, colors.rest, OrganicMetric.Rest, R.string.forge_last_night, R.string.tl_slept_well)
    SectionHeader(stringResource(R.string.trends_this_week))
    PreviewTiles(
        { ForgeTodayTile(Icons.Rounded.Bedtime, colors.rest, stringResource(R.string.forge_sl_time_asleep), durationWords(462), "", null,
                         "", dense = false, modifier = it, trend = TREND_UP) },
        { ForgeTodayTile(Icons.Rounded.MonitorHeart, purple, stringResource(R.string.forge_hrv), "62", "ms", null,
                         "", dense = false, modifier = it, trend = TREND_DOWN) },
    )
    PreviewTextCard(R.string.forge_you_sleep_need, R.string.tl_slept_well, R.string.forge_timeline_title, colors.accent,
                    colors.onAccent)
}

@Composable
private fun PreviewTraining() {
    val colors = Forge.colors
    PreviewRingCard(R.string.forge_effort, 46.0, colors.effort, OrganicMetric.Effort, R.string.forge_effort, R.string.tl_ready)
    SectionHeader(stringResource(R.string.trends_this_week))
    PreviewTiles(
        { ForgeTodayTile(Icons.Rounded.DirectionsRun, colors.trainingAccent, stringResource(R.string.forge_more_workouts), "4", "",
                         null, "", dense = false, modifier = it, trend = TREND_UP) },
        { ForgeTodayTile(Icons.Rounded.DirectionsWalk, colors.effort, stringResource(R.string.forge_mt_steps),
                         java.text.NumberFormat.getIntegerInstance().format(8412), "", null, "", dense = false, modifier = it,
                         trend = TREND_DOWN) },
    )
    PreviewTextCard(R.string.forge_effort, R.string.tl_ready, R.string.forge_qa_start_workout, colors.trainingAccent,
                    colors.onTrainingAccent)
}

/** A tab's lead card: one score ring beside its title and a line. */
@Composable
private fun PreviewRingCard(labelRes: Int, score: Double, tint: Color, metric: OrganicMetric, titleRes: Int, lineRes: Int) {
    ForgeCard(Modifier.fillMaxWidth()) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space4)) {
            Box(Modifier.size(104.dp), contentAlignment = Alignment.Center) {
                OrganicRing(score, tint, 104.dp, metric, Modifier.requiredSize(104.dp))
            }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
                Text(stringResource(titleRes), style = Forge.type.headline, color = Forge.colors.text, maxLines = 1)
                Text(stringResource(lineRes), style = Forge.type.subhead, color = Forge.colors.textSecondary, maxLines = 2)
                Text(stringResource(labelRes), style = Forge.type.caption, color = Forge.colors.textTertiary, maxLines = 1)
            }
        }
    }
}

/** Two tiles side by side, as Today's tile grid places them. */
@Composable
private fun PreviewTiles(first: @Composable (Modifier) -> Unit, second: @Composable (Modifier) -> Unit) {
    // As tall as the taller tile and no taller (Today's grid, iOS `fixedSize`): the tiles fill their height, so an
    // unbounded row stretched them down the whole page and pushed the card under them out of the preview.
    Row(Modifier.fillMaxWidth().height(IntrinsicSize.Max), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.gap)) {
        first(Modifier.weight(1f))
        second(Modifier.weight(1f))
    }
}

/**
 * A card with a title, a line, a quiet line and the main button, solid in every theme, as the pages draw it.
 */
@Composable
private fun PreviewTextCard(titleRes: Int, lineRes: Int, buttonRes: Int, fill: Color, onFill: Color) {
    val colors = Forge.colors
    ForgeCard(Modifier.fillMaxWidth()) {
        Text(stringResource(titleRes), style = Forge.type.headline, color = colors.text, maxLines = 1)
        Text(stringResource(lineRes), style = Forge.type.subhead, color = colors.textSecondary, maxLines = 2)
        Text(stringResource(R.string.tl_slept_well), style = Forge.type.caption, color = colors.textTertiary, maxLines = 1)
        Spacer(Modifier.height(ForgeMetrics.space3))
        Row(Modifier.background(LegibleText.fill(fill, onFill), RoundedCornerShape(ForgeMetrics.buttonRadius))
                .padding(horizontal = ForgeMetrics.space4, vertical = ForgeMetrics.space3),
            verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.PlayArrow, contentDescription = null, tint = onFill, modifier = Modifier.size(18.dp))
            Spacer(Modifier.width(ForgeMetrics.space2))
            Text(stringResource(buttonRes), style = Forge.type.headline, color = onFill, maxLines = 1)
        }
    }
}

/** The HRV tile's purple: the theme's `palette.metricPurple`, else the app's (iOS `StrandPalette.metricPurple`). */
@Composable
private fun previewPurple(): Color =
    (ForgeMetrics.palette?.metricPurple ?: ForgeTokens.StrandPalette.metricPurple).resolve()

private val TREND_UP = listOf(52.0, 55.0, 53.0, 58.0, 57.0, 60.0, 62.0)
private val TREND_DOWN = listOf(58.0, 57.0, 58.0, 56.0, 55.0, 55.0, 54.0)
