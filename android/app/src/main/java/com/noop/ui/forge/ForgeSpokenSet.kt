package com.noop.ui.forge

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.FitnessCenter
import androidx.compose.material.icons.rounded.Mic
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import com.noop.core.CoreCoach
import com.noop.core.CoreInput
import com.noop.core.CoreStudio.objects
import com.noop.core.CoreStudio.str
import com.noop.core.StudioText
import com.noop.ui.CoachVoiceInput
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject

/*
 * A spoken set in the logger: listening, what was understood, and the one tap that saves it (iOS `SpokenSetPage`). What is
 * understood, asked and refused is the core's (`SpokenSetSheet`), its words too.
 *
 * Analysis migration required: no.
 */

/** The small microphone beside a set. Not there on a phone that cannot turn speech into text by itself, without a network. */
@Composable
internal fun SpokenSetButton(onClick: () -> Unit) {
    val context = LocalContext.current
    if (!remember { CoachVoiceInput.isAvailable(context) }) return
    val spoken = StudioText.t("Say your set")
    Box(Modifier.size(48.dp).background(Forge.colors.inset, RoundedCornerShape(ForgeMetrics.groupedRadius)).clickable(role = Role.Button, onClick = onClick)
            .semantics { contentDescription = spoken }, contentAlignment = Alignment.Center) {
        Icon(Icons.Rounded.Mic, contentDescription = null, tint = Forge.colors.text, modifier = Modifier.size(20.dp))
    }
}

private enum class SpokenStep { Waiting, Listening, Typing, Answered }

