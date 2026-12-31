package com.noop.ui.forge

import android.content.Context
import android.os.PowerManager
import androidx.annotation.DrawableRes
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.EmojiPeople
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import com.noop.R
import com.noop.core.CoreFigure
import com.noop.core.CoreStudio.str
import com.noop.core.CoreTodayMessages
import com.noop.core.StudioText
import com.noop.ui.NoopPrefs
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

/*
 * Fork (DX23876): the figure, as iOS's `Forge/Figure`. Who was chosen, how they stand on Today, and what they do there and at the
 * other places (`ForgeFigureCompanion.kt`). It speaks
 * the advice of the day, or, on a day without a message, a sentence of its own; never both, and once one of its messages was put
 * away it says nothing of its own that day. Every rule about what it says and does is the core's (`Figure`, `MessageKinds.figureSays`). Analysis migration required: no.
 */
internal object TodayFigure {
    enum class Place { Away, Coming, Standing, Leaving }

    /** How it stands today, as the core said it. */
    data class Shown(val person: String, val stills: List<String>, val standing: String?, val remarks: Map<String, String>, val enter: List<String>, val leave: List<String>,
                     val text: String?, val entryId: String?) {
        /** The names are names and are never translated. */
        val name: String get() = person.replaceFirstChar { it.uppercase() }
    }
    data class Ask(val title: String, val text: String, val no: String)

    var shown by mutableStateOf<Shown?>(null)
        private set
    /** The words of the one offer while Today may ask. */
    var ask by mutableStateOf<Ask?>(null)
        private set
    var place by mutableStateOf(Place.Away)
        private set
    /** Who stands anywhere at all; null is nobody. */
    var person by mutableStateOf<String?>(null)
        private set
    /** What it does at every place, in the order it is played, as the core said it for today. */
    var spots by mutableStateOf<Map<String, List<FigureScene>>>(emptyMap())
        private set
    private var spotsAt = 0L
    /** Counted up by every choice: what was asked before it no longer counts, or somebody turned off could come back. */
    private var asked = 0
    /** What it does on Today, or did last. */
    var turn by mutableStateOf<FigureTurn?>(null)
        private set
    /** Counted up by a choice, so Today reads again. */
    var choices by mutableIntStateOf(0)
        private set
    var clips by mutableStateOf<FigureClips?>(null)
        private set
    private var clipsOf: String? = null
    private var left by mutableStateOf<String?>(null)

    /** The day it walked in: later that day it simply stands there. */
    private const val CAME = "figure.cameDay"
    /** The day a message it spoke was put away. */
    private const val LEFT = "figure.leftDay"
    /** The gesture seen last, wherever that was: never the same twice in a row. Of this phone only. */
    private const val LAST = "figure.lastGesture"
    private fun today() = java.time.LocalDate.now().toString()
    private fun heardToday(context: Context) = (left ?: NoopPrefs.of(context).getString(LEFT, null)) == today()

    /** A few words of its own under a message it says. */
    fun remark(card: CoreTodayMessages.Card): String? = shown?.remarks?.get(card.kind)?.takeIf { card.spoken }

    /** Somebody was chosen, and how they stand is known. */
    fun comes(): Boolean = shown != null

    /** With reduced motion and the battery saver a gesture is one picture. */
    fun moves(context: Context, reduce: Boolean): Boolean =
        !reduce && context.getSystemService(PowerManager::class.java)?.isPowerSaveMode != true

    /** What it does when it is seen, or after a tap, at a place. Remembered as the last one. */
    suspend fun act(context: Context, spot: String, tapped: Boolean): FigureTurn? {
        val scenes = spots[spot].orEmpty().ifEmpty { return null }
        val prefs = NoopPrefs.of(context)
        val at = CoreFigure.next(context, scenes.map { it.gesture }, prefs.getString(LAST, null), tapped).json?.optInt("at", 0) ?: return null
        val scene = scenes.getOrNull(at) ?: return null
        prefs.edit().putString(LAST, scene.gesture).apply()
        return FigureTurn(scene)
    }

