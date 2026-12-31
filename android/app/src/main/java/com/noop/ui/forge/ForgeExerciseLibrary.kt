package com.noop.ui.forge


import com.noop.ui.Palette
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.material.icons.rounded.AccessibilityNew
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.AddCircle
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.FilterAlt
import androidx.compose.material.icons.rounded.FilterList
import com.noop.ui.Dumbbell
import androidx.compose.material.icons.rounded.MoreHoriz
import androidx.compose.material.icons.rounded.Route
import androidx.compose.material.icons.rounded.SportsGymnastics
import androidx.compose.material.icons.rounded._3dRotation
import androidx.compose.material.icons.rounded.Timer
import androidx.compose.material.icons.rounded.UnfoldMore
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.Star
import androidx.compose.material.icons.rounded.StarBorder
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import com.noop.R
import com.noop.core.ChartFigure
import com.noop.core.CoreCharts
import com.noop.core.CoreRead
import com.noop.core.CoreTraining
import com.noop.core.CoreTrainingLibrary
import com.noop.core.StudioText
import com.noop.ui.NoopPrefs
import com.noop.ui.UnitFormatter
import com.noop.ui.legibleOnWash
import com.noop.ui.legibleText
import com.noop.ui.solidButtonColors
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.ByteArrayOutputStream

/** Written the same in every language. */
private const val FIGURE_CHIP = "3D"

private const val AVAILABLE_EQUIPMENT = "training.availableEquipment"

private const val FAVORITES = "training.favoriteExerciseIds"

