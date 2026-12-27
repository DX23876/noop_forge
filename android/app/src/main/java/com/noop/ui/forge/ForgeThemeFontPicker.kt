package com.noop.ui.forge

import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.Clear
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.Language
import androidx.compose.material.icons.rounded.Numbers
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.Warning
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.StudioText
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** The name a family is shown by, in the list and in the editor: the system faces in words, any other as it is called. */
@Composable
internal fun themeFontDisplayName(family: String): String = when (family) {
    ThemeCatalog.FAMILY_SYSTEM -> stringResource(R.string.fsw4_system)
    ThemeCatalog.FAMILY_SYSTEM_ROUNDED -> stringResource(R.string.tl_system_rounded)
    ThemeCatalog.FAMILY_SYSTEM_SERIF -> stringResource(R.string.tl_system_serif)
    else -> family
}

/** One font in the picker (iOS `ThemeFontEntry`). */
private class FontEntry(val family: String, val title: String, val missesLanguage: Boolean, val tabularFigures: Boolean)

/** The face a row's sample draws in: the system stand-ins, else the bundled or imported family. */
private fun sampleFamily(family: String): FontFamily? = when (family) {
    ThemeCatalog.FAMILY_SYSTEM -> forgeType.body.fontFamily
    ThemeCatalog.FAMILY_SYSTEM_ROUNDED -> roundedFamily
    ThemeCatalog.FAMILY_SYSTEM_SERIF -> FontFamily.Serif
    else -> ThemeFontFiles.family(family)
}

/**
 * The font list of the theme editor (iOS `ThemeFontPicker`): the three system faces, every bundled family and the
 * wearer's imported ones, each row drawn in its own face with a sample in the app language. Rows mark a font that
 * lacks letters the app language needs and one with digits of equal width. Imports go through a licence notice and a
 * review of what the core read in the file; an imported family is removed with its row's bin. A removed family that is
 * chosen gives way to the system face, here and through [onRemoveFamily] wherever else the editor names it.
 */
