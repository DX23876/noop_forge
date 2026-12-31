package com.noop.ui.forge

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Image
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
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.FitnessCenter
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.noop.core.CoreAnswer
import com.noop.core.CoreMovement
import com.noop.core.CorePlans
import com.noop.core.CoreStudio.objects
import com.noop.core.CoreStudio.str
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import com.noop.ui.forge.studio.StudioGuidedSessionView
import com.noop.ui.forge.studio.StudioPhotoHeader
import com.noop.ui.forge.studio.StudioPhotoImage
import com.noop.ui.forge.studio.studioOnPhoto
import com.noop.ui.forge.studio.studioOnPhotoSecondary
import com.noop.ui.forge.studio.studioSymbol
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

/** What the pages of the programmes tell each other. */
internal object ProgrammeAsked {
    /** The programme the page opens on, where something else than its list asked for it: today's row, the movement check. */
    var id: String? = null
    /** Counts written weekdays and played programmes, so the Training tab under these pages reads today's rows again. */
    var kept by mutableIntStateOf(0)
}

private fun JSONArray?.holds(value: String): Boolean = this != null && (0 until length()).any { optString(it) == value }

/**
 * Every ready programme in one place (iOS `ForgeProgrammesPage`): mobility, stretching and core to play at once, and the strength
 * plans to follow.
 *
 * Analysis migration required: no.
 */
