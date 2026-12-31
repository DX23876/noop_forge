package com.noop.ui.forge

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import com.noop.R
import com.noop.alarm.WindDownStore
import com.noop.core.CoreCoach
import com.noop.core.CoreFinishSetup
import com.noop.core.CoreHelp
import com.noop.core.CoreHelpTour
import com.noop.core.CoreIllness
import com.noop.core.CoreJetLag
import com.noop.core.CoreRead
import com.noop.core.CoreShadow
import com.noop.core.CoreRhythm
import com.noop.core.CoreTodayMessages
import com.noop.core.SwiftCore
import com.noop.notif.NotificationOpen
import com.noop.ui.AppViewModel
import com.noop.ui.NoopPrefs
import com.noop.ui.UnitPrefs
import com.noop.ui.UpdateKind
import com.noop.ui.UpdateStore
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

/*
 * Fork (DX23876): what Today has to say, gathered for the one message card (iOS `ForgeTodayMessages` with the page's own
 * `messages`). Each part is read where it always was; which of it is said, when, in which order and in which words is the
 * core's (`messages.today`). Analysis migration required: no.
 */

/**
 * The message card with everything that feeds it. [states] is what the state of the day says (`today.stateLine`), [basis]
 * what the scores stand on, [nightMeasured] whether last night has a Recovery of its own; [ready] once the page read its day.
 */