@Composable
internal fun ThemeFontPickerPage(title: String, selection: String, onSelect: (String) -> Unit,
                                 onRemoveFamily: (String) -> Unit, onBack: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val focus = LocalFocusManager.current
    val uri = LocalUriHandler.current
    val colors = Forge.colors
    var query by remember { mutableStateOf("") }
    var imported by remember { mutableStateOf(UserFontStore.familyNames) }
    var showsLicence by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var pending by remember { mutableStateOf<PendingUserFont?>(null) }
    var errorMessage by remember { mutableStateOf<String?>(null) }
    val language = appFontLanguage()
    val languageName = java.util.Locale.forLanguageTag(language).getDisplayLanguage(java.util.Locale.getDefault()).ifEmpty { language }
    val required = ThemeFontScripts.required(language)

    BackHandler { focus.clearFocus(); onBack() }

    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { picked ->
        if (picked == null) return@rememberLauncherForActivityResult
        busy = true
        scope.launch {
            val outcome = withContext(Dispatchers.IO) {
                runCatching { UserFontStore.prepare(context, picked) }
            }
            busy = false
            outcome.onSuccess { pending = it }.onFailure { e ->
                errorMessage = (e as? UserFontImportError ?: UserFontImportError.NotSaved).message(context)
            }
        }
    }

    fun finish(font: PendingUserFont, keep: Boolean) {
        pending = null
        if (!keep) { UserFontStore.discard(font); return }
        busy = true
        scope.launch {
            val outcome = withContext(Dispatchers.IO) { runCatching { UserFontStore.keep(font) } }
            busy = false
            outcome.onSuccess { kept ->
                imported = UserFontStore.familyNames
                onSelect(kept.family)
            }.onFailure { e -> errorMessage = (e as? UserFontImportError ?: UserFontImportError.NotSaved).message(context) }
        }
    }

    val system = listOf(ThemeCatalog.FAMILY_SYSTEM, ThemeCatalog.FAMILY_SYSTEM_ROUNDED, ThemeCatalog.FAMILY_SYSTEM_SERIF)
        .map { FontEntry(it, themeFontDisplayName(it), missesLanguage = false, tabularFigures = true) }
    val bundled = ThemeFontCatalog.families.map { f ->
        FontEntry(f.family, f.family, missesLanguage = !f.scripts.toSet().containsAll(required), tabularFigures = f.tabularFigures)
    }
    val own = imported.map { family ->
        val files = UserFontStore.fonts(family)
        FontEntry(family, family, missesLanguage = !files.flatMap { it.scripts }.toSet().containsAll(required),
                  tabularFigures = files.any { it.tabularFigures })
    }
    fun filtered(list: List<FontEntry>): List<FontEntry> {
        val q = query.trim()
        return if (q.isEmpty()) list else list.filter { it.title.contains(q, ignoreCase = true) || it.family.contains(q, ignoreCase = true) }
    }

    @Composable
    fun row(entry: FontEntry, removable: Boolean) {
        val chosen = UserFontStore.familyKey(entry.family) == UserFontStore.familyKey(selection)
        Row(Modifier.fillMaxWidth().heightIn(min = ForgeMetrics.minHitTarget)
                .semantics { selected = chosen }
                .clickable(role = Role.Button) { focus.clearFocus(); onSelect(entry.family) }
                .padding(vertical = ForgeMetrics.space2),
            verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(entry.title, style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = colors.textSecondary)
                Text(stringResource(R.string.tl_sample), style = Forge.type.title2.copy(fontFamily = sampleFamily(entry.family),
                                                                                         fontWeight = FontWeight.Normal),
                     color = colors.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
                if (entry.missesLanguage || entry.tabularFigures) {
                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        if (entry.missesLanguage) Marker(Icons.Rounded.Warning, stringResource(R.string.tl_missing_letters, languageName))
                        if (entry.tabularFigures) Icon(Icons.Rounded.Numbers, stringResource(R.string.tl_equal_digits), tint = colors.textSecondary,
                                                          modifier = Modifier.size(14.dp))
                    }
                }
            }
            if (chosen) Icon(Icons.Rounded.Check, null, tint = colors.accent, modifier = Modifier.size(20.dp))
            if (removable) {
                IconButton(onClick = {
                    UserFontStore.delete(entry.family)
                    if (chosen) onSelect(ThemeCatalog.FAMILY_SYSTEM)
                    onRemoveFamily(entry.family)
                    imported = UserFontStore.familyNames
                }) { Icon(Icons.Rounded.Delete, stringResource(R.string.tl_remove_font), tint = colors.textSecondary) }
            }
        }
    }

    @Composable
    fun section(heading: String, entries: List<FontEntry>, removable: Boolean = false, explainsMark: Boolean = false) {
        if (entries.isEmpty()) return
        SettingsCard(title = heading, blurb = null) {
            entries.forEachIndexed { i, e -> if (i > 0) RowDivider(); row(e, removable) }
            // Said once under the first list; the rows then only carry the mark.
            if (explainsMark) Marker(Icons.Rounded.Numbers, StudioText.t("Digits of equal width, so figures stand still while they change"))
        }
    }

    SettingsColumn(rememberScrollState()) {
        PageTitle(title, { focus.clearFocus(); onBack() })
        OutlinedTextField(query, { query = it }, singleLine = true, modifier = Modifier.fillMaxWidth(),
                          placeholder = { Text(stringResource(R.string.tl_search_fonts)) },
                          leadingIcon = { Icon(Icons.Rounded.Search, null) },
                          trailingIcon = if (query.isEmpty()) null else {
                              { IconButton(onClick = { query = "" }) { Icon(Icons.Rounded.Clear, stringResource(R.string.tl_clear)) } }
                          },
                          colors = forgeFieldColors(container = colors.surface))
        section(stringResource(R.string.tl_system_fonts), filtered(system), explainsMark = true)
        section(stringResource(R.string.tl_your_fonts), filtered(own), removable = true)
        section(stringResource(R.string.tl_included_fonts), filtered(bundled))
        SettingsCard(title = stringResource(R.string.tl_more_fonts), blurb = stringResource(R.string.tl_more_fonts_note)) {
            TileLinkRow(Icons.Rounded.Download, MenuHue.cyan.color(), stringResource(R.string.tl_import_font), null, busy = busy) {
                focus.clearFocus()
                showsLicence = true
            }
            RowDivider()
            // Brand names, written as they are in every language.
            TileLinkRow(Icons.Rounded.Language, MenuHue.blue.color(), GOOGLE_FONTS, null, external = true) { uri.openUri(GOOGLE_FONTS_URL) }
            RowDivider()
            TileLinkRow(Icons.Rounded.Language, MenuHue.blue.color(), FONTSHARE, null, external = true) { uri.openUri(FONTSHARE_URL) }
        }
    }

    if (showsLicence) {
        AlertDialog(
            onDismissRequest = { showsLicence = false },
            title = { Text(stringResource(R.string.tl_licence_title)) },
            text = { Text(stringResource(R.string.tl_licence_note)) },
            confirmButton = {
                TextButton(onClick = {
                    showsLicence = false
                    picker.launch(arrayOf("font/ttf", "font/otf", "font/sfnt", "application/x-font-ttf", "application/x-font-otf",
                                          "application/vnd.ms-opentype", "application/font-sfnt", "application/octet-stream"))
                }) { Text(stringResource(R.string.tl_choose_file)) }
            },
            dismissButton = { TextButton(onClick = { showsLicence = false }) { Text(stringResource(R.string.tl_cancel)) } },
        )
    }
    pending?.let { font -> FontImportReview(font, language, languageName) { keep -> finish(font, keep) } }
    errorMessage?.let { text ->
        AlertDialog(
            onDismissRequest = { errorMessage = null },
            title = { Text(stringResource(R.string.tl_font_not_imported)) },
            text = { Text(text) },
            confirmButton = { TextButton(onClick = { errorMessage = null }) { Text(stringResource(R.string.forge_library_ok)) } },
        )
    }
}