    private suspend fun perform(context: Context, tapped: Boolean = false) { act(context, "today", tapped)?.let { turn = it } }

    /** Who stands there and what is true today; null when it could not be read, then what stood there stays. */
    private suspend fun learn(context: Context, poseOnly: Boolean): JSONObject? {
        demo(context)
        val mine = asked
        val look = demoLook()
        val a = CoreFigure.read(context, poseOnly, look?.takeIf { it.startsWith(PLAY) }?.removePrefix(PLAY)).json ?: return null
        if (mine != asked) return null
        val who = a.str("person")
        // Its clips are known before it is, or a place would show the wrong picture for a moment.
        if (who != null && clipsOf != who) {
            val found = withContext(Dispatchers.IO) { FigureClips.load(context, who) }
            if (mine != asked) return null
            clips = found
            clipsOf = who
        }
        if (person != who) { turn = null; person = who }
        val all = a.optJSONObject("spots")
        spots = all?.keys()?.asSequence()?.associateWith { FigureScene.list(all.optJSONArray(it)) }.orEmpty()
        if (who != null && look != null && !look.startsWith(PLAY)) spots = spots.mapValues { listOf(FigureScene("photo", emptyList(), "figure_${who}_$look")) }
        spotsAt = android.os.SystemClock.elapsedRealtime()
        if (who == null) {
            shown = null
            place = Place.Away
        } else ask = null
        return a
    }

    /** For the places beside Today. After a workout or a medal the day is another one, so there it is read [again]. */
    suspend fun readSpots(context: Context, again: Boolean) {
        val fresh = spotsAt > 0 && android.os.SystemClock.elapsedRealtime() - spotsAt < 600_000
        if (fresh && (!again || person == null)) return
        learn(context, poseOnly = true)
    }

    /** [poseOnly]: a message stands on Today, so only the pose is asked for and the sentence of the day stays free. */
    suspend fun read(context: Context, poseOnly: Boolean) {
        val before = spots["today"]?.firstOrNull()?.gesture
        val a = learn(context, poseOnly || heardToday(context)) ?: return
        val person = a.str("person")
        if (person == null) {
            ask = a.str("askTitle")?.let { Ask(it, a.str("askText").orEmpty(), a.str("askNo").orEmpty()) }
            return
        }
        // Without a pose the core could not tell whether to keep quiet: then nobody stands there.
        // A photo's picture (`demo_figure` "marv:night2").
        val look = demoLook()?.takeUnless { it.startsWith(PLAY) }
        val stills = look?.let { listOf("figure_${person}_$it") } ?: a.optJSONArray("stills").words().ifEmpty { return }
        val remarks = a.optJSONObject("remarks")?.let { r -> r.keys().asSequence().associateWith { r.getString(it) } }.orEmpty()
        val other = shown?.stills != stills
        shown = Shown(person, stills, if (look == null) a.str("standing") else null, remarks, a.optJSONArray("enter").words(), a.optJSONArray("leave").words(), a.str("text"), a.str("entryId"))
        // Something happened while it stood there: it reacts. Another hour only changes its clothes.
        if (place == Place.Standing && before != null && spots["today"]?.firstOrNull()?.gesture != before) perform(context)
        else if (other) turn = null
    }

    /** [person] null is nobody. False when it could not be kept. */
    suspend fun choose(context: Context, person: String?): Boolean {
        asked++
        if (!CoreFigure.choose(context, person).ok) return false
        if (person != null) keepLeft(context, null)
        // Nobody holds at once, whether or not the reading below comes back.
        else {
            this.person = null
            spots = emptyMap()
            shown = null
            turn = null
            place = Place.Away
        }
        ask = null
        read(context, poseOnly = true)
        choices++
        return true
    }

