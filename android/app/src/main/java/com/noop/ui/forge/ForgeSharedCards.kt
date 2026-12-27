package com.noop.ui.forge

import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowForward
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.ExpandLess
import androidx.compose.material.icons.rounded.ExpandMore
import androidx.compose.material.icons.rounded.OpenInNew
import androidx.compose.material3.Icon
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import com.noop.core.CoreOffers
import com.noop.core.StudioText
import com.noop.ui.legibleOnWash
import com.noop.ui.legibleText
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

/*
 * The blocks every page of round B is made of, under the names the iPhone gives them (`StrandiOS/Forge/Shared`), so that
 * no package builds its own. They draw what they are given and decide nothing.
 * Analysis migration required: no. Presentation only.
 */

/** A page's frame: its name with the way back, and its cards under it. */
@Composable
internal fun ForgePlainPage(title: String, onBack: () -> Unit, content: @Composable ColumnScope.() -> Unit) =
    SettingsColumn { PageTitle(title, onBack); content() }

/**
 * The two buttons of a card: side by side while both fit on one line each, else one under the other. The first is the one to
 * press, the second is quiet.
 */
@Composable
internal fun ForgeCardButtons(first: String, second: String? = null, modifier: Modifier = Modifier, tint: Color = Forge.colors.accent, busy: Boolean = false,
                              onSecond: () -> Unit = {}, onFirst: () -> Unit) {
    val stacked = second != null && (first.length + second.length) * androidx.compose.ui.platform.LocalDensity.current.fontScale > STACK_FROM
    val one: @Composable (Modifier) -> Unit = { CardButton(first, it, tint, strong = true, enabled = !busy, onClick = onFirst) }
    val two: @Composable (Modifier) -> Unit = { m -> second?.let { CardButton(it, m, tint, strong = false, enabled = !busy, onClick = onSecond) } }
    if (stacked) Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        one(Modifier.fillMaxWidth()); two(Modifier.fillMaxWidth())
    } else Row(modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        one(Modifier.weight(1f)); if (second != null) two(Modifier.weight(1f))
    }
}

/** Letters of both labels together, from which two halves of a phone's card no longer hold a line each. */
private const val STACK_FROM = 30

@Composable
private fun CardButton(title: String, modifier: Modifier, tint: Color, strong: Boolean, enabled: Boolean, onClick: () -> Unit) {
    Box(modifier.heightIn(min = 48.dp).clip(RoundedCornerShape(ForgeMetrics.controlRadius))
            .background(if (strong && enabled) tint.copy(alpha = 0.14f) else Forge.colors.inset)
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .padding(horizontal = ForgeMetrics.space3, vertical = ForgeMetrics.space2),
        contentAlignment = Alignment.Center) {
        Text(title, style = Forge.type.subhead.copy(fontWeight = if (strong) FontWeight.SemiBold else FontWeight.Normal), textAlign = TextAlign.Center,
             color = if (!enabled) Forge.colors.textTertiary else if (strong) tint.legibleOnWash(0.14f) else Forge.colors.text)
    }
}

/** A word to press at the end of a sentence or a row. */
@Composable
internal fun ForgeTextAction(label: String, tint: Color = Forge.colors.accent, onClick: () -> Unit) {
    Box(Modifier.heightIn(min = 48.dp).clickable(role = Role.Button, onClick = onClick), contentAlignment = Alignment.CenterStart) {
        Text(label, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = tint.legibleText())
    }
}

/** What a card or a page says while it has nothing to show. Reading, not readable and nothing yet are three different things. */
internal sealed interface ForgeShown {
    /** Still being read: grey lines, no sentence. */
    data class Loading(val lines: Int = 2) : ForgeShown
    /** It could not be read. What was read before stays where it is; this stands under it. */
    data class Failed(val retry: () -> Unit) : ForgeShown
    /** Nothing there yet: one sentence that names the next step, from the core, and the step itself where there is one. */
    data class Empty(val text: String, val step: Pair<String, () -> Unit>? = null) : ForgeShown
    /** Something is there, but too little: "3 of 5" with the sentence that says what is missing. */
    data class TooLittle(val text: String, val have: Int, val need: Int) : ForgeShown
}

