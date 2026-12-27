package com.noop.ui.forge

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.material.icons.filled.Bluetooth
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.ui.NoopType
import com.noop.ui.Palette
import org.json.JSONObject

/**
 * The strap's one clock on Today (Forge round 2026-12-17, item 4), as iOS's `ForgeStrapClock`: the strap's
 * warning ticks it every minute and whenever the link changes, and the state of the day reads the strap again on each tick
 * with the same `nowSec`, so both stand on one moment.
 */
internal object StrapClock {
    private val _nowSec = kotlinx.coroutines.flow.MutableStateFlow(0L)
    /** The moment of the last tick, epoch seconds; 0 before the first. */
    val nowSec: kotlinx.coroutines.flow.StateFlow<Long> = _nowSec

    fun tick(): Long = (System.currentTimeMillis() / 1000).also { _nowSec.value = it }
}

/** The core's `StrapSyncWarning` as the `strap.syncHealth` op sends it. */
internal data class StrapSyncWarning(val kind: String, val cause: String, val sinceSec: Long?, val urgent: Boolean,
                                     /** The core's own words, for a cause that has none here. */
                                     val title: String? = null, val detail: String? = null) {
    /** The Bluetooth state the warning stands for, or null when it is about the strap. */
    val radio: com.noop.ble.StrapRadio?
        get() = when (cause) {
            "bluetoothOff" -> com.noop.ble.StrapRadio.OFF
            "bluetoothNotAllowed" -> com.noop.ble.StrapRadio.NOT_ALLOWED
            "bluetoothUnsupported" -> com.noop.ble.StrapRadio.UNSUPPORTED
            else -> null
        }

    companion object {
        fun parse(json: String?): StrapSyncWarning? {
            if (json == null || json == "null") return null
            return runCatching {
                val o = JSONObject(json)
                StrapSyncWarning(o.getString("kind"), o.getString("cause"),
                    if (o.has("sinceSec") && !o.isNull("sinceSec")) o.getLong("sinceSec") else null,
                    o.optBoolean("urgent"),
                    if (o.has("title")) o.getString("title") else null, if (o.has("detail")) o.getString("detail") else null)
            }.getOrNull()
        }
    }
}

/** The public page about the firmware, the Swift `StrapHistoryAccess.helpURL`. */
internal const val STRAP_ACCESS_HELP_URL = "https://dx23876.github.io/forge/firmware/"

/**
 * A calm note naming whether the strap gives its stored history (`strap.historyAccess`), as iOS's
 * `StrapHistoryAccessNote`. Draws nothing for "open".
 */
@Composable
internal fun StrapHistoryAccessNote(access: String, modifier: Modifier = Modifier) {
    val (title, detail) = when (access) {
        "locked" -> R.string.strap_access_locked_title to R.string.strap_access_locked_detail
        "held_back" -> R.string.strap_access_held_back_title to R.string.strap_access_held_back_detail
        "may_lock" -> R.string.strap_access_may_lock_title to R.string.strap_access_may_lock_detail
        else -> return
    }
    val uriHandler = androidx.compose.ui.platform.LocalUriHandler.current
    Column(modifier = modifier, verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        Text(stringResource(title), style = NoopType.subhead,
            color = if (access == "may_lock") Palette.textPrimary else ForgeTokens.StrandPalette.statusWarningForeground.resolve())
        Text(stringResource(detail) + if (access == "locked") " " + stringResource(R.string.strap_access_strap_lab) else "",
            style = NoopType.footnote, color = Palette.textSecondary)
        androidx.compose.material3.TextButton(onClick = { uriHandler.openUri(STRAP_ACCESS_HELP_URL) },
            contentPadding = androidx.compose.foundation.layout.PaddingValues(0.dp)) {
            Text(stringResource(R.string.strap_access_what_to_do), style = NoopType.footnote)
        }
    }
}