    /** The switch: on brings back who stood there last. */
    suspend fun switched(context: Context, on: Boolean): Boolean {
        if (!on) return choose(context, null)
        return choose(context, CoreFigure.choice(context).json?.str("last") ?: return false)
    }

    /** Walks in the first time of a day where it has the clips for it, else it stands there; then it reacts to the day. */
    suspend fun come(context: Context, reduce: Boolean) {
        if (!comes() || (place != Place.Away && place != Place.Leaving)) return
        val prefs = NoopPrefs.of(context)
        val first = prefs.getString(CAME, null) != today()
        prefs.edit().putString(CAME, today()).apply()
        turn = null
        place = if (first && clips != null && moves(context, reduce) && place == Place.Away) Place.Coming else Place.Standing
        if (place == Place.Standing) perform(context)
    }

    /** A card it spoke was put away or opened: it comes again with the next message and has no sentence of its own today. */
    fun heard(context: Context) = keepLeft(context, today())

    fun leave() {
        if (place == Place.Standing || place == Place.Coming) place = Place.Leaving
    }

    suspend fun done(context: Context, of: Place) {
        if (place != of) return
        if (of == Place.Leaving) place = Place.Away
        if (of == Place.Coming) { place = Place.Standing; perform(context) }
    }

    /** A tap plays the next gesture that fits the day. */
    suspend fun tapped(context: Context) {
        if (place == Place.Standing) perform(context, tapped = true)
    }

    /** Its own sentence was put away: the conversation ledger keeps that. */
    suspend fun putAway(context: Context) {
        val id = shown?.entryId ?: return
        shown = shown?.copy(text = null, entryId = null)
        withContext(Dispatchers.IO) { com.noop.notif.ConversationGate.mark(id, "putAway") }
    }

    private fun keepLeft(context: Context, day: String?) {
        left = day ?: ""
        NoopPrefs.of(context).edit().apply { if (day == null) remove(LEFT) else putString(LEFT, day) }.apply()
    }

    private var demoDone = false
    /** "marv:play-cheer" plays that gesture at every place, "marv:night2" shows that picture. */
    private const val PLAY = "play-"
    private fun demoLook(): String? = ForgeDemoStart.figure?.substringAfter(":", "")?.ifEmpty { null }

    /** A photo's figure (`demo_figure`, iOS `--demo-figure`): chosen in the demo's own store. */
    private suspend fun demo(context: Context) {
        val word = ForgeDemoStart.figure ?: return
        if (demoDone) return
        demoDone = true
        NoopPrefs.of(context).edit().remove(CAME).remove(LEFT).apply()
        if (word == "offer") CoreFigure.reopen(context) else CoreFigure.choose(context, word.substringBefore(":"))
    }

    private fun JSONArray?.words(): List<String> = this?.let { a -> List(a.length()) { a.getString(it) } }.orEmpty()