/** One offline library for browsing and the workout/routine pickers. Rows are virtualized, not capped. */
@Composable
fun ForgeExerciseLibrary(onClose: () -> Unit, multiple: Boolean = false,
                         onPicked: ((List<String>) -> Unit)? = null, onAdded: (() -> Unit)? = null) {
    val context = LocalContext.current
    val prefs = remember(context) { NoopPrefs.of(context) }
    val scope = rememberCoroutineScope()
    var catalog by remember { mutableStateOf<CoreTrainingLibrary.Catalog?>(null) }
    var loaded by remember { mutableStateOf(false) }
    var revision by remember { mutableIntStateOf(0) }
    var query by rememberSaveable { mutableStateOf("") }
    var region by rememberSaveable { mutableStateOf<String?>(null) }
    var muscle by rememberSaveable { mutableStateOf<String?>(null) }
    var equipment by rememberSaveable { mutableStateOf<String?>(null) }
    var mode by rememberSaveable { mutableStateOf<String?>(null) }
    var favoritesOnly by rememberSaveable { mutableStateOf(false) }
    var figuresOnly by rememberSaveable { mutableStateOf(false) }
    var favoritesPayload by remember { mutableStateOf(prefs.getString(FAVORITES, "").orEmpty()) }
    val favorites = remember(favoritesPayload) { favoritesPayload.lineSequence().filter { it.isNotBlank() }.toSet() }
    var selected by rememberSaveable { mutableStateOf<String?>(null) }
    var creating by rememberSaveable { mutableStateOf(false) }
    var mediaSettings by rememberSaveable { mutableStateOf(false) }
    var providerPage by rememberSaveable { mutableStateOf(false) }
    var filtersOpen by rememberSaveable { mutableStateOf(false) }
    var equipmentDialog by rememberSaveable { mutableStateOf(false) }
    var availablePayload by remember { mutableStateOf(prefs.getString(AVAILABLE_EQUIPMENT, "").orEmpty()) }
    val available = remember(availablePayload) { availablePayload.lineSequence().filter { it.isNotBlank() }.toSet() }
    var musclePicker by rememberSaveable { mutableStateOf(false) }
    var picked by rememberSaveable { mutableStateOf(arrayListOf<String>()) }
    var importing by remember { mutableStateOf(false) }
    var importResult by remember { mutableStateOf<Int?>(null) }
    var importFailed by remember { mutableStateOf(false) }
    LaunchedEffect(revision, availablePayload) {
        loaded = false
        catalog = withContext(Dispatchers.IO) { CoreRead.open(context); CoreTrainingLibrary.catalog(com.noop.core.CoreTraining.effectiveEquipment(context, availablePayload).toList()) }
        loaded = true
    }
    // The exercises with a recorded session, read after the catalog so the list shows at once.
    var done by remember { mutableStateOf<List<CoreTrainingLibrary.Done>>(emptyList()) }
    LaunchedEffect(revision) {
        done = withContext(Dispatchers.IO) {
            CoreRead.open(context); CoreTrainingLibrary.doneBefore(dismissedTrainingWorkouts(context))
        }
    }
    fun toggleFavorite(id: String) {
        val values = favorites.toMutableSet()
        if (!values.add(id)) values.remove(id)
        favoritesPayload = values.sorted().joinToString("\n")
        prefs.edit().putString(FAVORITES, favoritesPayload).apply()
    }
    fun choose(id: String) {
        if (multiple) picked = ArrayList(picked.toMutableList().also { if (!it.remove(id)) it.add(id) })
        else onPicked?.invoke(listOf(id))
    }
    // "Add" has added it, as on the iPhone: going back takes the picked exercises along instead of dropping them.
    fun leave() {
        if (multiple && picked.isNotEmpty()) onPicked?.invoke(picked.toList()) else onClose()
    }
    val importer = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) scope.launch {
            importing = true
            val count = withContext(Dispatchers.IO) {
                runCatching {
                    val json = context.contentResolver.openInputStream(uri)!!.use { input ->
                        val output = ByteArrayOutputStream()
                        val buffer = ByteArray(8 * 1024)
                        while (true) {
                            val size = input.read(buffer)
                            if (size < 0) break
                            check(output.size() + size <= 25 * 1024 * 1024)
                            output.write(buffer, 0, size)
                        }
                        output.toString(Charsets.UTF_8.name())
                    }
                    CoreTrainingLibrary.importCatalog(json)
                }.getOrNull()
            }
            importing = false
            if (count == null) importFailed = true else { importResult = count; if (count > 0) revision++ }
        }
    }
    BackHandler { when { creating -> creating = false; selected != null -> selected = null; musclePicker -> musclePicker = false; else -> leave() } }
    if (providerPage) { ForgeExerciseProviderPage(onClose = { providerPage = false }, onImported = { providerPage = false; revision++ }); return }
    if (mediaSettings) { ForgeExerciseMediaSettings { mediaSettings = false; revision++ }; return }
    if (creating) {
        catalog?.let { choices -> CustomExercisePage(choices, onClose = { creating = false }) { id ->
            creating = false; selected = id; revision++
        } }
        return
    }
    selected?.let { id ->
        LibraryExercisePage(id, id in favorites, { toggleFavorite(id) }, { selected = null },
            if (onPicked != null) ({ choose(id); if (multiple) selected = null }) else null, onAdded)
        return
    }
    if (musclePicker) catalog?.let { cat ->
        ForgeExerciseMusclePicker(cat, onClose = { musclePicker = false }, onOpen = { selected = it },
            onPick = if (onPicked != null) ({ id: String -> choose(id) }) else null, picked = picked.toSet(),
            favorites = favorites, onFavorite = ::toggleFavorite)
        return
    }
    if (importResult != null || importFailed) AlertDialog(onDismissRequest = { importResult = null; importFailed = false },
        title = { Text(stringResource(R.string.forge_library_title)) },
        text = { Text(if (importFailed) stringResource(R.string.forge_library_import_failed)
            else if (importResult == CoreTrainingLibrary.OFFLINE_NOT_ALLOWED) com.noop.core.StudioText.t("This catalog does not allow local storage.")
            else stringResource(R.string.forge_library_imported_count, importResult ?: 0)) },
        confirmButton = { TextButton(onClick = { importResult = null; importFailed = false }) { Text(stringResource(R.string.forge_library_ok)) } })
    val c = catalog
    if (equipmentDialog && c != null) AvailableEquipmentDialog(c.equipment, available,
        onDismiss = { equipmentDialog = false }) { values ->
        availablePayload = values.sorted().joinToString("\n")
        prefs.edit().putString(AVAILABLE_EQUIPMENT, availablePayload).apply()
        if (values.isEmpty() && equipment == "available") equipment = null
        equipmentDialog = false
    }
    val muscleLabels = c?.muscles.orEmpty().associateWith { muscleName(it) }
    val equipmentLabels = c?.equipment.orEmpty().associateWith { equipmentName(it) }
    // The core's search beside the plain one: "RDL", words in any order, a letter off. Kept while the next answer comes.
    var found by remember { mutableStateOf<List<String>>(emptyList()) }
    LaunchedEffect(query, c, done) {
        found = if (query.isBlank() || c == null) emptyList()
                else core(context) { com.noop.core.CoreStrengthRound.search(query.trim(), done.map { it.id }) }.orEmpty()
    }
    val shown = remember(c, query, region, muscle, equipment, mode, favoritesOnly, figuresOnly, favorites, muscleLabels, equipmentLabels, found) {
        ExerciseLibraryFilters(query, region, muscle, equipment, mode, favoritesOnly)
            .apply(c?.exercises.orEmpty().filter { !figuresOnly || Exercise3DCatalog.animation(context, it) != null }, favorites, muscleLabels, equipmentLabels, c?.availableExerciseIds.orEmpty().toSet(), found)
    }
    val filtersActive = region != null || muscle != null || mode != null || equipment != null || favoritesOnly || figuresOnly
    val favoriteRows = remember(c, favorites) { c?.exercises.orEmpty().filter { it.id in favorites }.sortedBy { it.title.lowercase() } }
    val showFavorites = !favoritesOnly && favoriteRows.isNotEmpty() && query.isBlank() && !filtersActive
    val doneRows = remember(c, done) {
        val byId = c?.exercises.orEmpty().associateBy { it.id }
        done.mapNotNull { d -> byId[d.id]?.let { it to d } }.sortedBy { it.first.title.lowercase() }
    }
    val showDone = !favoritesOnly && doneRows.isNotEmpty() && query.isBlank() && !filtersActive
    val units = strengthUnits()
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
    LazyColumn(Modifier.fillMaxHeight().widthIn(max = ForgeMetrics.maxContentWidth).fillMaxWidth()
            .statusBarsPadding().navigationBarsPadding().imePadding(), contentPadding = PaddingValues(ForgeMetrics.screenPadding)) {
        section {
            // The title with the filter and "More" menus where iOS has them, in the navigation bar.
            PageTitle(stringResource(R.string.forge_library_title), ::leave) {
                if (multiple && picked.isNotEmpty()) {
                    TextButton(onClick = { onPicked?.invoke(picked.toList()) }) {
                        Text(stringResource(R.string.forge_training_selected, picked.size), color = Forge.colors.trainingAccent)
                    }
                }
                IconButton(onClick = { filtersOpen = true }, enabled = c != null) {
                    Icon(if (filtersActive) Icons.Rounded.FilterAlt else Icons.Rounded.FilterList,
                         stringResource(R.string.forge_library_filter), tint = Forge.colors.trainingAccent)
                }
                Box {
                    var more by remember { mutableStateOf(false) }
                    IconButton(onClick = { more = true }) {
                        Icon(Icons.Rounded.MoreHoriz, stringResource(R.string.forge_library_more), tint = Forge.colors.trainingAccent)
                    }
                    DropdownMenu(more, { more = false }) {
                        if (onPicked == null) {
                            DropdownMenuItem({ Text(stringResource(R.string.forge_library_new)) }, { more = false; creating = true })
                            DropdownMenuItem({ Text(stringResource(R.string.forge_provider_title)) }, { more = false; providerPage = true })
                            DropdownMenuItem({ Text(stringResource(R.string.forge_library_import)) }, enabled = !importing,
                                onClick = { more = false; importer.launch(arrayOf("application/json", "text/plain")) })
                        }
                        DropdownMenuItem({ Text(stringResource(R.string.forge_media_title)) }, { more = false; mediaSettings = true })
                    }
                }
            }
        }
        section {
            OutlinedTextField(query, { query = it }, singleLine = true, modifier = Modifier.fillMaxWidth(),
                placeholder = { Text(stringResource(R.string.forge_library_search)) },
                leadingIcon = { Icon(Icons.Rounded.Search, contentDescription = null) }, colors = forgeFieldColors(Forge.colors.surface),
                shape = RoundedCornerShape(ForgeMetrics.groupedRadius))
        }
        if (!loaded && c == null) section { ForgePageLoading(cards = 3) }
        else if (!loaded || importing) section { LinearProgressIndicator(Modifier.fillMaxWidth()) }
        if (loaded && c == null) section { ForgeCard(Modifier.fillMaxWidth()) {
            ReportNote(stringResource(R.string.forge_library_unavailable))
            TextButton(onClick = { revision++ }) { Text(stringResource(R.string.forge_report_retry)) }
        } }
        if (c != null) {
            // One row (iOS `filterChips`): the equipment as a menu, then the favourites and the parts of the body.
            section {
                LazyRow(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2), verticalAlignment = Alignment.CenterVertically) {
                    item { EquipmentMenu(equipment, c.equipment, available.isNotEmpty(), equipmentLabels) { equipment = it } }
                    if (Exercise3DCatalog.isPartial(context)) item {
                        LibraryChip(figuresOnly, { figuresOnly = !figuresOnly }, FIGURE_CHIP, Icons.Rounded._3dRotation)
                    }
                    if (favorites.isNotEmpty()) item {
                        LibraryChip(favoritesOnly, { favoritesOnly = !favoritesOnly }, stringResource(R.string.forge_library_favorites), Icons.Rounded.Star)
                    }
                    items(c.regions) { id -> LibraryChip(region == id, { region = if (region == id) null else id }, regionName(id)) }
                }
            }
            if (!Exercise3DCatalog.coversCatalog(context)) section { ExerciseMediaCard { mediaSettings = true } }
            section {
                GroupedRow(Icons.Rounded.AccessibilityNew, stringResource(R.string.forge_library_find_muscle)) { musclePicker = true }
            }
            if (showFavorites) {
                section { LibrarySectionTitle(stringResource(R.string.forge_library_favorites)) }
                itemsIndexed(favoriteRows, key = { _, row -> "fav-" + row.id }) { index, row ->
                    LibraryRow(row, libraryMetadata(row, muscleLabels, equipmentLabels), true, index, favoriteRows.size,
                        onOpen = { selected = row.id }, onPick = if (onPicked != null) ({ choose(row.id) }) else null,
                        picked = row.id in picked, onFavorite = { toggleFavorite(row.id) })
                }
            }
            // What this wearer has done before, with their own record instead of the catalogue's description.
            if (showDone) {
                section { LibrarySectionTitle(com.noop.core.StudioText.t("Done before")) }
                itemsIndexed(doneRows, key = { _, pair -> "done-" + pair.first.id }) { index, (row, record) ->
                    LibraryRow(row, record.heaviestKg?.let { UnitFormatter.massFromKilograms(it, units) }
                                   ?: com.noop.core.StudioText.t("%lld sessions", record.sessions),
                        row.id in favorites, index, doneRows.size,
                        onOpen = { selected = row.id }, onPick = if (onPicked != null) ({ choose(row.id) }) else null,
                        picked = row.id in picked, onFavorite = { toggleFavorite(row.id) })
                }
            }
            section { LibrarySectionTitle(stringResource(R.string.forge_library_all_exercises), stringResource(R.string.forge_library_count, shown.size)) }
            // Nothing found is where an own exercise is offered (iOS), not a row above every list.
            if (shown.isEmpty()) section {
                Column(Modifier.fillMaxWidth().padding(vertical = 24.dp), horizontalAlignment = Alignment.CenterHorizontally,
                       verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Icon(Icons.Rounded.Search, contentDescription = null, tint = Forge.colors.textTertiary, modifier = Modifier.size(24.dp))
                    Text(stringResource(R.string.forge_library_no_match), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold),
                         color = Forge.colors.text)
                    Text(stringResource(R.string.forge_library_try_another), style = Forge.type.caption, color = Forge.colors.textSecondary,
                         textAlign = androidx.compose.ui.text.style.TextAlign.Center)
                    if (onPicked == null) TextButton(onClick = { creating = true }) {
                        Text(stringResource(R.string.forge_library_create_own), color = Forge.colors.trainingAccent)
                    }
                }
            }
            itemsIndexed(shown, key = { _, row -> row.id }) { index, row ->
                LibraryRow(row, libraryMetadata(row, muscleLabels, equipmentLabels), row.id in favorites, index, shown.size,
                    onOpen = { selected = row.id }, onPick = if (onPicked != null) ({ choose(row.id) }) else null,
                    picked = row.id in picked, onFavorite = { toggleFavorite(row.id) })
            }
        }
        section { Spacer(Modifier.height(ForgeMetrics.tabBarClearance)) }
    }
    }
    if (filtersOpen && c != null) LibraryFilterSheet(c, region, muscle, mode, filtersActive, muscleLabels,
        onRegion = { region = it }, onMuscle = { muscle = it }, onMode = { mode = it },
        onAvailableEquipment = { filtersOpen = false; equipmentDialog = true },
        onClear = { region = null; muscle = null; equipment = null; mode = null; favoritesOnly = false; figuresOnly = false },
        onDismiss = { filtersOpen = false })
}