/** [onSave] writes the set and says whether the store kept it. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun SpokenSetSheet(entry: String, onDismiss: () -> Unit, onSave: suspend (JSONObject) -> Boolean) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var words by remember { mutableStateOf<JSONObject?>(null) }
    var step by remember { mutableStateOf(SpokenStep.Waiting) }
    var denied by remember { mutableStateOf(false) }
    var partial by remember { mutableStateOf("") }
    var text by remember { mutableStateOf("") }
    var answer by remember { mutableStateOf<JSONObject?>(null) }
    var card by remember { mutableStateOf<JSONObject?>(null) }
    var typed by remember { mutableStateOf<Map<String, String>>(emptyMap()) }
    var problem by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }

    fun read(heard: List<String>, chosen: String? = null) = scope.launch {
        problem = null
        val found = CoreInput.spoken(context, heard.ifEmpty { listOf("") }, entry, chosen, listeningLanguage()).json?.optJSONObject("answer")
        val cards = found?.optJSONArray("cards").objects()
        answer = found ?: JSONObject().put("refusal", words?.str("notSaved").orEmpty())
        card = cards.singleOrNull()
        typed = emptyMap()
        step = SpokenStep.Answered
    }

    lateinit var voice: CoachVoiceInput
    voice = remember {
        CoachVoiceInput(context.applicationContext, onPartial = { partial = it }, onFinal = {},
            // Nothing heard, or no recognition: said where the answer stands, with the way to try again or to type.
            onError = { why -> if (step == SpokenStep.Listening) { answer = JSONObject().put("refusal", why); card = null; step = SpokenStep.Answered } },
            // One sentence is one set: a pause ends it, and the next one is asked for.
            onHeard = { heard -> voice.stop(); read(heard) })
    }
    DisposableEffect(voice) { onDispose { voice.destroy() } }

    fun listen() {
        answer = null; card = null; problem = null; partial = ""
        step = SpokenStep.Listening
        scope.launch { voice.start(listeningLanguage()) }
    }
    fun type() { voice.destroy(); answer = null; card = null; problem = null; step = SpokenStep.Typing }
    val ask = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        denied = !granted
        if (granted) listen() else step = SpokenStep.Typing
    }
    fun start() { if (voice.isPermissionGranted()) listen() else ask.launch(voice.requiredPermission) }

    LaunchedEffect(Unit) { words = CoreInput.spoken(context, emptyList()).json?.optJSONObject("words") ?: JSONObject(); start() }

    fun save(shown: JSONObject) = scope.launch {
        var proposal = shown.optJSONObject("proposal") ?: return@launch
        busy = true
        for (open in shown.optJSONArray("asks").objects()) {
            val field = open.optString("field")
            val next = CoreInput.spokenFill(context, proposal, field, typed[field].orEmpty()).json?.optJSONObject("card")?.optJSONObject("proposal")
            if (next == null) { problem = words?.str("wrong"); busy = false; return@launch }
            proposal = next
        }
        if (onSave(proposal)) onDismiss() else { problem = words?.str("notSaved"); busy = false }
    }

    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true), containerColor = Forge.colors.canvas) {
        Column(Modifier.fillMaxWidth().imePadding().verticalScroll(rememberScrollState()).navigationBarsPadding().padding(horizontal = ForgeMetrics.screenPadding)
                   .padding(bottom = ForgeMetrics.space4), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space4)) {
            val w = words
            if (w == null) { ForgeLinesLoading(2); return@Column }
            Text(w.optString("title"), Modifier.semantics { heading() }, style = Forge.type.title2, color = Forge.colors.text)
            val again: () -> Unit = { if (denied) type() else start() }
            val againWord = w.optString(if (denied) "type" else "again")
            when (step) {
                SpokenStep.Waiting -> ForgeLinesLoading(2)
                SpokenStep.Listening -> {
                    Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2), verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Rounded.Mic, contentDescription = null, tint = Forge.colors.trainingAccent, modifier = Modifier.size(22.dp))
                        Text(w.optString("listening"), style = Forge.type.headline, color = Forge.colors.text)
                    }
                    Text(partial.ifEmpty { w.optString("example") }, Modifier.semantics { liveRegion = LiveRegionMode.Polite }, style = Forge.type.title2,
                         color = if (partial.isEmpty()) Forge.colors.textSecondary else Forge.colors.text)
                    ForgeCardButtons(w.optString("stop"), w.optString("type"), tint = Forge.colors.trainingAccent, onSecond = ::type) { voice.stop() }
                    ForgeQuietText(w.optString("stays"))
                }
                SpokenStep.Typing -> {
                    if (denied) {
                        ForgeQuietText(w.optString("denied"))
                        ForgeTextAction(w.optString("settings"), Forge.colors.trainingAccent) { openAppSettings(context) }
                    }
                    OutlinedTextField(text, { text = it }, Modifier.fillMaxWidth(), singleLine = true, label = { Text(w.optString("field")) },
                                      placeholder = { Text(w.optString("example")) }, keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
                                      keyboardActions = KeyboardActions(onDone = { read(listOf(text)) }))
                    ForgeCardButtons(w.optString("read"), w.optString("speak").takeIf { !denied }, tint = Forge.colors.trainingAccent, onSecond = { start() }) { read(listOf(text)) }
                }
                SpokenStep.Answered -> {
                    val shown = card
                    val several = answer?.optJSONArray("cards").objects()
                    if (shown != null) ProposalCard(shown, typed, problem, busy, againWord, onType = { field, value -> typed = typed + (field to value); problem = null },
                                                    onChoose = { id -> read(listOf(shown.optJSONObject("proposal")?.optString("heard").orEmpty()), id) },
                                                    onYes = { save(shown) }, onNo = again)
                    else {
                        if (several.isNotEmpty()) {
                            answer?.str("several")?.let { Text(it, Modifier.semantics { heading() }, style = Forge.type.headline, color = Forge.colors.text) }
                            ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
                                several.forEachIndexed { i, one ->
                                    if (i > 0) HubDivider()
                                    HubRow(Icons.Rounded.FitnessCenter, Forge.colors.trainingAccent, one.optString("value"), one.optString("title")) { typed = emptyMap(); card = one }
                                }
                            }
                        } else Text(answer?.str("refusal").orEmpty(), Modifier.semantics { liveRegion = LiveRegionMode.Polite }, style = Forge.type.body, color = Forge.colors.text)
                        ForgeCardButtons(againWord, w.optString("type").takeIf { !denied }, tint = Forge.colors.trainingAccent, onSecond = ::type, onFirst = again)
                    }
                }
            }
        }
    }
}

@Composable
private fun ProposalCard(card: JSONObject, typed: Map<String, String>, problem: String?, busy: Boolean, no: String, onType: (String, String) -> Unit,
                         onChoose: (String) -> Unit, onYes: () -> Unit, onNo: () -> Unit) {
    val asks = card.optJSONArray("asks").objects()
    val choose = card.str("choose")
    ForgeReadCard(card.optString("title"), card.optString("value"), card.str("from"), card.str("doubt"), problem, card.optString("yes"), no,
                  enabled = !busy && choose == null && asks.all { !typed[it.optString("field")].isNullOrBlank() }, tint = Forge.colors.trainingAccent, onYes = onYes, onNo = onNo) {
        card.optJSONArray("notes")?.let { notes -> repeat(notes.length()) { ForgeQuietText(notes.optString(it)) } }
        if (choose != null) {
            Text(choose, style = Forge.type.subhead, color = Forge.colors.text)
            card.optJSONArray("choices").objects().forEach { one -> ForgeTextAction(one.optString("title"), Forge.colors.trainingAccent) { onChoose(one.optString("id")) } }
        }
        asks.forEach { ask ->
            val field = ask.optString("field")
            val title = ask.optString("title")
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2), verticalAlignment = Alignment.CenterVertically) {
                Text(title, Modifier.weight(1f), style = Forge.type.body, color = Forge.colors.text)
                Box(Modifier.width(96.dp).heightIn(min = 48.dp).background(Forge.colors.inset, RoundedCornerShape(ForgeMetrics.tileRadius))
                        .padding(horizontal = ForgeMetrics.space3), contentAlignment = Alignment.CenterStart) {
                    BasicTextField(typed[field].orEmpty(), { if (it.length <= 7) onType(field, it) }, Modifier.fillMaxWidth().semantics { contentDescription = title },
                        singleLine = true, textStyle = Forge.type.bodyNumber.copy(color = Forge.colors.text), cursorBrush = SolidColor(Forge.colors.trainingAccent),
                        keyboardOptions = KeyboardOptions(keyboardType = if (ask.optBoolean("decimal")) KeyboardType.Decimal else KeyboardType.Number, imeAction = ImeAction.Done))
                }
                ask.str("unit")?.let { Text(it, style = Forge.type.body, color = Forge.colors.textSecondary) }
            }
        }
    }
}

/** The coach's language when one is chosen, else the phone's: what is listened in is also what is read. */
private suspend fun listeningLanguage(): String = withContext(Dispatchers.IO) { CoreCoach.chatPrefs()?.replyLanguage } ?: java.util.Locale.getDefault().toLanguageTag()

private fun openAppSettings(context: Context) {
    runCatching { context.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", context.packageName, null)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
}