@Composable
internal fun ForgeStateLine(shown: ForgeShown) {
    when (shown) {
        is ForgeShown.Loading -> ForgeLinesLoading(shown.lines)
        is ForgeShown.Failed -> Column {
            ForgeQuietText(StudioText.t("This could not be read."))
            ForgeTextAction(StudioText.t("Try again"), onClick = shown.retry)
        }
        is ForgeShown.Empty -> Column {
            ForgeQuietText(shown.text)
            shown.step?.let { (label, run) -> ForgeTextAction(label, onClick = run) }
        }
        is ForgeShown.TooLittle -> Column(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            Text(StudioText.t("%lld of %lld", shown.have, shown.need), style = Forge.type.bodyNumber, color = Forge.colors.text)
            Box(Modifier.clearAndSetSemantics {}) {
                ForgeShareBar(shown.have.coerceIn(0, shown.need.coerceAtLeast(0)).toDouble() / shown.need.coerceAtLeast(1), Forge.colors.accent)
            }
            ForgeQuietText(shown.text)
        }
    }
}

/** A sentence in the second ink. */
@Composable
internal fun ForgeQuietText(text: String, modifier: Modifier = Modifier) =
    Text(text, modifier.fillMaxWidth(), style = Forge.type.subhead, color = Forge.colors.textSecondary)

@Composable
private fun CardHeading(text: String) =
    Text(text, Modifier.semantics { heading() }, style = Forge.type.headline, color = Forge.colors.text)

@Composable
private fun ForgeBlockCard(content: @Composable ColumnScope.() -> Unit) = ForgeCard(Modifier.fillMaxWidth()) {
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3), content = content)
}

/** Which offers nobody has answered yet. Unreadable is not "nobody answered": then nothing is asked. */
internal object ForgeOffers {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val open = mutableStateMapOf<String, Boolean>()

    fun isOpen(offer: String): Boolean = open[offer] == true

    suspend fun read(context: Context, offers: List<String>) {
        for (offer in offers) {
            open[offer] = CoreOffers.isOpen(context, offer)
        }
    }

    /** Kept for good; the card is gone at once. Not bound to the page, which a yes may leave. */
    fun answer(context: Context, offer: String, answer: CoreOffers.Answer) {
        open[offer] = false
        val app = context.applicationContext
        scope.launch { CoreOffers.answer(app, offer, answer) }
    }
}

/** Reads which of [offers] are still open, for the [ForgeOfferCard]s of the page. Once per page, beside its other reads. */
@Composable
internal fun ReadsOffers(vararg offers: String) {
    val context = LocalContext.current
    val asked = offers.toList()
    LaunchedEffect(asked) { ForgeOffers.read(context, asked) }
}

/**
 * Something the app offers by itself: a question, a yes in its own words ("Take them over") and a "No, thanks". The answer comes
 * along in a backup, so nobody is asked twice. Draws nothing until [ReadsOffers] found that nobody has answered yet.
 */
@Composable
internal fun ForgeOfferCard(offer: String, title: String, text: String? = null, yes: String, no: String = StudioText.t("No, thanks"),
                            tint: Color = Forge.colors.accent, onNo: () -> Unit = {}, onYes: () -> Unit) {
    if (!ForgeOffers.isOpen(offer)) return
    val context = LocalContext.current
    ForgeBlockCard {
        CardHeading(title)
        text?.let { ForgeQuietText(it) }
        ForgeCardButtons(yes, no, tint = tint, onSecond = { ForgeOffers.answer(context, offer, CoreOffers.Answer.no); onNo() }) {
            ForgeOffers.answer(context, offer, CoreOffers.Answer.yes); onYes()
        }
    }
}

/** One thing a consent means, with its symbol: what is asked for, who sees it, how much. */
internal class ForgePoint(val icon: ImageVector, val text: String)

/**
 * The page before something is switched on that a person should know about first: what happens, who gets what, how to take it back,
 * and one yes. Who shows it keeps the answer where the matter itself lives, never here. The buttons stay in sight at any text size.
 */
@Composable
internal fun ForgeConsentPage(title: String, text: String, points: List<ForgePoint> = emptyList(), source: Pair<String, String>? = null, yes: String,
                              no: String = StudioText.t("No, thanks"), takenBack: String? = null, tint: Color = Forge.colors.accent,
                              moreSources: List<Pair<String, String>> = emptyList(), onNo: () -> Unit, onYes: () -> Unit) {
    Column(Modifier.fillMaxSize().background(Forge.colors.canvas).statusBarsPadding().navigationBarsPadding().padding(horizontal = ForgeMetrics.gutterDetail)
               .widthIn(max = ForgeMetrics.maxContentWidth)) {
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(vertical = ForgeMetrics.space5),
               verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space4)) {
            Text(title, Modifier.semantics { heading() }, style = Forge.type.title1, color = Forge.colors.text)
            Text(text, style = Forge.type.body, color = Forge.colors.text)
            points.forEach { point ->
                Row(Modifier.semantics(mergeDescendants = true) {}, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                    Icon(point.icon, contentDescription = null, tint = tint.legibleText(), modifier = Modifier.size(22.dp))
                    ForgeQuietText(point.text)
                }
            }
            (listOfNotNull(source) + moreSources).forEach { (name, url) -> ForgeSourceLine(name, url) }
            takenBack?.let { Text(it, style = Forge.type.footnote, color = Forge.colors.textSecondary) }
        }
        ForgeCardButtons(yes, no, Modifier.padding(vertical = ForgeMetrics.space3), tint, onSecond = onNo, onFirst = onYes)
    }
}