/** A list item that keeps the section gap below itself; rows of one grouped card are plain items and sit flush. */
internal fun LazyListScope.section(content: @Composable () -> Unit) =
    item { Box(Modifier.fillMaxWidth().padding(bottom = ForgeMetrics.space2)) { content() } }

/** iOS's `filterChips`: a filled capsule when chosen, a quiet raised one otherwise, never an outline. */
@Composable
private fun LibraryChip(selected: Boolean, onClick: () -> Unit, label: String, icon: ImageVector? = null) {
    val colors = Forge.colors
    Row(Modifier.minimumInteractiveComponentSize().clip(CircleShape).background(if (selected) colors.accentFill else colors.surface)
            .clickable(role = Role.Tab, onClick = onClick).padding(horizontal = 12.dp, vertical = 7.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        val tint = if (selected) colors.onAccentFixed else colors.textSecondary
        icon?.let { Icon(it, contentDescription = null, tint = tint, modifier = Modifier.size(14.dp)) }
        Text(label, style = Forge.type.caption.copy(fontWeight = FontWeight.SemiBold), color = tint.legibleText(), maxLines = 1)
    }
}

/** iOS's `equipmentMenu`: a capsule naming the chosen equipment, which opens the choices. */
@Composable
private fun EquipmentMenu(chosen: String?, equipment: List<String>, hasOwn: Boolean, labels: Map<String, String>, onPick: (String?) -> Unit) {
    val colors = Forge.colors
    var open by remember { mutableStateOf(false) }
    val any = stringResource(R.string.forge_library_any_equipment)
    val own = stringResource(R.string.forge_library_my_equipment)
    Box {
        Row(Modifier.minimumInteractiveComponentSize().clip(CircleShape).background(if (chosen != null) colors.accentFill else colors.surface)
                .clickable(role = Role.DropdownList) { open = true }.padding(horizontal = 12.dp, vertical = 7.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            val tint = if (chosen != null) colors.onAccentFixed else colors.textSecondary
            Text(when (chosen) {
                     null -> stringResource(R.string.forge_library_equipment)
                     "available" -> own
                     else -> labels[chosen] ?: chosen.orEmpty()
                 }, style = Forge.type.caption.copy(fontWeight = FontWeight.SemiBold), color = tint.legibleText(), maxLines = 1)
            Icon(Icons.Rounded.KeyboardArrowDown, contentDescription = null, tint = tint, modifier = Modifier.size(14.dp))
        }
        DropdownMenu(open, { open = false }, Modifier.heightIn(max = 420.dp)) {
            val choices: List<Pair<String?, String>> = listOf(null to any) + (if (hasOwn) listOf("available" to own) else emptyList()) + equipment.map { it to (labels[it] ?: it) }
            choices.forEach { (id, name) ->
                DropdownMenuItem({ Text(name) }, { open = false; onPick(id) },
                    trailingIcon = if (chosen == id) ({ Icon(Icons.Rounded.Check, null, tint = colors.trainingAccent) }) else null)
            }
        }
    }
}

@Composable
internal fun LibrarySectionTitle(title: String, trailing: String? = null) {
    Row(Modifier.fillMaxWidth().padding(top = ForgeMetrics.space3), verticalAlignment = Alignment.Bottom) {
        ForgeSectionLabel(title, Forge.type.title2, Forge.colors.text, Modifier.weight(1f))
        trailing?.let { Text(it, style = Forge.type.caption, color = Forge.colors.textTertiary) }
    }
}

/** The shape of row [index] of [count] in one grouped card, as an inset grouped list draws it. */
internal fun groupedShape(index: Int, count: Int): RoundedCornerShape {
    val r = ForgeMetrics.groupedRadius
    return when {
        count == 1 -> RoundedCornerShape(r)
        index == 0 -> RoundedCornerShape(topStart = r, topEnd = r)
        index == count - 1 -> RoundedCornerShape(bottomStart = r, bottomEnd = r)
        else -> RoundedCornerShape(0.dp)
    }
}

/** "Find by muscle": one tappable row with its symbol. */
@Composable
private fun GroupedRow(icon: ImageVector, title: String, onClick: () -> Unit) {
    val colors = Forge.colors
    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(ForgeMetrics.groupedRadius)).background(colors.surface)
            .heightIn(min = ForgeMetrics.minHitTarget).clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
        Icon(icon, contentDescription = null, tint = colors.trainingAccent, modifier = Modifier.size(22.dp))
        Text(title, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.trainingAccent)
    }
}

