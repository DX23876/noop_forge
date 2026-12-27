package com.noop.ui.forge

import android.content.Context
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.Error
import androidx.compose.material.icons.rounded.IosShare
import androidx.compose.material.icons.rounded.MoreHoriz
import androidx.compose.material.icons.rounded.Tune
import androidx.compose.material.icons.rounded.Warning
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.noop.R
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject

/** One theme in the editor (iOS `ThemeEditorSession`): the file it starts from, the theme it draws, whether it is new. */
internal class ThemeEditorSession(val source: JSONObject, val theme: Theme, val isNew: Boolean)

/** A colour of a theme file as Compose draws it. */
internal fun themeColor(c: ForgeColor, dark: Boolean): Color = Color((if (dark) c.dark else c.light).toInt())

/** A `#RRGGBB(AA)` hex as Compose draws it; [fallback] for an unreadable one. */
internal fun hexColor(hex: String, fallback: Color = Color.Unspecified): Color =
    ThemeFileCodec.argb(hex)?.let { Color(it.toInt()) } ?: fallback

/** The appearance a theme's preview draws in: the one it forces, else the app's. */
internal fun previewIsDark(theme: Theme, appDark: Boolean): Boolean = when (theme.scheme) {
    ThemeScheme.DARK -> true
    ThemeScheme.LIGHT -> false
    ThemeScheme.SYSTEM -> appDark
}

/**
 * Settings › Appearance › Your themes (iOS `SettingsThemeLibrary`): every bundled theme and the wearer's own, each with
 * its preview. A theme is chosen by a tap; any theme can be exported or copied into the editor; own themes are edited,
 * renamed and deleted here, and a theme file picked through the system's file picker is checked and imported. The
 * editor and its font list open in place of the list, so Back and a save come back to it.
 */
