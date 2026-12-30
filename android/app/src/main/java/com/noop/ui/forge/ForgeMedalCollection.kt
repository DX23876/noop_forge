package com.noop.ui.forge

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.foundation.Image
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.BottomSheetDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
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
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.CoreMedals
import com.noop.core.StudioText
import com.noop.ui.legibleText
import com.noop.ui.rememberReduceMotion
import kotlinx.coroutines.launch
import kotlin.math.cos
import kotlin.math.roundToInt

/** The rendered frames by name, one per area and two of their own: five looks from the front, then the same five from behind. */
private val FRAMES = mapOf(
    "strength" to intArrayOf(R.drawable.medal_strength_1, R.drawable.medal_strength_2, R.drawable.medal_strength_3, R.drawable.medal_strength_4, R.drawable.medal_strength_5, R.drawable.medal_strength_1_back, R.drawable.medal_strength_2_back, R.drawable.medal_strength_3_back, R.drawable.medal_strength_4_back, R.drawable.medal_strength_5_back),
    "endurance" to intArrayOf(R.drawable.medal_endurance_1, R.drawable.medal_endurance_2, R.drawable.medal_endurance_3, R.drawable.medal_endurance_4, R.drawable.medal_endurance_5, R.drawable.medal_endurance_1_back, R.drawable.medal_endurance_2_back, R.drawable.medal_endurance_3_back, R.drawable.medal_endurance_4_back, R.drawable.medal_endurance_5_back),
    "everyday" to intArrayOf(R.drawable.medal_everyday_1, R.drawable.medal_everyday_2, R.drawable.medal_everyday_3, R.drawable.medal_everyday_4, R.drawable.medal_everyday_5, R.drawable.medal_everyday_1_back, R.drawable.medal_everyday_2_back, R.drawable.medal_everyday_3_back, R.drawable.medal_everyday_4_back, R.drawable.medal_everyday_5_back),
    "sleep" to intArrayOf(R.drawable.medal_sleep_1, R.drawable.medal_sleep_2, R.drawable.medal_sleep_3, R.drawable.medal_sleep_4, R.drawable.medal_sleep_5, R.drawable.medal_sleep_1_back, R.drawable.medal_sleep_2_back, R.drawable.medal_sleep_3_back, R.drawable.medal_sleep_4_back, R.drawable.medal_sleep_5_back),
    "recovery" to intArrayOf(R.drawable.medal_recovery_1, R.drawable.medal_recovery_2, R.drawable.medal_recovery_3, R.drawable.medal_recovery_4, R.drawable.medal_recovery_5, R.drawable.medal_recovery_1_back, R.drawable.medal_recovery_2_back, R.drawable.medal_recovery_3_back, R.drawable.medal_recovery_4_back, R.drawable.medal_recovery_5_back),
    "nutrition" to intArrayOf(R.drawable.medal_nutrition_1, R.drawable.medal_nutrition_2, R.drawable.medal_nutrition_3, R.drawable.medal_nutrition_4, R.drawable.medal_nutrition_5, R.drawable.medal_nutrition_1_back, R.drawable.medal_nutrition_2_back, R.drawable.medal_nutrition_3_back, R.drawable.medal_nutrition_4_back, R.drawable.medal_nutrition_5_back),
    "goals" to intArrayOf(R.drawable.medal_goals_1, R.drawable.medal_goals_2, R.drawable.medal_goals_3, R.drawable.medal_goals_4, R.drawable.medal_goals_5, R.drawable.medal_goals_1_back, R.drawable.medal_goals_2_back, R.drawable.medal_goals_3_back, R.drawable.medal_goals_4_back, R.drawable.medal_goals_5_back),
    "special" to intArrayOf(R.drawable.medal_special_1, R.drawable.medal_special_2, R.drawable.medal_special_3, R.drawable.medal_special_4, R.drawable.medal_special_5, R.drawable.medal_special_1_back, R.drawable.medal_special_2_back, R.drawable.medal_special_3_back, R.drawable.medal_special_4_back, R.drawable.medal_special_5_back),
    "plate" to intArrayOf(R.drawable.medal_plate_1, R.drawable.medal_plate_2, R.drawable.medal_plate_3, R.drawable.medal_plate_4, R.drawable.medal_plate_5, R.drawable.medal_plate_1_back, R.drawable.medal_plate_2_back, R.drawable.medal_plate_3_back, R.drawable.medal_plate_4_back, R.drawable.medal_plate_5_back),
    "star" to intArrayOf(R.drawable.medal_star_1, R.drawable.medal_star_2, R.drawable.medal_star_3, R.drawable.medal_star_4, R.drawable.medal_star_5, R.drawable.medal_star_1_back, R.drawable.medal_star_2_back, R.drawable.medal_star_3_back, R.drawable.medal_star_4_back, R.drawable.medal_star_5_back),
)

