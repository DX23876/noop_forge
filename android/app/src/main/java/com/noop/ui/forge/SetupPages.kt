package com.noop.ui.forge

import kotlinx.coroutines.withContext
import kotlinx.coroutines.Dispatchers
import androidx.compose.runtime.LaunchedEffect
import androidx.annotation.DrawableRes
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Schedule
import androidx.compose.material3.Icon
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.CoreSetup
import com.noop.core.StudioText
import com.noop.ui.NoopPrefs
import com.noop.ui.StepShell
import com.noop.ui.setupEmber
import com.noop.ui.setupOnEmber
import kotlinx.coroutines.launch
import org.json.JSONObject

// The pages of the first setup beside the connection: figure, goal, training, look, values and the end (iPhone
// `SetupPages.swift`). Order, words and answers are the core's (`CoreSetup`); here they are only drawn.
//
// Analysis migration required: no. Presentation only.

/** Whether the setup stands open again (iOS `OnboardingWizard.againKey`), kept until it is closed. */
internal object SetupAgain {
    private const val KEY = "onboarding.again"
    private var open by mutableStateOf<Boolean?>(null)

    fun wanted(context: android.content.Context): Boolean = open ?: NoopPrefs.of(context).getBoolean(KEY, false)

    fun set(context: android.content.Context, on: Boolean) {
        NoopPrefs.of(context).edit().putBoolean(KEY, on).apply()
        open = on
    }
}

/** As many goals as may be picked, `OnboardingPackage.maxPicked`. */
internal const val SETUP_GOALS = 3

/** Who says a page's line and what it does meanwhile (iOS `SetupGuide.Stand`). */
internal class SetupGuide(val who: CoreSetup.Person, val gesture: String?)

/** The figure that says a page's line, null for nobody (iOS `setupGuide`). */
internal val LocalSetupGuide = staticCompositionLocalOf<SetupGuide?> { null }

/**
 * The figure with the page's line in a bubble beside it. It plays its gesture as the page opens and again after a tap; without motion
 * it only shows the picture, and with very large letters the words have the row to themselves.
 */
@Composable
internal fun SetupGuideLine(guide: SetupGuide, text: String, tall: Dp = 92.dp) {
    val scene = remember(guide.who.id, guide.gesture) { FigureScene.list(guide.who.scenes).let { all -> all.firstOrNull { it.gesture == guide.gesture } ?: all.firstOrNull() } }
    val still = com.noop.ui.rememberPoseStill()
    var onScreen by remember { mutableStateOf(true) }
    // Read before the figure is drawn, or it would begin with the painted picture and change to the clip.
    val context = LocalContext.current
    var isRead by remember(guide.who.id) { mutableStateOf(false) }
    var clips by remember(guide.who.id) { mutableStateOf<FigureClips?>(null) }
    LaunchedEffect(guide.who.id) {
        clips = withContext(Dispatchers.IO) { FigureClips.load(context, guide.who.id) }
        isRead = true
    }
    var turn by remember(scene) { mutableStateOf(scene?.let { FigureTurn(it) }) }
    Row(Modifier.fillMaxWidth().padding(top = 12.dp).clearAndSetSemantics { contentDescription = guide.who.name + ": " + text },
        horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally), verticalAlignment = Alignment.Bottom) {
        // Room for raised arms and what it holds.
        if (scene != null && LocalDensity.current.fontScale < 1.5f) Box(Modifier.size(tall * 0.62f, tall).onFigureScreen { onScreen = it }
                .pointerInput(scene) { detectTapGestures { turn = FigureTurn(scene) } }) {
            if (isRead) FigureStage(scene.rests(clips.gesture(scene, !still) != null), turn, moves = !still && onScreen, tall = tall, clips = clips)
        }
        Text(text, style = Forge.type.body, color = Forge.colors.text,
             modifier = Modifier.weight(1f, fill = false).padding(bottom = 16.dp)
                 .background(Forge.colors.surface, RoundedCornerShape(topStart = ForgeMetrics.cardRadius, topEnd = ForgeMetrics.cardRadius,
                                                                     bottomEnd = ForgeMetrics.cardRadius, bottomStart = ForgeMetrics.space1))
                 .padding(horizontal = 16.dp, vertical = 12.dp))
    }
}