@Composable
internal fun ForgeProgrammesPage(viewModel: AppViewModel, onBack: () -> Unit, onOpen: (MoreDest) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val select = LocalForgeTabSelect.current
    // Asked for from elsewhere, closing it leaves the page; opened from the list, it goes back to the list.
    val asked by rememberSaveable { mutableStateOf(ProgrammeAsked.id.also { ProgrammeAsked.id = null }) }
    var opened by rememberSaveable { mutableStateOf<String?>(asked) }
    var answer by remember { mutableStateOf<CoreAnswer?>(null) }
    var again by remember { mutableIntStateOf(0) }
    var kind by rememberSaveable { mutableStateOf("") }
    var length by rememberSaveable { mutableStateOf("any") }
    var saving by remember { mutableStateOf<String?>(null) }
    var notSaved by remember { mutableStateOf(false) }

    val shown = opened
    if (shown != null) {
        val close: () -> Unit = { if (asked != null) onBack() else opened = null }
        BackHandler { close() }
        ProgrammePage(shown, viewModel, close)
        return
    }
    LaunchedEffect(again) { CoreMovement.page(context, planDemo(context, "demo_movement")).let { if (it.ok || answer?.ok != true) answer = it } }

    ForgePlainPage(MoreDest.Programmes.pageTitle(), onBack) {
        val page = answer?.json
        if (page == null) {
            ForgeCard(Modifier.fillMaxWidth()) {
                ForgeStateLine(if (answer == null) ForgeShown.Loading(4) else ForgeShown.Failed { answer = null; again++ })
            }
            return@ForgePlainPage
        }
        val kinds = page.optJSONArray("kinds").objects().map { it.optString("id") to it.optString("title") }
        val cards = page.optJSONArray("cards").objects().filter { (kind.isEmpty() || it.optString("kind") == kind) && it.optJSONArray("lengths").holds(length) }
        val showsStrength = (kind.isEmpty() || kind == "strength") && page.optJSONArray("strengthLengths").holds(length)
        // What fits and the check stand only while nothing is narrowed down.
        val whole = kind.isEmpty() && length == "any"
        val perRow = if (LocalDensity.current.fontScale > 1.5f) 1 else 2
        // The page's blocks stand in the core for both phones (`ProgrammesPageBlock`): no else here, so that none is left out.
        ProgrammesPageBlock.entries.forEach { block ->
            when (block) {
                ProgrammesPageBlock.Choices -> {
                    Column {
                        WaysChips(StudioText.t("Kind"), kinds, kind, training = true) { kind = it }
                        WaysChips(StudioText.t("Length"), page.optJSONArray("lengths").objects().map { it.optString("id") to it.optString("title") }, length, training = true) { length = it }
                    }
                }
                ProgrammesPageBlock.Suggestion -> {
                    if (whole) page.optJSONObject("suggestion")?.let { fits ->
                        Section(page.optString("suggestionTitle")) { MovementTile(fits, 168.dp, Modifier.fillMaxWidth()) { opened = fits.optString("id") } }
                    }
                }
                ProgrammesPageBlock.Check -> {
                    if (whole) {
                        ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
                            TrainingGroupRow(MoreDest.MovementCheck.icon, Forge.colors.trainingAccent, page.optString("checkTitle"), page.optString("checkLine"), false) {
                                onOpen(MoreDest.MovementCheck)
                            }
                        }
                    }
                }
                ProgrammesPageBlock.Kinds -> {
                    kinds.forEach { (id, title) ->
                        val group = cards.filter { it.optString("kind") == id }
                        if (group.isNotEmpty()) Section(title) {
                            group.chunked(perRow).forEach { row ->
                                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                                    row.forEach { card -> MovementTile(card, 148.dp, Modifier.weight(1f)) { opened = card.optString("id") } }
                                    if (row.size < perRow) Box(Modifier.weight(1f))
                                }
                            }
                        }
                    }
                }
                ProgrammesPageBlock.Strength -> {
                    if (showsStrength) Section(kinds.firstOrNull { it.first == "strength" }?.second.orEmpty()) {
                        ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
                            page.optJSONArray("strength").objects().forEachIndexed { i, plan ->
                                TrainingGroupRow(Icons.Rounded.FitnessCenter, Forge.colors.trainingAccent, plan.optString("title"),
                                                 plan.optString("line") + "\n" + plan.optString("summary"), i > 0) {
                                    if (saving == null) scope.launch {
                                        saving = plan.optString("id")
                                        notSaved = false
                                        // Written as a resting plan and opened, as the list of ready-made plans does.
                                        val made = core(context) { CorePlans.useTemplate(plan.optString("id"), TrainingStepPrefs.weightIncrementKg(context)) }
                                        saving = null
                                        if (made == null) notSaved = true
                                        else { onBack(); ForgeDesign.openTraining = "plan:$made"; select(ForgeTab.Training) }
                                    }
                                }
                            }
                        }
                        if (notSaved) Text(StudioText.t("The plan could not be saved."), style = Forge.type.caption, color = Forge.colors.text)
                        Text(StudioText.t("A plan you pick here rests until you follow it, and everything in it can be edited."),
                             style = Forge.type.caption, color = Forge.colors.textSecondary)
                    }
                }
                ProgrammesPageBlock.Nothing -> {
                    if (cards.isEmpty() && !showsStrength) ForgeQuietText(page.optString("nothing"))
                }
            }
        }
    }
}

@Composable
private fun Section(title: String, content: @Composable () -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        PlanHeading(title)
        content()
    }
}

