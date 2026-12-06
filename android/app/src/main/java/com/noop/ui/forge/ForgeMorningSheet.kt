package com.noop.ui.forge

import android.content.Context
import android.text.format.DateFormat
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Bedtime
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.RadioButtonUnchecked
import androidx.compose.material.icons.rounded.SentimentDissatisfied
import androidx.compose.material.icons.rounded.SentimentNeutral
import androidx.compose.material.icons.rounded.SentimentSatisfied
import androidx.compose.material.icons.rounded.Tune
import androidx.compose.material.icons.rounded.WbSunny
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.noop.R
import com.noop.core.CoreRead
import com.noop.data.JournalEntry
import com.noop.notif.JournalReminder
import com.noop.ui.AppViewModel
import com.noop.ui.JOURNAL_DEVICE_ID
import com.noop.ui.NoopPrefs
import com.noop.ui.loadJournalCatalogItems
import com.noop.ui.resolveJournalItems
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.Date
import kotlin.math.roundToInt
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

// "Last night" as a sheet on the first open after waking, once per night (iOS `ForgeMorningSheet`): the night's span,
// how the wearer slept in three steps, and the journal questions they chose for the morning, answered in place.
//
// Everything it stores is journal data under the wake day, the day the journal page itself writes for today: each
// answer a native journal row (`JOURNAL_DEVICE_ID`), the sleep rating the numeric entry [ForgeMorningSheet.RATING_QUESTION]
// (1 poorly, 2 okay, 3 rested). No new table. The sheet does not open when the night is missing, older than
// [ForgeMorningSheet.FRESH_HOURS], already shown, or when the wearer turned it off (Settings, next to the journal
// reminder). Analysis migration required: no.

object ForgeMorningSheet {
    /** Same keys and meaning as iOS (`forge.morningSheet.*`), in the shared preferences file. */
    const val ENABLED_KEY = "forge.morningSheet.enabled"
    /** The local day of the last night the sheet opened for. Keyed on the day rather than the wake second: a later
     *  pass can move a night's end by minutes, and the sheet must not come back for the same morning. */
    const val LAST_SHOWN_KEY = "forge.morningSheet.lastNightDay"
    const val QUESTIONS_KEY = "forge.morningSheet.questions"
    /** The journal question the sleep rating is stored under. */
    const val RATING_QUESTION = "How did you sleep?"
    /** A night that ended longer ago than this is no longer "last night" for the sheet. */
    const val FRESH_HOURS = 14.0
    /** The questions asked when the wearer has not chosen any: the starters about the evening before. */
    val defaultQuestions = listOf("Did you drink any alcohol?", "Did you take magnesium?",
                                  "Did you eat close to bedtime?", "Did you view a screen in bed?")

    /** A night as the sheet asks about it; times in epoch seconds. */
    data class Night(val start: Long, val end: Long, val asleepMinutes: Double) {
        val id: Long get() = end
    }

    fun enabled(context: Context): Boolean = NoopPrefs.of(context).getBoolean(ENABLED_KEY, true)
    fun setEnabled(context: Context, on: Boolean) { NoopPrefs.of(context).edit().putBoolean(ENABLED_KEY, on).apply() }

    /** The night to ask about now, or null. Pure over its inputs so the gate can be tested. */
    fun due(latest: Night?, now: Long, lastShownDay: String?, enabled: Boolean, zone: ZoneId = ZoneId.systemDefault()): Night? {
        if (!enabled || latest == null || latest.asleepMinutes <= 0) return null
        val age = now - latest.end
        if (age < 0 || age > FRESH_HOURS * 3_600 || dayOf(latest, zone) == lastShownDay) return null
        val endDay = Instant.ofEpochSecond(latest.end).atZone(zone).toLocalDate()
        if (endDay != Instant.ofEpochSecond(now).atZone(zone).toLocalDate()) return null
        return latest
    }

    /** The local day a night ended on (`yyyy-MM-dd`), which the once-per-night mark keys on. */
    fun dayOf(night: Night, zone: ZoneId = ZoneId.systemDefault()): String =
        Instant.ofEpochSecond(night.end).atZone(zone).toLocalDate().toString()

