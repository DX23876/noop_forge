package com.noop.ui.forge

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.noop.core.CoreDaySession
import com.noop.core.CoreShadow
import com.noop.core.CoreStudio.objects
import com.noop.core.CoreStudio.str
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import com.noop.ui.forge.studio.StudioGuidedSessionView
import com.noop.ui.forge.studio.StudioPhotoImage
import com.noop.ui.forge.studio.studioSymbol
import kotlinx.coroutines.launch
import org.json.JSONObject

/**
 * The head of the Training tab (iOS `ForgeTrainingHero`): today's session on a photo with the button that starts it, and under it
 * what else would do today with the way to every other workout. The core decides what stands there (`TrainingHero`).
 *
 * Analysis migration required: no.
 */
@Composable
internal fun ForgeTrainingHero(viewModel: AppViewModel, day: JSONObject?, onOpenLogger: () -> Unit, onSaved: () -> Unit, onChoose: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val open = LocalForgeOpenDest.current
    val hero = day?.optJSONObject("hero")
    val options = hero?.optJSONArray("options").objects()
    var chosen by remember { mutableStateOf<String?>(null) }
    var guided by remember { mutableStateOf<JSONObject?>(null) }
    var starting by remember { mutableStateOf(false) }
    var notStarted by remember { mutableStateOf(false) }
    val shown = options.firstOrNull { it.str("id") == chosen } ?: options.firstOrNull()

    val needsChoice = shown?.str("start") == "choose"

    suspend fun startRoutine(id: String) { if (!StrengthStarts.start(context, listOf(id)) { onOpenLogger() }) notStarted = true }

    fun start(option: JSONObject) {
        if (day == null || starting) return
        notStarted = false
        when (option.str("start")) {
            "choose" -> onChoose()
            "planned" -> {
                val row = day.optJSONArray("planned").objects().firstOrNull { it.str("id") == option.str("id") }
                when (row?.str("start")) {
                    "guided" -> guided = JSONObject().put("session", row.optJSONObject("session")).put("planId", day.optString("planId"))
                        .put("profile", day.optJSONObject("profile"))
                    "routine" -> row.str("routineId")?.let { id -> scope.launch { starting = true; startRoutine(id); starting = false } }
                    else -> notStarted = true
                }
            }
            "suggested" -> scope.launch {
                starting = true
                val out = option.optJSONObject("session")?.let { CoreDaySession.start(context, it).json }
                when (out?.str("start")) {
                    "guided" -> guided = JSONObject().put("session", out.optJSONObject("session")).put("profile", out.optJSONObject("profile"))
                    "routine" -> startRoutine(out.optString("routineId"))
                    else -> notStarted = true
                }
                starting = false
            }
        }
    }

    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Box(Modifier.fillMaxWidth().clip(RoundedCornerShape(ForgeMetrics.cardRadius)), contentAlignment = Alignment.BottomStart) {
            StudioPhotoImage(shown?.str("photo") ?: hero?.str("photo") ?: wearerPhoto("trainHero_strength_m", "trainHero_strength_f"),
                             Modifier.matchParentSize())
            Box(Modifier.matchParentSize().background(Brush.verticalGradient(
                0f to Color.Black.copy(alpha = 0.1f), 0.45f to Color.Black.copy(alpha = 0.35f), 1f to Color.Black.copy(alpha = 0.8f))))  // theme-ok: on a photo
            Column(Modifier.fillMaxWidth().heightIn(min = 250.dp).padding(16.dp),
                   verticalArrangement = Arrangement.spacedBy(14.dp, Alignment.Bottom)) {
                if (shown != null) {
                    // Where it comes from, its name and length; a tap opens the session's page with why this one.
                    Column(Modifier.fillMaxWidth().clickable(enabled = open != null, role = Role.Button) { open?.invoke(MoreDest.DaySession) }
                               .semantics(mergeDescendants = true) { heading() }.padding(top = 40.dp),
                           verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        hero?.str("source")?.let { Text(it, style = Forge.type.subhead, color = ON_PHOTO_QUIET) }
                        Text(shown.optString("title"), style = Forge.type.title1, color = Color.White)  // theme-ok: on a photo
                        shown.str("line")?.let { Text(it, style = Forge.type.subhead, color = ON_PHOTO_QUIET) }
                    }
                    PlanSolidButton(if (needsChoice) StudioText.t("Start training") else day?.str("startText").orEmpty(), "play.fill", busy = starting) { start(shown) }
                } else if (day == null) {
                    // The day is still read: no button that would mean something else a moment later.
                    Box(Modifier.fillMaxWidth().heightIn(min = 52.dp).clip(CircleShape).background(ON_PHOTO_QUIET.copy(alpha = 0.16f)))
                } else {
                    // A tap opens the day's page: what is gentle enough on a rest day, or the pause.
                    hero?.str("words")?.let { words ->
                        Row(Modifier.fillMaxWidth().clickable(enabled = open != null, role = Role.Button) { open?.invoke(MoreDest.DaySession) }
                                .padding(top = 40.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Text(words, Modifier.weight(1f), style = Forge.type.title2, color = Color.White)  // theme-ok: on a photo
                            Icon(studioSymbol("chevron.right"), null, tint = Color.White, modifier = Modifier.size(18.dp))  // theme-ok: on a photo
                        }
                    }
                    // A day that says rest has no start of its own; the two ways under the card stay open.
                    if (hero?.str("words") == null) PlanSolidButton(StudioText.t("Start training"), "play.fill", onClick = onChoose)
                }
                if (notStarted) Text(StudioText.t("This could not be started. Please try again."), style = Forge.type.caption, color = Color.White)  // theme-ok: on a photo
            }
        }
        if (options.size > 1) Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            options.forEach { option -> Chip(option.optString("title"), on = option === shown) { chosen = option.str("id") } }
        }
        // Whatever the day says: a free workout with one tap, and every activity and routine to choose from (iOS).
        Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Way(StudioText.t("Freestyle workout"), "dumbbell.fill", Modifier.weight(1f)) {
                if (!starting) scope.launch { starting = true; notStarted = !StrengthStarts.start(context, emptyList()) { onOpenLogger() }; starting = false }
            }
            Way(StudioText.t("Choose a workout"), "list.bullet", Modifier.weight(1f), onChoose)
        }
    }
    // Without a plan the core saves it as an ordinary workout; the followed plan's own session counts in it.
    guided?.let { script ->
        val close: () -> Unit = { guided = null }
        ForgeOverlayPage(onDismiss = close) {
            BackHandler { close() }
            StudioGuidedSessionView(script = script, heartRate = { viewModel.bpm.value }, onFinish = { out ->
                // The day is read again, so the finished session is not offered a second time.
                if (out.optBoolean("recorded")) CoreShadow.noteDataChanged()
                onSaved(); close()
            })
        }
    }
}