/** A programme as its photo with the name and the minutes on it. */
@Composable
internal fun MovementTile(card: JSONObject, height: Dp, modifier: Modifier = Modifier, onClick: () -> Unit) {
    Box(modifier.heightIn(min = height).clip(RoundedCornerShape(ForgeMetrics.cardRadius)).clickable(role = Role.Button, onClick = onClick)
            .semantics(mergeDescendants = true) {}) {
        StudioPhotoImage(card.optString("photo"), Modifier.matchParentSize())
        Box(Modifier.matchParentSize().background(Brush.verticalGradient(0.25f to ForgePhoto.shade.copy(alpha = 0f), 1f to ForgePhoto.shade.copy(alpha = 0.8f))))
        Column(Modifier.align(Alignment.BottomStart).padding(12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(card.optString("title"), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = studioOnPhoto)
            Text(card.optString("line"), style = Forge.type.caption, color = studioOnPhotoSecondary)
        }
    }
}

/** One programme (iOS `ForgeProgrammePage`): its photo, the start, its exercises and the weekdays it is kept on. */
@Composable
private fun ProgrammePage(id: String, viewModel: AppViewModel, onBack: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val demo = remember { planDemo(context, "demo_movement") }
    var answer by remember(id) { mutableStateOf<CoreAnswer?>(null) }
    var again by remember { mutableIntStateOf(0) }
    // The weekdays as tapped, while they are being written.
    var days by remember(id) { mutableStateOf<Set<Int>?>(null) }
    var writing by remember { mutableStateOf<kotlinx.coroutines.Job?>(null) }
    var notSaved by remember { mutableStateOf(false) }
    var guided by remember { mutableStateOf<JSONObject?>(null) }
    var saved by remember { mutableStateOf(false) }
    var drill by remember { mutableStateOf<JSONObject?>(null) }
    LaunchedEffect(id, again) { CoreMovement.detail(context, id, demo).let { if (it.ok || answer?.ok != true) answer = it } }

    val detail = answer?.json?.optJSONObject("detail")
    val card = detail?.optJSONObject("card")
    ForgePlainPage(card?.optString("title").orEmpty(), onBack) {
        if (detail == null || card == null) {
            ForgeCard(Modifier.fillMaxWidth()) {
                ForgeStateLine(if (answer == null) ForgeShown.Loading(4) else ForgeShown.Failed { answer = null; again++ })
            }
            return@ForgePlainPage
        }
        if (saved) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Icon(studioSymbol("checkmark.circle"), null, tint = Forge.colors.text)
            Text(StudioText.t("Saved with your workouts."), style = Forge.type.body, color = Forge.colors.text)
        }
        ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
            StudioPhotoHeader(photo = card.optString("photo"), title = card.optString("title"), eyebrow = card.str("line"), height = 240.dp,
                              modifier = Modifier.clip(RoundedCornerShape(topStart = ForgeMetrics.cardRadius, topEnd = ForgeMetrics.cardRadius)))
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(card.optString("summary"), style = Forge.type.body, color = Forge.colors.text)
                Text(listOfNotNull(detail.str("needs"), detail.str("care")).joinToString(" "), style = Forge.type.caption, color = Forge.colors.textSecondary)
                PlanSolidButton(detail.optString("start"), "play.fill") {
                    saved = false
                    guided = JSONObject().put("session", answer?.json?.optJSONObject("session"))
                }
            }
        }
        Section(detail.optString("exercises")) {
            ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
                detail.optJSONArray("drills").objects().forEach { one -> DrillRow(one) { drill = one } }
            }
        }
        val chosen = days ?: detail.optJSONArray("weekdays").objects().filter { it.optBoolean("isOn") }.map { it.optInt("id") }.toSet()
        ForgeCard(Modifier.fillMaxWidth()) {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                PlanHeading(detail.optString("daysTitle"))
                PlanChipGrid(detail.optJSONArray("weekdays").objects(), 4) { day, modifier ->
                    val number = day.optInt("id")
                    PlanChip(day.optString("short"), number in chosen, modifier, name = day.optString("name")) {
                        val next = if (number in chosen) chosen - number else chosen + number
                        val before = writing
                        days = next
                        notSaved = false
                        // One after the other: a quick second tap must not be overtaken by the first.
                        // Leaving the page must not drop it.
                        writing = scope.launch(NonCancellable) {
                            before?.join()
                            if (CoreMovement.keep(context, id, next.sorted()).ok) ProgrammeAsked.kept++
                            else { notSaved = true; days = null; again++ }
                        }
                    }
                }
                Text(detail.optString("daysNote"), style = Forge.type.caption, color = Forge.colors.textSecondary)
                if (notSaved) Text(StudioText.t("The plan could not be saved."), style = Forge.type.caption, color = Forge.colors.text)
            }
        }
    }
    drill?.let { one -> DrillPage(one) { drill = null } }
    guided?.let { script ->
        val close: () -> Unit = { guided = null }
        ForgeOverlayPage(onDismiss = close) {
            BackHandler { close() }
            StudioGuidedSessionView(script = script, heartRate = { viewModel.bpm.value },
                                    onFinish = { out -> if (out.optBoolean("recorded")) { saved = true; ProgrammeAsked.kept++ }; close() })
        }
    }
}

