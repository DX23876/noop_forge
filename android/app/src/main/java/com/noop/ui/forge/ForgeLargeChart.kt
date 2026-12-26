package com.noop.ui.forge

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.content.pm.ActivityInfo
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.OpenInFull
import androidx.compose.material.icons.rounded.Remove
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.noop.core.StudioText
import com.noop.ui.panForChart
import com.noop.ui.zoomForChart
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.ui.input.pointer.pointerInput

// Analysis migration required: no.

/**
 * Opens [chart] over the whole screen, across it on a phone (iOS `LargeChartButton`). [full] is all the time there is and
 * [closest] the shortest stretch it goes down to, in the chart's own unit (days or seconds). [chart] gets the height it
 * has and the stretch to show. Closing it puts the phone upright again and leaves the page where it was.
 */
@Composable
internal fun LargeChartButton(title: String, full: LongRange, closest: Long, chart: @Composable (Dp, LongRange) -> Unit) {
    val page = LocalLargeChart.current
    val own = remember { LargeChartHolder() }
    val shown by rememberUpdatedState(LargeChart(title, full, closest, chart))
    LargeButton(Icons.Rounded.OpenInFull, StudioText.t("Show this chart large"), true) { (page ?: own).open = { shown } }
    if (page == null) own.Page()
}

/** The large chart of a page: what the button hands over. */
internal class LargeChart(val title: String, val full: LongRange, val closest: Long, val chart: @Composable (Dp, LongRange) -> Unit)

internal class LargeChartHolder {
    /** The open chart as its button last described it; null while none is open. */
    var open by mutableStateOf<(() -> LargeChart)?>(null)

    companion object {
        private var shown: LargeChartHolder? = null

        /** Closes the large chart that is open on whatever page, before the shell opens another one (`ForgeCovers.close`). */
        fun closeShown() { shown?.open = null }
    }

    @Composable
    fun Page() {
        val now = open ?: return
        DisposableEffect(this) {
            shown = this@LargeChartHolder
            onDispose { if (shown === this@LargeChartHolder) shown = null }
        }
        ForgeOverlayPage(onDismiss = { open = null }) {
            val it = now()
            LargeChartPage(it.title, it.full, it.closest, { open = null }, it.chart)
        }
    }
}

private val LocalLargeChart = staticCompositionLocalOf<LargeChartHolder?> { null }

/**
 * Holds the large chart for a page whose list drops the rows out of sight: turning the phone makes the page below half as
 * high, and a chart held by its own row closed itself with the row.
 */
@Composable
internal fun LargeChartHost(content: @Composable () -> Unit) {
    val holder = remember { LargeChartHolder() }
    CompositionLocalProvider(LocalLargeChart provides holder, content = content)
    holder.Page()
}

@Composable
private fun LargeButton(icon: ImageVector, label: String, enabled: Boolean, onClick: () -> Unit) {
    Box(Modifier.size(48.dp).clickable(enabled = enabled, role = Role.Button, onClick = onClick), contentAlignment = Alignment.Center) {
        Icon(icon, label, Modifier.size(20.dp), tint = if (enabled) Forge.colors.textSecondary else Forge.colors.textTertiary.copy(alpha = 0.5f))
    }
}

@Composable
private fun LargeChartPage(title: String, full: LongRange, closest: Long, onClose: () -> Unit, chart: @Composable (Dp, LongRange) -> Unit) {
    TurnedAcross()
    var window by remember(full) { mutableStateOf(full) }
    val now by rememberUpdatedState(window)
    val whole = window == full
    Column(Modifier.fillMaxSize().background(Forge.colors.canvas).safeDrawingPadding().padding(horizontal = 16.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(title, style = Forge.type.headline, color = Forge.colors.text, maxLines = 1, overflow = TextOverflow.Ellipsis,
                 modifier = Modifier.weight(1f).semantics { heading() })
            LargeButton(Icons.Rounded.Remove, StudioText.t("Show more time"), !whole) { window = zoomForChart(window, 0.5f, 0.5f, full, closest) }
            LargeButton(Icons.Rounded.Add, StudioText.t("Look closer"), window.last - window.first > closest) {
                window = zoomForChart(window, 2f, 0.5f, full, closest)
            }
            LargeButton(Icons.Rounded.Close, StudioText.t("Close"), true, onClose)
        }
        // Two fingers look closer, one moves along once closer; a hold reads, since the chart inside takes it first.
        BoxWithConstraints(Modifier.weight(1f).fillMaxWidth().pointerInput(full, closest) {
            detectTransformGestures { at, pan, zoom, _ ->
                val width = size.width.toFloat().coerceAtLeast(1f)
                var next = if (zoom != 1f) zoomForChart(now, zoom, at.x / width, full, closest) else now
                if (pan.x != 0f) next = panForChart(next, (-pan.x * (next.last - next.first) / width).toLong(), full)
                window = next
            }
        }, contentAlignment = Alignment.TopStart) {
            // What the figure above the chart and the dates under it take.
            chart((maxHeight - 72.dp).coerceAtLeast(120.dp), window)
        }
    }
}

/** Holds the phone's screen across while this is shown. A tablet or a folded-out phone stays as it is held. */
@Composable
private fun TurnedAcross() {
    val context = LocalContext.current
    DisposableEffect(Unit) {
        val activity = context.activity()
        val phone = context.resources.configuration.smallestScreenWidthDp < 600
        val before = activity?.requestedOrientation
        if (phone) activity?.requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
        onDispose { if (phone && before != null) activity.requestedOrientation = before }
    }
}

private tailrec fun Context.activity(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.activity()
    else -> null
}