@Composable
internal fun ForgeThemeLibraryPage(title: String, onBack: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var editing by remember { mutableStateOf<ThemeEditorSession?>(null) }
    var importCheck by remember { mutableStateOf<ThemeCheck?>(null) }
    var pendingExport by remember { mutableStateOf<String?>(null) }
    var renaming by remember { mutableStateOf<Theme?>(null) }
    var renameText by remember { mutableStateOf("") }
    var deleting by remember { mutableStateOf<Theme?>(null) }
    var problem by remember { mutableStateOf<String?>(null) }
    var reading by remember { mutableStateOf(false) }
    var savedCount by remember { mutableIntStateOf(0) }
    var showsSaved by remember { mutableStateOf(false) }
    // Held above the editor, so closing it returns to the same place in the list.
    val listScroll = rememberScrollState()

    val importer = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        reading = true
        scope.launch {
            val picked = withContext(Dispatchers.IO) { readPicked(context, uri) }
            reading = false
            importCheck = when (picked) {
                is PickedTheme.Text -> UserThemeStore.checkImport(context, picked.text)
                PickedTheme.TooLarge -> ThemeCheck.failed(context.getString(R.string.tl_too_large))
                PickedTheme.Unreadable -> ThemeCheck.failed(context.getString(R.string.tl_not_opened))
            }
        }
    }
    val exporter = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/json")) { uri ->
        val text = pendingExport
        pendingExport = null
        if (uri == null || text == null) return@rememberLauncherForActivityResult
        scope.launch {
            val written = withContext(Dispatchers.IO) {
                runCatching { context.contentResolver.openOutputStream(uri, "wt")?.use { it.write(text.toByteArray()) } != null }
                    .getOrDefault(false)
            }
            if (!written) problem = context.getString(R.string.tl_not_exported)
        }
    }

    LaunchedEffect(savedCount) {
        if (savedCount == 0) return@LaunchedEffect
        showsSaved = true
        delay(1600)
        showsSaved = false
    }

    val session = editing
    if (session != null) {
        ThemeEditorPage(session, onClose = { editing = null }, onSaved = { savedCount++ })
        return
    }

    Box(Modifier.fillMaxSize()) {
        SettingsColumn(listScroll) {
            PageTitle(title, onBack)
            Text(stringResource(R.string.tl_subtitle), style = Forge.type.subhead, color = Forge.colors.textSecondary,
                 modifier = Modifier.padding(horizontal = ForgeMetrics.space4))
            SettingsCard(title = stringResource(R.string.tl_built_in), blurb = null) {
                ThemeCatalog.all.forEachIndexed { i, theme ->
                    if (i > 0) RowDivider()
                    ThemeRow(theme, own = false,
                             onEdit = {}, onDuplicate = { duplicate(context, theme)?.let { editing = it } ?: run { problem = context.getString(R.string.tl_not_copied) } },
                             onRename = {}, onExport = { export(context, theme)?.let { pendingExport = it.second; exporter.launch(it.first) } ?: run { problem = context.getString(R.string.tl_not_exported) } },
                             onDelete = {})
                }
            }
            val own = UserThemeStore.themes
            SettingsCard(title = stringResource(R.string.tl_your_themes),
                         blurb = if (own.isEmpty()) stringResource(R.string.tl_your_themes_note) else null) {
                own.forEachIndexed { i, (theme, text) ->
                    if (i > 0) RowDivider()
                    ThemeRow(theme, own = true,
                             onEdit = {
                                 val source = runCatching { JSONObject(text) }.getOrNull()
                                 if (source != null) editing = ThemeEditorSession(source, theme, isNew = false)
                             },
                             onDuplicate = { duplicate(context, theme)?.let { editing = it } ?: run { problem = context.getString(R.string.tl_not_copied) } },
                             onRename = { renameText = theme.name; renaming = theme },
                             onExport = { export(context, theme)?.let { pendingExport = it.second; exporter.launch(it.first) } ?: run { problem = context.getString(R.string.tl_not_exported) } },
                             onDelete = { deleting = theme })
                }
                if (own.isNotEmpty()) RowDivider()
                TileLinkRow(Icons.Rounded.Download, MenuHue.cyan.color(), stringResource(R.string.tl_import_theme), null, busy = reading) {
                    // JSON files by type, and the types file pickers give a `.json` they do not know; the check reads
                    // the bytes and refuses a file that is not a theme in words.
                    importer.launch(arrayOf("application/json", "text/plain", "application/octet-stream"))
                }
            }
        }
        AnimatedVisibility(showsSaved, enter = fadeIn(), exit = fadeOut(),
                           modifier = Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(bottom = ForgeMetrics.space6)) {
            Row(Modifier.background(Forge.colors.surfaceTop, CircleShape).border(ForgeMetrics.hairline, Forge.colors.divider, CircleShape)
                    .padding(horizontal = ForgeMetrics.space4, vertical = ForgeMetrics.space2)
                    .semantics { liveRegion = LiveRegionMode.Polite },
                horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2), verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Rounded.CheckCircle, null, tint = Forge.colors.charge, modifier = Modifier.size(18.dp))
                Text(stringResource(R.string.tl_saved), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold),
                     color = Forge.colors.text)
            }
        }
    }

    importCheck?.let { check ->
        ThemeIssuesSheet(stringResource(R.string.tl_import_theme), check, stringResource(R.string.forge_tr_import), showsPreview = true,
                         onDismiss = { importCheck = null }) {
            UserThemeStore.store(context, check) ?: run { importCheck = null; null }
        }
    }
    renaming?.let { theme ->
        AlertDialog(
            onDismissRequest = { renaming = null },
            title = { Text(stringResource(R.string.tl_rename_theme)) },
            text = {
                OutlinedTextField(renameText, { renameText = it.take(40) }, singleLine = true,
                                  label = { Text(stringResource(R.string.forge_library_name)) }, colors = forgeFieldColors())
            },
            confirmButton = {
                TextButton(onClick = { problem = UserThemeStore.rename(context, theme.id, renameText); renaming = null }) {
                    Text(stringResource(R.string.tl_save))
                }
            },
            dismissButton = { TextButton(onClick = { renaming = null }) { Text(stringResource(R.string.tl_cancel)) } },
        )
    }
    deleting?.let { theme ->
        AlertDialog(
            onDismissRequest = { deleting = null },
            title = { Text(stringResource(R.string.tl_delete_question)) },
            text = { Text(stringResource(R.string.tl_delete_note)) },
            confirmButton = {
                TextButton(onClick = { UserThemeStore.delete(context, theme.id); deleting = null }) {
                    Text(stringResource(R.string.tl_delete), color = ForgeTokens.Color.systemRed.resolve())
                }
            },
            dismissButton = { TextButton(onClick = { deleting = null }) { Text(stringResource(R.string.tl_cancel)) } },
        )
    }
    problem?.let { text ->
        AlertDialog(
            onDismissRequest = { problem = null },
            title = { Text(stringResource(R.string.tl_problem)) },
            text = { Text(text) },
            confirmButton = { TextButton(onClick = { problem = null }) { Text(stringResource(R.string.forge_library_ok)) } },
        )
    }
}

