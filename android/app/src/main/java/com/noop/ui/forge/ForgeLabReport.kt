package com.noop.ui.forge

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.RadioButtonUnchecked
import androidx.compose.material.icons.rounded.WarningAmber
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import com.noop.BuildConfig
import com.noop.core.CoreInput
import com.noop.core.CoreShadow
import com.noop.core.CoreStudio.str
import com.noop.ui.AppViewModel
import com.noop.ui.LAB_STRAP_DEVICE_ID
import com.noop.ui.MarkerEditorScreen
import java.io.File
import java.time.LocalDate
import kotlinx.coroutines.launch
import org.json.JSONObject

/**
 * "Read a report", as on the iPhone (`ForgeLabReportPage`): the camera, photos or a file, then one review page for all of them, and
 * nothing stored before the wearer says so there. Behind the lock of the health records where that is on. The rows, the reasons and
 * every word are the core's (`LabReportSheet`).
 *
 * Analysis migration required: no.
 */
@Suppress("UNUSED_PARAMETER")
@Composable
internal fun ForgeLabReportPage(viewModel: AppViewModel, onBack: () -> Unit, onOpen: (MoreDest) -> Unit = {}) =
    ForgePrivateGate(PrivateArea.healthRecords, onBack) { LabReportPage(viewModel, onBack) }

@Composable
private fun LabReportPage(viewModel: AppViewModel, onBack: () -> Unit) {
    val context = LocalContext.current
    val app = context.applicationContext
    val scope = rememberCoroutineScope()
    var words by remember { mutableStateOf(JSONObject()) }
    var sheet by remember { mutableStateOf<JSONObject?>(null) }
    var ticked by remember { mutableStateOf(emptySet<String>()) }
    var reading by remember { mutableStateOf(false) }
    var unreadable by remember { mutableStateOf(false) }
    var saving by remember { mutableStateOf(false) }
    var receipt by remember { mutableStateOf<JSONObject?>(null) }
    var message by remember { mutableStateOf<String?>(null) }
    var typesIn by remember { mutableStateOf(false) }

    fun startOver() { sheet = null; ticked = emptySet(); receipt = null; message = null; unreadable = false }
    fun show(read: JSONObject) { sheet = read; ticked = rows(read).filter { it.optBoolean("takes") }.map { it.optString("id") }.toSet() }
    fun read(files: List<Uri>) {
        if (files.isEmpty()) return
        startOver()
        reading = true
        scope.launch {
            try {
                val pages = ForgeLabReportReader.read(app, files)
                val answer = pages?.let { CoreInput.report(app, LAB_STRAP_DEVICE_ID, it.readings, it.pages).json }
                if (answer == null) unreadable = true else show(answer)
            } finally {
                reading = false
                clearPictures(app)
            }
        }
    }
    LaunchedEffect(Unit) {
        // The words come with every answer; an empty request brings them alone.
        CoreInput.report(app, LAB_STRAP_DEVICE_ID).json?.optJSONObject("words")?.let { words = it }
        // `demo_report read` shows an invented report, `demo_report nothing` a picture without values. Stores nothing.
        if (BuildConfig.ENABLE_DEMO) demoReport(context)?.let { wanted -> CoreInput.report(app, LAB_STRAP_DEVICE_ID, demo = wanted != "nothing").json?.let(::show) }
    }
    // Leaving the page forgets the pictures, also when it is left in the middle.
    DisposableEffect(Unit) { onDispose { clearPictures(app) } }

    ForgePlainPage(MoreDest.LabReport.pageTitle(), onBack) {
        val shown = sheet
        when {
            reading -> { ForgeStateLine(ForgeShown.Loading(4)); ForgeQuietText(words.optString("reading")) }
            receipt != null -> Done(words, message, onUndo = {
                val done = receipt ?: return@Done
                scope.launch {
                    if (CoreInput.reportUndo(app, done)) { receipt = null; message = words.optString("undone"); CoreShadow.noteDataChanged() }
                    else message = words.optString("failed")
                }
            }, onAgain = ::startOver)
            shown != null -> {
                Review(shown, words, ticked, message, saving,
                    onTick = { id -> ticked = if (id in ticked) ticked - id else ticked + id },
                    onDay = { day -> scope.launch {
                        CoreInput.reportDay(app, LAB_STRAP_DEVICE_ID, shown, day).json?.let { next ->
                            sheet = next; message = null
                            // What the health records hold for that day already goes out of the ticks, everything else stays.
                            ticked = ticked - rows(next).filter { it.str("note") != null }.map { it.optString("id") }.toSet()
                        }
                    } },
                    onCorrect = { row, typed, refused -> scope.launch {
                        val fixed = CoreInput.reportValue(app, row, typed)
                        if (fixed == null) refused(true) else {
                            sheet = replaced(shown, fixed); ticked = ticked + fixed.optString("id"); refused(false)
                        }
                    } },
                    onTypeIn = { typesIn = true },
                    onSave = {
                        saving = true; message = null
                        scope.launch {
                            val answer = CoreInput.reportSave(app, LAB_STRAP_DEVICE_ID, shown, ticked).json
                            saving = false
                            val done = answer?.optJSONObject("receipt")
                            if (done != null) { receipt = done; CoreShadow.noteDataChanged() } else message = answer?.str("refusal") ?: words.optString("failed")
                        }
                    })
                ForgeTextAction(words.optString("again"), onClick = ::startOver)
            }
            else -> WaysIn(words, unreadable, onFiles = ::read, onTypeIn = { typesIn = true })
        }
    }
    if (typesIn) MarkerEditorScreen(onDismiss = { typesIn = false }, onSave = { drafts ->
        typesIn = false
        scope.launch { viewModel.repo.upsertLabMarkers(drafts); CoreShadow.noteDataChanged() }
    })
}

