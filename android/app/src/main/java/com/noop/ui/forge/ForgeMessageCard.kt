@file:OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
package com.noop.ui.forge

import android.content.Context
import android.view.accessibility.AccessibilityManager
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.SizeTransform
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutLinearInEasing
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.core.updateTransition
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.Undo
import androidx.compose.material.icons.rounded.Inbox
import androidx.compose.material.icons.rounded.Warning
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.ClipOp
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathOperation
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.input.pointer.util.VelocityTracker
import androidx.compose.ui.input.pointer.util.addPointerInputChange
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.imageResource
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.noop.R
import com.noop.core.CoreHelpTour
import com.noop.core.CoreTodayMessages
import com.noop.core.CoreTodayMessages.Card
import com.noop.core.CoreUndoDelete
import com.noop.core.StudioText
import com.noop.ui.NoopPrefs
import com.noop.ui.ProfileStore
import com.noop.ui.UpdateStore
import com.noop.ui.rememberReduceMotion
import kotlin.math.abs
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject

/*
 * Fork (DX23876): Today's one message card ("Voice", owner 2026-12-26), as iOS's `ForgeMessageCard.swift`. Everything
 * that speaks to the wearer stands in it and nowhere else on Today. What it says, in which order and with which picture
 * is the core's (`CoreTodayMessages`); here it is drawn, moved and kept. Analysis migration required: no.
 */

/**
 * Keeps the card (iOS `ForgeMessageCentre`): takes what the page and the app found, stores what was read, and lets
 * nothing new slide in under a finger. One for the process, so a tab changed and come back to finds its card there.
 */
@Stable
internal class ForgeMessageCentre private constructor(private val context: Context) {
    var cards by mutableStateOf<List<Card>>(emptyList())
        private set

    /** The card just put away, while "Undo" stands there. */
    var undoing by mutableStateOf<Card?>(null)
        private set

    var words by mutableStateOf<CoreTodayMessages.Words?>(null)
        private set

    /** A finger is on the page or a card is being moved: it stays as it is, and letting go asks again. */
    enum class Hold { FINGER, SWIPE }
    private val holds = mutableSetOf<Hold>()
    private val held get() = holds.isNotEmpty()
    /** Nobody walks in under a finger. */
    val isTouched: Boolean get() = held
    /** What the figure says by itself, on a day without a message ([TodayFigure]). It never enters the inbox or the order. */
    private var own: Card? = null

    /** The figure's own sentence for the empty place, or null. */
    fun speak(card: Card?) {
        if (card == own) return
        own = card
        if (!held) settle()
    }

    fun hold(what: Hold, on: Boolean) {
        if (on == (what in holds)) return
        if (on) holds += what else holds -= what
        touch()
        if (!held && cards.isNotEmpty()) settle()
    }

    /** A menu is open over the card. */
    var menuOpen = false
        set(value) {
            field = value
            touch()
            if (!value) settle()
        }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    /** Every core call here changes what the next one reads, so they run one after another. */
    @OptIn(ExperimentalCoroutinesApi::class)
    private val line = Dispatchers.IO.limitedParallelism(1)
    private val prefs get() = NoopPrefs.of(context)
    private var found: JSONObject? = null
    private var bedtimeMinute: Int? = null
    private var wakeMinute: Int? = null
    private var touched = 0L
    private var turn = 0
    private var waiting: Job? = null
    private var undoTimer: Job? = null

    fun touch() { touched = System.currentTimeMillis() }

    fun take(found: JSONObject, bedtimeMinute: Int?, wakeMinute: Int?) {
        this.found = found
        this.bedtimeMinute = bedtimeMinute
        this.wakeMinute = wakeMinute
        settle()
    }

    /** Today is opened again: the order starts anew, and what was in front keeps no place. */
    fun reopened() = settle(fresh = true)

    /** Reads everything again, at once when the card was left alone for a moment, else as soon as it was. Then whatever is
     *  new stands in front, a warning before it. */
    fun settle(fresh: Boolean = false) {
        waiting?.cancel()
        if (cards.isEmpty() || fresh) return show(null)
        // Letting go, or the end of "Undo", asks again: nothing is waited for in between.
        if (held || menuOpen || undoing != null) return
        // A card TalkBack may be reading stays where it is: what is new comes behind it until it is put away, and only a
        // warning comes before it, after a longer pause.
        val reading = context.screenReaderOn()
        val rest = (if (reading) READING else QUIET) - (System.currentTimeMillis() - touched)
        if (rest > 0) {
            waiting = scope.launch { delay(rest + 50); settle() }
            return
        }
        show(cards.firstOrNull()?.id, quiet = true, reading = reading)
    }

    private fun show(holding: String?, quiet: Boolean = false, reading: Boolean = false) {
        val now = found ?: return
        val mine = ++turn
        scope.launch {
            val r = withContext(line) { runCatching { settled(now, holding, quiet, reading) }.getOrNull() } ?: return@launch
            // Something was read or found meanwhile: that asks again itself.
            if (mine != turn) return@launch
            if ((held || menuOpen) && cards.isNotEmpty()) return@launch
            words = r.words
            val front = cards.firstOrNull()?.id
            val next = if (r.cards.isEmpty() && undoing == null) listOfNotNull(own) else r.cards
            if (cards != next) cards = next
            val first = next.firstOrNull() ?: return@launch
            if (first.id == front || !context.screenReaderOn()) return@launch
            touch()
            if (reading && first.warning) announce(first.spoken(r.words.warning))
        }
    }

