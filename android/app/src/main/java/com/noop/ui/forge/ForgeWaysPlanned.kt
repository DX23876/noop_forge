package com.noop.ui.forge

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.Description
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import com.noop.R
import com.noop.core.CoreRoutes
import com.noop.core.CoreStudio.dbl
import com.noop.core.CoreStudio.objects
import com.noop.core.CoreWayPlan
import com.noop.core.StudioText
import com.noop.ui.UnitPrefs
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File

/*
 * The routes the wearer planned: the way in on the routes page, and what can be done with one. The iPhone's `PlanRouteEntry` and
 * `PlannedWayActions`.
 * Analysis migration required: no.
 */

/** Tells the open pages that a planned route was saved, brought in or deleted, and reads one again. */
internal object PlannedRoutes {
    /** The sports a route can be planned for (`RoutePlan.families`). */
    val FAMILIES = listOf("running", "walking", "hiking", "cycling")

    var changes by mutableIntStateOf(0)
        private set
    fun changed() { changes++ }

    sealed interface Read {
        class Here(val way: ShownWay) : Read
        data object Gone : Read
        data object Failed : Read
    }

    suspend fun read(context: Context, id: String): Read {
        val own = CoreRoutes.own(context).json ?: return Read.Failed
        val wire = own.optJSONArray("planned").objects().firstOrNull { it.optString("id") == id } ?: return Read.Gone
        val pace = CoreWayPlan.pace(context, wire.optString("family"))
        val seconds = if (pace == null) null else CoreWayPlan.open(context, id, pace).json?.optJSONObject("state")?.dbl("seconds")
        val families = own.optJSONArray("families").objects().associate { it.optString("id") to it.optString("text") }
        return Read.Here(ShownWay.planned(wire, families, UnitPrefs.distanceSystem(context), seconds))
    }

    /** Reads the file and stores its route. The new route's id, or why there is none. */
    suspend fun bring(context: Context, uri: Uri, family: String): Pair<String?, String?> {
        val copy = File(context.cacheDir, "route-in.gpx")
        val name = withContext(Dispatchers.IO) {
            runCatching {
                context.contentResolver.openInputStream(uri)?.use { input ->
                    // A route is small. A film chosen by mistake is not copied to its end, and the core says that it is no route.
                    copy.outputStream().use { out ->
                        val part = ByteArray(64 * 1024)
                        var all = 0L
                        while (all < LARGEST) { val n = input.read(part); if (n < 0) break; out.write(part, 0, n); all += n }
                    }
                } ?: return@runCatching null
                context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { if (it.moveToFirst()) it.getString(0) else null }.orEmpty()
            }.getOrNull()
        } ?: return null to StudioText.t("This could not be read.")
        val got = CoreWayPlan.bring(context, copy, name, family)
        withContext(Dispatchers.IO) { copy.delete() }
        val id = got.json?.optString("id")
        if (id != null) changed()
        return id to if (id == null) got.refusalText ?: StudioText.t("This could not be read.") else null
    }

    private const val LARGEST = 50L * 1024 * 1024
}