private fun rows(sheet: JSONObject): List<JSONObject> = sheet.optJSONArray("clear").jsonItems() + sheet.optJSONArray("check").jsonItems()

/** A copy, so that Compose sees the change. */
private fun replaced(sheet: JSONObject, row: JSONObject): JSONObject = JSONObject(sheet.toString()).also { copy ->
    for (part in listOf("clear", "check")) copy.optJSONArray(part)?.let { list ->
        for (i in 0 until list.length()) if (list.getJSONObject(i).optString("id") == row.optString("id")) list.put(i, row)
    }
}

// MARK: The ways in

/** Taking a picture or choosing a file takes no longer; after that the lock asks again. */
private const val AWAY_MS = 10 * 60_000L

@Composable
private fun ColumnScope.WaysIn(words: JSONObject, unreadable: Boolean, onFiles: (List<Uri>) -> Unit, onTypeIn: () -> Unit) {
    val context = LocalContext.current
    var cameraOff by remember { mutableStateOf(false) }
    // The camera takes one page at a time, so the pages are collected. Kept while the system's camera has the phone.
    var taken by rememberSaveable { mutableStateOf(0) }
    // After a turn of the phone the pictures of the page before are gone.
    LaunchedEffect(Unit) { if (taken > 0 && !picture(context, taken - 1).exists()) taken = 0 }
    // The camera and the pickers are screens of the system: over them the lock would close this page and lose what they bring back.
    var left by rememberSaveable { mutableStateOf(0L) }
    fun leave() { left = System.currentTimeMillis(); PrivateLock.checkStarts() }
    fun back() = PrivateLock.checkEnds(System.currentTimeMillis() - left < AWAY_MS)
    val camera = rememberLauncherForActivityResult(ActivityResultContracts.TakePicture()) { ok -> back(); if (ok) taken++ }
    fun shoot() { leave(); camera.launch(address(context, taken)) }
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { ok -> if (ok) shoot() else cameraOff = true }
    val photos = rememberLauncherForActivityResult(ActivityResultContracts.PickMultipleVisualMedia(12)) { back(); onFiles(it) }
    val file = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri -> back(); uri?.let { onFiles(listOf(it)) } }
    val takePicture = {
        // The app declares the camera for its scanner, so the system's camera may only be opened once that is granted.
        if (ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) shoot()
        else permission.launch(Manifest.permission.CAMERA)
    }
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            if (taken > 0) {
                Text(words.optString("taken"), style = Forge.type.body, color = Forge.colors.text)
                ForgeCardButtons(words.optString("readNow"), words.optString("nextPage").takeIf { taken < 12 }, onSecond = takePicture) {
                    onFiles((0 until taken).map { address(context, it) })
                }
            } else {
                Text(words.optString("intro"), style = Forge.type.body, color = Forge.colors.text)
                if (unreadable) Text(words.optString("unreadable"), style = Forge.type.footnote, color = Forge.colors.text)
                if (cameraOff) Text(words.optString("cameraOff"), style = Forge.type.footnote, color = Forge.colors.text)
                val hasCamera = remember { context.packageManager.hasSystemFeature(PackageManager.FEATURE_CAMERA_ANY) }
                val choosePhotos = { leave(); photos.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) }
                if (hasCamera && !cameraOff) ForgeCardButtons(words.optString("camera"), onFirst = takePicture)
                ForgeCardButtons(words.optString("photos"), words.optString("file"), onSecond = { leave(); file.launch(arrayOf("application/pdf", "image/*")) }, onFirst = choosePhotos)
                Text(words.optString("stays"), style = Forge.type.footnote, color = Forge.colors.textSecondary)
            }
        }
    }
    ForgeTextAction(words.optString("typeIn"), onClick = onTypeIn)
}