    /** A warning that came forward by itself, said aloud (a live region of the stack). */
    var said by mutableStateOf("")
        private set

    private fun announce(text: String) {
        said = text
        // Long enough to be said, then gone: it stands on the card.
        scope.launch { delay(READING); if (said == text) said = "" }
    }

    private fun settled(found: JSONObject, holding: String?, quiet: Boolean, reading: Boolean): CoreTodayMessages.Settled? {
        // First on its own, so the notification of what no longer holds goes with it.
        found.optJSONObject("facts")?.let { com.noop.notif.AppMessageNotifier.ask(context, it) }
        var out: CoreTodayMessages.Settled? = null
        UpdateStore.from(context).exchangeInbox { inbox ->
            val state = prefs.getString(CoreTodayMessages.STATE_KEY, null)
            val r = CoreTodayMessages.settle(found, inbox, state, holding, bedtimeMinute, wakeMinute, java.util.Locale.getDefault().country,
                                             ProfileStore.from(context).enteredSex, ForgeMessagePictures.find(context).keys, quiet, reading)
            out = r
            if (r != null && r.state != state) prefs.edit().putString(CoreTodayMessages.STATE_KEY, r.state).apply()
            r?.inbox
        }
        return out
    }

    /** Put away or opened. With [undo], "Undo" stands in the next card for a few seconds. */
    fun read(card: Card, undo: Boolean) {
        touch()
        cards = cards.filterNot { it.id == card.id }
        if (card.isFigure) {
            own = null
            return settle()
        }
        undoing = if (undo) card else null
        undoTimer?.cancel()
        mark(card, read = true)
        if (undo) undoTimer = scope.launch {
            val screenReader = context.screenReaderOn()
            val seconds = withContext(line) { CoreUndoDelete.policy(CoreUndoDelete.FOOD_ENTRY, screenReader = screenReader).seconds }
            delay((seconds * 1000).toLong())
            undoing = null
            settle()
        }
    }

    fun undo() {
        val card = undoing ?: return
        undoTimer?.cancel()
        touch()
        undoing = null
        cards = listOf(card) + cards
        mark(card, read = false)
    }

    private fun mark(card: Card, read: Boolean) {
        turn++
        scope.launch {
            withContext(line) {
                runCatching {
                    UpdateStore.from(context).exchangeInbox { inbox ->
                        val state = prefs.getString(CoreTodayMessages.STATE_KEY, null)
                        val (kept, new) = (if (read) CoreTodayMessages.read(card, inbox, state) else CoreTodayMessages.unread(card, inbox, state))
                            ?: return@exchangeInbox null
                        prefs.edit().putString(CoreTodayMessages.STATE_KEY, new).apply()
                        kept
                    }
                }
            }
            note(card, read)
            show(if (read) cards.firstOrNull()?.id else card.id)
            settle()
        }
    }

    /** What keeps its own mark of having been read. */
    private suspend fun note(card: Card, read: Boolean) {
        val what = card.id.substringAfter(':', "")
        when (card.kind) {
            "hint.whatsNew" -> UpdateStore.from(context).let { if (read) it.markRead(what) else it.markUnread(what) }
            // A step put away is a step done, so the next one can come.
            "hint.tour" -> {
                val coachOn = com.noop.ui.BottomBarStyleStore.coachEnabled
                withContext(line) { if (read) CoreHelpTour.mark(what, coachOn) else CoreHelpTour.unmark(what) }
                ForgeTour.revision.value += 1
            }
        }
    }

    /** Whether the front card has moved aside once already, to show that it can be swiped (`State.nudged`). */
    suspend fun nudged(): Boolean = withContext(line) { state().optBoolean("nudged") }

    suspend fun markNudged() = withContext(line) {
        prefs.edit().putString(CoreTodayMessages.STATE_KEY, state().put("nudged", true).toString()).apply()
    }

    private fun state(): JSONObject =
        prefs.getString(CoreTodayMessages.STATE_KEY, null)?.let { runCatching { JSONObject(it) }.getOrNull() }
            ?: JSONObject().put("entries", JSONObject()).put("pictures", JSONObject())

    companion object {
        /** How long the card has to be left alone before a new one may come. */
        private const val QUIET = 2_000L
        /** The same while TalkBack may be reading it. */
        private const val READING = 8_000L

        @android.annotation.SuppressLint("StaticFieldLeak") // the application's context
        private var instance: ForgeMessageCentre? = null

        /** On the main thread. */
        fun of(context: Context): ForgeMessageCentre =
            instance ?: ForgeMessageCentre(context.applicationContext).also { instance = it }
    }
}

/** What a screen reader says of a card. */
private fun Card.spoken(warningWord: String, remark: String? = null): String =
    listOf(position, if (warning) warningWord else "", title, body, time, remark.orEmpty()).filter { it.isNotEmpty() }.joinToString(". ")