/** A theme's row: its preview, name and appearance, a check when chosen, and its menu. */
@Composable
private fun ThemeRow(theme: Theme, own: Boolean, onEdit: () -> Unit, onDuplicate: () -> Unit, onRename: () -> Unit,
                     onExport: () -> Unit, onDelete: () -> Unit) {
    val context = LocalContext.current
    val colors = Forge.colors
    val selected = ForgeColorProfile.selectedId == theme.id
    val name = themeDisplayName(theme)
    var menu by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth().heightIn(min = ForgeMetrics.minHitTarget), verticalAlignment = Alignment.CenterVertically) {
        Row(Modifier.weight(1f).clickable(role = Role.Button) { UserThemeStore.select(context, theme.id) }
                .padding(vertical = ForgeMetrics.space2),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            ThemeSwatch(theme)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(name, style = Forge.type.body, color = colors.text)
                Text(stringResource(when (theme.scheme) {
                    ThemeScheme.LIGHT -> R.string.tl_always_light
                    ThemeScheme.DARK -> R.string.tl_always_dark
                    ThemeScheme.SYSTEM -> R.string.tl_follows_phone
                }), style = Forge.type.footnote, color = colors.textSecondary)
            }
            if (selected) Icon(Icons.Rounded.Check, null, tint = colors.accent, modifier = Modifier.size(20.dp))
        }
        Box {
            IconButton(onClick = { menu = true }) {
                Icon(Icons.Rounded.MoreHoriz, stringResource(R.string.tl_more_for, name), tint = colors.textSecondary)
            }
            DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                @Composable
                fun item(label: Int, icon: androidx.compose.ui.graphics.vector.ImageVector, destructive: Boolean = false, action: () -> Unit) {
                    val tint = if (destructive) ForgeTokens.Color.systemRed.resolve() else colors.text
                    DropdownMenuItem(text = { Text(stringResource(label), color = tint) },
                                     leadingIcon = { Icon(icon, null, tint = tint) },
                                     onClick = { menu = false; action() })
                }
                if (own) item(R.string.tl_edit, Icons.Rounded.Tune, action = onEdit)
                item(R.string.tl_duplicate, Icons.Rounded.ContentCopy, action = onDuplicate)
                if (own) item(R.string.tl_rename, Icons.Rounded.Edit, action = onRename)
                item(R.string.tl_export, Icons.Rounded.IosShare, action = onExport)
                if (own) item(R.string.tl_delete, Icons.Rounded.Delete, destructive = true, action = onDelete)
            }
        }
    }
}

/** A theme's name for the wearer: a bundled one translated, an own one as its file writes it (iOS `themeName`). */
@Composable
internal fun themeDisplayName(theme: Theme): String =
    if (ThemeRegistry.isBundled(theme.id)) ForgeColorProfile.resolve(theme.id).settingsLabel() else theme.name

/** A small picture of a theme (iOS `ProfilePreview`): three nested rings in the theme's own colours. */
@Composable
internal fun ThemeSwatch(theme: Theme) {
    ThemeProfileRings(themePreviewColors(theme))
}

/** Three nested rings, 80, 65 and 50 per cent drawn, from the top (iOS `ProfilePreview`). */
@Composable
internal fun ThemeProfileRings(colors: List<Color>, modifier: Modifier = Modifier) {
    Canvas(modifier.size(54.dp)) {
        val stroke = 5.dp.toPx()
        val step = 8.dp.toPx()
        listOf(0.8f, 0.65f, 0.5f).forEachIndexed { i, share ->
            val inset = i * step
            val side = size.width - 2 * inset
            if (side <= 0f || colors.isEmpty()) return@forEachIndexed
            drawArc(colors[i % colors.size], -90f, 360f * share, useCenter = false, topLeft = Offset(inset, inset),
                    size = Size(side, side), style = Stroke(stroke, cap = StrokeCap.Round))
        }
    }
}

/**
 * Three colours for a theme's picker picture, from its own colours in the dark appearance, opaque (iOS
 * `Theme.previewSwatches`): an accent that differs between the appearances as a ramp from its dark to its light tone;
 * one accent for both beside Rest's and Effort's line colours; no accent (the wearer's) as Charge, Effort and Rest.
 */
