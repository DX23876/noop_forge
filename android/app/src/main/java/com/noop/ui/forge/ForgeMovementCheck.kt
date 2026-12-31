package com.noop.ui.forge

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.LocalIndication
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Remove
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.core.CoreAnswer
import com.noop.core.CoreAsk
import com.noop.core.CoreMovement
import com.noop.core.CoreStudio.objects
import com.noop.core.CoreStudio.str
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import com.noop.ui.UnitFormatter
import com.noop.ui.UnitPrefs
import com.noop.ui.forge.studio.StudioPhotoImage
import com.noop.ui.forge.studio.studioSymbol
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.json.JSONObject

/**
 * The movement check (iOS `ForgeMovementCheckPage`): the last one beside the wearer's own earlier values, what fits it, and the
 * start of the next. Nothing is judged here; the words and the comparison are the core's.
 *
 * Analysis migration required: no.
 */
@Composable
@Suppress("UNUSED_PARAMETER")
internal fun ForgeMovementCheckPage(viewModel: AppViewModel, onBack: () -> Unit, onOpen: (MoreDest) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var answer by remember { mutableStateOf<CoreAnswer?>(null) }
    var again by remember { mutableIntStateOf(0) }
    var testing by rememberSaveable { mutableStateOf(false) }
    var deleting by remember { mutableStateOf(false) }
    var notDeleted by remember { mutableStateOf(false) }
    LaunchedEffect(again) { CoreMovement.check(context, planDemo(context, "demo_movement")).let { if (it.ok || answer?.ok != true) answer = it } }

    ForgePlainPage(MoreDest.MovementCheck.pageTitle(), onBack) {
        val page = answer?.json
        if (page == null) {
            ForgeCard(Modifier.fillMaxWidth()) {
                ForgeStateLine(if (answer == null) ForgeShown.Loading(4) else ForgeShown.Failed { answer = null; again++ })
            }
            return@ForgePlainPage
        }
        // The page's blocks stand in the core for both phones (`MovementCheckPageBlock`): no else here, so that none is left out.
        MovementCheckPageBlock.entries.forEach { block ->
            when (block) {
                MovementCheckPageBlock.Start -> {
                    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
                        StudioPhotoImage(page.optJSONArray("tests").objects().firstOrNull()?.str("photo"),
                                         Modifier.fillMaxWidth().height(200.dp).clip(RoundedCornerShape(topStart = ForgeMetrics.cardRadius, topEnd = ForgeMetrics.cardRadius)))
                        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                            Text(page.str("due") ?: page.optString("intro"), style = Forge.type.body, color = Forge.colors.text)
                            Text(page.optString("care"), style = Forge.type.caption, color = Forge.colors.textSecondary)
                            PlanSolidButton(page.optString("start")) { testing = true }
                        }
                    }
                }
                MovementCheckPageBlock.Suggestion -> {
                    page.optJSONObject("suggestion")?.let { fits ->
                        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                            PlanHeading(page.optString("suggestionTitle"))
                            MovementTile(fits, 148.dp, Modifier.fillMaxWidth()) { ProgrammeAsked.id = fits.optString("id"); onOpen(MoreDest.Programmes) }
                        }
                    }
                }
                MovementCheckPageBlock.Last -> {
                    page.str("last")?.let { last ->
                        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text(last, Modifier.weight(1f).semantics { heading() }, style = Forge.type.title2, color = Forge.colors.text)
                                IconButton(onClick = { deleting = true }) {
                                    Icon(studioSymbol("trash"), StudioText.t("Delete"), tint = Forge.colors.textSecondary)
                                }
                            }
                            ForgeCard(Modifier.fillMaxWidth()) {
                                Column(verticalArrangement = Arrangement.spacedBy(16.dp)) { page.optJSONArray("rows").objects().forEach { ResultRow(it) } }
                            }
                            if (notDeleted) Text(StudioText.t("This could not be saved. Please try again."), style = Forge.type.caption, color = Forge.colors.text)
                        }
                    }
                }
            }
        }
    }
    val page = answer?.json
    if (deleting) AlertDialog(
        onDismissRequest = { deleting = false },
        title = { Text(StudioText.t("Delete")) },
        text = { Text(page?.str("last").orEmpty()) },
        confirmButton = {
            TextButton(onClick = {
                deleting = false
                val day = page?.str("lastDay")
                if (day != null) scope.launch {
                    val out = CoreMovement.deleteCheck(context, day)
                    notDeleted = !out.ok
                    if (out.ok) answer = out
                }
            }) { Text(StudioText.t("Delete")) }
        },
        dismissButton = { TextButton(onClick = { deleting = false }) { Text(StudioText.t("Cancel")) } })
    if (testing && page != null) ForgeOverlayPage(onDismiss = { testing = false }) {
        ForgeSceneBackdrop(ForgeBackdrop.Canvas) {
            CheckRun(page, onClose = { testing = false }, onKept = { answer = it; testing = false })
        }
    }
}