internal fun Context.screenReaderOn(): Boolean =
    (getSystemService(Context.ACCESSIBILITY_SERVICE) as? AccessibilityManager)?.isTouchExplorationEnabled == true

/** The pictures of the messages this app carries, looked for once and off the main thread. */
internal object ForgeMessagePictures {
    @Volatile private var known: Map<String, Int>? = null
    private val drawn = android.util.LruCache<Int, ImageBitmap>(4)

    /** Each name of the core's (`MessagePictures`) that is there, with its resource. Blocking the first time. */
    @Synchronized
    fun find(context: Context): Map<String, Int> = known ?: run {
        val names = CoreTodayMessages.pictureNames()
        val found = names.mapNotNull { name ->
            @android.annotation.SuppressLint("DiscouragedApi")
            val id = context.resources.getIdentifier(resourceName(name), "drawable", context.packageName)
            if (id == 0) null else name to id
        }.toMap()
        // Without an answer from the core the next question asks again.
        if (names.isNotEmpty()) known = found
        found
    }

    /** "yearLetterHero" as Android names it. */
    internal fun resourceName(name: String): String = name.replace(Regex("[A-Z]")) { "_" + it.value.lowercase() }

    /** The picture [name], null until it is read and for one this app does not carry. */
    @Composable
    fun remember(name: String?): ImageBitmap? {
        val context = LocalContext.current
        val picture by produceState(name?.let { known?.get(it) }?.let(drawn::get), name) {
            value = if (name == null) null else withContext(Dispatchers.IO) {
                val id = find(context)[name] ?: return@withContext null
                drawn.get(id) ?: runCatching { ImageBitmap.imageResource(context.resources, id) }.getOrNull()?.also { drawn.put(id, it) }
            }
        }
        return picture
    }
}

/**
 * Where the tips of the cards point: the middle of each ring as a share of the card's width, and the ring's colour. A
 * score that is not there has none, and its messages then have no tip.
 */
internal data class ForgeMessageRings(val charge: Ring? = null, val effort: Ring? = null, val rest: Ring? = null) {
    data class Ring(val place: Float, val tint: Color)

    fun ring(speaker: String): Ring? = when (speaker) {
        "charge" -> charge
        "effort" -> effort
        "rest" -> rest
        else -> null
    }
}

// MARK: - The stack

/** How far a card behind looks out, and how much narrower it is on each side. */
private val PEEK = 10.dp
/** How far a finger moves before the card follows, and how much of the page's edge belongs to the way back. */
private val EDGE = 24.dp
private val TIP = 11.dp
/** Milliseconds the old words take to go before new ones come in their place. */
private const val WORDS_OUT = 120

/**
 * The front card, the edges of the next two behind it, and what a finger does with them (iOS `ForgeMessageStackView`).
 * [coach] is the face beside what the coach says.
 */
@Composable
internal fun ForgeMessageStack(centre: ForgeMessageCentre, rings: ForgeMessageRings, coach: com.noop.core.CoreCoach.Identity?, figure: Boolean,
                               onOpen: (Card) -> Unit, onAct: (Card) -> Unit, onSkipTour: () -> Unit, onAway: () -> Unit) {
    val context = LocalContext.current
    val reduce = rememberReduceMotion()
    // The figure speaks the front card. Beside the largest letters there is no room for anybody.
    val wanted = figure && LocalDensity.current.fontScale < 1.5f && centre.cards.firstOrNull()?.spoken == true && TodayFigure.comes()
    // Comes when the card it speaks is there and no finger is on the page, goes when that card is gone.
    LaunchedEffect(wanted) {
        if (!wanted) return@LaunchedEffect TodayFigure.leave()
        while (centre.isTouched) delay(300)
        TodayFigure.come(context, reduce)
    }
    val beside = TodayFigure.place != TodayFigure.Place.Away
    // The card it spoke is gone, so the figure goes too, unless the next one is also its own.
    val dismissed = { card: Card ->
        if (card.spoken) {
            if (card.isFigure) onAway()
            TodayFigure.heard(context)
            if (beside && centre.cards.firstOrNull { it.id != card.id }?.spoken != true) TodayFigure.leave()
        }
    }
    val room by androidx.compose.animation.core.animateDpAsState(if (beside) FIGURE_ROOM else 0.dp, tween(if (reduce) 0 else 250), label = "figure")
    val high by androidx.compose.animation.core.animateDpAsState(if (beside) FIGURE_HEIGHT else 0.dp, tween(if (reduce) 0 else 250), label = "height")
    Box(Modifier.fillMaxWidth().heightIn(min = high)) {
        Box(Modifier.padding(end = room)) { Messages(centre, rings, coach, beside, onOpen, onAct, onSkipTour, dismissed) }
        if (beside) TodayFigureView(Modifier.align(Alignment.BottomEnd), reduce)
    }
}

