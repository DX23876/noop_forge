package com.noop.ui.forge

import android.content.Context
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import com.noop.core.CoreAnswer
import com.noop.core.CoreLoops
import com.noop.core.CoreStudio.objects
import com.noop.core.CoreStudio.str
import com.noop.core.StudioText
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URL

/**
 * The map data on this phone, and the one thing here that goes online: the list of regions and their files, each only after the wearer
 * said yes to it. One for the whole app, so that a file goes on loading when its page is closed. The iPhone's `RegionShelf`.
 *
 * Nothing is published yet: `regions.host` then names no address, and nothing here asks anybody for anything.
 *
 * Analysis migration required: no.
 */
internal object RegionShelf {
    /** What lies on the phone (`regions.installed`); null until it was read. */
    var installed by mutableStateOf<List<JSONObject>?>(null)
        private set
    /** The regions of the list as it was last loaded (`regions.list`). */
    var rows by mutableStateOf<List<JSONObject>>(emptyList())
        private set
    /** `regions.host`. */
    var host by mutableStateOf<JSONObject?>(null)
        private set
    /** The title and the introduction of the list. */
    var introText by mutableStateOf<String?>(null)
        private set
    var failed by mutableStateOf(false)
        private set
    /** The region being loaded, or "" for the list itself. */
    var loading by mutableStateOf<String?>(null)
        private set
    var progress by mutableStateOf(0f)
        private set
    var problem by mutableStateOf<String?>(null)
        private set

    val address: String? get() = host?.str("address")

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var job: Job? = null

    suspend fun read(context: Context) {
        val where = CoreLoops.host(context).json
        val here = CoreLoops.installed(context).rows
        val list = withContext(Dispatchers.IO) { CoreLoops.savedList(context) }?.let { CoreLoops.regions(context, it).json }
        where?.let { host = it }
        here?.let { installed = it.objects() }
        rows = list?.optJSONArray("regions").objects()
        introText = list?.str("introText")
        failed = where == null || here == null
    }

    fun loadList(context: Context) {
        val address = address ?: return
        val most = host?.optLong("mostListBytes") ?: return
        val app = context.applicationContext
        start(app, "") {
            val file = File(CoreLoops.folder(app), "list.part")
            try {
                download(address, file, most) {}
                val text = withContext(Dispatchers.IO) { file.readText() }
                CoreLoops.regions(app, text).also { if (it.ok) withContext(Dispatchers.IO) { CoreLoops.saveList(app, text) } }
            } finally { file.delete() }
        }
    }

    /** [row] of [rows]. */
    fun load(context: Context, row: JSONObject) {
        val entry = row.optJSONObject("row")?.optJSONObject("entry") ?: return
        val address = row.str("address") ?: return
        val app = context.applicationContext
        start(app, entry.optString("id")) {
            val file = File(CoreLoops.folder(app), "region.part")
            try {
                download(address, file, entry.optLong("bytes")) { progress = it }
                CoreLoops.install(app, withContext(Dispatchers.IO) { CoreLoops.savedList(app) }.orEmpty(), entry.optString("id"), file)
            } finally { file.delete() }
        }
    }

    fun cancel() { job?.cancel() }

    fun remove(context: Context, id: String) {
        val app = context.applicationContext
        scope.launch {
            val done = CoreLoops.remove(app, id)
            problem = if (done.ok) null else done.refusalText ?: StudioText.t("That was not deleted. Try again.")
            read(app)
        }
    }

    private fun start(app: Context, id: String, work: suspend () -> CoreAnswer) {
        if (loading != null) return
        loading = id
        progress = 0f
        problem = null
        job = scope.launch {
            try {
                val done = work()
                if (!done.ok) problem = done.refusalText ?: StudioText.t("That was not saved. Try again.")
            } catch (stopped: CancellationException) {
                // Stopped by the wearer is no failure to report.
                throw stopped
            } catch (_: Exception) {
                problem = host?.str("noNetworkText")
            } finally {
                loading = null
                scope.launch { read(app) }
            }
        }
    }

    /** Never more than [most] bytes, however large the server says the file is. */
    private suspend fun download(address: String, to: File, most: Long, onProgress: (Float) -> Unit) = withContext(Dispatchers.IO) {
        val url = URL(address)
        require(url.protocol == "https")
        val connection = (url.openConnection() as HttpURLConnection).apply {
            connectTimeout = 15_000
            readTimeout = 15_000
            // Android's own User-Agent names the phone's model; this one does not.
            setRequestProperty("User-Agent", "NOOP")
        }
        try {
            check(connection.responseCode == 200)
            var got = 0L
            var told = 0
            connection.inputStream.use { from -> to.outputStream().use { out ->
                val part = ByteArray(64 * 1024)
                while (true) {
                    ensureActive()
                    val count = from.read(part)
                    if (count < 0) break
                    got += count
                    check(got <= most)
                    out.write(part, 0, count)
                    val percent = (got * 100 / most.coerceAtLeast(1)).toInt()
                    if (percent != told) { told = percent; withContext(Dispatchers.Main) { onProgress(percent / 100f) } }
                }
            } }
        } finally {
            connection.disconnect()
        }
    }
}