@Composable
internal fun SetupFigurePage(page: CoreSetup.Page, words: CoreSetup.Words, choice: JSONObject?, chosen: String?, answered: Boolean, onAnswer: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var failed by remember { mutableStateOf(false) }
    StepShell(title = page.title, subtitle = page.line) {
        Column(verticalArrangement = Arrangement.spacedBy(24.dp)) {
            if (choice != null) ForgeCard(Modifier.fillMaxWidth(), contentPadding = 12.dp) {
                val choose = { who: String? ->
                    scope.launch {
                        val kept = TodayFigure.choose(context, who)
                        failed = !kept
                        if (kept) onAnswer()
                    }
                    Unit
                }
                FigureChoices(choice.optJSONArray("people").jsonItems(), chosen, ring = setupEmber(), onChoose = choose)
                // The no, as wide as the three together and as easy to choose.
                val nobody = answered && chosen == null
                val shape = RoundedCornerShape(ForgeMetrics.innerRadius)
                Box(Modifier.fillMaxWidth().padding(top = 12.dp).heightIn(min = 48.dp).clip(shape).background(Forge.colors.systemFill)
                        .then(if (nobody) Modifier.border(2.dp, setupEmber(), shape) else Modifier)
                        .clickable(role = Role.Button) { choose(null) }.semantics { selected = nobody }, contentAlignment = Alignment.Center) {
                    Text(words.labels["noFigure"].orEmpty(), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
                }
            }
            words.people.firstOrNull { it.id == chosen }?.takeIf { answered }?.let { SetupGuideLine(SetupGuide(it, page.gesture), it.greeting, 148.dp) }
            if (failed) ForgeQuietText(StudioText.t("This could not be saved. Try again."))
        }
    }
}

// MARK: - A choice with a photo

/** The photo the core names (`SetupText.photo`), null for one this app does not have: the tile is a calm card then. */
@DrawableRes
private fun setupPhoto(name: String): Int? = when (name) {
    "muscle_m" -> R.drawable.setup_photo_muscle_m
    "muscle_f" -> R.drawable.setup_photo_muscle_f
    "weight_m" -> R.drawable.setup_photo_weight_m
    "weight_f" -> R.drawable.setup_photo_weight_f
    "fit_m" -> R.drawable.setup_photo_fit_m
    "fit_f" -> R.drawable.setup_photo_fit_f
    "start_m" -> R.drawable.setup_photo_start_m
    "start_f" -> R.drawable.setup_photo_start_f
    "while_m" -> R.drawable.setup_photo_while_m
    "while_f" -> R.drawable.setup_photo_while_f
    "years_m" -> R.drawable.setup_photo_years_m
    "years_f" -> R.drawable.setup_photo_years_f
    "pause" -> R.drawable.setup_photo_pause
    "gym" -> R.drawable.setup_photo_gym
    "home" -> R.drawable.setup_photo_home
    "without" -> R.drawable.setup_photo_without
    "recovery" -> R.drawable.setup_photo_recovery
    "effort" -> R.drawable.setup_photo_effort
    "battery" -> R.drawable.setup_photo_battery
    "sleep" -> R.drawable.setup_photo_sleep
    else -> null
}

/** One answer as a photo with its words on it. The words decide the height, so large type makes the picture taller. */
@Composable
private fun SetupPhotoTile(photo: String, title: String, line: String?, on: Boolean, modifier: Modifier, minHeight: Dp, rank: Int? = null, onClick: () -> Unit) {
    val view = LocalView.current
    val shape = RoundedCornerShape(ForgeMetrics.cardRadius)
    val picture = setupPhoto(photo)
    val ink = if (picture != null) Color.White else Forge.colors.text  // theme-ok: on a photo
    val quiet = if (picture != null) ink.copy(alpha = 0.9f) else Forge.colors.textSecondary
    Box(modifier.height(IntrinsicSize.Min).heightIn(min = minHeight).clip(shape)
            .background(if (picture != null) Color.Black else Forge.colors.surface)  // theme-ok: on a photo
            .then(if (on) Modifier.border(3.dp, setupEmber(), shape) else Modifier)
            .clickable(role = Role.Button) { ForgeHaptic.SELECTION.play(view); onClick() }
            .semantics(mergeDescendants = true) { selected = on; if (rank != null) stateDescription = "$rank" }) {
        if (picture != null) {
            Image(painterResource(picture), contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.matchParentSize())
            Box(Modifier.matchParentSize().background(Brush.verticalGradient(0.25f to Color.Transparent, 0.72f to Color.Black.copy(alpha = 0.72f),  // theme-ok: on a photo
                                                                             1f to Color.Black.copy(alpha = 0.84f))))  // theme-ok: on a photo
        }
        SetupMark(on, rank, if (picture != null) ink.copy(alpha = 0.85f) else Forge.colors.textTertiary, Modifier.align(Alignment.TopEnd).padding(12.dp))
        Column(Modifier.align(Alignment.BottomStart).fillMaxWidth().padding(start = 12.dp, end = 12.dp, bottom = 12.dp, top = 56.dp),
               verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(title, style = Forge.type.headline, color = ink)
            if (line != null) Text(line, style = Forge.type.footnote, color = quiet)
        }
    }
}

/** The mark of a choice: its rank or a tick in the accent, an empty ring while it is not chosen. */
@Composable
private fun SetupMark(on: Boolean, rank: Int?, ring: Color = Forge.colors.textTertiary, modifier: Modifier = Modifier) {
    Box(modifier.size(26.dp).clip(CircleShape).then(if (on) Modifier.background(setupEmber()) else Modifier.border(1.5.dp, ring, CircleShape))
            .clearAndSetSemantics {}, contentAlignment = Alignment.Center) {
        if (on && rank != null) Text(rank.toString(), style = Forge.type.footnote.copy(fontWeight = FontWeight.Bold), color = setupOnEmber())
        else if (on) Icon(Icons.Rounded.Check, contentDescription = null, tint = setupOnEmber(), modifier = Modifier.size(18.dp))
    }
}

/** Two photos side by side at one height, one under the other with large type. */
@Composable
private fun <T> SetupPhotoGrid(items: List<T>, tile: @Composable (T, Modifier) -> Unit) {
    val columns = if (LocalDensity.current.fontScale >= 1.5f) 1 else 2
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        items.chunked(columns).forEach { row ->
            Row(Modifier.fillMaxWidth().height(IntrinsicSize.Max), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                row.forEach { tile(it, Modifier.weight(1f).fillMaxHeight()) }
                if (row.size < columns) Spacer(Modifier.weight(1f))
            }
        }
    }
}