@Composable
private fun DrillRow(drill: JSONObject, onClick: () -> Unit) {
    val still = rememberExerciseStill(drill.optString("id"), 156)
    Row(Modifier.fillMaxWidth().heightIn(min = 68.dp).clickable(role = Role.Button, onClick = onClick).semantics(mergeDescendants = true) {}
            .padding(horizontal = 16.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Box(Modifier.size(52.dp).clip(RoundedCornerShape(ForgeMetrics.innerRadius)).background(Forge.colors.inset)) {
            still?.let { Image(it, contentDescription = null, modifier = Modifier.matchParentSize()) }
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(drill.optString("name"), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
            Text(drill.optString("dose"), style = Forge.type.caption, color = Forge.colors.textSecondary)
        }
        Icon(studioSymbol("chevron.right"), null, tint = Forge.colors.textSecondary, modifier = Modifier.size(16.dp))
    }
}

/** How one exercise goes (iOS `MovementDrillSheet`): the figure to turn and the steps. */
@Composable
private fun DrillPage(drill: JSONObject, onClose: () -> Unit) {
    val id = drill.optString("id")
    val name = drill.optString("name")
    ForgeOverlayPage(onDismiss = onClose) {
        BackHandler { onClose() }
        ForgeSceneBackdrop(ForgeBackdrop.Canvas) {
            val context = LocalContext.current
            var figure by remember(id) { mutableStateOf<String?>(null) }
            LaunchedEffect(id) { figure = withContext(Dispatchers.IO) { Exercise3DCatalog.animation(context, id) } }
            ForgePlainPage(name, onClose) {
                figure?.let { Exercise3DCard(it, name, height = 300.dp, otherwise = {}) }
                Text(drill.optString("dose"), style = Forge.type.subhead, color = Forge.colors.textSecondary)
                val steps = drill.optJSONArray("steps")
                for (i in 0 until (steps?.length() ?: 0)) MovementStep(i + 1, steps?.optString(i).orEmpty())
                ExerciseReportButton(id, name)
            }
        }
    }
}

/** One numbered step. */
@Composable
internal fun MovementStep(number: Int, text: String) {
    Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(number.toString(), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.textSecondary,
             modifier = Modifier.widthIn(min = 20.dp))
        Text(text, style = Forge.type.body, color = Forge.colors.text, modifier = Modifier.weight(1f))
    }
}

/** The programmes kept for today, on the Training tab under the start button. Nothing while there are none. */
@Composable
internal fun MovementTodayRows() {
    val ready = pageReady("programmes")
    val context = LocalContext.current
    val open = LocalForgeOpenDest.current ?: return
    val key = rememberDataKey("workouts")
    var rows by remember { mutableStateOf<List<JSONObject>>(emptyList()) }
    LaunchedEffect(ready, key, ProgrammeAsked.kept, java.time.LocalDate.now()) {
        if (ready) CoreMovement.today(context, planDemo(context, "demo_movement")).json?.let { rows = it.optJSONArray("rows").objects() }
    }
    if (rows.isEmpty()) return
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        rows.forEachIndexed { i, row ->
            TrainingGroupRow(MoreDest.Programmes.icon, Forge.colors.trainingAccent, row.optString("title"), row.optString("line"), i > 0) {
                ProgrammeAsked.id = row.optString("id")
                open(MoreDest.Programmes)
            }
        }
    }
}