@Composable
private fun Messages(centre: ForgeMessageCentre, rings: ForgeMessageRings, coach: com.noop.core.CoreCoach.Identity?, beside: Boolean,
                     onOpen: (Card) -> Unit, onAct: (Card) -> Unit, onSkipTour: () -> Unit, onDismissed: (Card) -> Unit) {
    val stage = when {
        centre.cards.isNotEmpty() -> 0
        centre.undoing != null -> 1
        else -> 2
    }
    val transition = updateTransition(stage, label = "messages")
    if (transition.currentState == 2 && transition.targetState == 2) return
    transition.AnimatedContent(transitionSpec = {
        // One text gives its place to the other: the old one is gone before the new one comes (iOS `ForgeWordsInTurn`).
        // The last card left the page already, so nothing of it is waited for.
        val out = if (initialState == 0) 0 else WORDS_OUT
        fadeIn(tween(200, delayMillis = out)) togetherWith fadeOut(tween(out)) using
            SizeTransform(clip = false) { _, _ -> spring(dampingRatio = 0.9f, stiffness = Spring.StiffnessMediumLow) }
    }) { at ->
        when (at) {
            0 -> Stack(centre, rings, coach, beside, onOpen, onAct, onSkipTour, onDismissed)
            1 -> Gone(centre)
            else -> Spacer(Modifier.fillMaxWidth())
        }
    }
}

/** Right after the last card: a line with the way back, then the gap closes. */
@Composable
private fun Gone(centre: ForgeMessageCentre) {
    val words = centre.words ?: return
    ForgeCard(Modifier.fillMaxWidth().padding(top = 16.dp), contentPadding = ForgeMetrics.space3) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Icon(Icons.Rounded.Inbox, contentDescription = null, tint = Forge.colors.textSecondary, modifier = Modifier.size(18.dp))
            Text(words.moved, style = Forge.type.footnote, color = Forge.colors.textSecondary,
                 modifier = Modifier.weight(1f).semantics { liveRegion = LiveRegionMode.Polite })
            MessageUndo(words.undo) { centre.undo() }
        }
    }
}