    fun chosenQuestions(raw: String): List<String> {
        val list = raw.split("\n").filter { it.isNotEmpty() }
        return list.ifEmpty { defaultQuestions }
    }

    /** The newest night the core knows of, with its minutes asleep as the Today timeline counts them. */
    internal fun latestNight(now: Long): Night? {
        val n = CoreRead.nights(now - 3 * 86_400L, now).maxByOrNull { it.endTs } ?: return null
        val m = n.minutes
        val awake = m?.get("wake") ?: 0.0
        val staged = (m?.get("deep") ?: 0.0) + (m?.get("rem") ?: 0.0) + (m?.get("light") ?: 0.0)
        val asleep = if (staged > 0) staged else (n.endTs - n.startTs) / 60.0 - awake
        return Night(n.startTs, n.endTs, asleep)
    }
}

/**
 * Presents the sheet from the app root when a night is due, on a data change and on every return to the app. It is
 * marked as shown the moment it opens: skipping counts as an answer, so it never comes back for that night.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ForgeMorningSheetHost(viewModel: AppViewModel) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val coreRevision by com.noop.core.CoreShadow.dataRevision.collectAsState()
    var presented by remember { mutableStateOf<ForgeMorningSheet.Night?>(null) }
    var resumes by remember { mutableIntStateOf(0) }
    val owner = LocalLifecycleOwner.current
    DisposableEffect(owner) {
        val observer = LifecycleEventObserver { _, event -> if (event == Lifecycle.Event.ON_RESUME) resumes++ }
        owner.lifecycle.addObserver(observer)
        onDispose { owner.lifecycle.removeObserver(observer) }
    }
    LaunchedEffect(coreRevision, resumes) {
        if (presented != null) return@LaunchedEffect
        val prefs = NoopPrefs.of(context)
        if (!ForgeMorningSheet.enabled(context)) return@LaunchedEffect
        val now = System.currentTimeMillis() / 1000L
        val latest = withContext(Dispatchers.IO) {
            runCatching { CoreRead.open(context); ForgeMorningSheet.latestNight(now) }.getOrNull()
        }
        val due = ForgeMorningSheet.due(latest, now, prefs.getString(ForgeMorningSheet.LAST_SHOWN_KEY, null), true) ?: return@LaunchedEffect
        prefs.edit().putString(ForgeMorningSheet.LAST_SHOWN_KEY, ForgeMorningSheet.dayOf(due)).apply()
        presented = due
    }
    val night = presented ?: return
    ModalBottomSheet(onDismissRequest = { presented = null },
                     sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
                     containerColor = Forge.colors.canvas) {
        ForgeMorningSheetContent(night, viewModel, scope) { presented = null }
    }
}

@Composable
private fun ForgeMorningSheetContent(night: ForgeMorningSheet.Night, viewModel: AppViewModel, scope: CoroutineScope,
                                     onDismiss: () -> Unit) {
    val colors = Forge.colors
    val context = LocalContext.current
    val zone = remember { ZoneId.systemDefault() }
    val day = remember(night) { Instant.ofEpochSecond(night.end).atZone(zone).toLocalDate().toString() }
    val items = remember { resolveJournalItems(emptyList(), loadJournalCatalogItems(context)).filter { !it.kind.isNumeric } }
    val answers = remember { mutableStateMapOf<String, Boolean>() }
    var rating by remember { mutableStateOf<Int?>(null) }
    var choosing by remember { mutableStateOf(false) }
    var questionsRaw by remember { mutableStateOf(NoopPrefs.of(context).getString(ForgeMorningSheet.QUESTIONS_KEY, "") ?: "") }

    // What the wearer already answered for the wake day: yes and no rows, and the stored rating.
    LaunchedEffect(day) {
        val rows = withContext(Dispatchers.IO) { runCatching { viewModel.repo.journal(JOURNAL_DEVICE_ID, day, day) }.getOrDefault(emptyList()) }
        rows.forEach { r ->
            if (r.numericValue == null) answers[r.question] = r.answeredYes
            else if (r.question == ForgeMorningSheet.RATING_QUESTION) rating = r.numericValue.roundToInt()
        }
    }

    val chosen = ForgeMorningSheet.chosenQuestions(questionsRaw)
    val byKey = items.associateBy { it.canonical }
    val chosenItems = chosen.mapNotNull { byKey[it] }

    fun setAnswer(q: String, value: Boolean) {
        val selected = answers[q] == value
        if (selected) answers.remove(q) else answers[q] = value
        scope.launch(Dispatchers.IO) {
            if (selected) viewModel.repo.deleteJournalEntry(JOURNAL_DEVICE_ID, day, q)
            else {
                viewModel.repo.upsertJournal(listOf(JournalEntry(JOURNAL_DEVICE_ID, day, q, value)))
                JournalReminder.noteLogged(context, day)
            }
        }
    }

    fun save() {
        val r = rating
        scope.launch(Dispatchers.IO) {
            if (r != null) {
                viewModel.repo.upsertJournal(listOf(JournalEntry(JOURNAL_DEVICE_ID, day, ForgeMorningSheet.RATING_QUESTION,
                                                                 answeredYes = true, numericValue = r.toDouble())))
                JournalReminder.noteLogged(context, day)
            } else {
                viewModel.repo.deleteJournalEntry(JOURNAL_DEVICE_ID, day, ForgeMorningSheet.RATING_QUESTION)
            }
        }
        onDismiss()
    }

    Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).navigationBarsPadding()
               .padding(horizontal = ForgeMetrics.screenPadding).padding(bottom = ForgeMetrics.space4),
           verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        Box(Modifier.fillMaxWidth()) {
            Text(stringResource(R.string.forge_morning_skip), style = Forge.type.body, color = colors.textSecondary,
                 textAlign = TextAlign.End,
                 modifier = Modifier.align(Alignment.CenterEnd).clickable(role = Role.Button, onClick = onDismiss)
                     .padding(vertical = ForgeMetrics.space2))
        }
        Text(stringResource(R.string.forge_morning_title), style = Forge.type.title1, color = colors.text,
             modifier = Modifier.fillMaxWidth(), textAlign = TextAlign.Center)
        MorningSpan(night)
        MorningRatingCard(rating) { rating = if (rating == it) null else it }
        if (choosing) {
            ForgeCard(Modifier.fillMaxWidth()) {
                val chosenSet = chosen.toSet()
                items.forEach { item ->
                    val on = item.canonical in chosenSet
                    Row(Modifier.fillMaxWidth().heightIn(min = 44.dp)
                            .clickable(role = Role.Checkbox) {
                                val list = ForgeMorningSheet.chosenQuestions(questionsRaw).toMutableList()
                                if (on) list.removeAll { it == item.canonical } else list.add(item.canonical)
                                questionsRaw = list.joinToString("\n")
                                NoopPrefs.of(context).edit().putString(ForgeMorningSheet.QUESTIONS_KEY, questionsRaw).apply()
                            }
                            .semantics { selected = on },
                        verticalAlignment = Alignment.CenterVertically) {
                        Text(item.display, style = Forge.type.body, color = colors.text, modifier = Modifier.weight(1f))
                        Icon(if (on) Icons.Rounded.CheckCircle else Icons.Rounded.RadioButtonUnchecked, contentDescription = null,
                             tint = if (on) colors.accent else colors.textTertiary, modifier = Modifier.size(22.dp))
                    }
                }
            }
        } else {
            chosenItems.forEach { item ->
                ForgeCard(Modifier.fillMaxWidth(), contentPadding = ForgeMetrics.space3) {
                    Row(Modifier.fillMaxWidth().heightIn(min = 52.dp), verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                        JournalGroupIcon(item.group, lit = answers[item.canonical] != false)
                        Text(item.display, style = Forge.type.body.copy(fontWeight = FontWeight.Medium), color = colors.text,
                             modifier = Modifier.weight(1f))
                        JournalAnswerButtons(answers[item.canonical], journalGroupTint(item.group)) { setAnswer(item.canonical, it) }
                    }
                }
            }
        }
        Row(Modifier.fillMaxWidth().heightIn(min = ForgeMetrics.minHitTarget)
                .clickable(role = Role.Button) { choosing = !choosing },
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Center) {
            Icon(Icons.Rounded.Tune, contentDescription = null, tint = colors.text, modifier = Modifier.size(18.dp))
            Text(stringResource(if (choosing) R.string.forge_morning_done_choosing else R.string.forge_morning_choose),
                 style = Forge.type.body.copy(fontWeight = FontWeight.Medium), color = colors.text,
                 modifier = Modifier.padding(start = 8.dp))
        }
        Box(Modifier.fillMaxWidth().height(54.dp).clip(RoundedCornerShape(50)).background(colors.accent)
                .clickable(role = Role.Button) { save() },
            contentAlignment = Alignment.Center) {
            Text(stringResource(R.string.forge_morning_save), style = Forge.type.headline, color = colors.onAccent)
        }
    }
}

/** Fell asleep, slept for, woke: the night in one line over a bar from night to morning. */
@Composable
private fun MorningSpan(night: ForgeMorningSheet.Night) {
    val colors = Forge.colors
    val context = LocalContext.current
    val amber = ForgeTokens.StrandPalette.metricAmber.resolve()
    fun clock(ts: Long) = DateFormat.getTimeFormat(context).format(Date(ts * 1000L))
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Icon(Icons.Rounded.Bedtime, contentDescription = null, tint = colors.sleepLight, modifier = Modifier.size(16.dp))
                    Text(clock(night.start), style = Forge.type.headline, color = colors.sleepLight)
                }
                Text(forgeDurationWords(night.asleepMinutes.roundToInt()), style = Forge.type.title2, color = colors.text)
                Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.End)) {
                    Text(clock(night.end), style = Forge.type.headline, color = amber)
                    Icon(Icons.Rounded.WbSunny, contentDescription = null, tint = amber, modifier = Modifier.size(16.dp))
                }
            }
            Box(Modifier.fillMaxWidth().height(6.dp).clip(RoundedCornerShape(50))
                    .background(Brush.horizontalGradient(listOf(colors.sleepLight, amber))))
        }
    }
}