private fun frame(name: String, stage: Int, back: Boolean): Int =
    (FRAMES[name] ?: FRAMES.getValue("special"))[stage.coerceIn(1, 5) - 1 + if (back) 5 else 0]

/**
 * The growing medals on Achievements (iOS `MedalCollectionView`): one per thing that adds up, by area, in the look of the highest step
 * reached. A tap opens the medal: it turns under the finger, and every step so far stands below it.
 *
 * Analysis migration required: no.
 */
@Composable
internal fun MedalCollection() {
    val context = LocalContext.current
    var medals by remember { mutableStateOf<CoreMedals.Collection?>(null) }
    var failed by remember { mutableStateOf(false) }
    var attempt by remember { mutableIntStateOf(0) }
    var open by remember { mutableStateOf<CoreMedals.Series?>(null) }
    LaunchedEffect(attempt, rememberDataKey("workouts", "strength")) {
        val read = CoreMedals.collection(CoreMedals.series(context))
        failed = read == null && medals == null
        if (read == null) return@LaunchedEffect
        medals = read
        // They stay marked as new for as long as this page is open.
        if (read.seenIds.isNotEmpty()) CoreMedals.seen(context, read.seenIds)
    }
    val shown = medals
    if (shown == null) {
        ForgeCard(Modifier.fillMaxWidth()) { ForgeStateLine(if (failed) ForgeShown.Failed { attempt++ } else ForgeShown.Loading(3)) }
        return
    }
    shown.areas.forEach { area ->
        GoalSectionHeader(area.title)
        ForgeCard(Modifier.fillMaxWidth()) {
            Column(verticalArrangement = Arrangement.spacedBy(20.dp)) {
                area.series.chunked(3).forEach { line ->
                    // As tall as the tallest: names of one and of two lines leave the lines below them level.
                    Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        line.forEach { MedalTile(it, line, Modifier.weight(1f).fillMaxHeight()) { open = it } }
                        repeat(3 - line.size) { Spacer(Modifier.weight(1f)) }
                    }
                }
            }
        }
    }
    open?.let { MedalSheet(it) { open = null } }
}

/** The next three medals on My goals (iOS `MedalsWithinReach`): how far each is, and the way to all of them. */
@Composable
internal fun MedalsWithinReach(onOpen: () -> Unit) {
    val context = LocalContext.current
    var medals by remember { mutableStateOf<CoreMedals.Collection?>(null) }
    LaunchedEffect(rememberDataKey("workouts", "strength")) { CoreMedals.collection(CoreMedals.series(context))?.let { medals = it } }
    val shown = medals ?: return
    GoalSectionHeader(StudioText.t("Next medals"))
    ForgeCard(Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onOpen)) {
        if (shown.near.isNotEmpty()) Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            shown.near.forEach { s ->
                Column(Modifier.weight(1f).fillMaxHeight().semantics(mergeDescendants = true) {}, horizontalAlignment = Alignment.CenterHorizontally,
                       verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    s.ahead?.let { MedalFace(s, it, earned = true, Modifier.widthIn(max = 88.dp)) }
                    MedalWords(s, shown.near, Modifier.weight(1f))
                    MedalBar(s.share, s.colours, 8.dp, Modifier.widthIn(max = 80.dp).fillMaxWidth())
                    Text(s.progress, style = Forge.type.footnote, color = Forge.colors.text, textAlign = TextAlign.Center, maxLines = 1)
                }
            }
        }
        Row(Modifier.fillMaxWidth().padding(top = 14.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(StudioText.t("All medals"), Modifier.weight(1f), style = Forge.type.subhead, color = Forge.colors.text)
            if (shown.newIds.isNotEmpty()) Text(StudioText.t("%lld new", shown.newIds.size), style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold),
                                                color = Forge.colors.trainingAccent.legibleText())
            Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = Forge.colors.textTertiary, modifier = Modifier.size(18.dp))
        }
    }
}

@Composable
private fun MedalTile(series: CoreMedals.Series, line: List<CoreMedals.Series>, modifier: Modifier, onOpen: () -> Unit) {
    val earned = series.steps.isNotEmpty()
    Column(modifier.clickable(role = Role.Button, onClick = onOpen).semantics(mergeDescendants = true) {},
           horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        (series.steps.firstOrNull() ?: series.ahead)?.let { MedalFace(series, it, earned, Modifier.widthIn(max = 104.dp)) }
        MedalWords(series, line, Modifier.weight(1f))
        if (series.steps.firstOrNull()?.isNew == true) {
            Text(StudioText.t("New"), style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.trainingAccent.legibleText())
        } else {
            Text(if (earned) series.have else series.next.orEmpty(), style = Forge.type.footnote, color = Forge.colors.textSecondary,
                 textAlign = TextAlign.Center)
        }
    }
}