@Composable
private fun Stack(centre: ForgeMessageCentre, rings: ForgeMessageRings, coach: com.noop.core.CoreCoach.Identity?, beside: Boolean,
                  onOpen: (Card) -> Unit, onAct: (Card) -> Unit, onSkipTour: () -> Unit, onDismissed: (Card) -> Unit) {
    val cards = centre.cards
    val words = centre.words ?: return
    val context = LocalContext.current
    val density = LocalDensity.current
    val reduce = rememberReduceMotion()
    val view = LocalView.current
    val scope = rememberCoroutineScope()
    val drag = remember { Animatable(0f) }
    var leaving by remember { mutableStateOf(false) }
    var width by remember { mutableFloatStateOf(with(density) { 362.dp.toPx() }) }
    var left by remember { mutableFloatStateOf(0f) }
    var menu by remember { mutableStateOf(false) }
    LaunchedEffect(menu) { if (centre.menuOpen != menu) centre.menuOpen = menu }
    DisposableEffect(Unit) {
        onDispose { centre.menuOpen = false; ForgeMessageCentre.Hold.entries.forEach { centre.hold(it, false) } }
    }
    val screen = with(density) { LocalConfiguration.current.screenWidthDp.dp.toPx() }
    val front = cards.firstOrNull() ?: return
    // 0 at rest, 1 once the front card is gone: the next one grows with the finger.
    val progress = { (abs(drag.value) / width).coerceIn(0f, 1f) }

    fun opened(card: Card) {
        if (leaving) return
        onDismissed(card)
        centre.read(card, undo = false)
        onOpen(card)
    }

    // The card's own button. What answers the message puts it away; a way to help leaves it until it helped.
    fun acted(card: Card) {
        onAct(card)
        if (card.action in ANSWERS) centre.read(card, undo = false)
    }

    // Off the page to one side, then the next one is in front without another movement: it stood there already.
    fun wipe(card: Card, side: Int) {
        if (leaving) return
        leaving = true
        onDismissed(card)
        ForgeHaptic.COMMIT.play(view)
        scope.launch {
            drag.animateTo(side * width * 1.15f, tween(if (reduce) 200 else 250, easing = FastOutLinearInEasing))
            centre.read(card, undo = true)
            drag.snapTo(0f)
            leaving = false
            centre.hold(ForgeMessageCentre.Hold.SWIPE, false)
        }
    }

    // Once, ever: the front card moves aside and back, to show that it can be swiped.
    LaunchedEffect(cards.size > 1) {
        if (cards.size < 2 || reduce || context.screenReaderOn() || centre.nudged()) return@LaunchedEffect
        delay(1_200)
        if (drag.value != 0f || leaving) return@LaunchedEffect
        centre.markNudged()
        drag.animateTo(with(density) { -24.dp.toPx() }, tween(300))
        drag.animateTo(0f, spring(dampingRatio = 0.7f, stiffness = Spring.StiffnessMediumLow))
    }

    val settle = spring<Float>(dampingRatio = 0.9f, stiffness = Spring.StiffnessMediumLow)
    val current by rememberUpdatedState(front)
    val behind = minOf(2, cards.size - 1)
    Box(Modifier.fillMaxWidth().padding(top = 16.dp, bottom = PEEK * behind).height(IntrinsicSize.Min)
            .onSizeChanged { if (it.width > 0) width = it.width.toFloat() }
            .onGloballyPositioned { left = it.positionInWindow().x }) {
        // Stands there all the time, so a change of its words is said.
        Box(Modifier.size(1.dp).clearAndSetSemantics {
            liveRegion = LiveRegionMode.Assertive
            if (centre.said.isNotEmpty()) contentDescription = centre.said
        })
        cards.take(4).withIndex().reversed().forEach { (index, card) ->
            androidx.compose.runtime.key(card.id) {
                val depth = { maxOf(0f, index - progress()) }
                val face = Modifier.fillMaxWidth().fillMaxHeight().graphicsLayer {
                    val d = depth()
                    val scale = ((width - 2 * PEEK.toPx() * d) / width).coerceAtLeast(0.5f)
                    scaleX = scale
                    scaleY = scale
                    translationY = PEEK.toPx() * minOf(d, 2f)
                    transformOrigin = TransformOrigin(0.5f, 1f)
                    if (index == 0) {
                        transformOrigin = TransformOrigin(0.5f, 1.6f)
                        translationX = if (reduce) 0f else drag.value
                        rotationZ = if (reduce) 0f else drag.value / width * 3f
                        alpha = if (reduce) 1f - progress() else 1f
                    } else if (index > 2) alpha = progress()
                }
                if (index > 0) MessageFace(card, rings.ring(card.speaker), coach, beside, false, words, null, depth, face.clearAndSetSemantics {}, {}, {})
                else {
                    val actions = menuActions(centre, card, words, context, { acted(card) }, { opened(card) }, { wipe(card, -1) }, onSkipTour)
                    val undo = words.undo.takeIf { centre.undoing != null }
                    MessageFace(card, rings.ring(card.speaker), coach, beside, card.spoken && TodayFigure.place != TodayFigure.Place.Leaving, words, undo, depth,
                        face.pointerInput(Unit) {
                            sideways(allowed = { x -> left + x > EDGE.toPx() && left + x < screen - EDGE.toPx() && !leaving },
                                     moved = { x -> centre.hold(ForgeMessageCentre.Hold.SWIPE, true); scope.launch { drag.snapTo(x) } },
                                     ended = { x, velocity ->
                                         if (abs(x) > width / 3 || (abs(velocity) > 700.dp.toPx() && velocity * x > 0)) wipe(current, if (x < 0) -1 else 1)
                                         else { centre.hold(ForgeMessageCentre.Hold.SWIPE, false); scope.launch { drag.animateTo(0f, settle) } }
                                     })
                        }
                            .combinedClickable(interactionSource = remember { androidx.compose.foundation.interaction.MutableInteractionSource() }, indication = null, onLongClick = { menu = true }) { if (card.opens) opened(card) }
                            .clearAndSetSemantics {
                                contentDescription = card.spoken(words.warning, if (beside) TodayFigure.remark(card) else null)
                                if (card.opens) {
                                    role = Role.Button
                                    onClick(words.open) { opened(card); true }
                                }
                                customActions = actions.map { (title, run) -> CustomAccessibilityAction(title) { run(); true } }
                            },
                        onUndo = { centre.undo() }, onAct = { acted(card) })
                    // The same list for a long press and for TalkBack.
                    Box(Modifier.align(Alignment.BottomStart)) {
                        DropdownMenu(menu, onDismissRequest = { menu = false }) {
                            actions.forEach { (title, run) -> DropdownMenuItem(text = { Text(title) }, onClick = { menu = false; run() }) }
                        }
                    }
                }
            }
        }
    }
}

/** What answers a message and with it reads it (iOS `acted`). */
private val ANSWERS = setOf("doesntFit", "confirmWake", "accept", "answer")

private fun menuActions(centre: ForgeMessageCentre, card: Card, words: CoreTodayMessages.Words, context: Context, act: () -> Unit,
                        open: () -> Unit, wipe: () -> Unit, skipTour: () -> Unit): List<Pair<String, () -> Unit>> = buildList {
    if (card.action != null) card.actionTitle?.let { add(it to act) }
    if (card.opens) add(words.open to open)
    add(words.done to wipe)
    if (card.more != null) add(words.next to wipe)
    if (centre.undoing != null) add(words.undo to { centre.undo() })
    card.topic?.let { topic ->
        add(words.lessOften to { TodayNotices.add(context, topic, TodayNotices.LESS_OFTEN_KEY) })
        add(words.turnOff to { TodayNotices.add(context, topic, TodayNotices.MUTED_KEY); wipe() })
    }
    if (card.kind == "hint.tour") add(StudioText.t("Skip the tour") to skipTour)
}

/**
 * A sideways drag that starts only when it is one: half again as much sideways as up or down, and never at the page's
 * edges, which belong to the way back. From then on neither the page's scrolling nor its swipe to another day sees it.
 */
