package com.noop.ui.forge

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.CheckCircle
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.core.CoreAnswer
import com.noop.core.CoreRecords
import com.noop.core.CoreStudio.objects
import com.noop.core.CoreStudio.str
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import com.noop.ui.forge.studio.StudioMeterBar
import com.noop.ui.forge.studio.StudioPhotoHeader
import com.noop.ui.forge.studio.StudioPhotoImage
import com.noop.ui.forge.studio.studioPhoto
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.json.JSONObject

/**
 * The skill ladders (iOS `ForgeSkillLaddersPage`): the one worked on stands open with its photo and its steps, the others below as
 * rows. What moves a step on are the logged sets; the page only says where they stand.
 *
 * Analysis migration required: no.
 */
@Composable
internal fun ForgeSkillLaddersPage(@Suppress("UNUSED_PARAMETER") viewModel: AppViewModel, onBack: () -> Unit, @Suppress("UNUSED_PARAMETER") onOpen: (MoreDest) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val select = LocalForgeTabSelect.current
    val key = rememberDataKey("strength")
    val demo = planDemo(context, "demo_skills")
    var again by remember { mutableIntStateOf(0) }
    var answer by remember { mutableStateOf<CoreAnswer?>(null) }
    var chosen by rememberSaveable { mutableStateOf<String?>(null) }
    var placing by remember { mutableStateOf<JSONObject?>(null) }
    var starting by remember { mutableStateOf(false) }
    var notStarted by remember { mutableStateOf(false) }
    LaunchedEffect(key, again) { CoreRecords.ladders(context, demo).let { if (it.ok || answer?.ok != true) answer = it } }

    fun start(id: String) {
        if (starting) return
        scope.launch {
            starting = true
            notStarted = false
            val routine = CoreRecords.startStep(context, id, demo).json?.str("routineId")
            if (routine != null && startPreparedRoutine(context, routine)) { onBack(); ForgeDesign.openTraining = "session"; select(ForgeTab.Training) }
            else notStarted = true
            starting = false
        }
    }

    ForgePlainPage(MoreDest.SkillLadders.pageTitle(), onBack) {
        val page = answer?.json
        if (page == null) {
            ForgeCard(Modifier.fillMaxWidth()) {
                ForgeStateLine(if (answer == null) ForgeShown.Loading(5) else ForgeShown.Failed { answer = null; again++ })
            }
            return@ForgePlainPage
        }
        val ladders = page.optJSONArray("ladders").objects()
        val open = ladders.firstOrNull { it.optString("id") == chosen } ?: ladders.firstOrNull() ?: return@ForgePlainPage
        // The page's blocks stand in the core for both phones (`SkillLaddersPageBlock`): no else here, so that none is left out.
        SkillLaddersPageBlock.entries.forEach { block ->
            when (block) {
                SkillLaddersPageBlock.Intro -> {
                    Text(page.optString("intro"), style = Forge.type.body, color = Forge.colors.textSecondary)
                }
                SkillLaddersPageBlock.Current -> {
                    Ladder(open, page, starting, notStarted, onStart = { start(open.optString("id")) }, onAdd = { placing = open })
                }
                SkillLaddersPageBlock.Others -> {
                    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                        ladders.filter { it !== open }.forEach { other -> LadderRow(other) { notStarted = false; chosen = other.optString("id") } }
                    }
                }
                SkillLaddersPageBlock.Pace -> {
                    Text(page.optString("pace"), style = Forge.type.caption, color = Forge.colors.textSecondary)
                }
            }
        }
        placing?.let { ladder -> PlaceSheet(ladder, page, demo) { placing = null } }
    }
}

@Composable
private fun Ladder(c: JSONObject, page: JSONObject, starting: Boolean, notStarted: Boolean, onStart: () -> Unit, onAdd: () -> Unit) {
    val steps = c.optJSONArray("steps").objects()
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        Column {
            val photo = "skillPhoto_" + c.optString("photo")
            val line = listOfNotNull(c.str("line"), c.str("since")).joinToString(" · ")
            // Without its photo the card stays a plain raised card.
            if (studioPhoto(photo) == 0) Column(Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 16.dp).semantics(mergeDescendants = true) { heading() },
                                                verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(c.optString("name"), style = Forge.type.title1.copy(fontWeight = FontWeight.Bold), color = Forge.colors.text)
                Text(line, style = Forge.type.subhead, color = Forge.colors.textSecondary)
            } else StudioPhotoHeader(photo = photo, title = c.optString("name"), eyebrow = line, height = 240.dp,
                              modifier = Modifier.clip(RoundedCornerShape(topStart = ForgeMetrics.cardRadius, topEnd = ForgeMetrics.cardRadius)))
            Column(Modifier.padding(16.dp)) {
                steps.forEachIndexed { n, step -> StepRow(step, last = n == steps.lastIndex, now = page.optString("now")) }
                if (!c.optBoolean("reached")) {
                    PlanSolidButton(page.optString("train"), "play.fill", busy = starting, onClick = onStart)
                    if (notStarted) Text(StudioText.t("This could not be started. Please try again."), Modifier.padding(top = 4.dp), style = Forge.type.caption, color = Forge.colors.text)
                    Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) { ForgeTextAction(page.optString("add"), Forge.colors.trainingAccent, onAdd) }
                }
            }
        }
    }
}