private val ON_PHOTO_QUIET = Color.White.copy(alpha = 0.82f)  // theme-ok: on a photo

@Composable
private fun Way(label: String, symbol: String, modifier: Modifier, onClick: () -> Unit) {
    Row(modifier.fillMaxHeight().heightIn(min = 52.dp).clip(RoundedCornerShape(ForgeMetrics.cardRadius)).background(Forge.colors.surface)
            .clickable(role = Role.Button, onClick = onClick).padding(horizontal = 12.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally)) {
        Icon(studioSymbol(symbol), null, tint = Forge.colors.trainingAccent, modifier = Modifier.size(20.dp))
        Text(label, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
    }
}

@Composable
private fun Chip(label: String, on: Boolean, onClick: () -> Unit) {
    val ink = if (on) Forge.colors.onTrainingAccent else Forge.colors.text
    Row(Modifier.heightIn(min = ForgeMetrics.minHitTarget).clip(CircleShape).background(if (on) Forge.colors.trainingFill else Forge.colors.surface)
            .clickable(role = Role.Button, onClick = onClick).semantics { selected = on }.padding(horizontal = 16.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(label, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

/** The three ways into training that are no session (iOS `ForgeTrainingDiscover`): programmes, exercises and routes on their photos. */
@Composable
internal fun ForgeTrainingDiscover(onProgrammes: (() -> Unit)?, onExercises: () -> Unit, exercises: String, onRoutes: () -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        PlanHeading(StudioText.t("Discover"))
        Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            onProgrammes?.let { PhotoTile(MoreDest.Programmes.pageTitle(), wearerPhoto("studioPhoto_mobility", "studioPhoto_mobility_f"), it) }
            PhotoTile(exercises, wearerPhoto("studioPhoto_hybrid", "studioPhoto_hybrid_f"), onExercises)
            PhotoTile(MoreDest.Ways.pageTitle(), "routePhoto_running", onRoutes)
        }
    }
}

@Composable
private fun PhotoTile(title: String, photo: String, onClick: () -> Unit) {
    Box(Modifier.size(width = 156.dp, height = 128.dp).clip(RoundedCornerShape(ForgeMetrics.cardRadius)).clickable(role = Role.Button, onClick = onClick),
        contentAlignment = Alignment.BottomStart) {
        StudioPhotoImage(photo, Modifier.matchParentSize())
        Box(Modifier.matchParentSize().background(Brush.verticalGradient(0.3f to Color.Transparent, 1f to Color.Black.copy(alpha = 0.72f))))  // theme-ok: on a photo
        // Hyphenated as on iOS: "Übungsbibliothek" is wider than the tile and broke between two letters.
        ShrinkText(title, Forge.type.headline.copy(hyphens = androidx.compose.ui.text.style.Hyphens.Auto), Color.White, 0.65f, Modifier.padding(14.dp), maxLines = 2)  // theme-ok: on a photo
    }
}