private suspend fun androidx.compose.ui.input.pointer.PointerInputScope.sideways(
    allowed: (Float) -> Boolean, moved: (Float) -> Unit, ended: (Float, Float) -> Unit) = awaitEachGesture {
    val down = awaitFirstDown(requireUnconsumed = false)
    if (!allowed(down.position.x)) return@awaitEachGesture
    val slop = viewConfiguration.touchSlop
    // Followed in the window's terms: the card moves with the finger, so its own say nothing.
    val tracker = VelocityTracker()
    var x = 0f
    var y = 0f
    var ours = false
    while (true) {
        val change = awaitPointerEvent().changes.firstOrNull { it.id == down.id } ?: break
        if (!ours && change.isConsumed) return@awaitEachGesture
        if (!change.pressed) {
            if (ours) { change.consume(); ended(x, tracker.calculateVelocity().x) }
            return@awaitEachGesture
        }
        val step = change.positionChange()
        x += step.x
        y += step.y
        tracker.addPosition(change.uptimeMillis, Offset(x, y))
        if (!ours) {
            if (abs(x) > slop && abs(x) > 1.5f * abs(y)) ours = true
            else if (abs(y) > slop) return@awaitEachGesture
        }
        if (ours) { change.consume(); moved(x) }
    }
    if (ours) ended(0f, 0f)
}

// MARK: - One card

/**
 * One message as it is drawn (iOS `ForgeMessageFace`): the words, the foot, the speaker's tip or face, the picture, the
 * surface. [undo] stands in place of the time right after the card before it was put away.
 * [beside]: the figure stands to the right, so no picture, no face and no ring; when it [speaks] this card, the tip points at it. [depth] is 0 in front, 1 and
 * 2 behind it; a card behind shows none of its words.
 */
@Composable
private fun MessageFace(card: Card, itsRing: ForgeMessageRings.Ring?, coach: com.noop.core.CoreCoach.Identity?, beside: Boolean, speaks: Boolean,
                        words: CoreTodayMessages.Words,
                        undo: String?, depth: () -> Float, modifier: Modifier, onUndo: () -> Unit, onAct: () -> Unit) {
    val colors = Forge.colors
    val large = LocalDensity.current.fontScale >= 1.5f
    // A picture never stands beside the largest letters, nor beside a button.
    val picture = ForgeMessagePictures.remember(card.picture.takeIf { !large && !beside && card.action == null })
    val ring = itsRing.takeIf { !beside }
    val hasFace = !large && !beside && picture == null && (card.speaker == "coach" || card.speaker == "strap")
    val surface = rememberMessageSurface()
    val shown = { (1f - depth() * 2).coerceIn(0f, 1f) }
    Box(modifier) {
        Column(Modifier.fillMaxWidth().fillMaxHeight().heightIn(min = if (beside) FIGURE_HEIGHT - 12.dp else 138.dp)
                   .drawBehind { with(surface) { draw(ring, shown(), if (speaks) shown() else 0f, depth(), picture) } }
                   .graphicsLayer { alpha = shown() }
                   .padding(start = 20.dp, end = 18.dp, top = if (picture == null) 18.dp else 15.dp, bottom = if (picture == null) 14.dp else 11.dp)) {
            Row(Modifier.padding(end = when { picture != null -> if (colors.dark) 78.dp else 90.dp; hasFace -> 60.dp; else -> 0.dp }),
                horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                if (card.warning) Icon(Icons.Rounded.Warning, contentDescription = null, modifier = Modifier.padding(top = 2.dp).size(18.dp),
                                       tint = ForgeTokens.StrandPalette.statusWarningForeground.resolve())
                Text(card.title, style = Forge.type.headline.copy(lineHeight = 22.sp), color = colors.text,
                     maxLines = if (large || card.full) Int.MAX_VALUE else 3, overflow = TextOverflow.Ellipsis)
            }
            if (card.body.isNotEmpty()) {
                Text(card.body, style = Forge.type.body.copy(lineHeight = 21.sp), color = colors.textSecondary,
                     maxLines = if (large || card.full) Int.MAX_VALUE else 3, overflow = TextOverflow.Ellipsis,
                     modifier = Modifier.padding(top = if (picture == null) 4.dp else 3.dp, end = if (picture == null) 0.dp else 92.dp))
            }
            // What the figure beside it adds in its own words.
            if (beside) TodayFigure.remark(card)?.let {
                Text(it, style = Forge.type.subhead.copy(fontWeight = FontWeight.Medium), color = colors.text, modifier = Modifier.padding(top = 8.dp))
            }
            Spacer(Modifier.weight(1f).heightIn(min = if (large) 12.dp else 8.dp))
            Foot(card, coach?.name.takeIf { card.speaker == "coach" && !hasFace }, large, undo, if (picture == null) 32.dp else 18.dp, onUndo, onAct)
        }
        if (hasFace) MessageSpeaker(card.speaker, coach, Modifier.align(Alignment.TopEnd).offset(x = (-18).dp, y = (-20).dp).graphicsLayer { alpha = shown() })
    }
}