@Composable
private fun ResultRow(row: JSONObject) {
    Column(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(row.optString("title"), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
        row.optJSONArray("values").objects().forEach { v ->
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(v.str("side").orEmpty(), style = Forge.type.caption, color = Forge.colors.textSecondary, modifier = Modifier.weight(1f))
                Text(v.optString("text"), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
            }
            v.str("change")?.let { Text(it, style = Forge.type.caption, color = Forge.colors.textSecondary) }
        }
        row.str("note")?.let { Text(it, style = Forge.type.caption, color = Forge.colors.textSecondary) }
    }
}

private data class TestAnswer(val left: Double? = null, val right: Double? = null, val hurt: Boolean = false)

private val TestAnswersSaver = Saver<Map<String, TestAnswer>, String>(
    save = { answers ->
        val all = JSONObject()
        answers.forEach { (id, a) -> all.put(id, JSONObject().putOpt("left", a.left).putOpt("right", a.right).put("hurt", a.hurt)) }
        all.toString()
    },
    restore = { text ->
        val all = JSONObject(text)
        all.keys().asSequence().associateWith { id ->
            val a = all.getJSONObject(id)
            TestAnswer(if (a.has("left")) a.getDouble("left") else null, if (a.has("right")) a.getDouble("right") else null, a.optBoolean("hurt"))
        }
    })

/** The four tests, one after the other. Nothing is written before the last one, and a test can be left out. */
@Composable
private fun CheckRun(page: JSONObject, onClose: () -> Unit, onKept: (CoreAnswer) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val tests = remember(page) { page.optJSONArray("tests").objects() }
    // The phone lies aside while someone measures: what was entered outlives the app being put away by the system.
    var place by rememberSaveable { mutableIntStateOf(0) }
    var answers by rememberSaveable(stateSaver = TestAnswersSaver) { mutableStateOf<Map<String, TestAnswer>>(emptyMap()) }
    var saving by remember { mutableStateOf(false) }
    var notSaved by remember { mutableStateOf(false) }
    val test = tests.getOrNull(place)
    if (test == null) { LaunchedEffect(Unit) { onClose() }; return }
    val id = test.optString("id")
    val perSide = test.optBoolean("perSide")
    val given = answers[id] ?: TestAnswer()
    fun complete(t: JSONObject, a: TestAnswer): Boolean = a.hurt || (a.left != null && (!t.optBoolean("perSide") || a.right != null))
    val done = tests.filter { t -> answers[t.optString("id")]?.let { complete(t, it) } == true }
    val isLast = place == tests.lastIndex
    fun change(next: TestAnswer) { answers = answers + (id to next); notSaved = false }
    BackHandler { if (place > 0) place-- else onClose() }

    ForgePlainPage("${place + 1} / ${tests.size}", { if (place > 0) place-- else onClose() }) {
        StudioPhotoImage(test.str("photo"), Modifier.fillMaxWidth().height(240.dp).clip(RoundedCornerShape(ForgeMetrics.cardRadius)))
        Text(test.optString("title"), Modifier.semantics { heading() }, style = Forge.type.title1, color = Forge.colors.text)
        val steps = test.optJSONArray("steps")
        for (i in 0 until (steps?.length() ?: 0)) MovementStep(i + 1, steps?.optString(i).orEmpty())
        if (!given.hurt) ForgeCard(Modifier.fillMaxWidth()) {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(test.optString("question"), style = Forge.type.headline, color = Forge.colors.text)
                val starts = test.optJSONArray("starts")
                TestSide(test, if (perSide) page.optString("left") else null, given.left, starts?.optDouble(0, 10.0) ?: 10.0, page.optDouble("step", 0.5)) { change(given.copy(left = it)) }
                if (perSide) TestSide(test, page.optString("right"), given.right, starts?.optDouble(1, 10.0) ?: 10.0, page.optDouble("step", 0.5)) { change(given.copy(right = it)) }
            }
        }
        PrivateChip(page.optString("hurts"), given.hurt, Forge.colors.trainingAccent) { change(given.copy(hurt = !given.hurt)) }
        if (given.hurt) Text(page.optString("hurtLine"), style = Forge.type.caption, color = Forge.colors.textSecondary)
        if (notSaved) Text(StudioText.t("This could not be saved. Please try again."), style = Forge.type.caption, color = Forge.colors.text)
        val label = when {
            isLast && done.isEmpty() -> "Close"
            isLast -> "Save"
            complete(test, given) -> "Next"
            else -> "Skip"
        }
        PlanSolidButton(StudioText.t(label), busy = saving) {
            if (!isLast) place++
            else if (done.isEmpty()) onClose()
            else scope.launch {
                saving = true
                val results = done.mapNotNull { t ->
                    val key = t.optString("id")
                    answers[key]?.let { CoreAsk.args("test" to key, "left" to it.left, "right" to it.right, "hurt" to it.hurt) }
                }
                val out = CoreMovement.keepCheck(context, results)
                saving = false
                if (out.ok) onKept(out) else notSaved = true
            }
        }
    }
}

