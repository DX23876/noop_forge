package com.noop.ui.forge

import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import com.noop.core.StudioText
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.SwiftCore
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

//* "Help teach the app", the Android twin of iOS `RawDonationView`.
//*
//* Every decision is the core's: which sports are ticked, how the windows are laid out, what the package
//* carries and where it goes. Kotlin draws the page and presses the buttons. Nothing records until a
//* sport is ticked, nothing is sent until someone presses send, and without a service address in the feed
//* the send does not exist at all.

internal data class DonationRow(
    val id: String, val code: String, val sport: String, val seconds: Int, val bytes: Int,
    val sent: Boolean,
)

/** A sport the core offers for a recording (`RawDonationSettings`), and whether it is ticked. */
internal data class DonationSport(val name: String, val on: Boolean)

private fun parseSports(root: JSONObject?, key: String): List<DonationSport> {
    val array = root?.optJSONArray(key) ?: return emptyList()
    return (0 until array.length()).mapNotNull { i ->
        array.optJSONObject(i)?.let { DonationSport(it.optString("name"), it.optBoolean("on")) }
    }
}

private fun parseRows(json: String?): List<DonationRow> {
    val array = runCatching { JSONArray(json ?: "[]") }.getOrNull() ?: return emptyList()
    return (0 until array.length()).mapNotNull { index ->
        val row = array.optJSONObject(index) ?: return@mapNotNull null
        DonationRow(row.optString("id"), row.optString("code"), row.optString("sport"),
                    row.optInt("recordedSeconds"), row.optInt("bytes"), !row.isNull("sentAt"))
    }
}