/** What a change would do to one thing: [before] is missing where there was nothing. */
internal class ForgeFollowLine(val label: String, val before: String?, val after: String)

/**
 * "What follows from this": what a change would do, before it is done. Warnings are told and never forbid. Once it is done, [undo]
 * is the way back in place of the button. [nothing] is said when no line is left, so that silence is not read as "unknown".
 */
@Composable
internal fun ForgeFollows(lines: List<ForgeFollowLine>, nothing: String, act: String, title: String = StudioText.t("What follows from this"),
                          warnings: List<String> = emptyList(), undo: (() -> Unit)? = null, refusal: String? = null, busy: Boolean = false,
                          tint: Color = Forge.colors.accent, onAct: () -> Unit) {
    ForgeBlockCard {
        CardHeading(title)
        if (lines.isEmpty()) ForgeQuietText(nothing)
        lines.forEach { line ->
            Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(line.label, style = Forge.type.footnote, color = Forge.colors.textSecondary)
                if (line.before == null) Text(line.after, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
                else {
                    // The arrow is for the eye; the voice hears "from" and "to".
                    val spoken = StudioText.t("From %@ to %@", line.before, line.after)
                    Row(Modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = spoken },
                        horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2), verticalAlignment = Alignment.CenterVertically) {
                        Text(line.before, Modifier.weight(1f, fill = false), style = Forge.type.body, color = Forge.colors.textSecondary)
                        Icon(Icons.AutoMirrored.Rounded.ArrowForward, contentDescription = null, tint = Forge.colors.textTertiary, modifier = Modifier.size(16.dp))
                        Text(line.after, Modifier.weight(1f, fill = false), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
                    }
                }
            }
        }
        warnings.forEach { MarkedNote(it, warning = true) }
        refusal?.let { ForgeQuietText(it) }
        if (undo == null) ForgeCardButtons(act, tint = tint, busy = busy, onFirst = onAct)
        else Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.Check, contentDescription = null, tint = Forge.colors.text, modifier = Modifier.size(18.dp))
            Text(StudioText.t("Done"), Modifier.weight(1f).padding(start = ForgeMetrics.space2), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold),
                 color = Forge.colors.text)
            ForgeTextAction(StudioText.t("Undo"), tint, undo)
        }
    }
}

/**
 * Something the app read from words: a line typed into the plus, a spoken set, a value on a lab report. It says what it understood
 * and the words it came from, asks for what is missing ([fields]), and saves nothing before the yes.
 */
@Composable
internal fun ForgeReadCard(title: String, value: String, from: String? = null, doubt: String? = null, refusal: String? = null, yes: String, no: String? = null,
                           enabled: Boolean = true, tint: Color = Forge.colors.accent, onYes: () -> Unit, onNo: () -> Unit = {},
                           fields: @Composable ColumnScope.() -> Unit = {}) {
    ForgeBlockCard {
        Column(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, style = Forge.type.footnote, color = Forge.colors.textSecondary)
            ForgeFigureText(value, forgeFigureStyle(22f), Forge.colors.text)
            from?.let { Text(it, style = Forge.type.footnote, color = Forge.colors.textSecondary) }
            doubt?.let { Text(it, style = Forge.type.footnote, color = Forge.colors.text) }
        }
        fields()
        refusal?.let { MarkedNote(it, warning = true) }
        ForgeCardButtons(yes, no, tint = tint, busy = !enabled, onSecond = onNo, onFirst = onYes)
    }
}

/** One sentence as the answer to one question, its figure where it has one, what limits it, and folded away how it is worked out. */
@Composable
internal fun ForgeAnswerCard(question: String, answer: String, figure: String? = null, caveat: String? = null, made: String? = null) {
    var open by rememberSaveable(question) { mutableStateOf(false) }
    ForgeBlockCard {
        Column(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
            Text(question, style = Forge.type.footnote, color = Forge.colors.textSecondary)
            figure?.let { ForgeFigureText(it, forgeFigureStyle(28f), Forge.colors.text) }
            Text(answer, style = Forge.type.body, color = Forge.colors.text)
            caveat?.let { Text(it, style = Forge.type.footnote, color = Forge.colors.textSecondary) }
        }
        if (made != null) Column(Modifier.fillMaxWidth()) {
            val state = StudioText.t(if (open) "Expanded" else "Collapsed")
            Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Button) { open = !open }.semantics { stateDescription = state },
                verticalAlignment = Alignment.CenterVertically) {
                Text(StudioText.t("How this is worked out"), Modifier.weight(1f), style = Forge.type.subhead, color = Forge.colors.text)
                Icon(if (open) Icons.Rounded.ExpandLess else Icons.Rounded.ExpandMore, contentDescription = null, tint = Forge.colors.textSecondary)
            }
            if (open) ForgeQuietText(made)
        }
    }
}