    /** The pictures this app carries, by the name the core gives them (`Figure.Person.still`). */
    @DrawableRes
    fun picture(name: String): Int = when (name) {
        "figure_svea" -> R.drawable.figure_svea
        "figure_svea_action" -> R.drawable.figure_svea_action
        "figure_svea_morning" -> R.drawable.figure_svea_morning
        "figure_svea_training" -> R.drawable.figure_svea_training
        "figure_svea_after" -> R.drawable.figure_svea_after
        "figure_svea_rest" -> R.drawable.figure_svea_rest
        "figure_svea_night" -> R.drawable.figure_svea_night
        "figure_svea_morning0" -> R.drawable.figure_svea_morning0
        "figure_svea_training0" -> R.drawable.figure_svea_training0
        "figure_svea_after0" -> R.drawable.figure_svea_after0
        "figure_svea_rest0" -> R.drawable.figure_svea_rest0
        "figure_svea_night0" -> R.drawable.figure_svea_night0
        "figure_marv_morning0" -> R.drawable.figure_marv_morning0
        "figure_marv_training0" -> R.drawable.figure_marv_training0
        "figure_marv_after0" -> R.drawable.figure_marv_after0
        "figure_marv_rest0" -> R.drawable.figure_marv_rest0
        "figure_marv_night0" -> R.drawable.figure_marv_night0
        "figure_grist_morning0" -> R.drawable.figure_grist_morning0
        "figure_grist_training0" -> R.drawable.figure_grist_training0
        "figure_grist_after0" -> R.drawable.figure_grist_after0
        "figure_grist_rest0" -> R.drawable.figure_grist_rest0
        "figure_grist_night0" -> R.drawable.figure_grist_night0
        "figure_grist_morning" -> R.drawable.figure_grist_morning
        "figure_grist_training" -> R.drawable.figure_grist_training
        "figure_grist_after" -> R.drawable.figure_grist_after
        "figure_grist_rest" -> R.drawable.figure_grist_rest
        "figure_grist_night" -> R.drawable.figure_grist_night
        "figure_marv_morning" -> R.drawable.figure_marv_morning
        "figure_marv_training" -> R.drawable.figure_marv_training
        "figure_marv_after" -> R.drawable.figure_marv_after
        "figure_marv_rest" -> R.drawable.figure_marv_rest
        "figure_marv_night" -> R.drawable.figure_marv_night
        "figure_svea_calm" -> R.drawable.figure_svea_calm
        "figure_svea_calm2" -> R.drawable.figure_svea_calm2
        "figure_svea_proud" -> R.drawable.figure_svea_proud
        "figure_svea_waving" -> R.drawable.figure_svea_waving
        "figure_svea_sleepy" -> R.drawable.figure_svea_sleepy
        "figure_svea_morning2" -> R.drawable.figure_svea_morning2
        "figure_svea_training2" -> R.drawable.figure_svea_training2
        "figure_svea_after2" -> R.drawable.figure_svea_after2
        "figure_svea_rest2" -> R.drawable.figure_svea_rest2
        "figure_svea_night2" -> R.drawable.figure_svea_night2
        "figure_grist_calm" -> R.drawable.figure_grist_calm
        "figure_grist_calm2" -> R.drawable.figure_grist_calm2
        "figure_grist_proud" -> R.drawable.figure_grist_proud
        "figure_grist_waving" -> R.drawable.figure_grist_waving
        "figure_grist_sleepy" -> R.drawable.figure_grist_sleepy
        "figure_grist_morning2" -> R.drawable.figure_grist_morning2
        "figure_grist_training2" -> R.drawable.figure_grist_training2
        "figure_grist_after2" -> R.drawable.figure_grist_after2
        "figure_grist_rest2" -> R.drawable.figure_grist_rest2
        "figure_grist_night2" -> R.drawable.figure_grist_night2
        "figure_marv_calm" -> R.drawable.figure_marv_calm
        "figure_marv_calm2" -> R.drawable.figure_marv_calm2
        "figure_marv_proud" -> R.drawable.figure_marv_proud
        "figure_marv_waving" -> R.drawable.figure_marv_waving
        "figure_marv_sleepy" -> R.drawable.figure_marv_sleepy
        "figure_marv_morning2" -> R.drawable.figure_marv_morning2
        "figure_marv_training2" -> R.drawable.figure_marv_training2
        "figure_marv_after2" -> R.drawable.figure_marv_after2
        "figure_marv_rest2" -> R.drawable.figure_marv_rest2
        "figure_marv_night2" -> R.drawable.figure_marv_night2
        "figure_marv" -> R.drawable.figure_marv
        "figure_marv_action" -> R.drawable.figure_marv_action
        "figure_svea_cheer1" -> R.drawable.figure_svea_cheer1
        "figure_svea_cheer2" -> R.drawable.figure_svea_cheer2
        "figure_svea_stretch1" -> R.drawable.figure_svea_stretch1
        "figure_svea_stretch2" -> R.drawable.figure_svea_stretch2
        "figure_svea_yawn" -> R.drawable.figure_svea_yawn
        "figure_svea_run1" -> R.drawable.figure_svea_run1
        "figure_svea_run2" -> R.drawable.figure_svea_run2
        "figure_svea_relax" -> R.drawable.figure_svea_relax
        "figure_svea_fun1" -> R.drawable.figure_svea_fun1
        "figure_svea_fun2" -> R.drawable.figure_svea_fun2
        "figure_grist_cheer1" -> R.drawable.figure_grist_cheer1
        "figure_grist_cheer2" -> R.drawable.figure_grist_cheer2
        "figure_grist_stretch1" -> R.drawable.figure_grist_stretch1
        "figure_grist_stretch2" -> R.drawable.figure_grist_stretch2
        "figure_grist_yawn" -> R.drawable.figure_grist_yawn
        "figure_grist_run1" -> R.drawable.figure_grist_run1
        "figure_grist_run2" -> R.drawable.figure_grist_run2
        "figure_grist_relax" -> R.drawable.figure_grist_relax
        "figure_grist_fun1" -> R.drawable.figure_grist_fun1
        "figure_grist_fun2" -> R.drawable.figure_grist_fun2
        "figure_marv_cheer1" -> R.drawable.figure_marv_cheer1
        "figure_marv_cheer2" -> R.drawable.figure_marv_cheer2
        "figure_marv_stretch1" -> R.drawable.figure_marv_stretch1
        "figure_marv_stretch2" -> R.drawable.figure_marv_stretch2
        "figure_marv_yawn" -> R.drawable.figure_marv_yawn
        "figure_marv_run1" -> R.drawable.figure_marv_run1
        "figure_marv_run2" -> R.drawable.figure_marv_run2
        "figure_marv_relax" -> R.drawable.figure_marv_relax
        "figure_marv_fun1" -> R.drawable.figure_marv_fun1
        "figure_marv_fun2" -> R.drawable.figure_marv_fun2
        else -> R.drawable.figure_grist
    }
}