@Composable
internal fun RawDonationSection() {
    val scope = rememberCoroutineScope()
    var outdoor by remember { mutableStateOf(emptyList<DonationSport>()) }
    var indoor by remember { mutableStateOf(emptyList<DonationSport>()) }
    var deleting by remember { mutableStateOf<String?>(null) }
    var keepCopy by remember { mutableStateOf(false) }
    var rows by remember { mutableStateOf(emptyList<DonationRow>()) }
    var rowsRead by remember { mutableStateOf(false) }
    var canSend by remember { mutableStateOf(false) }
    var sending by remember { mutableStateOf<String?>(null) }
    var failed by remember { mutableStateOf<String?>(null) }

    suspend fun reload() {
        val settings = withContext(Dispatchers.IO) { SwiftCore.call("donation.settings", "{}") }
        val root = runCatching { JSONObject(settings ?: "{}") }.getOrNull()
        outdoor = parseSports(root, "outdoor")
        indoor = parseSports(root, "indoor")
        keepCopy = root?.optBoolean("keepCopy") == true
        rows = parseRows(withContext(Dispatchers.IO) { SwiftCore.call("donation.pending", "{}") })
        rowsRead = true
        val page = withContext(Dispatchers.IO) { SwiftCore.call("project.cached", "{}") }
        canSend = runCatching { JSONObject(page ?: "{}") }.getOrNull()?.isNull("service") == false
    }

    LaunchedEffect(Unit) { reload() }
    ProjectSharingAsk()
    ProjectSharingOffCard()

    SectionHeader(stringResource(R.string.donation_what_title))
    ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius) {
        Text(stringResource(R.string.donation_what), style = Forge.type.body,
             color = Forge.colors.textSecondary)
        Text(StudioText.t("What is not in it"), style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold),
             color = Forge.colors.textSecondary)
        listOf("No name and no mail address", "No device identifier", "No location and no route", "No heart data",
               "Times counted from the start of the recording, not the time of day").forEach {
            Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2), verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Rounded.Close, contentDescription = null, tint = Forge.colors.textSecondary, modifier = Modifier.size(14.dp))
                Text(StudioText.t(it), style = Forge.type.caption, color = Forge.colors.textSecondary)
            }
        }
        Text(stringResource(R.string.donation_no_link), style = Forge.type.caption,
             color = Forge.colors.textTertiary)
        Text(StudioText.t("What it is for"), style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold),
             color = Forge.colors.textSecondary)
        Text(stringResource(R.string.donation_what_for), style = Forge.type.body,
             color = Forge.colors.textSecondary)
        Text(stringResource(R.string.donation_promise), style = Forge.type.caption,
             color = Forge.colors.textTertiary)
    }

    fun tick(sport: String, on: Boolean) {
        scope.launch {
            withContext(Dispatchers.IO) {
                SwiftCore.call("donation.setSport", JSONObject().put("sport", sport).put("on", on).toString())
            }
            reload()
        }
    }
    SectionHeader(StudioText.t("Outdoors"))
    DonationSports(outdoor, ::tick)
    DonationNote(stringResource(R.string.donation_sports_note))
    SectionHeader(StudioText.t("Indoors"))
    DonationSports(indoor, ::tick)
    DonationNote(StudioText.t("The most useful of the lot: indoors there is no GPS, so how your arm moves is all there is to go on."))
    ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius) {
        ToggleRow(stringResource(R.string.donation_keep_copy), StudioText.t("Raw motion is the heaviest thing Forge can store"), keepCopy) { on ->
            scope.launch {
                withContext(Dispatchers.IO) { SwiftCore.call("donation.keepCopy", JSONObject().put("on", on).toString()) }
                reload()
            }
        }
    }

    SectionHeader(stringResource(R.string.donation_yours_title))
    ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius) {
        if (!rowsRead) {
            ForgeLinesLoading()
        } else if (rows.isEmpty()) {
            Text(stringResource(R.string.donation_none), style = Forge.type.body,
                 color = Forge.colors.textSecondary)
        } else {
            rows.forEach { row ->
                Column(Modifier.fillMaxWidth().padding(vertical = 4.dp)) {
                    val label = row.code + " \u00b7 " + com.noop.core.CoreSportName.name(row.sport)
                    Text(label, style = Forge.type.body, color = Forge.colors.text)
                    Text(stringResource(R.string.donation_summary,
                                        maxOf(1, row.seconds / 60), maxOf(1, row.bytes / 1000)),
                         style = Forge.type.caption, color = Forge.colors.textTertiary)
                    Row(verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                        when {
                            row.sent -> Text(stringResource(R.string.donation_sent),
                                             style = Forge.type.caption, color = Forge.colors.accent)
                            canSend -> TextButton(
                                enabled = sending == null,
                                onClick = {
                                    scope.launch {
                                        sending = row.id
                                        failed = null
                                        val ok = withContext(Dispatchers.IO) {
                                            // Kotlin holds the bytes only to hand them over; the core
                                            // decides where they go, as with every other write.
                                            val payload = RawDonationCapture.payloadBase64(row.id)
                                            val answer = SwiftCore.call(
                                                "donation.send",
                                                JSONObject().put("id", row.id)
                                                    .put("payload", payload)
                                                    .put("appVersion", com.noop.BuildConfig.VERSION_NAME)
                                                    .toString())
                                            runCatching { JSONObject(answer ?: "") }.getOrNull()
                                                ?.optBoolean("ok") == true
                                        }
                                        sending = null
                                        if (!ok) failed = row.id
                                        reload()
                                    }
                                },
                            ) {
                                Text(stringResource(R.string.donation_send), color = Forge.colors.accent)
                            }
                        }
                        TextButton(onClick = { deleting = row.id }) {
                            Text(stringResource(R.string.donation_delete),
                                 color = Forge.colors.textSecondary)
                        }
                        Spacer(Modifier.weight(1f))
                    }
                    if (failed == row.id) {
                        Text(stringResource(R.string.forge_roadmap_send_failed),
                             style = Forge.type.caption, color = Forge.colors.textSecondary)
                    }
                }
            }
        }
    }
    if (canSend && rows.isNotEmpty()) DonationNote(StudioText.t("Quote the code if you ever want one deleted again."))
    if (!canSend && rows.isNotEmpty()) {
        Text(stringResource(R.string.donation_no_service), style = Forge.type.caption,
             color = Forge.colors.textSecondary,
             modifier = Modifier.padding(horizontal = ForgeMetrics.space2))
    }

    // A recording cannot be made again, so the button asks first, as on the iPhone.
    deleting?.let { id ->
        AlertDialog(
            onDismissRequest = { deleting = null },
            containerColor = Forge.colors.surface,
            title = { Text(StudioText.t("Delete this recording?"), style = Forge.type.title2, color = Forge.colors.text) },
            text = { Text(StudioText.t("The motion in it is gone, and that workout cannot be recorded again."),
                          style = Forge.type.subhead, color = Forge.colors.textSecondary) },
            confirmButton = {
                TextButton(onClick = {
                    deleting = null
                    scope.launch {
                        withContext(Dispatchers.IO) { SwiftCore.call("donation.forget", JSONObject().put("id", id).toString()) }
                        reload()
                    }
                }) { Text(stringResource(R.string.donation_delete), color = ForgeTokens.Color.systemRed.resolve()) }
            },
            dismissButton = {
                TextButton(onClick = { deleting = null }) { Text(StudioText.t("Keep it"), color = Forge.colors.textSecondary) }
            },
        )
    }
    Text(stringResource(R.string.donation_caveat), style = Forge.type.caption,
         color = ForgeTokens.StrandPalette.statusWarningForeground.resolve(),
         modifier = Modifier.padding(horizontal = ForgeMetrics.space2))
}

/** One group of sports with a switch each, by the names the rest of the app uses. */
@Composable
private fun DonationSports(sports: List<DonationSport>, onTick: (String, Boolean) -> Unit) {
    if (sports.isEmpty()) return
    ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius) {
        sports.forEachIndexed { index, sport ->
            if (index > 0) RowDivider()
            ToggleRow(com.noop.core.CoreSportName.name(sport.name), null, sport.on) { on -> onTick(sport.name, on) }
        }
    }
}

@Composable
private fun DonationNote(text: String) {
    Text(text, style = Forge.type.caption, color = Forge.colors.textSecondary,
         modifier = Modifier.padding(horizontal = ForgeMetrics.space2))
}

/** Where the recorded bytes come from. Filled by the recorder; empty until something was recorded. */
internal object RawDonationCapture {
    @Volatile var payloadProvider: ((String) -> ByteArray)? = null

    fun payloadBase64(id: String): String {
        val bytes = payloadProvider?.invoke(id) ?: ByteArray(0)
        return android.util.Base64.encodeToString(bytes, android.util.Base64.NO_WRAP)
    }
}