/** One side of a test: a ruler value in the wearer's unit, or one of three descriptions. */
@Composable
private fun TestSide(test: JSONObject, name: String?, value: Double?, start: Double, step: Double, onSet: (Double) -> Unit) {
    val levels = test.optJSONArray("levels")
    if (levels != null && levels.length() > 0) {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (name != null) Text(name, style = Forge.type.body, color = Forge.colors.textSecondary)
            PrivateChips((0 until levels.length()).map { "${it + 1}" to levels.optString(it) }, value?.toInt()?.toString(), Forge.colors.trainingAccent) { it?.toDoubleOrNull()?.let(onSet) }
        }
        return
    }
    val context = LocalContext.current
    val text = value?.let { UnitFormatter.lengthText(it, UnitPrefs.system(context)) }
    val lowest = test.optDouble("lowest", 0.0)
    val highest = test.optDouble("highest", 40.0)
    val said = listOfNotNull(test.str("question"), name).joinToString(" ")
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Column(Modifier.weight(1f).semantics(mergeDescendants = true) { contentDescription = said; stateDescription = text.orEmpty() }) {
            if (name != null) Text(name, style = Forge.type.caption, color = Forge.colors.textSecondary)
            Text(text ?: "?", style = Forge.type.title2, color = if (text == null) Forge.colors.textSecondary else Forge.colors.text)
        }
        // The first tap takes the starting value, the ones after it move it; holding runs on.
        RulerButton(Icons.Rounded.Remove, StudioText.t("Less")) { onSet(value?.let { (it - step).coerceAtLeast(lowest) } ?: start) }
        RulerButton(Icons.Rounded.Add, StudioText.t("More")) { onSet(value?.let { (it + step).coerceAtMost(highest) } ?: start) }
    }
}

@Composable
private fun RulerButton(icon: ImageVector, label: String, onStep: () -> Unit) {
    val step by rememberUpdatedState(onStep)
    val source = remember { MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    var ran by remember { mutableStateOf(false) }
    LaunchedEffect(pressed) {
        if (pressed) {
            ran = false
            delay(450)
            ran = true
            while (true) { step(); delay(90) }
        }
    }
    Box(Modifier.size(48.dp).clip(CircleShape).background(Forge.colors.inset)
            // Lifting the finger after a run is no further step.
            .clickable(source, LocalIndication.current, role = Role.Button) { if (ran) ran = false else step() }
            .semantics { contentDescription = label },
        contentAlignment = Alignment.Center) {
        Icon(icon, null, tint = Forge.colors.text)
    }
}