/** The row's second line (`ExerciseLibraryRow.metadata`): main muscle and first equipment. */
@Composable
internal fun libraryMetadata(row: CoreTrainingLibrary.Row, muscles: Map<String, String>, equipment: Map<String, String>): String {
    val muscle = row.primaryMuscle?.let { muscles[it] ?: muscleName(it) } ?: ""
    val tool = row.equipment.firstOrNull()?.let { equipment[it] ?: equipmentName(it) } ?: stringResource(R.string.forge_library_no_equipment)
    return listOf(muscle, tool).filter { it.isNotBlank() }.joinToString(" · ")
}

/** Row padding, picture and the gap after it: where a row's text starts, and its separator with it. */
private val libraryRowPadding = 14.dp
private val libraryRowPicture = 56.dp
private val libraryRowGap = 12.dp
private val libraryRowTextInset = libraryRowPadding + libraryRowPicture + libraryRowGap

/** One exercise as `ExerciseLibraryRow` draws it, a segment of the grouped card it belongs to. */
@Composable
internal fun LibraryRow(row: CoreTrainingLibrary.Row, subtitle: String, favorite: Boolean, index: Int, count: Int,
                        onOpen: () -> Unit, onPick: (() -> Unit)?, picked: Boolean = false, onFavorite: () -> Unit) {
    val colors = Forge.colors
    Column(Modifier.fillMaxWidth().clip(groupedShape(index, count)).background(colors.surface)) {
        // The separator meets the title, so its inset follows the row's own leading geometry rather
        // than a number that was right while the picture was 48dp.
        if (index > 0) Box(Modifier.padding(start = libraryRowTextInset).fillMaxWidth()
            .height(ForgeMetrics.hairline).background(colors.divider.copy(alpha = 0.4f)))
        Row(Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onOpen)
                .padding(horizontal = libraryRowPadding, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(libraryRowGap)) {
            // The exercise's own picture rather than one of four glyphs: a bench press and a curl
            // looked the same, and the glyph only ever said how the exercise is measured.
            ExerciseMusclePicture(row.id, row.primary, row.secondary, libraryRowPicture)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text(row.title, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.text)
                Text(subtitle, style = Forge.type.caption, color = colors.textTertiary, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            // Stars or unstars right in the list (iOS `ExerciseLibraryRow`), so the ones used often gather on top.
            Box(Modifier.size(width = 36.dp, height = 44.dp)
                    .clickable(role = Role.Button, onClick = onFavorite),
                contentAlignment = Alignment.Center) {
                Icon(if (favorite) Icons.Rounded.Star else Icons.Rounded.StarBorder, stringResource(if (favorite) R.string.forge_library_unfavorite else R.string.forge_library_favorite) + ", " + row.title,
                     tint = if (favorite) ForgeTokens.Color.systemYellow.resolve() else colors.textTertiary, modifier = Modifier.size(20.dp))
            }
            if (onPick != null) {
                Row(Modifier.clip(CircleShape).background(colors.trainingAccent.copy(alpha = 0.14f)).clickable(role = Role.Button, onClick = onPick)
                        .padding(horizontal = 10.dp, vertical = 6.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    Icon(if (picked) Icons.Rounded.Check else Icons.Rounded.AddCircle, contentDescription = null,
                         tint = colors.trainingAccent.legibleOnWash(0.14f), modifier = Modifier.size(14.dp))
                    Text(stringResource(R.string.forge_library_add), style = Forge.type.caption.copy(fontWeight = FontWeight.SemiBold),
                         color = colors.trainingAccent.legibleOnWash(0.14f))
                }
            } else {
                Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = colors.textTertiary, modifier = Modifier.size(16.dp))
            }
        }
    }
}

/** iOS's `ExerciseMediaDownloadCard`: the optional animation pack, offered until it is installed, disabled or hidden. An
 *  exercise's own page always offers it ([dismissible] false), hidden in the list or not. */
@Composable
private fun ExerciseMediaCard(dismissible: Boolean = true, onOpen: () -> Unit) {
    val context = LocalContext.current
    val prefs = remember(context) { NoopPrefs.of(context) }
    var dismissed by remember { mutableStateOf(prefs.getBoolean(MEDIA_BANNER_DISMISSED, false)) }
    var info by remember { mutableStateOf<com.noop.core.CoreExerciseMedia.Info?>(null) }
    LaunchedEffect(Unit) { info = withContext(Dispatchers.IO) { com.noop.core.CoreExerciseMedia.info(context) } }
    val i = info ?: return
    if ((dismissible && dismissed) || i.state == "ready" || i.disabled || i.withdrawn) return
    val colors = Forge.colors
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(ForgeMetrics.groupedRadius)).background(colors.surface).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Icon(Icons.Rounded.Dumbbell, contentDescription = null, tint = colors.trainingAccent, modifier = Modifier.size(18.dp))
            Text(stringResource(R.string.forge_library_animations), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold),
                 color = colors.text, modifier = Modifier.weight(1f))
            if (dismissible) Icon(Icons.Rounded.Close, stringResource(R.string.forge_library_hide), tint = colors.textTertiary,
                 modifier = Modifier.size(18.dp).clickable(role = Role.Button) {
                     dismissed = true; prefs.edit().putBoolean(MEDIA_BANNER_DISMISSED, true).apply()
                 })
        }
        when (i.state) {
            "downloading", "installing" -> LinearProgressIndicator({ i.progress ?: 0f }, Modifier.fillMaxWidth())
            else -> Text(stringResource(R.string.forge_library_animations_text), style = Forge.type.caption, color = colors.textSecondary)
        }
        Row(Modifier.clickable(role = Role.Button, onClick = onOpen), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Icon(Icons.Rounded.Download, contentDescription = null, tint = colors.trainingAccent, modifier = Modifier.size(18.dp))
            Text(stringResource(R.string.forge_media_download) + " · " +
                     android.text.format.Formatter.formatShortFileSize(context, i.provider.approximateBytes),
                 style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.trainingAccent)
        }
    }
}