private fun folder(context: Context) = File(context.cacheDir, "lab-report")
private fun picture(context: Context, page: Int) = File(folder(context).apply { mkdirs() }, "page$page.jpg")
private fun address(context: Context, page: Int): Uri = FileProvider.getUriForFile(context, context.packageName + ".fileprovider", picture(context, page))
private fun clearPictures(context: Context) { folder(context).deleteRecursively() }

// MARK: The review

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun ColumnScope.Review(sheet: JSONObject, words: JSONObject, ticked: Set<String>, message: String?, saving: Boolean, onTick: (String) -> Unit,
                               onDay: (String) -> Unit, onCorrect: (JSONObject, String, (Boolean) -> Unit) -> Unit, onTypeIn: () -> Unit, onSave: () -> Unit) {
    val context = LocalContext.current
    sheet.optJSONArray("notes")?.let { notes -> List(notes.length()) { notes.optString(it) } }.orEmpty().forEach { note ->
        ForgeCard(Modifier.fillMaxWidth()) {
            Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                Icon(Icons.Rounded.WarningAmber, contentDescription = null, tint = ForgeTokens.StrandPalette.statusWarningForeground.resolve(), modifier = Modifier.size(20.dp))
                Text(note, style = Forge.type.subhead, color = Forge.colors.text)
            }
        }
    }
    val problem = sheet.str("problem")
    if (problem != null) ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            Text(problem, style = Forge.type.body, color = Forge.colors.text)
            ForgeCardButtons(words.optString("typeIn"), onFirst = onTypeIn)
        }
    }
    val clear = sheet.optJSONArray("clear").jsonItems()
    val check = sheet.optJSONArray("check").jsonItems()
    if (clear.isNotEmpty() || check.isNotEmpty()) ForgeCard(Modifier.fillMaxWidth()) {
        var picks by remember { mutableStateOf(false) }
        val day = sheet.str("day")?.let { runCatching { LocalDate.parse(it) }.getOrNull() }
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            Row(Modifier.fillMaxWidth().heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                Text(words.optString("day"), Modifier.weight(1f), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
                ForgeTextAction(day?.let { PrivateFormat.day(context, it) } ?: "–") { picks = true }
            }
            if (day == null) {
                Text(words.optString("needsDay"), style = Forge.type.footnote, color = Forge.colors.textSecondary)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                    sheet.optJSONArray("days").jsonItems().forEach { choice -> PrivateChip(choice.optString("title"), false) { onDay(choice.optString("day")) } }
                    PrivateChip(PrivateFormat.day(context, LocalDate.now()), false) { onDay(LocalDate.now().toString()) }
                }
            }
        }
        if (picks) ForgeDayPicker(day ?: LocalDate.now(), onPick = { onDay(it.toString()) }, onDismiss = { picks = false })
    }
    Group(words.optString("clear"), null, clear, words, ticked, onTick, onCorrect)
    Group(words.optString("check"), words.optString("checkHint"), check, words, ticked, onTick, onCorrect)
    val left = sheet.optJSONArray("left").jsonItems()
    if (left.isNotEmpty()) {
        Heading(words.optString("left"))
        ForgeCard(Modifier.fillMaxWidth()) {
            Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                left.forEach { line ->
                    Column(Modifier.semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        line.str("title")?.let { Text(it, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text) }
                        Text(line.optString("line"), style = Forge.type.subhead, color = Forge.colors.text)
                        Text(line.optString("reason"), style = Forge.type.footnote, color = Forge.colors.textSecondary)
                    }
                }
                if (problem == null) ForgeCardButtons(words.optString("typeIn"), onFirst = onTypeIn)
            }
        }
    }
    if (clear.isNotEmpty() || check.isNotEmpty()) {
        message?.let { Text(it, style = Forge.type.footnote, color = Forge.colors.text) }
        ForgeCardButtons(words.optString("save"), busy = saving || ticked.isEmpty(), onFirst = onSave)
        Text(words.optString("noDiagnosis"), style = Forge.type.footnote, color = Forge.colors.textSecondary)
    }
}

@Composable
private fun Heading(text: String) = Text(text, Modifier.semantics { heading() }, style = Forge.type.headline, color = Forge.sceneInk.text)

@Composable
private fun Group(title: String, hint: String?, rows: List<JSONObject>, words: JSONObject, ticked: Set<String>, onTick: (String) -> Unit,
                  onCorrect: (JSONObject, String, (Boolean) -> Unit) -> Unit) {
    if (rows.isEmpty()) return
    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        Heading(title)
        hint?.let { Text(it, style = Forge.type.footnote, color = Forge.sceneInk.secondary) }
        ForgeCard(Modifier.fillMaxWidth()) {
            Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                rows.forEachIndexed { index, row ->
                    key(row.optString("id")) {
                        if (index > 0) HorizontalDivider(color = Forge.colors.border)
                        ValueRow(row, words, row.optString("id") in ticked, onTick = { onTick(row.optString("id")) }, onCorrect = { typed, done -> onCorrect(row, typed, done) })
                    }
                }
            }
        }
    }
}