@Composable
private fun MorningRatingCard(rating: Int?, onPick: (Int) -> Unit) {
    val colors = Forge.colors
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            Text(stringResource(R.string.forge_morning_how_slept), style = Forge.type.headline, color = colors.text)
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                MorningRatingButton(1, stringResource(R.string.forge_morning_poorly), Icons.Rounded.SentimentDissatisfied,
                                    ForgeTokens.StrandPalette.metricAmber.resolve(), rating == 1, onPick, Modifier.weight(1f))
                MorningRatingButton(2, stringResource(R.string.forge_morning_okay), Icons.Rounded.SentimentNeutral,
                                    colors.sleepLight, rating == 2, onPick, Modifier.weight(1f))
                MorningRatingButton(3, stringResource(R.string.forge_morning_rested), Icons.Rounded.SentimentSatisfied,
                                    ForgeTokens.StrandPalette.statusPositive.resolve(), rating == 3, onPick, Modifier.weight(1f))
            }
        }
    }
}

@Composable
private fun MorningRatingButton(value: Int, label: String, icon: ImageVector, tint: Color, on: Boolean,
                                onPick: (Int) -> Unit, modifier: Modifier) {
    val shape = RoundedCornerShape(ForgeMetrics.space3)
    Column(modifier.heightIn(min = 96.dp).clip(shape).background(tint.copy(alpha = if (on) 0.28f else 0.08f))
               .border(1.5.dp, tint.copy(alpha = if (on) 0.8f else 0f), shape)
               .clickable(role = Role.RadioButton) { onPick(value) }
               .semantics { selected = on },
           horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
        Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(30.dp))
        Text(label, style = Forge.type.subhead.copy(fontWeight = FontWeight.Medium), color = Forge.colors.text,
             modifier = Modifier.padding(top = 8.dp))
    }
}