/** What the figure says by itself, as a card (iOS `TodayMessages.Card.figure`). It never enters the inbox or the order. */
internal fun TodayFigure.Shown.card(): CoreTodayMessages.Card? {
    val sentence = text ?: return null
    return CoreTodayMessages.Card(id = entryId ?: return null, kind = CoreFigure.KIND, title = sentence, body = "", speaker = "none", warning = false,
                                  picture = null, page = null, action = null, actionTitle = null, time = name, more = null, position = "", opens = false,
                                  inbox = null, full = true, topic = null, spoken = true, raw = "{}")
}

internal val CoreTodayMessages.Card.isFigure: Boolean get() = kind == CoreFigure.KIND

/** The figure's middle from the right edge of the page's content, and what the card beside it leaves free. */
private val MIDDLE = 28.dp
internal val FIGURE_ROOM = 76.dp
internal val FIGURE_HEIGHT = 164.dp
private val PLACE = 60.dp

/**
 * The figure at the right of Today's message, its soles on the lower edge of the box it stands in. It walks out over the page's edge
 * and says nothing to a screen reader. A video runs only while it moves; then the still picture stands there.
 */
@Composable
internal fun TodayFigureView(modifier: Modifier, reduceMotion: Boolean) {
    // Also while the battery is saved, or a picture is taken for the theme editor.
    val reduce = reduceMotion || com.noop.ui.rememberPoseStill()
    val context = LocalContext.current
    val shown = TodayFigure.shown ?: return
    val place = TodayFigure.place
    if (place == TodayFigure.Place.Away) return
    val clips = TodayFigure.clips
    val seen = remember { Animatable(0f) }
    // What plays now; a clip's first picture hides the still, its end brings it back.
    var run by remember { mutableStateOf<FigureWay?>(null) }

    val scope = rememberCoroutineScope()
    var onScreen by remember { mutableStateOf(true) }

    LaunchedEffect(place, shown.person) {
        val moves = TodayFigure.moves(context, reduce)
        fun plays(names: List<String>, from: Boolean) =
            clips?.takeIf { moves && it.has(names) }?.let { FigureWay(it, it.clips(names), arrives = from) }
        when (place) {
            TodayFigure.Place.Coming -> {
                run = plays(shown.enter, from = true)
                if (run == null) { seen.animateTo(1f, tween(250)); scope.launch { TodayFigure.done(context, place) } }
            }
            TodayFigure.Place.Leaving -> {
                run = plays(shown.leave, from = false)
                if (run == null) { seen.animateTo(0f, tween(250)); scope.launch { TodayFigure.done(context, place) } }
            }
            else -> {
                run = null
                seen.animateTo(1f, tween(250))
            }
        }
    }
    val now by rememberUpdatedState(place)
    Box(modifier.offset(x = PLACE / 2 - MIDDLE).size(PLACE, FIGURE_HEIGHT).clearAndSetSemantics {}
            .onFigureScreen { onScreen = it }
            .pointerInput(Unit) { detectTapGestures { scope.launch { TodayFigure.tapped(context) } } }, contentAlignment = Alignment.BottomCenter) {
        val turn = TodayFigure.turn
        val standing = shown.standing?.takeIf { !reduce && clips != null } ?: shown.stills.first()
        FigureStage(turn?.scene?.let { it.rests(clips.gesture(it, !reduce) != null) } ?: standing, turn, moves = !reduce && onScreen, tall = FIGURE_HEIGHT, clips = clips,
                    seen = { seen.value })
        run?.let { r ->
            androidx.compose.runtime.key(r) {
                FigurePlayer(r, FIGURE_HEIGHT, onFirst = { scope.launch { seen.snapTo(0f) } }) {
                    scope.launch {
                        seen.snapTo(if (now == TodayFigure.Place.Leaving) 0f else 1f)
                        if (run === r) run = null
                        TodayFigure.done(context, now)
                    }
                }
            }
        }
    }
}