/** One step on the rail: done, now or later. The step of now says how it is passed. */
@Composable
private fun StepRow(step: JSONObject, last: Boolean, now: String) {
    val colors = Forge.colors
    val stands = step.optString("stands")
    val said = when (stands) { "done" -> StudioText.t("Done"); "now" -> now; else -> "" }
    Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min).semantics(mergeDescendants = true) { stateDescription = said },
        horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Column(Modifier.fillMaxHeight().width(28.dp).clearAndSetSemantics {}, horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
            when (stands) {
                "done" -> Box(Modifier.size(28.dp).background(colors.trainingFill, CircleShape), contentAlignment = Alignment.Center) {
                    Icon(Icons.Rounded.Check, null, tint = colors.onTrainingAccent, modifier = Modifier.size(18.dp))
                }
                else -> Box(Modifier.size(28.dp).border(2.dp, if (stands == "now") colors.trainingAccent else colors.divider, CircleShape), contentAlignment = Alignment.Center) {
                    Text(step.optInt("number").toString(), style = Forge.type.footnote.copy(fontWeight = FontWeight.Bold), color = if (stands == "now") colors.text else colors.textSecondary)
                }
            }
            if (!last) Box(Modifier.width(2.dp).weight(1f).background(if (stands == "done") colors.trainingFill else colors.divider))
        }
        Column(Modifier.weight(1f).padding(top = 3.dp, bottom = if (last) 8.dp else 16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(step.optString("name"), style = if (stands == "now") Forge.type.headline else Forge.type.subhead.copy(fontWeight = FontWeight.Medium),
                 color = if (stands == "later") colors.textSecondary else colors.text)
            if (stands == "now") {
                Text(step.optString("mark"), style = Forge.type.body, color = colors.text)
                step.str("state")?.let { state ->
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        val needed = step.optInt("needed")
                        if (needed > 1) Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                            repeat(needed) { n -> Box(Modifier.size(8.dp).background(if (n < step.optInt("days")) colors.trainingAccent else colors.inset, CircleShape)) }
                        }
                        Text(state, style = Forge.type.caption, color = colors.textSecondary)
                    }
                }
            }
        }
    }
}

@Composable
private fun LadderRow(c: JSONObject, onClick: () -> Unit) {
    val reached = c.optBoolean("reached")
    ForgeCard(Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onClick), contentPadding = 10.dp) {
        Row(Modifier.semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            val photo = "skillPhoto_" + c.optString("photo")
            if (studioPhoto(photo) != 0) StudioPhotoImage(photo, Modifier.size(96.dp, 76.dp).clip(RoundedCornerShape(ForgeMetrics.tileRadius)))
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(c.optString("name"), style = Forge.type.headline, color = Forge.colors.text)
                Text(if (reached) c.optString("line") else c.optString("line") + " · " + c.optString("nowName"), style = Forge.type.caption, color = Forge.colors.textSecondary, maxLines = 2)
                if (c.optBoolean("started") && !reached) StudioMeterBar(c.optDouble("share"), Forge.colors.trainingAccent, Modifier.padding(top = 2.dp), height = 6.dp)
            }
            if (reached) Icon(Icons.Rounded.CheckCircle, null, tint = Forge.colors.goodInk, modifier = Modifier.size(22.dp))
        }
    }
}

/** Which of the wearer's own workouts takes the step. */
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
private fun PlaceSheet(ladder: JSONObject, page: JSONObject, demo: String?, onDismiss: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val id = ladder.optString("id")
    var workouts by remember { mutableStateOf<List<JSONObject>?>(null) }
    var failed by remember { mutableStateOf(false) }
    var saving by remember { mutableStateOf(false) }
    suspend fun read() { workouts = CoreRecords.workouts(context, id, demo).rows.objects() }
    LaunchedEffect(id) { read() }
    ForgeBottomSheet(onDismissRequest = onDismiss) {
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).navigationBarsPadding().padding(horizontal = ForgeMetrics.gutter).padding(bottom = 24.dp),
               verticalArrangement = Arrangement.spacedBy(16.dp)) {
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                PlanHeading(page.optString("pick"))
                Text(ladder.optString("nowName"), style = Forge.type.body, color = Forge.colors.textSecondary)
            }
            val rows = workouts
            if (rows != null && rows.isEmpty()) Text(page.optString("noWorkout"), style = Forge.type.body, color = Forge.colors.text)
            else if (rows != null) ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
                Column {
                    rows.forEachIndexed { i, w ->
                        if (i > 0) RecordHairline()
                        val has = w.optBoolean("has")
                        Row(Modifier.fillMaxWidth().heightIn(min = 52.dp).clickable(enabled = !has && !saving, role = Role.Button) {
                                scope.launch {
                                    saving = true
                                    failed = !CoreRecords.add(context, id, w.optString("id"), demo).ok
                                    saving = false
                                    if (!failed) { read(); delay(600); onDismiss() }
                                }
                            }.padding(horizontal = 16.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                            Text(w.optString("title"), Modifier.weight(1f), style = Forge.type.body, color = if (has) Forge.colors.textSecondary else Forge.colors.text)
                            Icon(if (has) Icons.Rounded.Check else Icons.Rounded.Add, contentDescription = if (has) StudioText.t("Done") else null,
                                 tint = if (has) Forge.colors.goodInk else Forge.colors.trainingAccent, modifier = Modifier.size(20.dp))
                        }
                    }
                }
            }
            if (failed) Text(StudioText.t("Not saved. Try again."), style = Forge.type.caption, color = ForgeTokens.StrandPalette.statusWarningForeground.resolve())
        }
    }
}