/** The first thing on the routes page: plan one or open one from a file. The photograph is of the sport the wearer's own routes are mostly in. */
@Composable
internal fun PlanRouteEntry(family: String?) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val sport = family?.takeIf { it in PlannedRoutes.FAMILIES } ?: "running"
    var plans by rememberSaveable { mutableStateOf(false) }
    var reads by remember { mutableStateOf(false) }
    var note by remember { mutableStateOf<String?>(null) }
    val files = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) scope.launch {
            reads = true
            note = null
            val (id, refusal) = PlannedRoutes.bring(context, uri, sport)
            val way = id?.let { PlannedRoutes.read(context, it) as? PlannedRoutes.Read.Here }?.way
            note = if (way != null) StudioText.t("%@ is in your routes.", way.title) else refusal
            reads = false
        }
    }
    RoutePhotoCard(when (sport) {
        "walking" -> R.drawable.route_photo_walking
        "hiking" -> R.drawable.route_photo_hiking
        "cycling" -> R.drawable.route_photo_cycling
        else -> R.drawable.route_photo_running
    }, StudioText.t("Your next route"), StudioText.t("Tap points on the map and see how far it is and how long it takes you.")) { plans = true }
    // The names of these files vary with the app they come from, so every file can be chosen.
    ForgeCardButtons(MoreDest.PlanRoute.pageTitle(), StudioText.t("Open a GPX file"), tint = Forge.colors.trainingAccent, busy = reads,
                     onSecond = { files.launch(arrayOf("*/*")) }) { plans = true }
    note?.let { Text(it, style = Forge.type.body, color = Forge.sceneInk.text) }
    if (plans) PlanRouteOverlay(family = family) { plans = false }
}

/** What can be done with a planned route beside following it: change it, give it on as a file, delete it. */
@Composable
internal fun PlannedWayActions(id: String, title: String, note: String? = null) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var changes by rememberSaveable { mutableStateOf(false) }
    var exports by remember { mutableStateOf(false) }
    var asksDelete by remember { mutableStateOf(false) }
    var refusal by remember { mutableStateOf<String?>(null) }
    fun export(whole: Boolean) {
        exports = false
        refusal = null
        scope.launch {
            val folder = withContext(Dispatchers.IO) { File(context.cacheDir, "exports").apply { mkdirs() } }
            val got = CoreWayPlan.file(context, id, whole, title, folder)
            val path = got.json?.optString("path")
            val sent = path != null && runCatching {
                val uri = FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", File(path))
                context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).apply {
                    type = "application/gpx+xml"
                    putExtra(Intent.EXTRA_STREAM, uri)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }, null))
            }.isSuccess
            if (!sent) refusal = got.refusalText ?: StudioText.t("The export file could not be created or shared.")
        }
    }
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        HubRow(Icons.Rounded.Edit, Forge.colors.trainingAccent, StudioText.t("Change the route"), "") { changes = true }
        HubDivider(MenuRowLabelInset)
        HubRow(Icons.Rounded.Description, Forge.colors.trainingAccent, StudioText.t("Export as a GPX file"), StudioText.t("For watches, bike computers and other apps")) { exports = true }
        HubDivider(MenuRowLabelInset)
        HubRow(Icons.Rounded.Delete, ForgeTokens.Color.systemRed.resolve(), StudioText.t("Delete this route"), "") { asksDelete = true }
    }
    refusal?.let { MarkedNote(it, warning = true) }
    if (changes) PlanRouteOverlay(id = id) { changes = false }
    if (exports) AlertDialog(onDismissRequest = { exports = false }, title = { Text(StudioText.t("Export as a GPX file")) },
        text = { Text(listOfNotNull(StudioText.t("The whole route shows where it starts and ends. That can be your home."), note).joinToString(" ")) },
        confirmButton = {
            TextButton({ export(whole = false) }) { Text(StudioText.t("Without start, end and private places")) }
            TextButton({ export(whole = true) }) { Text(StudioText.t("The whole route")) }
        }, dismissButton = { TextButton({ exports = false }) { Text(StudioText.t("Cancel")) } })
    if (asksDelete) AlertDialog(onDismissRequest = { asksDelete = false }, title = { Text(StudioText.t("Delete this route?")) },
        confirmButton = {
            TextButton({
                asksDelete = false
                refusal = null
                scope.launch {
                    if (CoreWayPlan.delete(context, id).ok) { PlanRouteState.forget(id); PlannedRoutes.changed() } else refusal = StudioText.t("That was not deleted. Try again.")
                }
            }) { Text(StudioText.t("Delete"), color = ForgeTokens.Color.systemRed.resolve()) }
        }, dismissButton = { TextButton({ asksDelete = false }) { Text(StudioText.t("Cancel")) } })
}