// MARK: - Goal

@Composable
internal fun SetupGoalPage(page: CoreSetup.Page, words: CoreSetup.Words, picked: List<String>, proposal: @Composable (List<String>) -> Unit, onToggle: (String) -> Unit) {
    fun rank(id: String): Int? = picked.indexOf(id).takeIf { it >= 0 }?.plus(1)
    val view = LocalView.current
    StepShell(title = page.title, subtitle = page.line) {
        Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
            SetupPhotoGrid(words.leadGoals) { goal, modifier ->
                SetupPhotoTile(goal.photo.orEmpty(), goal.title, null, rank(goal.id) != null, modifier, 164.dp, rank(goal.id)) { onToggle(goal.id) }
            }
            ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
                words.otherGoals.forEachIndexed { i, goal ->
                    val at = rank(goal.id)
                    Row(Modifier.fillMaxWidth().heightIn(min = 52.dp)
                            .clickable(role = Role.Button) { ForgeHaptic.SELECTION.play(view); onToggle(goal.id) }
                            .semantics(mergeDescendants = true) { selected = at != null; if (at != null) stateDescription = "$at" }
                            .padding(horizontal = 16.dp),
                        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        Text(goal.title, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text, modifier = Modifier.weight(1f))
                        SetupMark(at != null, at)
                    }
                    if (i < words.otherGoals.lastIndex) HubDivider(16.dp)
                }
            }
            proposal(picked)
        }
    }
}

// MARK: - Training