@Composable
private fun Foot(card: Card, coachName: String?, large: Boolean, undo: String?, height: androidx.compose.ui.unit.Dp, onUndo: () -> Unit,
                 onAct: () -> Unit) {
    val colors = Forge.colors
    val action = card.actionTitle?.takeIf { card.action != null }
    val times: @Composable (Modifier) -> Unit = { m ->
        Row(m, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            if (undo != null) MessageUndo(undo, onUndo)
            else Text(listOfNotNull(coachName, card.time.ifEmpty { null }).joinToString(" · "), style = Forge.type.footnote, color = colors.textTertiary)
            card.more?.let { Text(it, style = Forge.type.footnote, color = colors.textTertiary) }
        }
    }
    if (large) Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        times(Modifier)
        action?.let {
            Box(Modifier.fillMaxWidth().heightIn(min = 50.dp).clip(CircleShape).background(colors.systemFill).clickable(role = Role.Button, onClick = onAct)
                    .padding(horizontal = 14.dp, vertical = 8.dp), contentAlignment = Alignment.Center) {
                Text(it, style = Forge.type.body.copy(fontWeight = FontWeight.Medium), color = colors.text)
            }
        }
    } else Row(Modifier.fillMaxWidth().heightIn(min = height), verticalAlignment = Alignment.CenterVertically) {
        times(Modifier.weight(1f))
        action?.let {
            // 32 high as it is drawn, 48 where a finger may meet it: the rest reaches into the card's own margins.
            Box(Modifier.height(32.dp).clip(CircleShape).background(colors.systemFill).clickable(role = Role.Button, onClick = onAct)
                    .padding(horizontal = 14.dp), contentAlignment = Alignment.Center) {
                Text(it, style = Forge.type.body.copy(fontWeight = FontWeight.Medium), color = colors.text, maxLines = 1)
            }
        }
    }
}