internal fun themePreviewColors(theme: Theme): List<Color> {
    val c = theme.colors
    fun channel(v: Long, shift: Int): Int = ((v shr shift) and 0xFFL).toInt()
    fun opaque(v: Long): Color = Color(channel(v, 16), channel(v, 8), channel(v, 0))
    val accent = c.accent ?: return listOf(c.charge.dark, c.effort.dark, c.rest.dark).map(::opaque)
    val sameTone = (0..2).all { channel(accent.light, it * 8) == channel(accent.dark, it * 8) }
    if (!sameTone) {
        // iOS `ThemeColorPair.mix`: the light tone laid over the dark at half its own opacity.
        val a = 0.5 * channel(accent.light, 24) / 255.0
        fun mixed(shift: Int): Int =
            Math.round(channel(accent.dark, shift) * (1 - a) + channel(accent.light, shift) * a).toInt().coerceIn(0, 255)
        return listOf(opaque(accent.dark), Color(mixed(16), mixed(8), mixed(0)), opaque(accent.light))
    }
    val p = theme.palette
    return listOf(accent.dark, (p?.restLine ?: c.rest).dark, (p?.effortLine ?: c.effort).dark).map(::opaque)
}

/**
 * The colour profile tiles (iOS `ColorProfileTiles`): every bundled theme, then the wearer's own in the order the theme
 * page lists them, each named and pictured from its own data, three to a row. Only a theme that exists can be chosen;
 * a stored id whose theme is gone shows the fallback as chosen. The chosen tile is outlined in the chosen theme's
 * accent (the wearer's own for a theme without one).
 */
@Composable
internal fun ColorProfileTiles(onSelect: (Theme) -> Unit) {
    val colors = Forge.colors
    val themes = ThemeCatalog.all + UserThemeStore.themes.map { it.first }.filter { ThemeRegistry.byId(it.id) != null }
    val chosen = ForgeColorProfile.current.raw
    val chosenAccent = ForgeColorProfile.resolve(chosen).theme.colors.accent
    val tint = themeColor(chosenAccent ?: ForgeAccent.pair(), colors.dark)
    Column(Modifier.fillMaxWidth().padding(vertical = ForgeMetrics.space1),
           verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        Text(stringResource(R.string.forge_ap_color_profile), style = Forge.type.body, color = colors.text)
        PictureTiles(themes, selected = { it.id == chosen }, tint = tint, label = { themeDisplayName(it) }, onSelect = onSelect) { theme ->
            ThemeProfileRings(themePreviewColors(ThemeRegistry.byId(theme.id) ?: theme))
        }
    }
}

/** A choice of [options] as named pictures, [perRow] to a row; the chosen one is outlined and washed in [tint]. */
@Composable
internal fun <T> PictureTiles(options: List<T>, selected: (T) -> Boolean, tint: Color, label: @Composable (T) -> String,
                              onSelect: (T) -> Unit, perRow: Int = 3, picture: @Composable (T) -> Unit) {
    val colors = Forge.colors
    val shape = RoundedCornerShape(ForgeMetrics.space4)
    Column(Modifier.fillMaxWidth().selectableGroup(), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        options.chunked(perRow).forEach { row ->
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                row.forEach { option ->
                    val chosen = selected(option)
                    Column(
                        Modifier.weight(1f).clip(shape)
                            .background(if (chosen) tint.copy(alpha = 0.18f) else colors.inset)
                            .then(if (chosen) Modifier.border(1.5.dp, tint, shape) else Modifier)
                            .selectable(chosen, role = Role.RadioButton, onClick = { if (!chosen) onSelect(option) })
                            .padding(ForgeMetrics.space2),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2),
                    ) {
                        // The name says it; a sample figure in the picture is not read out.
                        Box(Modifier.fillMaxWidth().height(68.dp).clearAndSetSemantics {}, contentAlignment = Alignment.Center) {
                            picture(option)
                        }
                        // A long name shrinks a little before it is cut, as iOS's `minimumScaleFactor`.
                        ShrinkText(label(option), Forge.type.subhead.copy(fontWeight = if (chosen) FontWeight.SemiBold else FontWeight.Normal),
                                   if (chosen) colors.text else colors.textSecondary, minScale = 0.65f)
                    }
                }
                repeat(perRow - row.size) { Spacer(Modifier.weight(1f)) }
            }
        }
    }
}

/** A copy of [theme] for the editor, or null when the copy does not decode. */
private fun duplicate(context: Context, theme: Theme): ThemeEditorSession? {
    val obj = UserThemeStore.duplicate(context, theme)
    val copy = ThemeFileCodec.decode(obj) ?: return null
    return ThemeEditorSession(obj, copy, isNew = true)
}