private const val GOOGLE_FONTS = "Google Fonts"
private const val GOOGLE_FONTS_URL = "https://fonts.google.com"
private const val FONTSHARE = "Fontshare"
private const val FONTSHARE_URL = "https://www.fontshare.com"

@Composable
private fun Marker(icon: androidx.compose.ui.graphics.vector.ImageVector, text: String) {
    Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
        Icon(icon, null, tint = Forge.colors.textSecondary, modifier = Modifier.size(14.dp))
        Text(text, style = Forge.type.caption, color = Forge.colors.textSecondary)
    }
}

/**
 * What an imported file holds before it is kept (iOS `ThemeFontImportReview`): its name, style, weights, whether it is
 * variable, its digits and the letters the app language needs that it lacks. Only its buttons close it.
 */
@Composable
private fun FontImportReview(font: PendingUserFont, language: String, languageName: String, done: (Boolean) -> Unit) {
    val colors = Forge.colors
    AlertDialog(
        onDismissRequest = {},
        title = { Text(stringResource(R.string.tl_import_font_question)) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                SettingRow(stringResource(R.string.forge_library_name)) { Text(font.family, style = Forge.type.body, color = colors.textSecondary) }
                font.styleName?.let { SettingRow(stringResource(R.string.fsw4_style)) { Text(it, style = Forge.type.body, color = colors.textSecondary) } }
                SettingRow(stringResource(R.string.tl_font_weight)) {
                    Text(if (font.weightMin == font.weightMax) font.weightMin.toString()
                         else stringResource(R.string.tl_weight_range, font.weightMin, font.weightMax),
                         style = Forge.type.body, color = colors.textSecondary)
                }
                if (font.variable) Text(stringResource(R.string.tl_variable_font), style = Forge.type.body, color = colors.text)
                if (font.equalDigits) Text(stringResource(R.string.tl_equal_digits), style = Forge.type.body, color = colors.text)
                val missing = font.missingCharacters(language)
                if (missing.isEmpty()) {
                    Marker(Icons.Rounded.CheckCircle, stringResource(R.string.tl_every_letter, languageName))
                } else {
                    Marker(Icons.Rounded.Warning, stringResource(R.string.tl_missing_letters, languageName))
                    missing.forEach { Text(it, style = Forge.type.caption, color = colors.textSecondary) }
                    Text(stringResource(R.string.tl_letters_fallback), style = Forge.type.caption, color = colors.textSecondary)
                }
                Text(stringResource(R.string.tl_font_licence_own), style = Forge.type.caption, color = colors.textSecondary)
            }
        },
        confirmButton = { TextButton(onClick = { done(true) }) { Text(stringResource(R.string.tl_keep_font)) } },
        dismissButton = { TextButton(onClick = { done(false) }) { Text(stringResource(R.string.tl_cancel)) } },
    )
}
