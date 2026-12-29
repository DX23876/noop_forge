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
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.EmojiPeople
import androidx.compose.material.icons.rounded.Remove
import androidx.compose.material3.Icon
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
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import com.noop.R
import com.noop.core.CoreAnswer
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
 * Fork (DX23876): the figure on Today, as iOS's `Forge/Figure`. Who was chosen, how they stand, and whether they are there. It speaks
 * the advice of the day, or, on a day without a message, a sentence of its own; never both, and once one of its messages was put
 * away it says nothing of its own that day. Every rule about what it says is the core's (`Figure`, `MessageKinds.figureSays`). Analysis migration required: no.
 */
internal object TodayFigure {
    enum class Place { Away, Coming, Standing, Leaving }

    /** How it stands today, as the core said it. */
    data class Shown(val person: String, val stills: List<String>, val remarks: Map<String, String>, val gesture: String, val enter: List<String>, val leave: List<String>,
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
    /** Taps on it: each plays its gesture once. */
    var taps by mutableIntStateOf(0)
        private set
    /** Taps on a still picture: each shows the next one of its pose or outfit. */
    var looks by mutableIntStateOf(0)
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
    private fun today() = java.time.LocalDate.now().toString()
    private fun heardToday(context: Context) = (left ?: NoopPrefs.of(context).getString(LEFT, null)) == today()

    /** A few words of its own under a message it says. */
    fun remark(card: CoreTodayMessages.Card): String? = shown?.remarks?.get(card.kind)?.takeIf { card.spoken }

    /** Somebody was chosen, and how they stand is known. */
    fun comes(): Boolean = shown != null

    /** Reduced motion and the battery saver show the still picture and nothing else. */
    fun moves(context: Context, reduce: Boolean): Boolean =
        !reduce && clips != null && context.getSystemService(PowerManager::class.java)?.isPowerSaveMode != true

    /** [poseOnly]: a message stands on Today, so only the pose is asked for and the sentence of the day stays free. */
    suspend fun read(context: Context, poseOnly: Boolean) {
        demo(context)
        // Not readable is not "nobody": what stood there stays.
        val a = CoreFigure.read(context, poseOnly || heardToday(context)).json ?: return
        val person = a.str("person")
        if (person == null) {
            shown = null
            place = Place.Away
            ask = a.str("askTitle")?.let { Ask(it, a.str("askText").orEmpty(), a.str("askNo").orEmpty()) }
            return
        }
        ask = null
        if (clipsOf != person) {
            clips = withContext(Dispatchers.IO) { FigureClips.load(context, person) }
            clipsOf = person
        }
        // Without a pose the core could not tell whether to keep quiet: then nobody stands there.
        // A photo's picture (`demo_figure` "marv:night2").
        val look = ForgeDemoStart.figure?.substringAfter(":", "")?.ifEmpty { null }
        val stills = look?.let { listOf("figure_${person}_$it") } ?: a.optJSONArray("stills").words().ifEmpty { return }
        val remarks = a.optJSONObject("remarks")?.let { r -> r.keys().asSequence().associateWith { r.getString(it) } }.orEmpty()
        shown = Shown(person, stills, remarks, a.str("gesture").orEmpty(), a.optJSONArray("enter").words(), a.optJSONArray("leave").words(), a.str("text"), a.str("entryId"))
    }

    /** [person] null is nobody. False when it could not be kept. */
    suspend fun choose(context: Context, person: String?): Boolean {
        if (!CoreFigure.choose(context, person).ok) return false
        if (person != null) keepLeft(context, null)
        ask = null
        read(context, poseOnly = true)
        choices++
        return true
    }

    /** Walks in the first time of a day, later that day it stands there. */
    fun come(context: Context, reduce: Boolean) {
        if (!comes() || (place != Place.Away && place != Place.Leaving)) return
        val prefs = NoopPrefs.of(context)
        val first = prefs.getString(CAME, null) != today()
        prefs.edit().putString(CAME, today()).apply()
        taps = 0
        looks = 0
        place = if (first && moves(context, reduce) && place == Place.Away) Place.Coming else Place.Standing
    }

    /** A card it spoke was put away or opened: it comes again with the next message and has no sentence of its own today. */
    fun heard(context: Context) = keepLeft(context, today())

    fun leave() {
        if (place == Place.Standing || place == Place.Coming) place = Place.Leaving
    }

    fun done(of: Place) {
        if (place != of) return
        if (of == Place.Coming) place = Place.Standing
        if (of == Place.Leaving) place = Place.Away
    }

    /** A tap plays the gesture of its pose once more; who sits, wears an outfit or has no clips shows the next picture. */
    fun tapped(context: Context, reduce: Boolean) {
        if (place != Place.Standing) return
        if (moves(context, reduce) && shown?.leave?.isNotEmpty() == true) taps++ else looks++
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
/** Wide enough for every picture, so nothing is cut while one fades into the next. */
private val STAGE = 160.dp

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
    val taps = TodayFigure.taps
    val seen = remember { Animatable(0f) }
    // What plays now; a clip's first picture hides the still, its end brings it back.
    var run by remember { mutableStateOf<FigureWay?>(null) }

    LaunchedEffect(place, taps, shown.person) {
        val moves = TodayFigure.moves(context, reduce)
        fun plays(names: List<String>, needs: List<String>, from: Boolean) =
            clips?.takeIf { moves && it.has(needs) }?.let { FigureWay(it, it.clips(names), arrives = from) }
        when (place) {
            TodayFigure.Place.Coming -> {
                run = plays(shown.enter, shown.enter.take(2), from = true)
                if (run == null) { seen.animateTo(1f, tween(250)); TodayFigure.done(place) }
            }
            TodayFigure.Place.Leaving -> {
                run = plays(shown.leave, shown.leave, from = false)
                if (run == null) { seen.animateTo(0f, tween(250)); TodayFigure.done(place) }
            }
            else -> {
                run = if (taps > 0) plays(listOf(shown.gesture), listOf(shown.gesture), from = false) else null
                if (run == null) seen.animateTo(1f, tween(250))
            }
        }
    }
    val scope = rememberCoroutineScope()
    val now by rememberUpdatedState(place)
    Box(modifier.offset(x = PLACE / 2 - MIDDLE).size(PLACE, FIGURE_HEIGHT).clearAndSetSemantics {}
            .pointerInput(Unit) { detectTapGestures { TodayFigure.tapped(context, reduce) } }, contentAlignment = Alignment.BottomCenter) {
        // One gesture fades into the next.
        androidx.compose.animation.Crossfade(shown.stills[TodayFigure.looks % shown.stills.size], Modifier.requiredSize(STAGE, FIGURE_HEIGHT).graphicsLayer { alpha = seen.value },
                                             tween(250), label = "picture") { name ->
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.BottomCenter) {
                val still = painterResource(TodayFigure.picture(name))
                // The pictures are three pixels a point for a figure 164 points high, whatever the phone's own density.
                Image(still, contentDescription = null, contentScale = ContentScale.FillBounds,
                      modifier = Modifier.requiredSize((still.intrinsicSize.width / 3).dp, (still.intrinsicSize.height / 3).dp))
            }
        }
        run?.let { r ->
            androidx.compose.runtime.key(r) {
                FigurePlayer(r, onFirst = { scope.launch { seen.snapTo(0f) } }) {
                    scope.launch {
                        seen.snapTo(if (now == TodayFigure.Place.Leaving) 0f else 1f)
                        if (run === r) run = null
                        TodayFigure.done(now)
                    }
                }
            }
        }
    }
}

/** The clips of one way, one after another, moved over the page as far as each says (`way`). */
@Composable
private fun FigurePlayer(run: FigureWay, onFirst: () -> Unit, onEnd: () -> Unit) {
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
    AndroidView(
        factory = { FigureClipView(it, run, onClip = { i -> turn = i; if (i == 0) first() }, onEnd = { end() }) },
        onRelease = { it.release() },
        modifier = Modifier.requiredSize(stage.width.dp, stage.height.dp).offset(y = stage.below.dp).graphicsLayer { translationX = moved.floatValue * density })
}

// MARK: - Choosing

/** The three to choose from, as pictures with their names, and "None" where that is a choice (iOS `FigureChoices`). */
@Composable
internal fun FigureChoices(people: List<JSONObject>, chosen: String?, none: Boolean, onChoose: (String?) -> Unit) {
    val large = LocalDensity.current.fontScale >= 1.5f
    val all: List<JSONObject?> = (if (none) listOf(null) else emptyList()) + people
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        all.chunked(if (large) 2 else all.size.coerceAtLeast(1)).forEach { row ->
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                row.forEach { who ->
                    val id = who?.str("person")
                    val isOn = none && id == chosen
                    val shape = RoundedCornerShape(ForgeMetrics.innerRadius)
                    Column(Modifier.weight(1f).clip(shape).background(Forge.colors.systemFill)
                               .then(if (isOn) Modifier.border(2.dp, Forge.colors.accent, shape) else Modifier)
                               .clickable(role = Role.Button) { onChoose(id) }
                               .semantics(mergeDescendants = true) { selected = isOn }
                               .padding(vertical = 10.dp, horizontal = 4.dp),
                           horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Box(Modifier.height(96.dp), contentAlignment = Alignment.Center) {
                            val still = who?.str("still")
                            if (still != null) Image(painterResource(TodayFigure.picture(still)), contentDescription = null, contentScale = ContentScale.Fit)
                            else Icon(Icons.Rounded.Remove, contentDescription = null, tint = Forge.colors.textTertiary)
                        }
                        Text(who?.str("name") ?: StudioText.t("None"), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text, maxLines = 1)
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
            FigureChoices(people, chosen = null, none = false, onChoose = choose)
            Box(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Button) { choose(null) }, contentAlignment = Alignment.Center) {
                Text(ask.no, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.textSecondary)
            }
            if (failed) ForgeQuietText(StudioText.t("This could not be saved. Try again."))
        }
    }
}

/** The figure's place on the Extras page: who stands on Today, or nobody. */
@Composable
internal fun FigureExtraRow() {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val choice = rememberFigureChoice()
    var failed by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxWidth().padding(horizontal = ForgeMetrics.space4, vertical = ForgeMetrics.space3),
           verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            ForgeMenuIcon(Icons.Rounded.EmojiPeople, MenuHue.orange.symbol(), MenuTileSize)
            Column(Modifier.weight(1f).padding(start = ForgeMetrics.space3), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(StudioText.t("The figure"), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
                Text(StudioText.t("Stands beside the message on Today and says one sentence now and then. It is often silent."),
                     style = Forge.type.footnote, color = Forge.colors.textSecondary)
            }
        }
        if (choice != null) FigureChoices(choice.optJSONArray("people").jsonItems(), choice.str("chosen"), none = true) { who ->
            scope.launch { failed = !TodayFigure.choose(context, who) }
        }
        if (failed) ForgeQuietText(StudioText.t("This could not be saved. Try again."))
    }
}