@Composable
internal fun ForgeTodayMessages(viewModel: AppViewModel, day: String, ready: Boolean, states: JSONArray?, basis: String?,
                                nightMeasured: Boolean, rings: ForgeMessageRings) {
    val context = LocalContext.current
    val app = context.applicationContext
    val scope = rememberCoroutineScope()
    val centre = remember { ForgeMessageCentre.of(app) }
    val coachOn = com.noop.ui.BottomBarStyleStore.coachEnabled
    val scale = UnitPrefs.effortScale(context).raw
    val revision by CoreShadow.dataRevision.collectAsState()
    var answered by remember { mutableIntStateOf(0) }
    var resumed by remember { mutableIntStateOf(0) }

    // The advice, with the coach's own words for it.
    val guidance = rememberTrainingGuidance(day = day)
    val advice = guidance?.advice
    val adviceKey = advice?.key.orEmpty()
    val words by produceState<Pair<String, String>?>(null, adviceKey, revision) {
        value = withContext(Dispatchers.IO) { CoreCoach.adviceWords(adviceKey) }
    }
    // The note behind the advice is not repeated in the timeline.
    LaunchedEffect(words?.second) { TodayHints.coachHintId.value = words?.second }

    // Momentum: what is not ticked off, a kind with a cooldown only when it was let in (`TodayNotices`).
    val momentumLive = rememberMomentumLive(viewModel)
    val notices by produceState<Pair<List<TodayNotices.Notice>, Boolean>?>(null, revision, momentumLive, day) {
        value = withContext(Dispatchers.IO) { TodayHints.load(context, momentumLive, day) }
    }
    val feed = momentumFeed(0, momentumLive)
    val doneRaw by MomentumDoneToday.state(context)
    val proposal by produceState<CoreCoach.PlanRow?>(null, revision, answered, coachOn) {
        value = if (!coachOn) null else withContext(Dispatchers.IO) {
            runCatching { CoreCoach.plan(scale)?.pending?.firstOrNull { it.day == day } }.getOrNull()
        }
    }

    // The two warnings: what moved in the night, and a strap that sends too little.
    val alert by viewModel.healthAlert.collectAsState()
    val illness by produceState<CoreIllness.Hint?>(null, alert, revision, answered, day) {
        value = if (alert == null || NoopPrefs.of(context).getString(CoreIllness.DISMISSED_DAY_KEY, null) == day) null
                else withContext(Dispatchers.IO) { CoreIllness.hint(context) }
    }
    val strap = rememberStrapReading(viewModel)

    // Everything about the first days and the app itself.
    val live = rememberLive(viewModel) { it.steady() }
    val firstSync by produceState<CoreHelp.SyncLine?>(null, live.backfilling, live.historyCatchUp) {
        value = if (!live.backfilling) null else withContext(Dispatchers.IO) {
            CoreHelp.firstSyncLine(live.historyCatchUp)
        }
    }
    // With the day it was read for: a new one keeps the old line until its own is in.
    val firstWeekRead by produceState<Pair<String, Pair<String, Boolean>?>?>(null, revision, day) {
        value = day to withContext(Dispatchers.IO) { CoreHelp.firstWeek() }
    }
    val firstWeek = firstWeekRead?.takeIf { it.first == day }?.second
    val tourRevision by ForgeTour.revision.collectAsState()
    val tour by produceState<String?>(null, tourRevision, coachOn) {
        value = withContext(Dispatchers.IO) { CoreHelpTour.current(coachOn)?.topic?.id }
    }
    val older by OlderStrapRecordsHolder.state.collectAsState()
    val setup = rememberFinishSetup()?.progress?.ifEmpty { null }
    val jetLag = rememberJetLagLines(revision, day)
    val news = UpdateStore.from(app).items.filter { !it.read && (it.kind == UpdateKind.WHATS_NEW || it.kind == UpdateKind.NEW_VERSION) }

    // Read again only when the board can have changed: with the page, and when the arrangement was put back.
    val saves by TodayWidgets.saves.collectAsState()
    val momentumOnBoard = remember(saves, ArrangementReset.count, resumed) { TodayWidgets.load(context).any { it.kind == TodayWidget.Kind.Momentum } }
    val headline = advice?.let { a -> a.headline.ifEmpty { stanceTitle(a.stance) } }
    val facts = CoreTodayMessages.facts(live, illness = NoopPrefs.illnessWasRaised(context),
                                        pulse = rememberLive(viewModel) { it.heartRate != null })
    // Wait until each part has answered once, or the first one to answer would stand in front of a newer one. The advice can
    // stay away for good, so it is not waited for longer than a moment. A new day begins again: until its page and its
    // advice are read, the core says nothing of what stands here from the day before.
    var waited by remember(day) { mutableStateOf(false) }
    LaunchedEffect(day, ready) { if (ready) { delay(2_500); waited = true } }
    val readFor = JSONObject().putOpt("page", day.takeIf { ready }).putOpt("advice", guidance?.today).putOpt("momentum", feed.day)
        .put("waited", waited)
    val found = remember(readFor.toString(), advice, headline, words, basis, nightMeasured, illness, strap, states, feed, doneRaw, day, notices, momentumOnBoard, tour, coachOn, firstWeek,
                         firstSync, live.historyCatchUp?.detail, proposal, jetLag, setup, older, news, facts.toString()) { (ForgeDemoStart.demoMessages() ?: JSONObject()).apply {
        if (ForgeDemoStart.demoMessages() != null) return@apply
        put("readFor", readFor)
        put("facts", facts)
        put("host", if (android.os.Build.VERSION.SDK_INT < android.os.Build.VERSION_CODES.S) "androidLocation" else "android")
        put("tourCoach", coachOn)
        advice?.let { a ->
            put("advice", JSONObject().put("state", a.state).put("reason", a.reason)
                .put("headline", headline).put("reasonText", a.reasonText)
                .putOpt("coach", words?.first).put("ateTooLittle", a.ateTooLittle).putOpt("basis", basis)
                .put("nightMeasured", nightMeasured))
        }
        illness?.let { put("illness", JSONObject().put("title", it.title).put("signals", JSONArray(it.signals)).put("note", it.note)) }
        strap?.let { put("strap", it) }
        states?.let { put("states", it) }
        put("momentum", JSONArray().apply {
            MomentumDoneToday.open(feed.messages.orEmpty(), doneRaw, day).forEach { m ->
                val topic = TodayNotices.topic(m.kind)
                if (topic == null || notices?.first?.any { it.key == TodayNotices.key(m) } == true) {
                    put(JSONObject().put("kind", m.kind).put("tone", m.tone).put("headline", m.headline).put("detail", m.detail)
                        .putOpt("actionLine", m.actionLine).put("asks", m.answers.isNotEmpty() && m.answered == null).putOpt("topic", topic)
                        .putOpt("answerKey", m.answerKey))
                }
            }
        })
        put("momentumOnBoard", momentumOnBoard)
        putOpt("tour", tour)
        firstWeek?.let { put("firstWeek", it.first).put("firstWeekRecap", it.second) }
        firstSync?.let { put("firstSync", it.text).put("firstSyncLater", it.later).putOpt("firstSyncMore", live.historyCatchUp?.detail) }
        put("weighIn", notices?.second == true)
        proposal?.let { put("proposal", JSONObject().put("id", it.id).put("sport", it.sport.ifEmpty { it.summary })) }
        jetLag?.let { put("jetLag", JSONObject().put("line", it.first).put("today", it.second)) }
        putOpt("finishSetup", setup)
        put("olderRecords", JSONArray().apply {
            older.questions.filter { it.phase == "ask" || it.phase == "keeping" }
                .forEach { put(JSONObject().put("id", it.id.toString()).put("title", it.title).put("body", it.detail)) }
        })
        put("whatsNew", JSONArray().apply { news.forEach { put(JSONObject().put("id", it.id).put("title", it.title).put("body", it.message)) } })
    }.toString() }

    val all = ready && (waited || (advice != null && feed.loaded && notices != null))

    val wake = rememberTomorrowWake(viewModel)
    val needRevision by WindDownStore.needRevision.collectAsState()
    val bedtime = remember(wake, needRevision) { wake.minusMinutes(WindDownStore.from(context).sleepNeedMinutes.toLong()).let { it.hour * 60 + it.minute } }
    // When the wearer got up today: the morning's messages count from here. Read again with the night (the page's own Recovery).
    // Below 0 until it was read once: a morning counted from the usual hour would put a late riser's messages away for good.
    val woke by produceState<Int?>(-1, day, resumed, nightMeasured) {
        value = withContext(Dispatchers.IO) { runCatching { CoreRhythm.sleepWindow(context) }.getOrNull()?.wokeToday }
    }
    LaunchedEffect(found, bedtime, woke, all) {
        if (!all || (woke ?: 0) < 0) return@LaunchedEffect
        // Whoever is in the app without having ended the setup under this version knew it before: only they hear what moved.
        withContext(Dispatchers.IO) { CoreFinishSetup.begin(usedBefore = true) }
        centre.take(JSONObject(found), bedtime, woke)
    }
    // A message came into the list, or was read there.
    val listed = UpdateStore.from(app).messages.toList()
    LaunchedEffect(listed) { if (all && (woke ?: 0) >= 0) centre.settle() }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { resumed++; centre.reopened() }
    // A message's time runs out, or begins, while the page stands open.
    LaunchedEffect(Unit) { while (true) { delay(60_000); centre.settle() } }

    val identity by produceState<CoreCoach.Identity?>(null, coachOn) { value = withContext(Dispatchers.IO) { runCatching { CoreCoach.identity() }.getOrNull() } }
    val uri = LocalUriHandler.current
    val fixRadio = com.noop.ui.rememberStrapRadioFix(StrapSyncWarning.parse(strap?.toString())?.radio ?: com.noop.ble.StrapRadio.UNKNOWN)
    val openCoach = LocalForgeOpenCoach.current
    val openDest = LocalForgeOpenDest.current

    fun open(card: CoreTodayMessages.Card) {
        if (card.kind == "hint.jetLag") scope.launch(Dispatchers.IO) { CoreJetLag.opened(app) }
        when {
            // What the list knows a place for opens as it does there (the notification's route, one funnel).
            card.inbox != null -> NotificationOpen.pending.value = NotificationOpen.Tap(card.kind, card.inbox, null, null)
            // The coach explained the advice, so the coach can be asked about it.
            card.page == "adviceCoach" && openCoach != null -> openCoach(null)
            else -> card.page?.let(ForgeHelpRequest::open)
        }
    }

    fun act(card: CoreTodayMessages.Card) {
        when (card.action) {
            "doesntFit" -> scope.launch { withContext(Dispatchers.IO) { CoreIllness.doesntFit(app, day) }; answered++ }
            // The steps when the strap does not connect; the shell draws the page over Today.
            "connectionHelp" -> openDest?.invoke(MoreDest.StrapHelp)
            "radio" -> fixRadio()
            // Reconnecting does not help a locked strap; the firmware page says what does.
            "lockedHelp" -> uri.openUri(STRAP_ACCESS_HELP_URL)
            // The page reads the state again on `wakeAnswers`, wherever the answer was given.
            "confirmWake" -> scope.launch(Dispatchers.IO) { UpdateStore.from(app).confirmWake(app) }
            "accept" -> scope.launch {
                withContext(Dispatchers.IO) { CoreCoach.plan(scale, op = "accept", id = card.id.substringAfter(':')) }
                answered++
            }
            "answer" -> open(card)
        }
    }

    // Nothing to say today, and not only not yet.
    val empty = all && waited && centre.cards.all { it.isFigure }
    val figure = pageReady("figure")
    LaunchedEffect(figure, day, empty, revision, guidance != null, TodayFigure.choices) {
        // Again while Today stays open: what it wears follows the hour (`Figure.outfit`).
        while (figure) {
            runCatching { TodayFigure.read(context, poseOnly = !empty) }.onFailure { if (it is kotlinx.coroutines.CancellationException) throw it }
            delay(600_000)
        }
    }
    val own = if (figure && empty && TodayFigure.comes()) TodayFigure.shown?.card() else null
    LaunchedEffect(own) { centre.speak(own) }

    ForgeMessageStack(centre, rings, identity, figure, onOpen = ::open, onAct = ::act, onSkipTour = {
        scope.launch { withContext(Dispatchers.IO) { CoreHelpTour.skip() }; ForgeTour.revision.value += 1 }
    }, onAway = { scope.launch { TodayFigure.putAway(app) } })
    // Asked only where nothing else is said.
    val ask = TodayFigure.ask
    if (figure && ask != null && empty && centre.undoing == null) FigureOfferCard(ask)
}

