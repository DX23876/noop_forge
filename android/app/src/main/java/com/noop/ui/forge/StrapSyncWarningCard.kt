package com.noop.ui.forge

import android.text.format.DateUtils
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Bluetooth
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.ui.AppViewModel
import com.noop.ui.Metrics
import com.noop.ui.NoopType
import com.noop.ui.Palette
import com.noop.ui.StrandAlpha
import com.noop.ui.frostedCardSurface
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import org.json.JSONObject

/** The core's `StrapSyncWarning` as the `strap.syncHealth` op sends it. */
internal data class StrapSyncWarning(val kind: String, val cause: String, val sinceSec: Long?, val urgent: Boolean) {
    companion object {
        fun parse(json: String?): StrapSyncWarning? {
            if (json == null || json == "null") return null
            return runCatching {
                val o = JSONObject(json)
                StrapSyncWarning(o.getString("kind"), o.getString("cause"),
                    if (o.has("sinceSec") && !o.isNull("sinceSec")) o.getLong("sinceSec") else null,
                    o.optBoolean("urgent"))
            }.getOrNull()
        }
    }
}

/**
 * Today's warning when the strap's data stops arriving, as iOS's `StrapSyncWarningCard`: the rule is the core's
 * (`StrapSyncHealth`), the link facts are this client's, the store says when history last came. Re-read every
 * minute and whenever the link changes.
 */
@Composable
internal fun StrapSyncWarningCard(viewModel: AppViewModel, onOpenDevices: () -> Unit) {
    val connected = viewModel.live.collectAsState().value.connected
    var warning by remember { mutableStateOf<StrapSyncWarning?>(null) }
    LaunchedEffect(connected) {
        while (true) {
            warning = withContext(Dispatchers.IO) {
                StrapSyncWarning.parse(runCatching {
                    com.noop.core.SwiftCore.call("strap.syncHealth", viewModel.ble.strapLinkFactsJson())
                }.getOrNull())
            }
            delay(60_000)
        }
    }
    AnimatedVisibility(visible = warning != null) {
        val w = warning ?: return@AnimatedVisibility
        val context = LocalContext.current
        val since = w.sinceSec?.let {
            DateUtils.formatDateTime(context, it * 1000,
                DateUtils.FORMAT_SHOW_WEEKDAY or DateUtils.FORMAT_ABBREV_WEEKDAY or DateUtils.FORMAT_SHOW_DATE or
                    DateUtils.FORMAT_ABBREV_MONTH or DateUtils.FORMAT_NO_YEAR or DateUtils.FORMAT_SHOW_TIME)
        }
        val outOfRange = w.kind == "outOfRange"
        val lines = buildList {
            when {
                outOfRange -> add(since?.let { stringResource(R.string.strap_sync_last_contact, it) }
                    ?: stringResource(R.string.strap_sync_bring_close))
                w.cause == "pairingRefused" -> add(stringResource(R.string.strap_sync_pairing_refused))
                else -> {
                    add(since?.let { stringResource(R.string.strap_sync_none_since, it) }
                        ?: stringResource(R.string.strap_sync_none_yet))
                    add(stringResource(R.string.strap_sync_retry_hint))
                }
            }
            if (w.urgent && !outOfRange) add(stringResource(R.string.strap_sync_urgent))
        }
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(Metrics.cardRadius))
                .frostedCardSurface(tint = Palette.statusWarning, cornerRadius = Metrics.cardRadius)
                .padding(Metrics.space14),
            verticalArrangement = Arrangement.spacedBy(Metrics.space12),
        ) {
            Row(horizontalArrangement = Arrangement.spacedBy(Metrics.space12), verticalAlignment = Alignment.Top) {
                Box(
                    modifier = Modifier.size(30.dp).clip(CircleShape)
                        .background(Palette.statusWarning.copy(alpha = StrandAlpha.warningFill)),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(if (outOfRange) Icons.Filled.Bluetooth else Icons.Filled.Warning, contentDescription = null,
                        tint = Palette.statusWarning)
                }
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(stringResource(if (outOfRange) R.string.strap_sync_title_out_of_range else R.string.strap_sync_title_no_history),
                        style = NoopType.headline, color = Palette.textPrimary)
                    Text(lines.joinToString(" "), style = NoopType.subhead, color = Palette.textSecondary)
                }
            }
            if (!outOfRange && w.cause != "pairingRefused") {
                // An explicit Connect: one fresh handshake even while it is switched off (`WhoopBleClient.connect`).
                Button(onClick = { viewModel.connect() },
                    colors = ButtonDefaults.buttonColors(containerColor = Palette.statusWarning)) {
                    Icon(Icons.Filled.Refresh, contentDescription = null)
                    Text(stringResource(R.string.strap_sync_reconnect), modifier = Modifier.padding(start = 8.dp))
                }
            } else {
                OutlinedButton(onClick = onOpenDevices) {
                    Text(stringResource(R.string.strap_sync_open_devices), color = Palette.statusWarning)
                }
            }
        }
    }
}