@Composable
internal fun SetupExperiencePage(page: CoreSetup.Page, words: CoreSetup.Words, answers: CoreSetup.Answers?, onChoose: (String) -> Unit) {
    val none = CoreSetup.Choice("none", words.labels["noTraining"].orEmpty(), words.labels["noTrainingLine"].orEmpty(), words.labels["noTrainingPhoto"])
    StepShell(title = page.title, subtitle = page.line) {
        SetupPhotoGrid(words.experience + none) { level, modifier ->
            val on = if (level.id == "none") answers?.trains == false else answers?.trains == true && answers.experience == level.id
            SetupPhotoTile(level.photo.orEmpty(), level.title, level.line, on, modifier, 196.dp) { onChoose(level.id) }
        }
    }
}

@Composable
internal fun SetupDaysPage(page: CoreSetup.Page, words: CoreSetup.Words, answers: CoreSetup.Answers?, onChoose: (Int) -> Unit) {
    val view = LocalView.current
    StepShell(title = page.title, subtitle = page.line) {
        Column(Modifier.padding(top = 8.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            words.days.chunked(3).forEach { row ->
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    row.forEach { choice ->
                        val count = choice.id.toIntOrNull() ?: 0
                        val on = answers?.days == count
                        val shape = RoundedCornerShape(ForgeMetrics.cardRadius)
                        // The number with a week of seven dots under it, as many of them filled.
                        Column(Modifier.weight(1f).heightIn(min = 116.dp).clip(shape).background(Forge.colors.surface)
                                   .then(if (on) Modifier.border(3.dp, setupEmber(), shape) else Modifier)
                                   .clickable(role = Role.Button) { ForgeHaptic.SELECTION.play(view); onChoose(count) }
                                   .semantics(mergeDescendants = true) { contentDescription = choice.title; selected = on }
                                   .padding(vertical = 16.dp),
                               horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
                            Text(count.toString(), style = Forge.type.heroNumber, color = Forge.colors.text, modifier = Modifier.clearAndSetSemantics {})
                            Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                                repeat(7) { day ->
                                    Box(Modifier.size(7.dp).background(if (day < count) setupEmber() else Forge.colors.systemFill, CircleShape))
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun SetupPlacePage(page: CoreSetup.Page, words: CoreSetup.Words, answers: CoreSetup.Answers?, onPlace: (String) -> Unit, onKit: (String) -> Unit) {
    val view = LocalView.current
    StepShell(title = page.title, subtitle = page.line) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            words.places.forEach { place ->
                val on = answers?.place == place.id
                SetupPhotoTile(place.photo.orEmpty(), place.title, place.line, on, Modifier.fillMaxWidth(), 132.dp) { onPlace(place.id) }
                if (place.id == "home" && on) ForgeCard(Modifier.fillMaxWidth()) {
                    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        Text(words.labels["kit"].orEmpty(), style = Forge.type.headline, color = Forge.colors.text)
                        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            words.kit.forEach { item ->
                                val has = item.id in answers?.homeItems.orEmpty()
                                Box(Modifier.heightIn(min = 48.dp).clip(CircleShape).background(if (has) setupEmber() else Forge.colors.systemFill)
                                        .toggleable(has, role = Role.Checkbox) { ForgeHaptic.SELECTION.play(view); onKit(item.id) }
                                        .padding(horizontal = 16.dp), contentAlignment = Alignment.Center) {
                                    Text(item.title, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold),
                                         color = if (has) setupOnEmber() else Forge.colors.text)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - The look

/** The seven looks as small pictures of Today; the whole app takes one at the tap. */
@Composable
internal fun SetupDesignPage(page: CoreSetup.Page, chosen: Boolean, onChoose: () -> Unit) {
    val context = LocalContext.current
    val view = LocalView.current
    val selected = ForgeColorProfile.selectedId.takeIf { chosen }
    // Read once for the seven tiles.
    val facts = remember { TodayPreviewFacts.current(context) }
    val columns = if (LocalDensity.current.fontScale >= 1.5f) 2 else 3
    StepShell(title = page.title, subtitle = page.line) {
        Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
            ThemeCatalog.all.map { ThemeRegistry.byId(it.id) ?: it }.chunked(columns).forEachIndexed { line, row ->
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    row.forEachIndexed { i, theme ->
                        val on = selected == theme.id
                        Column(Modifier.weight(1f).clip(RoundedCornerShape(ForgeMetrics.innerRadius))
                                   .clickable(role = Role.Button) {
                                       ForgeHaptic.SELECTION.play(view)
                                       if (!on) UserThemeStore.select(context, theme.id)
                                       onChoose()
                                   }
                                   .semantics(mergeDescendants = true) { this.selected = on },
                               horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Box(if (on) Modifier.border(3.dp, setupEmber(), RoundedCornerShape(ForgeMetrics.innerRadius)) else Modifier) {
                                TodayPreviewTile(line * columns + i, theme = theme, facts = facts)
                            }
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                                if (on) Icon(Icons.Rounded.Check, contentDescription = null, tint = setupEmber(), modifier = Modifier.size(16.dp))
                                Text(themeDisplayName(theme), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text,
                                     textAlign = TextAlign.Center)
                            }
                        }
                    }
                    repeat(columns - row.size) { Spacer(Modifier.weight(1f)) }
                }
            }
        }
    }
}

// MARK: - The four values

/** One card per value: a photo of the moment it is about, what it tells and when it is there for the first time. */
@Composable
internal fun SetupValueCards(words: CoreSetup.Words) {
    val large = LocalDensity.current.fontScale >= 1.5f
    words.values.forEach { value ->
        val text: @Composable (Modifier) -> Unit = { modifier ->
            Column(modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(value.title, style = Forge.type.headline, color = Forge.colors.text)
                Text(value.tells, style = Forge.type.body, color = Forge.colors.text)
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Icon(Icons.Rounded.Schedule, contentDescription = null, tint = Forge.colors.textSecondary, modifier = Modifier.size(18.dp))
                    Text(value.appears, style = Forge.type.footnote, color = Forge.colors.textSecondary)
                }
            }
        }
        val card = Modifier.fillMaxWidth().clip(RoundedCornerShape(ForgeMetrics.cardRadius)).background(Forge.colors.surface).semantics(mergeDescendants = true) {}
        val picture = setupPhoto(value.photo)
        if (picture == null) text(card)
        else if (large) Column(card) {
            Image(painterResource(picture), contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxWidth().height(140.dp))
            text(Modifier.fillMaxWidth())
        } else Row(card.height(IntrinsicSize.Min)) {
            // The picture takes the height of the words: measured by itself it would ask for its own.
            Box(Modifier.width(104.dp).fillMaxHeight()) {
                Image(painterResource(picture), contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.matchParentSize())
            }
            text(Modifier.weight(1f))
        }
    }
    Text(words.labels["pastHelps"].orEmpty(), style = Forge.type.footnote, color = Forge.colors.textSecondary, textAlign = TextAlign.Center,
         modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp))
}

// MARK: - The end

/** The last page: one next step, and the first weekly goal to take along or leave. */
@Composable
internal fun SetupDonePage(page: CoreSetup.Page, end: CoreSetup.End?, guide: CoreSetup.Person?, takesGoal: Boolean, onTakesGoal: (Boolean) -> Unit, mark: @Composable () -> Unit) {
    StepShell {
        Column(Modifier.fillMaxWidth().padding(top = 32.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(32.dp)) {
            if (guide != null) SetupGuideLine(SetupGuide(guide, page.gesture), guide.farewell, 164.dp) else mark()
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(end?.title.orEmpty(), style = Forge.type.title1, color = Forge.colors.text, textAlign = TextAlign.Center, modifier = Modifier.semantics { heading() })
                Text(end?.line.orEmpty(), style = Forge.type.body, color = Forge.colors.textSecondary, textAlign = TextAlign.Center, modifier = Modifier.widthIn(max = 420.dp))
            }
            end?.goalText?.let { goal ->
                ForgeCard(Modifier.fillMaxWidth().toggleable(takesGoal, role = Role.Switch, onValueChange = onTakesGoal)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text(end?.goalTitle.orEmpty(), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
                            Text(goal, style = Forge.type.body, color = Forge.colors.textSecondary)
                        }
                        Switch(checked = takesGoal, onCheckedChange = null,
                               colors = SwitchDefaults.colors(checkedTrackColor = setupEmber(), checkedThumbColor = setupOnEmber()))
                    }
                }
            }
        }
    }
}