/** The clips of one way, one after another, moved over the page as far as each says (`way`), for a figure [tall] from the soles to the hair. */
@Composable
internal fun FigurePlayer(run: FigureWay, tall: Dp, onFirst: () -> Unit, onEnd: () -> Unit) {
    val density = LocalDensity.current.density
    var turn by remember { mutableIntStateOf(-1) }
    val moved = remember { mutableFloatStateOf(run.start) }
    val first by rememberUpdatedState(onFirst)
    val end by rememberUpdatedState(onEnd)
    LaunchedEffect(turn) {
        val clip = run.clips.getOrNull(turn) ?: return@LaunchedEffect
        val from = run.start + run.clips.take(turn).sumOf { it.total.toDouble() }.toFloat()
        val began = withFrameNanos { it }
        while (true) {
            val at = withFrameNanos { it }
            moved.floatValue = from + clip.moved((at - began) / 1e9f * run.book.framesPerSecond)
        }
    }
    val stage = run.book.stage
    val size = tall / FIGURE_HEIGHT
    AndroidView(
        factory = { FigureClipView(it, run, onClip = { i -> turn = i; if (i == 0) first() }, onEnd = { end() }) },
        onRelease = { it.release() },
        modifier = Modifier.wrapContentSize(Alignment.BottomCenter, unbounded = true).offset(y = (stage.below * size).dp)
            .graphicsLayer { translationX = moved.floatValue * size * density }.size((stage.width * size).dp, (stage.height * size).dp))
}

// MARK: - Choosing

