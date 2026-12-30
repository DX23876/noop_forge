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
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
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
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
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

/** The rendered frames of an area: five looks from the front, then the same five from behind. */
private val FRAMES = mapOf(
    "strength" to intArrayOf(R.drawable.medal_strength_1, R.drawable.medal_strength_2, R.drawable.medal_strength_3, R.drawable.medal_strength_4, R.drawable.medal_strength_5, R.drawable.medal_strength_1_back, R.drawable.medal_strength_2_back, R.drawable.medal_strength_3_back, R.drawable.medal_strength_4_back, R.drawable.medal_strength_5_back),
    "endurance" to intArrayOf(R.drawable.medal_endurance_1, R.drawable.medal_endurance_2, R.drawable.medal_endurance_3, R.drawable.medal_endurance_4, R.drawable.medal_endurance_5, R.drawable.medal_endurance_1_back, R.drawable.medal_endurance_2_back, R.drawable.medal_endurance_3_back, R.drawable.medal_endurance_4_back, R.drawable.medal_endurance_5_back),
    "everyday" to intArrayOf(R.drawable.medal_everyday_1, R.drawable.medal_everyday_2, R.drawable.medal_everyday_3, R.drawable.medal_everyday_4, R.drawable.medal_everyday_5, R.drawable.medal_everyday_1_back, R.drawable.medal_everyday_2_back, R.drawable.medal_everyday_3_back, R.drawable.medal_everyday_4_back, R.drawable.medal_everyday_5_back),
    "sleep" to intArrayOf(R.drawable.medal_sleep_1, R.drawable.medal_sleep_2, R.drawable.medal_sleep_3, R.drawable.medal_sleep_4, R.drawable.medal_sleep_5, R.drawable.medal_sleep_1_back, R.drawable.medal_sleep_2_back, R.drawable.medal_sleep_3_back, R.drawable.medal_sleep_4_back, R.drawable.medal_sleep_5_back),
    "recovery" to intArrayOf(R.drawable.medal_recovery_1, R.drawable.medal_recovery_2, R.drawable.medal_recovery_3, R.drawable.medal_recovery_4, R.drawable.medal_recovery_5, R.drawable.medal_recovery_1_back, R.drawable.medal_recovery_2_back, R.drawable.medal_recovery_3_back, R.drawable.medal_recovery_4_back, R.drawable.medal_recovery_5_back),
    "nutrition" to intArrayOf(R.drawable.medal_nutrition_1, R.drawable.medal_nutrition_2, R.drawable.medal_nutrition_3, R.drawable.medal_nutrition_4, R.drawable.medal_nutrition_5, R.drawable.medal_nutrition_1_back, R.drawable.medal_nutrition_2_back, R.drawable.medal_nutrition_3_back, R.drawable.medal_nutrition_4_back, R.drawable.medal_nutrition_5_back),
    "goals" to intArrayOf(R.drawable.medal_goals_1, R.drawable.medal_goals_2, R.drawable.medal_goals_3, R.drawable.medal_goals_4, R.drawable.medal_goals_5, R.drawable.medal_goals_1_back, R.drawable.medal_goals_2_back, R.drawable.medal_goals_3_back, R.drawable.medal_goals_4_back, R.drawable.medal_goals_5_back),
    "special" to intArrayOf(R.drawable.medal_special_1, R.drawable.medal_special_2, R.drawable.medal_special_3, R.drawable.medal_special_4, R.drawable.medal_special_5, R.drawable.medal_special_1_back, R.drawable.medal_special_2_back, R.drawable.medal_special_3_back, R.drawable.medal_special_4_back, R.drawable.medal_special_5_back),
)

private fun frame(area: String, stage: Int, back: Boolean): Int =
    (FRAMES[area] ?: FRAMES.getValue("special"))[stage.coerceIn(1, 5) - 1 + if (back) 5 else 0]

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
                        line.forEach { MedalTile(it, Modifier.weight(1f).fillMaxHeight()) { open = it } }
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
                    MedalWords(s, Modifier.weight(1f))
                    Box(Modifier.widthIn(max = 80.dp)) { ForgeShareBar(s.share, Forge.colors.trainingAccent, 4.dp) }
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
private fun MedalTile(series: CoreMedals.Series, modifier: Modifier, onOpen: () -> Unit) {
    val earned = series.steps.isNotEmpty()
    Column(modifier.clickable(role = Role.Button, onClick = onOpen).semantics(mergeDescendants = true) {},
           horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        (series.steps.firstOrNull() ?: series.ahead)?.let { MedalFace(series, it, earned, Modifier.widthIn(max = 104.dp)) }
        MedalWords(series, Modifier.weight(1f))
        if (series.steps.firstOrNull()?.isNew == true) {
            Text(StudioText.t("New"), style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.trainingAccent.legibleText())
        } else {
            Text(if (earned) series.have else series.next.orEmpty(), style = Forge.type.footnote, color = Forge.colors.textSecondary,
                 textAlign = TextAlign.Center)
        }
    }
}

/** The medal's name and what it counts. With a weight it takes the height left over in its row. */
@Composable
private fun MedalWords(series: CoreMedals.Series, modifier: Modifier) {
    Column(modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
        Text(series.name, style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text, textAlign = TextAlign.Center)
        Text(series.title, style = Forge.type.footnote, color = Forge.colors.textSecondary, textAlign = TextAlign.Center)
    }
}