/** "Undo" with its arrow, where the time stood. */
@Composable
private fun MessageUndo(title: String, onClick: () -> Unit) {
    Row(Modifier.heightIn(min = 32.dp).clickable(role = Role.Button, onClick = onClick).padding(end = 6.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
        Icon(Icons.AutoMirrored.Rounded.Undo, contentDescription = null, tint = Forge.colors.accent, modifier = Modifier.size(15.dp))
        Text(title, style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.accent)
    }
}

/** The coach's face or the strap, in a gap of the page's colour, over the card's upper edge. */
@Composable
private fun MessageSpeaker(speaker: String, coach: com.noop.core.CoreCoach.Identity?, modifier: Modifier) {
    Box(modifier.background(Forge.colors.canvas, CircleShape).padding(3.5.dp)) {
        if (speaker == "coach") com.noop.ui.CoachIdentityAvatar(coach, 52.dp)
        else Image(painterResource(R.drawable.device_strap), contentDescription = null, contentScale = ContentScale.Crop,
                   modifier = Modifier.size(52.dp).clip(CircleShape))
    }
}

@Composable
private fun rememberMessageSurface(): MessageSurface {
    val colors = Forge.colors
    val radius = ForgeMetrics.cardRadius
    return remember(colors, radius) { MessageSurface(colors, radius) }
}

/** The card's surface with the tip under the ring that speaks, its light, and the photograph at its right edge. */
private class MessageSurface(private val colors: ForgeColors, private val radius: androidx.compose.ui.unit.Dp) {
    fun DrawScope.draw(ring: ForgeMessageRings.Ring?, tip: Float, side: Float, depth: Float, picture: ImageBitmap?) {
        val r = radius.toPx()
        val shape = outline(r, ring?.let { it.place * size.width }, tip, side)
        if (!colors.dark && colors.shadowTint.alpha > 0f) shadow(shape)
        drawPath(shape, colors.surface)
        clipPath(shape) {
            // Behind: darker where the card in front lies on it, its lower edge lit.
            if (depth > 0f) drawRect(Brush.verticalGradient(listOf(Color.Black.copy(alpha = if (colors.dark) 0.35f else 0.10f),  // theme-ok: shade of the card in front
                                                                   Color.Transparent)), alpha = minOf(1f, depth))
            if (picture != null) photo(picture, tip)
            if (ring != null && tip > 0f) {
                val s = if (colors.dark) 1f else 0.5f
                val at = Offset(ring.place * size.width, 0f)
                drawCircle(Brush.radialGradient(0f to ring.tint.copy(alpha = 0.40f * s), 0.5f to ring.tint.copy(alpha = 0.13f * s),
                                                1f to ring.tint.copy(alpha = 0f), center = at, radius = 90.dp.toPx()),
                           radius = 90.dp.toPx(), center = at, alpha = tip)
            }
        }
        if (ring != null && tip > 0f) {
            val edge = ring.tint.copy(alpha = (if (colors.dark) 0.55f else 0.35f) * tip)
            drawPath(shape, Brush.radialGradient(0f to edge, 0.5f to edge.copy(alpha = edge.alpha * 0.35f), 1f to edge.copy(alpha = 0f),
                                                 center = Offset(ring.place * size.width, 0f), radius = 90.dp.toPx()), style = Stroke(1.dp.toPx()))
        }
        if (depth > 0f) drawPath(shape, Brush.verticalGradient(0.5f to Color.Transparent,
                                                               1f to Color.White.copy(alpha = if (colors.dark) 0.17f else 0.9f),  // theme-ok: light on the lower edge
                                                               startY = 0f, endY = size.height), style = Stroke(1.dp.toPx()))
    }

    /** The rounded card with a tip on its upper edge: 44 wide at its foot, soft shoulders, a small round point. It keeps
     *  clear of the corners. [tip] is 0 sunk in, 1 out. */
    private fun DrawScope.outline(r: Float, tipX: Float?, tip: Float, side: Float): Path {
        val plain = Path().apply { addRoundRect(RoundRect(Rect(Offset.Zero, size), CornerRadius(r, r))) }
        val body = if (side <= 0.01f) plain else Path().apply { op(plain, sideTip(r, side), PathOperation.Union) }
        if (tipX == null || tip <= 0.01f) return body
        val half = 22.dp.toPx()
        val h = TIP.toPx() * tip
        val x = tipX.coerceIn(r + half, maxOf(r + half, size.width - r - half))
        val point = Path().apply {
            moveTo(x - half, 1f)
            lineTo(x - half, 0f)
            cubicTo(x - half * 0.45f, 0f, x - half * 0.30f, -h, x, -h)
            cubicTo(x + half * 0.30f, -h, x + half * 0.45f, 0f, x + half, 0f)
            lineTo(x + half, 1f)
            close()
        }
        return Path().apply { op(body, point, PathOperation.Union) }
    }

    /** The tip on the right edge, at the height of the figure's mouth. */
    private fun DrawScope.sideTip(r: Float, side: Float): Path {
        val half = 9.dp.toPx()
        val w = 10.dp.toPx() * side
        val x = size.width
        val y = minOf(maxOf(26.dp.toPx(), r * 0.6f + half), size.height - r - half)
        return Path().apply {
            moveTo(x - 1f, y - half)
            lineTo(x, y - half)
            cubicTo(x, y - half * 0.45f, x + w, y - half * 0.30f, x + w, y)
            cubicTo(x + w, y + half * 0.30f, x, y + half * 0.45f, x, y + half)
            lineTo(x - 1f, y + half)
            close()
        }
    }

    /** The card's soft shadow, outside of it only, as [ForgeCard] draws it in a light look. */
    private fun DrawScope.shadow(shape: Path) = clipPath(shape, ClipOp.Difference) {
        drawIntoCanvas { canvas ->
            val paint = android.graphics.Paint().apply {
                isAntiAlias = true
                setShadowLayer(12.dp.toPx(), 0f, 4.dp.toPx(), colors.shadowTint.copy(alpha = colors.shadowTint.alpha * 0.12f).toArgb())
            }
            val body = size
            canvas.nativeCanvas.drawRoundRect(0f, 0f, body.width, body.height, radius.toPx(), radius.toPx(), paint)
        }
    }

    /** The photograph at the right edge, as high as the card and cut by its outline. In a dark look it fades towards the
     *  words, else it ends in a straight edge. */
    private fun DrawScope.photo(picture: ImageBitmap, alpha: Float) {
        val w = size.height * 1.5f
        val place = Rect(size.width - w, 0f, size.width, size.height)
        fun image() {
            // Cut to 3:2 around its middle, whatever its own shape.
            val scale = maxOf(w / picture.width, size.height / picture.height)
            val cut = IntSize((w / scale).toInt(), (size.height / scale).toInt())
            drawImage(picture, IntOffset((picture.width - cut.width) / 2, (picture.height - cut.height) / 2), cut,
                      IntOffset(place.left.toInt(), 0), IntSize(w.toInt() + 1, size.height.toInt() + 1), alpha)
        }
        if (!colors.dark) {
            val edge = 104.dp.toPx()
            clipPath(Path().apply { addRect(Rect(size.width - edge, 0f, size.width, size.height)) }) { image() }
            return
        }
        drawIntoCanvas { canvas ->
            canvas.saveLayer(place, Paint())
            image()
            val stops = PHOTO_FADE.map { (fromRight, seen) -> (1f - fromRight.dp.toPx() / w).coerceIn(0f, 1f) to Color.Black.copy(alpha = seen) }  // theme-ok: alpha mask
            drawRect(Brush.horizontalGradient(*stops.toTypedArray(), startX = place.left, endX = place.right), place.topLeft, place.size,
                     blendMode = BlendMode.DstIn)
            canvas.restore()
        }
    }

    private companion object {
        /** How much of the photograph is seen, by the distance from the card's right edge. */
        val PHOTO_FADE = listOf(176f to 0f, 112f to 0.10f, 98f to 0.24f, 84f to 0.68f, 72f to 0.93f, 62f to 1f)
    }
}

/** On the page that carries the card: no new message slides in while a finger is on it. Every touch is seen first and
 *  taken from nobody. */
@Composable
internal fun Modifier.holdsMessages(): Modifier {
    val context = LocalContext.current.applicationContext
    val centre = remember { ForgeMessageCentre.of(context) }
    return pointerInput(centre) {
        awaitPointerEventScope {
            while (true) {
                val event = awaitPointerEvent(androidx.compose.ui.input.pointer.PointerEventPass.Initial)
                centre.hold(ForgeMessageCentre.Hold.FINGER, event.changes.any { it.pressed })
            }
        }
    }
}