/** The three to choose from, as pictures with their names. Nobody is not among them: that is the switch, or the offer's button (iOS `FigureChoices`). */
@Composable
internal fun FigureChoices(people: List<JSONObject>, chosen: String?, ring: Color = Forge.colors.accent, onChoose: (String) -> Unit) {
    val large = LocalDensity.current.fontScale >= 1.5f
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        people.chunked(if (large) 2 else people.size.coerceAtLeast(1)).forEach { row ->
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                row.forEach { who ->
                    val id = who.str("person").orEmpty()
                    val isOn = id == chosen
                    val shape = RoundedCornerShape(ForgeMetrics.innerRadius)
                    Column(Modifier.weight(1f).clip(shape).background(Forge.colors.systemFill)
                               .then(if (isOn) Modifier.border(2.dp, ring, shape) else Modifier)
                               .clickable(role = Role.Button) { onChoose(id) }
                               .semantics(mergeDescendants = true) { selected = isOn }
                               .padding(vertical = 10.dp, horizontal = 4.dp),
                           horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Box(Modifier.height(96.dp), contentAlignment = Alignment.Center) {
                            Image(painterResource(TodayFigure.picture(who.str("still").orEmpty())), contentDescription = null, contentScale = ContentScale.Fit)
                        }
                        Text(who.str("name").orEmpty(), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text, maxLines = 1)
                    }
                }
                if (large && row.size == 1) Box(Modifier.weight(1f))
            }
        }
    }
}

@Composable
private fun rememberFigureChoice(): JSONObject? {
    val context = LocalContext.current
    val choice by produceState<JSONObject?>(null, TodayFigure.choices) { value = CoreFigure.choice(context).json ?: value }
    return choice
}

/** Asked once, after the first full week, and only where no message stands. */
@Composable
internal fun FigureOfferCard(ask: TodayFigure.Ask) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val people = rememberFigureChoice()?.optJSONArray("people").jsonItems()
    var failed by remember { mutableStateOf(false) }
    val choose = { who: String? -> scope.launch { failed = !TodayFigure.choose(context, who) }; Unit }
    ForgeCard(Modifier.fillMaxWidth().padding(top = 16.dp)) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            Text(ask.title, Modifier.semantics { heading() }, style = Forge.type.headline, color = Forge.colors.text)
            ForgeQuietText(ask.text)
            FigureChoices(people, chosen = null, onChoose = choose)
            Box(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Button) { choose(null) }, contentAlignment = Alignment.Center) {
                Text(ask.no, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.textSecondary)
            }
            if (failed) ForgeQuietText(StudioText.t("This could not be saved. Try again."))
        }
    }
}

/** The one switch, on Settings, Appearance and on the Extras page: off, nobody stands anywhere; on, who it is (iOS `FigureExtraRow`). */
@Composable
internal fun FigureExtraRow() {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val choice = rememberFigureChoice()
    val chosen = choice?.str("chosen")
    // What was just asked for, until the choice is read again. One answer after the other: two at once could be kept in the wrong order.
    var wanted by remember(choice) { mutableStateOf<Boolean?>(null) }
    var failed by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxWidth()) {
        ForgeExtraRow(Icons.Rounded.EmojiPeople, MenuHue.orange, StudioText.t("The figure"),
                      StudioText.t("Keeps you company on Today, beside your medals and after a workout. Now and then it says a sentence. Turned off, it is gone everywhere."),
                      wanted ?: (chosen != null), onOpen = null) { on ->
            if (choice != null && wanted == null) {
                wanted = on
                scope.launch { failed = !TodayFigure.switched(context, on); if (failed) wanted = null }
            }
        }
        Column(Modifier.padding(horizontal = ForgeMetrics.space4), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            if (chosen != null) {
                FigureChoices(choice.optJSONArray("people").jsonItems(), chosen) { who -> scope.launch { failed = !TodayFigure.choose(context, who) } }
            }
            if (failed) ForgeQuietText(StudioText.t("This could not be saved. Try again."))
            if (chosen != null || failed) Box(Modifier.height(ForgeMetrics.space1))
        }
    }
}