@Composable
private fun FilterDivider() = Box(Modifier.fillMaxWidth().height(ForgeMetrics.hairline).background(Forge.colors.divider.copy(alpha = 0.4f)))

/** One line of iOS's filter menu: the facet on the left, its value on the right, the choices in a menu. */
@Composable
private fun FilterRow(label: String, value: String?, any: String, choices: List<Pair<String, String>>, onPick: (String?) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        Row(Modifier.fillMaxWidth().heightIn(min = ForgeMetrics.minHitTarget).clickable(role = Role.Button) { open = true }
                .padding(vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(label, style = Forge.type.body, color = Forge.colors.text, modifier = Modifier.weight(1f))
            Text(value ?: any, style = Forge.type.body, color = if (value != null) Forge.colors.trainingAccent else Forge.colors.textSecondary,
                 maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.widthIn(max = 200.dp))
            Spacer(Modifier.width(4.dp))
            Icon(Icons.Rounded.UnfoldMore, contentDescription = null, tint = Forge.colors.textTertiary, modifier = Modifier.size(16.dp))
        }
        DropdownMenu(open, { open = false }, Modifier.heightIn(max = 420.dp)) {
            DropdownMenuItem({ Text(any) }, { open = false; onPick(null) },
                trailingIcon = if (value == null) ({ Icon(Icons.Rounded.Check, null, tint = Forge.colors.trainingAccent) }) else null)
            choices.forEach { (id, name) ->
                DropdownMenuItem({ Text(name) }, { open = false; onPick(id) },
                    trailingIcon = if (value == name) ({ Icon(Icons.Rounded.Check, null, tint = Forge.colors.trainingAccent) }) else null)
            }
        }
    }
}

private const val MEDIA_BANNER_DISMISSED = "training.exerciseMedia.bannerDismissed"