/**
 * One place on a board of bests: its place (1 to 3), what it is, the value and the day, and the workout behind it. Stands in a card
 * without padding, with a [HubDivider] between two. Without [onOpen] it leads nowhere and shows no arrow.
 */
@Composable
internal fun ForgeBoardRow(place: Int?, title: String, value: String, detail: String? = null, onOpen: (() -> Unit)? = null) {
    val spoken = place?.let { StudioText.t("Place %lld", it) }
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).then(if (onOpen == null) Modifier else Modifier.clickable(role = Role.Button, onClick = onOpen))
            .semantics(mergeDescendants = true) {}.padding(horizontal = ForgeMetrics.space4, vertical = ForgeMetrics.space3),
        horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3), verticalAlignment = Alignment.CenterVertically) {
        Text(place?.toString().orEmpty(), Modifier.widthIn(min = 24.dp).then(if (spoken == null) Modifier else Modifier.semantics { contentDescription = spoken }),
             style = Forge.type.bodyNumber, color = if (place == 1) Forge.colors.trainingAccent.legibleText() else Forge.colors.textSecondary)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
            Text(title, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
            detail?.let { Text(it, style = Forge.type.footnote, color = Forge.colors.textSecondary) }
        }
        Text(value, style = Forge.type.bodyNumber.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
        if (onOpen != null) Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = Forge.colors.textTertiary, modifier = Modifier.size(18.dp))
    }
}

/** Where something comes from: a study, a food table, a map. A tap opens its page. */
@Composable
internal fun ForgeSourceLine(name: String, url: String? = null) {
    val uri = LocalUriHandler.current
    val text = StudioText.t("Source: %@", name)
    if (url == null) { Text(text, style = Forge.type.footnote, color = Forge.colors.textSecondary); return }
    Row(Modifier.heightIn(min = 48.dp).clickable(role = Role.Button, onClickLabel = StudioText.t("Opens in the browser")) { runCatching { uri.openUri(url) } },
        horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space1), verticalAlignment = Alignment.CenterVertically) {
        Text(text, Modifier.weight(1f, fill = false), style = Forge.type.footnote.copy(textDecoration = TextDecoration.Underline), color = Forge.colors.textSecondary)
        Icon(Icons.Rounded.OpenInNew, contentDescription = null, tint = Forge.colors.textSecondary, modifier = Modifier.size(14.dp))
    }
}

/** One thing on the Extras page: its name, one sentence, its switch, and the way in ([onOpen]) once it is on. */
@Composable
internal fun ForgeExtraRow(icon: ImageVector, hue: MenuHue, title: String, text: String, isOn: Boolean, onOpen: (() -> Unit)?, onChange: (Boolean) -> Unit) {
    Column(Modifier.fillMaxWidth()) {
        Row(Modifier.fillMaxWidth().toggleable(isOn, role = Role.Switch, onValueChange = onChange)
                .padding(horizontal = ForgeMetrics.space4, vertical = ForgeMetrics.space3),
            verticalAlignment = Alignment.CenterVertically) {
            ForgeMenuIcon(icon, hue.symbol(), MenuTileSize)
            Column(Modifier.weight(1f).padding(horizontal = ForgeMetrics.space3), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(title, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
                Text(text, style = Forge.type.footnote, color = Forge.colors.textSecondary)
            }
            Switch(checked = isOn, onCheckedChange = null, colors = settingsSwitchColors())
        }
        if (isOn && onOpen != null) {
            val spoken = StudioText.t("Open %@", title)
            Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Button, onClick = onOpen)
                    .clearAndSetSemantics { contentDescription = spoken }.padding(start = MenuRowLabelInset, end = ForgeMetrics.space4),
                verticalAlignment = Alignment.CenterVertically) {
                Text(StudioText.t("Open"), Modifier.weight(1f), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.accent.legibleText())
                Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = Forge.colors.textTertiary, modifier = Modifier.size(18.dp))
            }
        }
    }
}

/** Whether a page or a part of one has its content (`PageReady` in the core): an unfinished one is drawn nowhere. */
@Composable
internal fun pageReady(name: String): Boolean = rememberAppPages()?.ready?.contains(name) == true