/** The map data on this phone: which regions there are, how large, how old, and what can be done with each. */
@Composable
internal fun RegionsSection() {
    val context = LocalContext.current
    val shelf = RegionShelf
    /** The region the wearer is asked about, and the one to be deleted. */
    var asked by remember { mutableStateOf<JSONObject?>(null) }
    var removed by remember { mutableStateOf<String?>(null) }
    val known = shelf.rows.mapNotNull { it.optJSONObject("row")?.optJSONObject("entry")?.optString("id") }
    val strays = shelf.installed.orEmpty().map { it.optJSONObject("region")?.optString("id").orEmpty() }.filter { it.isNotEmpty() && it !in known }
    Text(StudioText.t("Map data on this phone"), Modifier.padding(top = ForgeMetrics.space3).semantics { heading() }, style = Forge.type.title2, color = Forge.sceneInk.text)
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            shelf.introText?.let { ForgeQuietText(it) }
            shelf.rows.forEach { row -> RegionRow(row, { asked = row }) { removed = it } }
            // On the phone, but not in the list any more or the list was never loaded.
            strays.forEach { id -> ForgeCardButtons(StudioText.t("Delete %@", id), tint = ForgeTokens.Color.systemRed.resolve(), busy = shelf.loading != null) { removed = id } }
            shelf.problem?.let { MarkedNote(it, warning = true) }
            val host = shelf.host
            if (shelf.address != null && host != null) {
                ForgeQuietText(listOfNotNull(host.str("lookText"), host.str("servedByText")).joinToString(" "))
                ForgeCardButtons(StudioText.t(if (shelf.rows.isEmpty()) "Show the regions" else "Look for new map data"), tint = Forge.colors.trainingAccent, busy = shelf.loading != null) { shelf.loadList(context) }
            } else host?.str("notYetText")?.let { ForgeQuietText(it) }
        }
    }
    asked?.let { row ->
        AlertDialog(onDismissRequest = { asked = null }, title = { Text(row.optString("askText")) }, text = { shelf.host?.str("servedByText")?.let { Text(it) } },
            confirmButton = { TextButton({ asked = null; shelf.load(context, row) }) { Text(StudioText.t("Load it")) } },
            dismissButton = { TextButton({ asked = null }) { Text(StudioText.t("No, thanks")) } })
    }
    removed?.let { id ->
        AlertDialog(onDismissRequest = { removed = null }, title = { Text(StudioText.t("Delete this map data?")) },
            confirmButton = { TextButton({ removed = null; shelf.remove(context, id) }) { Text(StudioText.t("Delete"), color = ForgeTokens.Color.systemRed.resolve()) } },
            dismissButton = { TextButton({ removed = null }) { Text(StudioText.t("Cancel")) } })
    }
}

@Composable
private fun RegionRow(wire: JSONObject, onLoad: () -> Unit, onDelete: (String) -> Unit) {
    val shelf = RegionShelf
    val row = wire.optJSONObject("row") ?: return
    val id = row.optJSONObject("entry")?.optString("id") ?: return
    val name = wire.optString("name")
    val tint = Forge.colors.trainingAccent
    val busy = shelf.loading != null
    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        Column(Modifier.semantics(mergeDescendants = true) {}) {
            Text(name, style = Forge.type.body, color = Forge.colors.text)
            ForgeQuietText(wire.optString("stateText") + " · " + StudioText.t("%lld MB", wire.optInt("megabytes")))
            if (row.optBoolean("isHere")) ForgeQuietText(StudioText.t("You are in this region"))
        }
        val load = StudioText.t("Load %@", name)
        if (shelf.loading == id) {
            val spoken = StudioText.t("Loading %@", name)
            LinearProgressIndicator(progress = { shelf.progress }, modifier = Modifier.fillMaxWidth().semantics { contentDescription = spoken }, color = tint, trackColor = Forge.colors.inset)
            ForgeCardButtons(StudioText.t("Stop"), tint = tint) { shelf.cancel() }
        } else when (row.optString("state")) {
            "notLoaded" -> ForgeCardButtons(load, tint = tint, busy = busy) { onLoad() }
            "update", "broken" -> ForgeCardButtons(load, StudioText.t("Delete"), tint = tint, busy = busy, onSecond = { onDelete(id) }) { onLoad() }
            "loaded" -> ForgeCardButtons(StudioText.t("Delete"), tint = ForgeTokens.Color.systemRed.resolve(), busy = busy) { onDelete(id) }
        }
    }
}
