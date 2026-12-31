package com.noop.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.LocationOn
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.TouchApp
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.noop.analytics.ClockFormat
import com.noop.analytics.Sport
import com.noop.core.StudioText
import com.noop.location.GpsSession
import com.noop.ui.forge.STRENGTH_SPORTS

/**
 * A workout that waits for the double tap ([StrapWorkoutControl.ready], iOS `WorkoutStartReadyView`): the phone can go
 * into the pocket, GPS already runs, and the tap starts the clock.
 */
@Composable
internal fun ActiveWorkoutReadyPage(control: StrapWorkoutControl, ready: StrapWorkoutControl.Ready) {
    val context = LocalContext.current
    BackHandler { control.endReady() }
    Column(
        Modifier.fillMaxSize().background(Palette.surfaceBase).systemBarsPadding()
            .verticalScroll(rememberScrollState()).padding(Metrics.screenPadding),
        verticalArrangement = Arrangement.spacedBy(16.dp, Alignment.CenterVertically),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Box(Modifier.size(88.dp).background(Palette.effortColor.copy(alpha = 0.12f), CircleShape),
            contentAlignment = Alignment.Center) {
            Icon(sportIcon(ready.sport.name), contentDescription = null, modifier = Modifier.size(44.dp),
                 tint = Palette.effortColor.legibleOnWash(0.12f))
        }
        Text(StudioText.t("Ready: %@", WorkoutEditing.shownSport(ready.sport.name)), style = NoopType.title2,
             color = Palette.textPrimary, textAlign = TextAlign.Center)
        Text(StudioText.t("Double-tap your strap to start. You can lock the phone and put it away."), style = NoopType.body,
             color = Palette.textSecondary, textAlign = TextAlign.Center)
        if (ready.route) ReadyGpsLine()
        Text(StudioText.t("Waits until %@.", clockLabel(context, ready.endsAtMs)), style = NoopType.footnote,
             color = Palette.textTertiary, textAlign = TextAlign.Center)
        NoopButton(text = StudioText.t("Start now"), leadingIcon = Icons.Rounded.PlayArrow, fullWidth = true,
                   onClick = control::startReady)
        NoopButton(text = StudioText.t("Cancel"), kind = NoopButtonKind.Secondary, fullWidth = true,
                   onClick = control::endReady)
    }
}

/** Whether the route can begin at once. A leaf of its own: positions arrive every other second. */
@Composable
private fun ReadyGpsLine() {
    val gps by GpsSession.state.collectAsStateWithLifecycle()
    val tint = if (gps.standByHasFix) Palette.statusPositive else Palette.trainingTint
    Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
        Icon(Icons.Rounded.LocationOn, contentDescription = null, tint = tint, modifier = Modifier.size(16.dp))
        Text(if (gps.standByHasFix) StudioText.t("GPS is ready") else StudioText.t("Finding GPS"), style = NoopType.footnote,
             color = tint)
    }
}

private fun clockLabel(context: android.content.Context, ms: Long): String =
    java.text.SimpleDateFormat(ClockFormat.hourMinutePattern(ClockPrefs.uses24Hour(context)), java.util.Locale.getDefault())
        .format(java.util.Date(ms))

/**
 * "Start with a double tap" under the start button (iOS `WorkoutStartReadyButton`), only for someone who gave the double
 * tap this job and never for strength, whose logger has a double tap of its own.
 */
@Composable
internal fun StrapReadyButton(vm: AppViewModel, sport: Sport, route: Boolean, onReady: () -> Unit) {
    val action by vm.doubleTapAction.collectAsStateWithLifecycle()
    // Without the permission it waits without GPS, as a start on the phone records without a route.
    val withRoute = rememberRequestLocation { granted -> vm.strapWorkout.getReady(sport, route = granted); onReady() }
    if (action != DoubleTapAction.WORKOUT || sport.name.lowercase() in STRENGTH_SPORTS) return
    val title = StudioText.t("Start with a double tap")
    val spoken = title + ". " + StudioText.t("Opens a page that waits for the double tap, with GPS already running.")
    NoopButton(text = title, leadingIcon = Icons.Rounded.TouchApp,
               kind = NoopButtonKind.Secondary, fullWidth = true,
               modifier = Modifier.fillMaxWidth().semantics { contentDescription = spoken },
               onClick = {
                   if (route) withRoute() else { vm.strapWorkout.getReady(sport, route = false); onReady() }
               })
}