/** iOS's filter menu: body region, muscle and type, then clear; the equipment chips sit on the page itself. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun LibraryFilterSheet(c: CoreTrainingLibrary.Catalog, region: String?, muscle: String?, mode: String?, active: Boolean,
                               muscleLabels: Map<String, String>, onRegion: (String?) -> Unit, onMuscle: (String?) -> Unit,
                               onMode: (String?) -> Unit, onAvailableEquipment: () -> Unit, onClear: () -> Unit, onDismiss: () -> Unit) {
    ForgeBottomSheet(onDismissRequest = onDismiss, containerColor = Forge.colors.canvas) {
        Column(Modifier.fillMaxWidth().forgeSheetGlow().padding(horizontal = ForgeMetrics.screenPadding).padding(bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            Text(stringResource(R.string.forge_library_filter), style = Forge.type.headline, color = Forge.colors.text)
            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(ForgeMetrics.groupedRadius)).background(Forge.colors.surface)
                    .padding(horizontal = 16.dp)) {
                FilterRow(stringResource(R.string.forge_library_region), region?.let { regionName(it) },
                    stringResource(R.string.forge_library_any_region), c.regions.map { it to regionName(it) }, onRegion)
                FilterDivider()
                FilterRow(stringResource(R.string.forge_library_muscle), muscle?.let { muscleLabels[it] ?: it },
                    stringResource(R.string.forge_library_any_muscle), c.muscles.map { it to (muscleLabels[it] ?: it) }, onMuscle)
                FilterDivider()
                FilterRow(stringResource(R.string.forge_library_type), mode?.let { measurementName(it) },
                    stringResource(R.string.forge_library_any_type), c.modes.map { it to measurementName(it) }, onMode)
                FilterDivider()
                ForgeLinkRow(stringResource(R.string.forge_library_available_equipment), null, onClick = onAvailableEquipment)
            }
            if (active) TextButton(onClick = { onClear(); onDismiss() }) {
                Text(stringResource(R.string.forge_library_clear_filters), color = Forge.colors.trainingAccent)
            }
        }
    }
}

/** One exercise's library page (the movement, its muscles and the wearer's history of it) from outside the library,
 *  as the logger's "Exercise history" opens it: the wearer's own sets first, unless they asked how the exercise goes. */
@Composable
fun ForgeExerciseDetailPage(id: String, onClose: () -> Unit, instructionsFirst: Boolean = false) {
    val context = LocalContext.current
    val prefs = remember(context) { NoopPrefs.of(context) }
    var payload by remember { mutableStateOf(prefs.getString(FAVORITES, "").orEmpty()) }
    val favorites = remember(payload) { payload.lineSequence().filter { it.isNotBlank() }.toSet() }
    LibraryExercisePage(id, id in favorites, {
        val values = favorites.toMutableSet()
        if (!values.add(id)) values.remove(id)
        payload = values.sorted().joinToString("\n")
        prefs.edit().putString(FAVORITES, payload).apply()
    }, onClose, onPick = null, onAdded = null, progressFirst = !instructionsFirst)
}

/**
 * One exercise as iOS's `forgeContent` lays it out: the picture on top, its name, the muscles in the colours the picture
 * lights them in, then one part at a time, how it is done or what the wearer has lifted.
 */
@Composable
private fun LibraryExercisePage(id: String, favorite: Boolean, toggleFavorite: () -> Unit, onClose: () -> Unit,
                                onPick: (() -> Unit)?, onAdded: (() -> Unit)?, progressFirst: Boolean = false) {
    val context = LocalContext.current
    val colors = Forge.colors
    val scope = rememberCoroutineScope()
    var detail by remember(id) { mutableStateOf<CoreTrainingLibrary.Detail?>(null) }
    var loaded by remember(id) { mutableStateOf(false) }
    var revision by remember { mutableIntStateOf(0) }
    // Null until the wearer turns the page themselves.
    var chosenProgress by rememberSaveable(id) { mutableStateOf<Boolean?>(null) }
    var mediaSettings by rememberSaveable(id) { mutableStateOf(false) }
    var adding by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    LaunchedEffect(id, revision) {
        loaded = false
        detail = withContext(Dispatchers.IO) { CoreTrainingLibrary.detail(id, dismissedTrainingWorkouts(context)) }
        loaded = true
    }
    if (mediaSettings) { ForgeExerciseMediaSettings { mediaSettings = false }; return }
    BackHandler { if (!adding) onClose() }
    SettingsColumn {
        PageTitle(stringResource(R.string.forge_report_exercise), onClose)
        if (!loaded) { ForgePageLoading(cards = 3); return@SettingsColumn }
        val d = detail ?: run {
            ForgeCard(Modifier.fillMaxWidth()) {
                ReportNote(stringResource(R.string.forge_library_unavailable))
                TextButton(onClick = { revision++ }) { Text(stringResource(R.string.forge_report_retry)) }
            }
            return@SettingsColumn
        }
        val e = d.exercise
        val main = ForgeTokens.StrandPalette.liquidHeart.resolve()
        val also = Palette.metricAmber
        // The downloaded picture, else the body with the exercise's muscles lit, and the way to the pictures.
        val picture: @Composable () -> Unit = { ForgeLocalExerciseMedia(e.id, e.title) {
            Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally,
                   verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                ExerciseMuscleFigures(e, main, also)
                if (d.hasMedia) ExerciseMediaCard(dismissible = false) { mediaSettings = true }
            }
        } }
        // The turnable figure stands in for the downloaded picture where the app has one.
        Exercise3DCatalog.animation(context, e)?.let { Exercise3DCard(it, e.title, otherwise = picture) } ?: picture()
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(e.title, style = Forge.type.title1, color = colors.text, modifier = Modifier.weight(1f))
            IconButton(onClick = toggleFavorite) { Icon(if (favorite) Icons.Rounded.Star else Icons.Rounded.StarBorder,
                stringResource(if (favorite) R.string.forge_library_unfavorite else R.string.forge_library_favorite),
                tint = if (favorite) also else colors.textSecondary) }
        }
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            MuscleLine(stringResource(R.string.forge_report_primary_muscle),
                       if (e.primary.isEmpty()) "—" else e.primary.map { muscleName(it) }.joinToString(", "), main)
            if (e.secondary.isNotEmpty()) MuscleLine(stringResource(R.string.forge_library_also_involved),
                                                     e.secondary.map { muscleName(it) }.joinToString(", "), also)
            MuscleLine(stringResource(R.string.forge_library_equipment),
                       if (e.equipment.isEmpty()) stringResource(R.string.forge_library_no_equipment)
                       else e.equipment.map { equipmentName(it) }.joinToString(", "), null)
        }
        // Before the steps, so it is in reach without reading to the end (iOS keeps it at the screen's bottom edge).
        if (onPick != null) Button(colors = solidButtonColors(), onClick = onPick, modifier = Modifier.fillMaxWidth()) { Text(stringResource(R.string.forge_library_add)) }
        else if (d.hasDraft && onAdded != null) Button(colors = solidButtonColors(), enabled = !adding, modifier = Modifier.fillMaxWidth(), onClick = {
            scope.launch {
                adding = true
                val saved = withContext(Dispatchers.IO) { CoreTraining.addExercise(id) != null }
                adding = false
                if (saved) onAdded() else failed = true
            }
        }) { Text(stringResource(R.string.forge_library_add_workout)) }
        if (failed) ReportNote(stringResource(R.string.forge_library_add_failed))
        val trained = d.records.sessions > 0
        val progress = trained && (chosenProgress ?: progressFirst)
        if (trained) ForgeSegmented(listOf(stringResource(R.string.forge_library_how), StudioText.t("Your progress")),
                                    if (progress) 1 else 0, Modifier.fillMaxWidth()) { chosenProgress = it == 1 }
        if (progress) ExerciseProgress(d) else ExerciseInstructions(d.instructions)
        if (!trained) Text(stringResource(R.string.forge_library_no_history), style = Forge.type.footnote, color = colors.textSecondary)
        // Where a name comes from matters for the wearer's own and imported exercises, not for the built-in ones.
        when (e.source) {
            "user" -> Text(stringResource(R.string.forge_library_user_source), style = Forge.type.footnote, color = colors.textSecondary)
            "imported" -> Text(stringResource(R.string.forge_library_import_source), style = Forge.type.footnote, color = colors.textSecondary)
        }
        ExerciseReportButton(e.id, e.title)
        Spacer(Modifier.height(ForgeMetrics.space4))
    }
}