/**
 * The medal's name and what it counts. A name is given the height of the tallest one in its row, so that the lines under it stand level.
 * With a weight it takes the height left over in its row.
 */
@Composable
private fun MedalWords(series: CoreMedals.Series, line: List<CoreMedals.Series>, modifier: Modifier) {
    Column(modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
        val style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold)
        Box(contentAlignment = Alignment.TopCenter) {
            line.forEach { Text(it.name, Modifier.alpha(0f).clearAndSetSemantics {}, style = style, textAlign = TextAlign.Center) }
            Text(series.name, style = style, color = Forge.colors.text, textAlign = TextAlign.Center)
        }
        Text(series.title, style = Forge.type.footnote, color = Forge.colors.textSecondary, textAlign = TextAlign.Center)
    }
}

/** The front of a medal: the rendered frame, in its glass the medal's own drawing with the number on it. Grey while it is still ahead. */
@Composable
internal fun MedalFace(series: CoreMedals.Series, step: CoreMedals.Step, earned: Boolean, modifier: Modifier = Modifier, colour: Float = if (earned) 1f else 0f) {
    BoxWithConstraints(modifier.fillMaxWidth().aspectRatio(1f).alpha(if (earned) 1f else 0.45f), contentAlignment = Alignment.Center) {
        val glass = maxWidth * step.glass
        val grey = if (colour >= 1f) null else ColorFilter.colorMatrix(ColorMatrix().apply { setToSaturation(colour) })
        Image(painterResource(frame(series.frame, step.stage, back = false)), contentDescription = null, modifier = Modifier.fillMaxSize(), colorFilter = grey)
        medalGlass(series.picture)?.let { Image(painterResource(it), contentDescription = null, modifier = Modifier.size(glass), colorFilter = grey) }
        Column(Modifier.width(glass * 0.66f).offset(y = glass * (if (step.unit == null) 0.21f else 0.2f)), horizontalAlignment = Alignment.CenterHorizontally) {
            // A long number takes a smaller size, so that it stays on one line.
            val size = glass * (0.27f * (4.2f / step.figure.length.coerceAtLeast(4)).coerceAtMost(1f))
            Text(step.figure, style = forgeFigureStyle(1f).copy(fontSize = size.asText(), lineHeight = (size * 1.1f).asText(), fontWeight = FontWeight.ExtraBold),
                 color = Forge.colors.onDark, maxLines = 1, softWrap = false)
            step.unit?.let {
                Text(it, style = Forge.type.footnote.copy(fontSize = (glass * 0.12f).asText(), lineHeight = (glass * 0.14f).asText(), fontWeight = FontWeight.Bold),
                     color = Forge.colors.onDarkSecondary, maxLines = 1)
            }
        }
    }
}

/** The medal's drawing large, behind the open medal; it runs out into the page below. */
@Composable
private fun MedalBackdrop(picture: String) {
    val art = medalPicture(picture) ?: return
    val page = Forge.colors.canvas
    Image(painterResource(art), contentDescription = null, contentScale = ContentScale.FillWidth, modifier = Modifier.fillMaxWidth().aspectRatio(2f / 3f).drawWithContent {
        drawContent()
        drawRect(Brush.verticalGradient(0.5f to page.copy(alpha = 0f), 1f to page))
    })
}

/** A length as a text size that does not grow with the system's text size: it is written on a picture. */
@Composable
private fun Dp.asText() = with(LocalDensity.current) { this@asText.toSp() }