/** The front of a medal: the rendered frame, with symbol, number and unit written on it. Grey while it is still ahead. */
@Composable
internal fun MedalFace(series: CoreMedals.Series, step: CoreMedals.Step, earned: Boolean, modifier: Modifier = Modifier) {
    BoxWithConstraints(modifier.fillMaxWidth().aspectRatio(1f).alpha(if (earned) 1f else 0.45f), contentAlignment = Alignment.Center) {
        val side = maxWidth
        Image(painterResource(frame(series.area, step.stage, back = false)), contentDescription = null, modifier = Modifier.fillMaxSize(),
              colorFilter = if (earned) null else ColorFilter.colorMatrix(ColorMatrix().apply { setToSaturation(0f) }))
        val ink = Forge.colors.onDark
        Column(Modifier.width(side * (if (step.stage == 5) 0.42f else 0.5f)), horizontalAlignment = Alignment.CenterHorizontally) {
            Icon(medalSymbol(series.id), contentDescription = null, tint = ink, modifier = Modifier.size(side * 0.16f))
            // A long number takes a smaller size, so that it stays on one line.
            val size = side * (0.2f * (4.2f / step.figure.length.coerceAtLeast(4)).coerceAtMost(1f))
            Text(step.figure, style = forgeFigureStyle(1f).copy(fontSize = size.asText(), lineHeight = (size * 1.1f).asText(), fontWeight = FontWeight.ExtraBold),
                 color = ink, maxLines = 1, softWrap = false)
            step.unit?.let {
                Text(it, style = Forge.type.footnote.copy(fontSize = (side * 0.085f).asText(), lineHeight = (side * 0.1f).asText(), fontWeight = FontWeight.Bold),
                     color = Forge.colors.onDarkSecondary, maxLines = 1)
            }
        }
    }
}

/** A length as a text size that does not grow with the system's text size: it is written on a picture. */
@Composable
private fun Dp.asText() = with(LocalDensity.current) { this@asText.toSp() }

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun MedalSheet(series: CoreMedals.Series, onDismiss: () -> Unit) {
    val earned = series.steps.isNotEmpty()
    var step by remember(series.id) { mutableStateOf(series.steps.firstOrNull() ?: series.ahead) }
    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
                     containerColor = Forge.colors.canvas) {
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).padding(bottom = 32.dp),
               horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(20.dp)) {
            step?.let { TurningMedal(series, it, earned) }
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
                if (series.next != null) ForgeShareBar(series.share, Forge.colors.trainingAccent, 4.dp)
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
            Image(painterResource(frame(series.area, step.stage, back = true)), contentDescription = null, modifier = Modifier.fillMaxSize(),
                  alpha = if (earned) 1f else 0.45f)
            Column(Modifier.width(124.dp).offset(y = 34.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                Text(series.name, style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.onDark,
                     textAlign = TextAlign.Center, maxLines = 2)
                Text(step.day, style = Forge.type.footnote, color = Forge.colors.onDarkSecondary, textAlign = TextAlign.Center, maxLines = 1)
            }
        }
    }
}

private fun medalSymbol(id: String): ImageVector = when (id) {
    "strengthWorkouts" -> Icons.Rounded.FitnessCenter
    "workingSets" -> Icons.Rounded.Layers
    "liftedWeight" -> Icons.Rounded.Scale
    "exercises" -> Icons.Rounded.FormatListBulleted
    "bestLifts" -> Icons.Rounded.TrendingUp
    "strengthWeeks", "activeWeeks" -> Icons.Rounded.EventAvailable
    "longSessions" -> Icons.Rounded.HourglassBottom
    "farthest" -> Icons.Rounded.SportsScore
    "runs", "runDistance", "runs5", "runs10", "runsHalf", "runsMarathon" -> Icons.Rounded.DirectionsRun
    "rideDistance" -> Icons.Rounded.DirectionsBike
    "swimDistance" -> Icons.Rounded.Pool
    "hikes" -> Icons.Rounded.Hiking
    "climb" -> Icons.Rounded.Terrain
    "enduranceHours" -> Icons.Rounded.Timer
    "workouts" -> Icons.Rounded.SportsGymnastics
    "activeDays" -> Icons.Rounded.CalendarMonth
    "bestStepDay" -> Icons.Rounded.EmojiEvents
    "weekGoals" -> Icons.Rounded.Verified
    "steps", "stepDays", "walkDistance" -> Icons.Rounded.DirectionsWalk
    "sports" -> Icons.Rounded.SportsBasketball
    "mobility" -> Icons.Rounded.SelfImprovement
    "nights" -> Icons.Rounded.DarkMode
    "fullNights" -> Icons.Rounded.Bedtime
    "fullWeeks" -> Icons.Rounded.Hotel
    "fullMonths" -> Icons.Rounded.Bedtime
    "restWeeks" -> Icons.Rounded.LocalCafe
    "foodWeeks" -> Icons.Rounded.CalendarMonth
    "variedWeeks" -> Icons.Rounded.ShoppingBasket
    "trainingYears" -> Icons.Rounded.MilitaryTech
    "midsummer" -> Icons.Rounded.WbSunny
    "leapDay" -> Icons.Rounded.Event
    "chargedDays" -> Icons.Rounded.Bolt
    "restTaken" -> Icons.Rounded.Spa
    "comebacks" -> Icons.Rounded.Replay
    "foodDays" -> Icons.Rounded.Restaurant
    "fullFoodDays" -> Icons.Rounded.CheckCircle
    "differentFoods" -> Icons.Rounded.Egg
    "plannedMeals" -> Icons.Rounded.Checklist
    "goals" -> Icons.Rounded.Flag
    "balancedWeeks" -> Icons.Rounded.Balance
    "allRoundWeeks" -> Icons.Rounded.Hub
    else -> Icons.Rounded.AutoAwesome
}