/** The body from both sides with the exercise's muscles in the page's two colours, where there is no picture of it. */
@Composable
private fun ExerciseMuscleFigures(e: CoreTrainingLibrary.Row, main: Color, also: Color) {
    val context = LocalContext.current
    val gender = wearerFigure(context)
    val fills = buildMap {
        e.secondary.mapNotNull(MuscleMapArt::muscle).forEach { put(it, also) }
        e.primary.mapNotNull(MuscleMapArt::muscle).forEach { put(it, main) }
    }
    val height = ForgeMetrics.chartHeight
    val width = height * MuscleMapArt.aspect(context, gender)
    Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space4)) {
        ForgeBodyMap(gender, "front", fills, Modifier.size(width, height), e.title)
        ForgeBodyMap(gender, "back", fills, Modifier.size(width, height))
    }
}

/** A muscle group in the colour the picture lights it in; without one (the equipment) an empty ring. */
@Composable
private fun MuscleLine(label: String, names: String, color: Color?) {
    val colors = Forge.colors
    Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.Top,
        horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        Box(Modifier.padding(top = 5.dp).size(9.dp).then(
            if (color != null) Modifier.background(color, CircleShape) else Modifier.border(1.5.dp, colors.textTertiary, CircleShape)))
        Text(label, style = Forge.type.subhead, color = colors.textSecondary)
        Text(names, style = Forge.type.subhead, color = colors.text, textAlign = androidx.compose.ui.text.style.TextAlign.End,
             modifier = Modifier.weight(1f))
    }
}

/** What the wearer has lifted: the best estimate large, the heaviest set of each session on a line, the last sessions. */
@Composable
private fun ExerciseProgress(d: CoreTrainingLibrary.Detail) {
    val colors = Forge.colors
    val units = strengthUnits()
    d.records.estimatedOneRepMaxKg?.let {
        Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.Bottom) {
            Text(UnitFormatter.massFromKilograms(it, units), style = forgeFigureStyle(44f), color = colors.text, modifier = Modifier.weight(1f))
            Text(StudioText.t("Best 1RM · est."), style = Forge.type.footnote, color = colors.textSecondary)
        }
    }
    if (d.recent.isEmpty()) return
    var range by rememberSaveable { mutableIntStateOf(1) }
    val zone = remember { java.time.ZoneId.systemDefault() }
    val today = remember { java.time.LocalDate.now() }
    // A day's heaviest set, in the wearer's unit.
    val all = remember(d, units) {
        d.history.mapNotNull { s -> s.heaviestKg?.let { java.time.Instant.ofEpochSecond(s.startTs).atZone(zone).toLocalDate().toString() to UnitFormatter.mass(it, units) } }
            .groupBy({ it.first }, { it.second }).map { (day, values) -> day to values.max() }.sortedBy { it.first }
    }
    val days = listOf(31L, 92L, 366L, null)[range]
    val points = remember(all, days) { days?.let { n -> today.minusDays(n).toString().let { from -> all.filter { it.first >= from } } } ?: all }
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            Row(verticalAlignment = Alignment.Bottom) {
                Text(stringResource(R.string.forge_library_your_history), style = Forge.type.title2, color = colors.text, modifier = Modifier.weight(1f))
                Text(StudioText.t("%lld sessions", d.records.sessions), style = Forge.type.caption, color = colors.textTertiary)
            }
            if (all.size >= 2) ForgeSegmented(listOf(StudioText.t("1M"), StudioText.t("3M"), StudioText.t("1Y"), StudioText.t("All")),
                                              range, Modifier.fillMaxWidth()) { range = it }
            if (points.size >= 2) {
                val (low, high, ticks) = daysScale(points.map { it.second })
                val unit = UnitFormatter.massUnit(units)
                val format: (Double) -> String = { kg ->
                    java.text.NumberFormat.getNumberInstance(java.util.Locale.getDefault()).apply { maximumFractionDigits = 1 }.format(kg)
                }
                val curve = rememberDaysCurve(points, remember(points) { CoreCharts.Window(points.first().first, points.last().first, false) },
                                              CoreCharts.Kind.MEASURE)
                ForgeDaysChart(curve, DaysLook(low, high, ticks, axis = format, said = { format(it) + " " + unit },
                                               figure = ChartFigure.Number(1, unit)),
                               colors.trainingAccent, StudioText.t("Heaviest set per session"), 130.dp)
            } else if (all.size >= 2) Box(Modifier.fillMaxWidth().height(130.dp), contentAlignment = Alignment.Center) {
                Text(StudioText.t("Fewer than two sessions in this range."), style = Forge.type.caption, color = colors.textSecondary)
            }
            d.recent.forEachIndexed { index, s ->
                if (index > 0) FilterDivider()
                Row(Modifier.fillMaxWidth().heightIn(min = 36.dp).semantics(mergeDescendants = true) {},
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                    Text(java.time.format.DateTimeFormatter.ofLocalizedDate(java.time.format.FormatStyle.LONG)
                             .withLocale(java.util.Locale.getDefault()).withZone(zone).format(java.time.Instant.ofEpochSecond(s.startTs)),
                         style = Forge.type.subhead, color = colors.text)
                    if (!s.isNative) Text(stringResource(R.string.forge_library_imported), style = Forge.type.caption, color = colors.textTertiary)
                    Spacer(Modifier.weight(1f))
                    val sets = StudioText.t("%lld sets", s.workingSets)
                    Text(listOfNotNull(sets, s.heaviestKg?.let { UnitFormatter.massFromKilograms(it, units) }).joinToString(" · "),
                         style = Forge.type.subhead, color = colors.textSecondary)
                }
            }
            if (d.records.estimatedOneRepMaxKg != null)
                Text(stringResource(R.string.forge_library_estimate_note), style = Forge.type.caption, color = colors.textTertiary)
        }
    }
}

