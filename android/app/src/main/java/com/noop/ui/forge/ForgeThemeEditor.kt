package com.noop.ui.forge

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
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
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.Warning
import androidx.compose.material.icons.rounded.WbSunny
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.noop.R
import org.json.JSONObject

/** Which part of the editor is open: the form, or the font list for one of the three roles. */
private enum class FontRole { Titles, Numbers, Text }

/**
 * The editor for one of the wearer's own themes (iOS `SettingsThemeEditor`): name, light or dark, the colours, three
 * fonts, corners, page margin, section labels and the page glow, under a live preview of the theme being edited
 * ([ThemeDraftPreview]). The preview draws the draft by itself, so the app keeps its theme while the editor is open;
 * Cancel throws the draft away. Save has the core check the theme, stores it and chooses it.
 */
@Composable
internal fun ThemeEditorPage(session: ThemeEditorSession, onClose: () -> Unit, onSaved: () -> Unit) {
    val context = LocalContext.current
    val focus = LocalFocusManager.current
    val prefersDark = Forge.colors.dark
    val original = remember(session) { ThemeDraft.of(session.theme, prefersDark) }
    var draft by remember(session) { mutableStateOf(original) }
    var pendingCheck by remember { mutableStateOf<ThemeCheck?>(null) }
    var confirmsDiscard by remember { mutableStateOf(false) }
    var saveError by remember { mutableStateOf<String?>(null) }
    var picking by remember { mutableStateOf<FontRole?>(null) }
    var openWell by remember { mutableStateOf<String?>(null) }
    // Held above the font list, so Back from it returns to the same place in the editor, as a pushed page does on iOS.
    val scroll = rememberScrollState()

    fun edited(): JSONObject = JSONObject(session.source.toString()).also { draft.apply(it, original) }
    val preview = remember(draft, UserFontStore.revision) { ThemeFileCodec.decode(edited()) ?: session.theme }
    val hasChanges = session.isNew || draft != original

    fun cancel() {
        focus.clearFocus()
        if (draft != original) confirmsDiscard = true else onClose()
    }

    fun commit(check: ThemeCheck): String? {
        UserThemeStore.store(context, check)?.let { return it }
        val id = check.theme?.id ?: return context.getString(R.string.tl_not_saved)
        pendingCheck = null
        onClose()
        UserThemeStore.select(context, id)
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
            Text(stringResource(if (session.isNew) R.string.tl_new_theme else R.string.tl_edit_theme),
                 style = Forge.type.headline, color = Forge.sceneInk.text, textAlign = TextAlign.Center,
                 maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
            val canSave = hasChanges && draft.name.isNotBlank()
            TextButton(onClick = ::save, enabled = canSave) {
                Text(stringResource(R.string.tl_save), color = if (canSave) colors.accent else colors.textTertiary,
                     style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold))
            }
        }
        Box(Modifier.padding(horizontal = ForgeMetrics.space4, vertical = ForgeMetrics.space2).widthIn(max = ForgeMetrics.maxContentWidth)) {
            ThemeDraftPreview(preview, draft.dark)
        }
        Column(Modifier.weight(1f).verticalScroll(scroll).padding(horizontal = ForgeMetrics.gutterDetail)
                   .widthIn(max = ForgeMetrics.maxContentWidth).padding(bottom = ForgeMetrics.space4),
               verticalArrangement = Arrangement.spacedBy(ForgeMetrics.cardGapDetail(ForgeMetrics.gap))) {
            val note = if (draft.sourceScheme != ThemeScheme.SYSTEM) null
                       else stringResource(if (draft.dark) R.string.tl_note_dark else R.string.tl_note_light)
            SettingsCard(title = stringResource(R.string.tl_group_theme), blurb = note) {
                SettingRow(stringResource(R.string.forge_library_name)) {
                    OutlinedTextField(draft.name, { draft = draft.copy(name = it.take(40)) }, singleLine = true,
                                      textStyle = Forge.type.body.copy(textAlign = TextAlign.End), colors = forgeFieldColors(),
                                      modifier = Modifier.widthIn(max = 220.dp))
                }
                RowDivider()
                SettingRow(stringResource(R.string.tl_light_or_dark)) {
                    Segmented(listOf(false, true), draft.dark,
                              label = { stringResource(if (it) R.string.tl_dark else R.string.tl_light) },
                              onSelect = { draft = draft.copy(dark = it) })
                }
            }

            fun toggleWell(id: String) { focus.clearFocus(); openWell = if (openWell == id) null else id }
            SettingsCard(title = stringResource(R.string.tl_colours), blurb = stringResource(R.string.tl_colours_info)) {
                ToggleRow(stringResource(R.string.tl_own_accent), stringResource(R.string.tl_own_accent_info), draft.accent != null) { on ->
                    draft = draft.copy(accent = if (on) (original.accent ?: "#17A2E6") else null)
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
            }
            SettingsCard(title = stringResource(R.string.forge_settings_scores), blurb = null) {
                ColourRow("charge", stringResource(R.string.tl_charge), draft.charge, openWell, ::toggleWell) { draft = draft.copy(charge = it) }
                RowDivider()
                ColourRow("effort", stringResource(R.string.tl_effort), draft.effort, openWell, ::toggleWell) { draft = draft.copy(effort = it) }
                RowDivider()
                ColourRow("rest", stringResource(R.string.tl_rest), draft.rest, openWell, ::toggleWell) { draft = draft.copy(rest = it) }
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
                ToggleRow(stringResource(R.string.tl_caps_labels), null, draft.uppercaseLabels) { draft = draft.copy(uppercaseLabels = it) }
                RowDivider()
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

@Composable
private fun SliderRow(title: String, value: Float, range: ClosedFloatingPointRange<Float>, low: String, high: String,
                      onChange: (Float) -> Unit) {
    Column(Modifier.padding(vertical = ForgeMetrics.space1), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
        Text(title, style = Forge.type.body, color = Forge.colors.text)
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            Text(low, style = Forge.type.footnote, color = Forge.colors.textSecondary)
            Slider(value = value.coerceIn(range), onValueChange = { onChange(Math.round(it).toFloat()) }, valueRange = range,
                   steps = (range.endInclusive - range.start).toInt() - 1, modifier = Modifier.weight(1f),
                   colors = SliderDefaults.colors(thumbColor = Forge.colors.accent, activeTrackColor = Forge.colors.accent))
            Text(high, style = Forge.type.footnote, color = Forge.colors.textSecondary)
        }
    }
}

/**
 * The editor's and the importer's live preview (iOS `ThemeDraftPreview`): a small Today page drawn from the edited
 * theme's own data in the appearance it forces: the canvas and its page glow, the page margin, the title face, the
 * section label, a card with its corner, rim, padding and shadow, the three rings in the theme's ring style, the figure
 * face, the score's ink, text in its three tones, the main button as the theme's controls fill it, and the tab bar with
 * the chosen tab in the theme's tint. It reads only [theme], never the theme the app draws with.
 */
@Composable
internal fun ThemeDraftPreview(theme: Theme, dark: Boolean) {
    val c = theme.colors
    val type = remember(theme, UserFontStore.revision) { forgeTypeFor(theme) }
    fun col(p: ForgeColor) = themeColor(p, dark)
    val wearerAccent = ForgeAccent.pair()
    val accent = c.accent?.let(::col) ?: themeColor(wearerAccent, dark)
    val onAccent = c.onAccent?.let(::col) ?: Color(android.graphics.Color.WHITE)
    val description = stringResource(R.string.tl_preview)
    val glow = theme.pageGlow
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(theme.radii.panel.dp)).background(col(c.canvas))
               .drawBehind {
                   if (glow != null) {
                       val g = col(glow.color)
                       drawRect(Brush.verticalGradient(listOf(g.copy(alpha = g.alpha * glow.opacity), g.copy(alpha = 0f)),
                                                       startY = 0f, endY = size.height * glow.height))
                   }
               }
               .clearAndSetSemantics { contentDescription = description }) {
        Column(Modifier.padding(horizontal = theme.spacing.gutter.dp).padding(top = 12.dp, bottom = 10.dp),
               verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(theme.name.ifEmpty { stringResource(R.string.tl_my_theme) }, style = type.title2, color = col(c.primaryText),
                     maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                Spacer(Modifier.size(4.dp))
                val filled = (theme.controls ?: ThemeControls.STANDARD).buttons == ThemeButtonFill.FILLED_PILL
                Text(stringResource(R.string.forge_nx_start),
                     style = type.subhead.copy(fontFamily = type.overline.fontFamily, fontWeight = FontWeight.SemiBold),
                     color = if (filled) onAccent else accent, maxLines = 1,
                     modifier = Modifier.background(if (filled) accent else accent.copy(alpha = 0.15f), CircleShape)
                         .padding(horizontal = 14.dp, vertical = 6.dp))
            }
            val label = theme.sectionLabel ?: ThemeSectionLabel.STANDARD
            val today = stringResource(R.string.tl_today)
            val labelStyle = if (label == ThemeSectionLabel.STANDARD) type.title2.copy(fontSize = type.headline.fontSize, fontWeight = FontWeight.Bold)
                             else type.overline.copy(letterSpacing = label.tracking.sp)
            Text(if (label.uppercase) today.uppercase() else today, style = labelStyle, maxLines = 1,
                 color = col(when (label.tone) { "secondary" -> c.secondaryText; "tertiary" -> c.tertiaryText; else -> c.primaryText }))
            PreviewCard(theme, dark, type)
        }
        PreviewTabBar(theme, dark, accent)
    }
}

@Composable
private fun PreviewCard(theme: Theme, dark: Boolean, type: ForgeType) {
    val c = theme.colors
    fun col(p: ForgeColor) = themeColor(p, dark)
    val shape = RoundedCornerShape(theme.radii.card.dp)
    val shadowTint = col(theme.chrome?.shadowTint ?: ThemeCatalog.defaultChrome.shadowTint!!)
    Row(Modifier.fillMaxWidth()
            .then(if (theme.card.shadow && !dark) Modifier.shadow(6.dp, shape, ambientColor = shadowTint.copy(alpha = 0.12f),
                                                                  spotColor = shadowTint.copy(alpha = 0.12f)) else Modifier)
            .background(Brush.verticalGradient(listOf(col(c.surfaceTop), col(c.surfaceBottom))), shape)
            .then(if (theme.card.borderWidth > 0f) Modifier.border(theme.card.borderWidth.dp,
                Color(android.graphics.Color.WHITE).copy(alpha = theme.card.borderOpacity), shape) else Modifier)
            .padding(minOf(theme.spacing.cardPadding, 18f).dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        PreviewRings(theme, dark)
        Column(verticalArrangement = Arrangement.spacedBy(1.dp)) {
            Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Text("72", style = type.bodyNumber.copy(fontSize = type.title2.fontSize), color = col(c.primaryText), maxLines = 1)
                Text(stringResource(R.string.tl_charge), style = type.headline.copy(fontSize = type.subhead.fontSize),
                     color = col(c.chargeInk), maxLines = 1)
            }
            Text(stringResource(R.string.tl_ready), style = type.footnote.copy(fontFamily = type.body.fontFamily),
                 color = col(c.secondaryText), maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(stringResource(R.string.tl_slept_well), style = type.caption, color = col(c.tertiaryText),
                 maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}

/** Charge, Effort and Rest as the score rings draw them, through this theme's ring style. */
@Composable
private fun PreviewRings(theme: Theme, dark: Boolean) {
    val style = theme.ring
    val p = theme.palette
    val colours = listOf(p?.chargeLine ?: theme.colors.charge, p?.ringEffort ?: p?.effortLine ?: theme.colors.effort,
                         p?.ringRest ?: p?.restLine ?: theme.colors.rest).map { themeColor(it, dark) }
    val track = style.track(themeColor(theme.colors.primaryText, dark).copy(alpha = 0.12f))
    val cap = if (style.isStandard) StrokeCap.Round else if (style.cap == ThemeRingCap.BUTT) StrokeCap.Butt else StrokeCap.Round
    Canvas(Modifier.size(58.dp)) {
        val w = style.lineWidth(5.dp).toPx()
        val gap = w + 2.5.dp.toPx()
        listOf(0.72f, 0.55f, 0.84f).forEachIndexed { i, share ->
            val inset = w / 2 + i * gap
            val s = Size(size.width - 2 * inset, size.height - 2 * inset)
            if (s.width <= 0f) return@forEachIndexed
            drawArc(track, 0f, 360f, false, Offset(inset, inset), s, style = Stroke(w))
            drawArc(colours[i], -90f, 360f * share, false, Offset(inset, inset), s, style = Stroke(w, cap = cap))
        }
    }
}

/** The tab bar with Today chosen: the bar's fill and hairline as the theme sets them, the chosen tab in its tint. */
@Composable
private fun PreviewTabBar(theme: Theme, dark: Boolean, accent: Color) {
    val bar = theme.resolvedTabBar
    val c = theme.colors
    val border = themeColor(theme.chrome?.tabBarBorder ?: ThemeCatalog.defaultChrome.tabBarBorder!!, dark)
    val chosen = if (bar.tint == ThemeTabTint.AREAS) themeColor(ForgeTokens.Color.systemBlue, dark) else accent
    val fill = themeColor(if (bar.fillOpacity == null) c.surface else c.canvas, dark)
    Row(Modifier.fillMaxWidth().height(34.dp).background(fill.copy(alpha = fill.alpha * (bar.fillOpacity ?: 0.9f)))
            .drawBehind { drawRect(border.copy(alpha = border.alpha * (bar.strokeOpacity ?: 0.5f)), size = Size(size.width, 0.5.dp.toPx())) },
        verticalAlignment = Alignment.CenterVertically) {
        listOf(Icons.Rounded.WbSunny, Icons.Rounded.DirectionsRun, Icons.Rounded.Bedtime, Icons.Rounded.Favorite).forEachIndexed { i, icon ->
            Box(Modifier.weight(1f), contentAlignment = Alignment.Center) {
                Icon(icon, null, tint = if (i == 0) chosen else themeColor(c.tertiaryText, dark), modifier = Modifier.size(16.dp))
            }
        }
    }
}