/** One value: the tick, what it is, the printed line, the range it will be compared with and what to check. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun ValueRow(row: JSONObject, words: JSONObject, isOn: Boolean, onTick: () -> Unit, onCorrect: (String, (Boolean) -> Unit) -> Unit) {
    var editing by remember { mutableStateOf(false) }
    var typed by remember { mutableStateOf("") }
    var refused by remember { mutableStateOf(false) }
    Column {
        Row(Modifier.fillMaxWidth().toggleable(isOn, role = Role.Checkbox) { onTick() }.heightIn(min = 48.dp).padding(vertical = ForgeMetrics.space1),
            horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            Icon(if (isOn) Icons.Rounded.CheckCircle else Icons.Rounded.RadioButtonUnchecked, contentDescription = null,
                 tint = if (isOn) Forge.colors.accent else Forge.colors.textSecondary, modifier = Modifier.size(24.dp))
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    Text(row.optString("title"), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
                    Text(row.optString("text"), style = Forge.type.bodyNumber, color = Forge.colors.text)
                }
                for (key in listOf("line", "dayText", "range")) row.str(key)?.let { Text(it, style = Forge.type.footnote, color = Forge.colors.textSecondary) }
                row.str("note")?.let { Text(it, style = Forge.type.footnote, color = Forge.colors.text) }
                row.optJSONArray("doubts")?.let { all -> List(all.length()) { all.optString(it) } }.orEmpty().forEach { Text(it, style = Forge.type.footnote, color = Forge.colors.text) }
            }
        }
        if (!editing) ForgeTextAction(words.optString("change")) { typed = ""; refused = false; editing = true }
        else {
            Row(Modifier.fillMaxWidth().background(Forge.colors.inset, RoundedCornerShape(ForgeMetrics.tileRadius)).heightIn(min = 48.dp).padding(horizontal = ForgeMetrics.space3),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                val said = listOf(row.optString("title"), words.optString("change")).joinToString(", ")
                BasicTextField(typed, { value -> if (value.length <= 9 && value.all { it.isDigit() || it == '.' || it == ',' }) typed = value },
                    Modifier.weight(1f).semantics { contentDescription = said }, singleLine = true, textStyle = Forge.type.bodyNumber.copy(color = Forge.colors.text),
                    cursorBrush = SolidColor(Forge.colors.accent), keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal, imeAction = ImeAction.Done))
                Text(row.optJSONObject("finding")?.optString("unit").orEmpty(), style = Forge.type.subhead, color = Forge.colors.textSecondary)
                ForgeTextAction(words.optString("done")) { onCorrect(typed) { no -> refused = no; if (!no) editing = false } }
            }
            if (refused) Text(words.optString("noNumber"), style = Forge.type.footnote, color = Forge.colors.text)
        }
    }
}

// MARK: Afterwards

@Composable
private fun ColumnScope.Done(words: JSONObject, message: String?, onUndo: () -> Unit, onAgain: () -> Unit) {
    val context = LocalContext.current
    ForgeCard(Modifier.fillMaxWidth()) {
        Column {
            Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                Icon(Icons.Rounded.CheckCircle, contentDescription = null, tint = ForgeTokens.StrandPalette.statusPositive.resolve(), modifier = Modifier.size(20.dp))
                Text(words.optString("saved"), style = Forge.type.body, color = Forge.colors.text)
            }
            message?.let { Text(it, style = Forge.type.footnote, color = Forge.colors.text) }
            ForgeTextAction(words.optString("undo"), onClick = onUndo)
        }
    }
    val locked = PrivateLock.isLocked(context, PrivateArea.healthRecords)
    var note by remember { mutableStateOf<String?>(null) }
    if (!locked || note != null) ForgeCard(Modifier.fillMaxWidth()) {
        Column {
            Text(note ?: words.optString("lock"), style = Forge.type.footnote, color = Forge.colors.text)
            if (!locked) ForgeTextAction(words.optString("lockYes")) {
                note = if (!PrivateLock.hasCode(context)) words.optString("lockNoCode") else {
                    // This visit goes on; the next one asks.
                    PrivateLock.setLocked(context, PrivateArea.healthRecords, true)
                    PrivateLock.open(PrivateArea.healthRecords)
                    words.optString("locked")
                }
            }
        }
    }
    ForgeTextAction(words.optString("again"), onClick = onAgain)
}

/** The intent extra `demo_report` (iOS `--demo-report`). */
private fun demoReport(context: Context): String? {
    var c: Context = context
    while (c is android.content.ContextWrapper && c !is android.app.Activity) c = c.baseContext
    return (c as? android.app.Activity)?.intent?.getStringExtra("demo_report")
}