/** How the exercise is done, step by step (iOS `forgeInstructions`). */
@Composable
private fun ExerciseInstructions(steps: List<String>) {
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            if (steps.isEmpty()) Text(stringResource(R.string.forge_library_no_instructions), style = Forge.type.subhead,
                                      color = Forge.colors.textSecondary)
            steps.forEachIndexed { index, text ->
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                    Text((index + 1).toString(), style = Forge.type.headline, color = Forge.colors.textTertiary, modifier = Modifier.width(20.dp.withText()))
                    Text(text, style = Forge.type.body, color = Forge.colors.text, modifier = Modifier.weight(1f))
                }
            }
        }
    }
}

@Composable
private fun CustomExercisePage(catalog: CoreTrainingLibrary.Catalog, onClose: () -> Unit, onCreated: (String) -> Unit) {
    val scope = rememberCoroutineScope()
    var title by rememberSaveable { mutableStateOf("") }
    var mode by rememberSaveable { mutableStateOf("weight_reps") }
    var primary by rememberSaveable { mutableStateOf("chest") }
    var equipment by rememberSaveable { mutableStateOf("") }
    var instructions by rememberSaveable { mutableStateOf("") }
    var unilateral by rememberSaveable { mutableStateOf(false) }
    var saving by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    BackHandler { if (!saving) onClose() }
    SettingsColumn {
        PageTitle(stringResource(R.string.forge_library_new), onBack = { if (!saving) onClose() })
        ForgeCard(Modifier.fillMaxWidth()) {
            OutlinedTextField(title, { title = it }, label = { Text(stringResource(R.string.forge_library_name)) }, enabled = !saving, modifier = Modifier.fillMaxWidth(), colors = forgeFieldColors())
            ReportNote(stringResource(R.string.forge_library_tracking))
            if (!saving) ReportPicker(measurementName(mode), catalog.modes.map { measurementName(it) }) {
                mode = catalog.modes[it]
                if (mode == "duration" || mode == "distance_duration") unilateral = false
            }
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.forge_library_unilateral), style = Forge.type.subhead, color = Forge.colors.text, modifier = Modifier.weight(1f))
                Switch(unilateral, { unilateral = it }, colors = forgeSwitchColors(), enabled = !saving && mode != "duration" && mode != "distance_duration")
            }
        }
        ForgeCard(Modifier.fillMaxWidth()) {
            ReportNote(stringResource(R.string.forge_report_primary_muscle))
            if (!saving) ReportPicker(muscleName(primary), catalog.muscles.map { muscleName(it) }) { primary = catalog.muscles[it] }
            OutlinedTextField(equipment, { equipment = it }, label = { Text(stringResource(R.string.forge_library_equipment_optional)) }, enabled = !saving, modifier = Modifier.fillMaxWidth(), colors = forgeFieldColors())
            OutlinedTextField(instructions, { instructions = it }, label = { Text(stringResource(R.string.forge_library_instruction_optional)) }, enabled = !saving, modifier = Modifier.fillMaxWidth(), colors = forgeFieldColors())
            ReportNote(stringResource(R.string.forge_library_custom_local))
        }
        if (failed) ReportNote(stringResource(R.string.forge_library_save_failed))
        Button(colors = solidButtonColors(), enabled = !saving && title.isNotBlank(), modifier = Modifier.fillMaxWidth(), onClick = {
            scope.launch {
                saving = true
                val id = withContext(Dispatchers.IO) { CoreTrainingLibrary.create(title, mode, primary, equipment, instructions, unilateral) }
                saving = false
                if (id != null) onCreated(id) else failed = true
            }
        }) { Text(stringResource(R.string.forge_report_save)) }
        if (saving) LinearProgressIndicator(Modifier.fillMaxWidth())
    }
}

@Composable
private fun AvailableEquipmentDialog(equipment: List<String>, saved: Set<String>, onDismiss: () -> Unit,
                                     onSave: (Set<String>) -> Unit) {
    var selected by remember(saved) { mutableStateOf(saved) }
    AlertDialog(onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.forge_library_available_equipment)) },
        text = { Column {
            ReportNote(stringResource(R.string.forge_library_equipment_help))
            LazyColumn(Modifier.heightIn(max = ForgeMetrics.chartHeight)) {
                items(equipment.filter { it != "bodyweight" }) { id ->
                    Row(Modifier.fillMaxWidth().heightIn(min = ForgeMetrics.minHitTarget).clickable {
                        selected = if (id in selected) selected - id else selected + id
                    }, verticalAlignment = Alignment.CenterVertically) {
                        Checkbox(id in selected, onCheckedChange = null)
                        Text(equipmentName(id), style = Forge.type.subhead, color = Forge.colors.text)
                    }
                }
            }
        } },
        confirmButton = { TextButton(onClick = { onSave(selected) }) { Text(stringResource(R.string.forge_library_ok)) } },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.forge_report_cancel)) } })
}