/** The strap's warning as the core judged it (`strap.syncHealth`), read every minute on the strap's one clock and at once
 *  when the link or Bluetooth changes. */
@Composable
private fun rememberStrapReading(viewModel: AppViewModel): JSONObject? {
    val connected = rememberLive(viewModel) { it.connected }
    val radio = com.noop.ui.rememberStrapRadio()
    val reading by produceState<String?>(null, connected, radio) {
        while (true) {
            // The line under the rings reads the strap at this moment too.
            val now = StrapClock.tick()
            value = withContext(Dispatchers.IO) {
                runCatching {
                    val args = runCatching { JSONObject(viewModel.ble.strapLinkFactsJson()) }.getOrDefault(JSONObject()).put("nowSec", now)
                    SwiftCore.call("strap.syncHealth", args.toString())
                }.getOrNull()
            }
            delay(60_000)
        }
    }
    return remember(reading) {
        reading?.let { runCatching { JSONObject(it) }.getOrNull() }?.takeIf { it.has("kind") && it.has("cause") }
    }
}

/** The two lines of a trip's plan on a day of it: which day it is, and what is good today. */
@Composable
private fun rememberJetLagLines(revision: Long, day: String): Pair<String, String>? {
    val context: Context = LocalContext.current
    val clock = rememberJetLagClock()
    val card by produceState<Pair<String, CoreJetLag.Card?>?>(null, revision, day) {
        value = day to withContext(Dispatchers.IO) {
            runCatching { CoreRead.open(context); CoreJetLag.observe(context, background = false); CoreJetLag.card(context) }.getOrNull()
        }
    }
    val c = card?.takeIf { it.first == day }?.second ?: return null
    return stringResource(R.string.w2_jetlag_card_day, c.day.index, c.plan.days.size, jetLagShift(c.plan.shiftMinutes)) to
        stringResource(R.string.w2_jetlag_card_today, clock(c.day.lightStartMinute), clock(c.day.lightEndMinute),
                       clock(c.day.dimStartMinute), clock(c.day.dimEndMinute), clock(c.day.bedMinute))
}

/**
 * What the morning's coach card did beside being a card: opening Today runs the day's notes, whenever the coach is on.
 * What it says stands on the message card (the note as the advice's words, the plan as a message, an unsettled night as the
 * state of the day).
 */
@Composable
internal fun ForgeMorningBrief() {
    val app = LocalContext.current.applicationContext
    var resumes by remember { mutableIntStateOf(0) }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { resumes++ }
    LaunchedEffect(resumes) {
        withContext(Dispatchers.IO) {
            val scale = UnitPrefs.effortScale(app).raw
            CoreRead.open(app)
            CoreCoach.configureFromStores(app)
            CoreCoach.morning(scale)
            if (NoopPrefs.coachEnabled(app)) {
                CoreCoach.morning(scale, generate = true)
                // Then the note after a workout or the evening recap, whichever is due.
                com.noop.notif.CoachNoteNotifier.check(app, todayOpen = true)
                com.noop.core.CoreTimeline.changed()
            }
        }
    }
}