/** The file name and text a theme is exported as; null when it does not pass the check. */
private fun export(context: Context, theme: Theme): Pair<String, String>? {
    val text = UserThemeStore.exportText(theme) ?: return null
    val name = if (ThemeRegistry.isBundled(theme.id)) {
        ForgeColorProfile.resolve(theme.id).settingsLabelRes?.let(context::getString) ?: theme.name
    } else theme.name
    return UserThemeStore.exportFileName(context, name) to text
}

private sealed interface PickedTheme {
    data class Text(val text: String) : PickedTheme
    object TooLarge : PickedTheme
    object Unreadable : PickedTheme
}

/** The text of a picked file, read off the main thread: at most one byte more than a theme may have. */
private fun readPicked(context: Context, uri: Uri): PickedTheme = runCatching {
    val input = context.contentResolver.openInputStream(uri) ?: return PickedTheme.Unreadable
    input.use { src ->
        val limit = UserThemeStore.MAX_BYTES + 1
        val buffer = java.io.ByteArrayOutputStream()
        val chunk = ByteArray(16 * 1024)
        while (buffer.size() < limit) {
            val n = src.read(chunk, 0, minOf(chunk.size, limit - buffer.size()))
            if (n < 0) break
            buffer.write(chunk, 0, n)
        }
        if (buffer.size() > UserThemeStore.MAX_BYTES) PickedTheme.TooLarge else PickedTheme.Text(buffer.toString(Charsets.UTF_8.name()))
    }
}.getOrDefault(PickedTheme.Unreadable)

/**
 * What the theme check found, in plain words (iOS `ThemeIssuesSheet`): errors stop the step, warnings are listed and
 * the wearer decides. An import also shows the theme's name and preview before it is added. [onConfirm] stores the
 * theme and answers null when it worked, else what went wrong, shown here.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun ThemeIssuesSheet(title: String, check: ThemeCheck, confirm: String, showsPreview: Boolean = false,
                              onDismiss: () -> Unit, onConfirm: () -> String?) {
    val colors = Forge.colors
    var failure by remember { mutableStateOf<String?>(null) }
    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
                     containerColor = colors.canvas) {
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = ForgeMetrics.gutterDetail)
                   .padding(bottom = ForgeMetrics.space6),
               verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                TextButton(onClick = onDismiss) {
                    Text(stringResource(if (check.canStore) R.string.tl_cancel else R.string.tl_close), color = colors.accent)
                }
                Spacer(Modifier.weight(1f))
                if (check.canStore) {
                    TextButton(onClick = { failure = onConfirm() }) {
                        Text(confirm, color = colors.accent, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold))
                    }
                }
            }
            Text(title, style = Forge.type.title1, color = colors.text)
            val theme = check.theme
            if (showsPreview && theme != null) {
                SheetGroup(null) {
                    SettingRow(stringResource(R.string.forge_library_name)) { Text(themeDisplayName(theme), style = Forge.type.body, color = colors.textSecondary) }
                    Box(Modifier.fillMaxWidth().padding(vertical = ForgeMetrics.space2), contentAlignment = Alignment.Center) {
                        ThemeDraftPreview(theme, previewIsDark(theme, colors.dark))
                    }
                }
            }
            failure?.let { SheetGroup(null) { IssueLine(it, error = true) } }
            if (check.errors.isNotEmpty()) {
                SheetGroup(stringResource(R.string.tl_cannot_use)) { check.errors.forEach { IssueLine(it, error = true) } }
            }
            if (check.warnings.isNotEmpty()) {
                SheetGroup(stringResource(R.string.tl_worth_a_look)) { check.warnings.forEach { IssueLine(it, error = false) } }
            }
            if (check.errors.isEmpty() && check.warnings.isEmpty()) {
                SheetGroup(null) { Text(stringResource(R.string.tl_all_fine), style = Forge.type.body, color = colors.text) }
            }
        }
    }
}

@Composable
private fun SheetGroup(title: String?, content: @Composable ColumnScope.() -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        if (title != null) {
            Text(title, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.textSecondary,
                 modifier = Modifier.padding(horizontal = ForgeMetrics.space4))
        }
        SettingsGroupSurface { Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2), content = content) }
    }
}

@Composable
private fun IssueLine(text: String, error: Boolean) {
    Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2), verticalAlignment = Alignment.Top) {
        Icon(if (error) Icons.Rounded.Error else Icons.Rounded.Warning, null,
             tint = if (error) ForgeTokens.Color.systemRed.resolve() else ForgeTokens.StrandPalette.statusWarningForeground.resolve(),
             modifier = Modifier.size(18.dp).padding(top = 1.dp))
        Text(text, style = Forge.type.body, color = Forge.colors.text, modifier = Modifier.weight(1f))
    }
}