/** One medal large, on its own drawing. The drawings are dark in both appearances, so the sheet is too. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun MedalSheet(series: CoreMedals.Series, onDismiss: () -> Unit) = ForgeTheme(dark = true) {
    val earned = series.steps.isNotEmpty()
    var step by remember(series.id) { mutableStateOf(series.steps.firstOrNull() ?: series.ahead) }
    ForgeBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
                     containerColor = Forge.colors.canvas, dragHandle = null) {
        Box(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()), contentAlignment = Alignment.TopCenter) {
        MedalBackdrop(series.picture)
        BottomSheetDefaults.DragHandle(color = Forge.colors.onDarkSecondary)
        Column(Modifier.fillMaxWidth().padding(horizontal = 20.dp).padding(top = 190.dp, bottom = 32.dp),
               horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(20.dp)) {
            step?.let {
                Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                    TurningMedal(series, it, earned)
                    // In the free corner beside the round medal, and only where there is something to cheer.
                    if (earned) FigureCompanion("medal", Modifier.align(Alignment.BottomEnd))
                }
            }
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(series.name, style = Forge.type.title2, color = Forge.colors.text, textAlign = TextAlign.Center)
                step?.let { Text(it.rarity, style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.textSecondary) }
                Text(series.title, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text, textAlign = TextAlign.Center)
                Text(series.line, style = Forge.type.subhead, color = Forge.colors.textSecondary, textAlign = TextAlign.Center)
            }
            ForgeCard(Modifier.fillMaxWidth()) {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Box(Modifier.weight(1f)) { ForgeFigureText(series.have, forgeFigureStyle(22f), Forge.colors.text) }
                    series.next?.let { Text(it, style = Forge.type.footnote, color = Forge.colors.textSecondary) }
                }
                series.ahead?.let { ahead ->
                    Box(Modifier.fillMaxWidth().height(64.dp).clearAndSetSemantics {}, contentAlignment = Alignment.CenterEnd) {
                        MedalBar(series.share, series.colours, 20.dp, Modifier.fillMaxWidth().padding(end = 34.dp), runs = true)
                        // The medal it leads to gains its colour with the way there.
                        MedalFace(series, ahead, earned = true, Modifier.size(64.dp), colour = 0.15f + 0.85f * series.share.toFloat().coerceIn(0f, 1f))
                    }
                }
            }
            // Every step so far; a tap shows that medal above.
            if (earned) ForgeCard(Modifier.fillMaxWidth()) {
                Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
                    series.steps.chunked(3).forEach { line ->
                        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            line.forEach { one ->
                                Column(Modifier.weight(1f).clickable(role = Role.Button) { step = one }.semantics(mergeDescendants = true) {},
                                       horizontalAlignment = Alignment.CenterHorizontally) {
                                    MedalFace(series, one, earned = true, Modifier.widthIn(max = 76.dp))
                                    Text(one.day, style = Forge.type.footnote, color = Forge.colors.textSecondary, textAlign = TextAlign.Center)
                                }
                            }
                            repeat(3 - line.size) { Spacer(Modifier.weight(1f)) }
                        }
                    }
                }
            }
            // The bests and goals it was earned with, each with its day.
            if (series.moments.isNotEmpty()) ForgeCard(Modifier.fillMaxWidth()) {
                Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Text(StudioText.t("What stands behind it"), style = Forge.type.headline, color = Forge.colors.text)
                    series.moments.forEach { m ->
                        Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                            Column(Modifier.weight(1f)) {
                                Text(m.title, style = Forge.type.body, color = Forge.colors.text)
                                Text(m.detail, style = Forge.type.footnote, color = Forge.colors.textSecondary)
                            }
                            m.value?.let { Text(it, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text) }
                        }
                    }
                }
            }
        }
        }
    }
}

/** The medal large: it turns under the finger and with a tap; its back carries the name and the day. */
@Composable
private fun TurningMedal(series: CoreMedals.Series, step: CoreMedals.Step, earned: Boolean) {
    val still = rememberReduceMotion()
    val angle = remember(series.id) { Animatable(if (earned && !still) -360f else 0f) }
    val scope = rememberCoroutineScope()
    val swing = spring<Float>(dampingRatio = 0.7f, stiffness = Spring.StiffnessLow)
    suspend fun rest(at: Float) { if (still) angle.snapTo(at) else angle.animateTo(at, swing) }
    LaunchedEffect(series.id) { rest(0f) }
    val behind = cos(Math.toRadians(angle.value.toDouble())) < 0
    val perDp = 0.8f / LocalDensity.current.density
    Box(Modifier.size(280.dp)
            .pointerInput(series.id) {
                // It comes to rest on the side it is closest to when the finger lifts.
                val settle: () -> Unit = { scope.launch { rest((angle.value / 180f).roundToInt() * 180f) } }
                detectHorizontalDragGestures(onDragEnd = settle, onDragCancel = settle) { change, by ->
                    change.consume()
                    scope.launch { angle.snapTo(angle.value + by * perDp) }
                }
            }
            .clickable(role = Role.Button, onClickLabel = StudioText.t("Turns the medal around")) {
                scope.launch { rest(((angle.value / 180f).roundToInt() + 1) * 180f) }
            }
            .graphicsLayer {
                rotationY = angle.value
                cameraDistance = 14f * density
            },
        contentAlignment = Alignment.Center) {
        if (!behind) MedalFace(series, step, earned)
        else Box(Modifier.fillMaxSize().graphicsLayer { rotationY = 180f }, contentAlignment = Alignment.Center) {
            Image(painterResource(frame(series.frame, step.stage, back = true)), contentDescription = null, modifier = Modifier.fillMaxSize(),
                  alpha = if (earned) 1f else 0.45f)
            Column(Modifier.width(124.dp).offset(y = 34.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                Text(series.name, style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.onDark,
                     textAlign = TextAlign.Center, maxLines = 2)
                Text(step.day, style = Forge.type.footnote, color = Forge.colors.onDarkSecondary, textAlign = TextAlign.Center, maxLines = 1)
            }
        }
    }
}
