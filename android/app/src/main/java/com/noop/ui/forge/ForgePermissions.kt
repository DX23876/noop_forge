package com.noop.ui.forge

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.Settings
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Bluetooth
import androidx.compose.material.icons.rounded.CalendarMonth
import androidx.compose.material.icons.rounded.Call
import androidx.compose.material.icons.rounded.CameraAlt
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.DoNotDisturbOn
import androidx.compose.material.icons.rounded.FavoriteBorder
import androidx.compose.material.icons.rounded.LocationOn
import androidx.compose.material.icons.rounded.Mic
import androidx.compose.material.icons.rounded.Notifications
import androidx.compose.material.icons.rounded.Vibration
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.health.connect.client.HealthConnectClient
import com.noop.core.CorePermissions
import com.noop.ingest.HealthConnectImporter
import com.noop.notif.QuietHoursDnd
import com.noop.notif.WristAlertAccess
import com.noop.ui.blePermissions
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * Every permission on the Data page: what it is for, whether the phone granted it and the way to change it (iOS
 * `ForgePermissionsGroup`). The words are the core's (`pages.permissions`). The state is read as the page opens and when the
 * wearer comes back from the settings; nothing here ever asks the system.
 */
@Composable
internal fun ForgePermissionsGroup(onHealthConnect: () -> Unit) {
    val context = LocalContext.current
    val shown = rememberShownCount()
    val table by produceState<CorePermissions.Table?>(null) { value = withContext(Dispatchers.IO) { CorePermissions.read() } }
    val states by produceState(emptyMap<String, String>(), table, shown) {
        value = withContext(Dispatchers.IO) { table?.rows.orEmpty().associate { it.id to state(context, it.id) } }
    }
    val read = table ?: return
    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        SettingsGroupHeader(read.heading)
        SettingsGroupSurface(contentPadding = androidx.compose.ui.unit.Dp(0f)) {
            read.rows.forEachIndexed { i, row ->
                PermissionRow(row, states[row.id]?.let { read.states[it] }) {
                    // Health Connect has its page here: what is read, what is written back, and the way to its settings (as iOS).
                    if (row.id == "health") onHealthConnect() else open(context, row.id)
                }
                if (i < read.rows.lastIndex) HubDivider(MenuRowLabelInset)
            }
        }
        Text(read.note, style = Forge.type.footnote, color = Forge.colors.textSecondary)
    }
}

@Composable
private fun PermissionRow(row: CorePermissions.Row, state: String?, onClick: () -> Unit) {
    val colors = Forge.colors
    Row(Modifier.fillMaxWidth().heightIn(min = ForgeMetrics.minHitTarget).clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = ForgeMetrics.space4, vertical = ForgeMetrics.space3),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        ForgeMenuIcon(icon(row.id), hue(row.id).symbol(), SettingsGlyphSize)
        Column(Modifier.weight(1f)) {
            Text(row.title, style = Forge.type.body.copy(fontWeight = FontWeight.Medium), color = colors.text)
            Text(row.purpose, style = Forge.type.footnote, color = colors.textSecondary)
        }
        state?.let { Text(it, style = Forge.type.footnote, color = colors.textSecondary, maxLines = 1) }
        Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = colors.textTertiary, modifier = Modifier.size(18.dp))
    }
}

private fun granted(context: Context, vararg permissions: String): Boolean =
    permissions.all { ContextCompat.checkSelfPermission(context, it) == PackageManager.PERMISSION_GRANTED }

private suspend fun state(context: Context, id: String): String {
    val allowed = when (id) {
        "bluetooth" -> granted(context, *blePermissions())
        "notifications" -> NotificationManagerCompat.from(context).areNotificationsEnabled()
        "location" -> granted(context, Manifest.permission.ACCESS_FINE_LOCATION) || granted(context, Manifest.permission.ACCESS_COARSE_LOCATION)
        "health" -> {
            if (HealthConnectImporter.sdkStatus(context) != HealthConnectClient.SDK_AVAILABLE) return "unavailable"
            val granted = HealthConnectImporter.grantedPermissions(context)
            return healthState(HealthConnectImporter.permissionsFor(HealthConnectImporter.selectedTypes(context)), granted)
        }
        "microphone" -> granted(context, Manifest.permission.RECORD_AUDIO)
        "camera" -> granted(context, Manifest.permission.CAMERA)
        "calendar" -> granted(context, Manifest.permission.READ_CALENDAR)
        "wristAlerts" -> WristAlertAccess.granted(context)
        "calls" -> granted(context, Manifest.permission.READ_PHONE_STATE)
        "quiet" -> QuietHoursDnd.granted(context)
        else -> false
    }
    // Android does not tell whether a permission was refused or never asked for, so nothing here claims it.
    return if (allowed) "allowed" else "notAllowed"
}

/** Health Connect grants each kind of data by itself, so "Allowed" is said only when everything that is imported may be read. */
internal fun healthState(wanted: Set<String>, granted: Set<String>): String = when {
    granted.isEmpty() -> "notAllowed"
    granted.containsAll(wanted) -> "allowed"
    else -> "partly"
}

/** The system page the permission is changed on; the app's own page where there is none or the phone lacks it. */
private fun open(context: Context, id: String) {
    val app = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", context.packageName, null))
    val intent = when (id) {
        "notifications" -> Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
        "health" -> Intent(HealthConnectClient.ACTION_HEALTH_CONNECT_SETTINGS)
        "wristAlerts" -> Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
        "quiet" -> Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS)
        else -> app
    }
    runCatching { context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
        .onFailure { runCatching { context.startActivity(app.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) } }
}

private fun icon(id: String): ImageVector = when (id) {
    "bluetooth" -> Icons.Rounded.Bluetooth
    "notifications" -> Icons.Rounded.Notifications
    "location" -> Icons.Rounded.LocationOn
    "health" -> Icons.Rounded.FavoriteBorder
    "microphone" -> Icons.Rounded.Mic
    "camera" -> Icons.Rounded.CameraAlt
    "calendar" -> Icons.Rounded.CalendarMonth
    "wristAlerts" -> Icons.Rounded.Vibration
    "calls" -> Icons.Rounded.Call
    else -> Icons.Rounded.DoNotDisturbOn
}

private fun hue(id: String): MenuHue = when (id) {
    "bluetooth" -> MenuTopic.device.hue
    "notifications" -> MenuTopic.neutral.hue
    "location" -> MenuTopic.food.hue
    "health" -> MenuTopic.heart.hue
    "microphone" -> MenuTopic.coach.hue
    "camera" -> MenuTopic.body.hue
    "calendar" -> MenuTopic.journal.hue
    "wristAlerts" -> MenuTopic.training.hue
    "calls" -> MenuTopic.water.hue
    else -> MenuTopic.sleep.hue
}
