package com.noop.ui

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import com.noop.core.StudioText

/**
 * The way to the connection help and the warning that is about no step of it, as the iPhone's `StrapConnectHelpCard` has
 * them on the same page. Bluetooth being off or not allowed has its own notice above
 * (`StrapRadioNotice`), with the button that fixes it. Android can do one thing more: while the official app is
 * installed, a button opens its system page, where it can be stopped.
 */
@Composable
fun ConnectionHelp(modifier: Modifier = Modifier, onSteps: () -> Unit) {
    val context = LocalContext.current
    val whoopInstalled = remember { packageInstalled(context, WHOOP_PACKAGE) }
    NoopCard(modifier = modifier) {
        Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(StudioText.t("When your strap does not connect"), style = NoopType.subhead, color = Palette.textPrimary)
                OutlinedButton(onClick = onSteps) { Text(StudioText.t("Connection help"), style = NoopType.footnote) }
            }
            HelpEntry(StudioText.t("Why not the official WHOOP app"),
                      StudioText.t("Keep your strap away from the official WHOOP app. It can install new firmware that locks the strap for Forge. That cannot be undone."))
            if (whoopInstalled) {
                OutlinedButton(onClick = { openAppInfo(context, WHOOP_PACKAGE) }) {
                    Text(StudioText.t("Open its app page to stop it"), style = NoopType.footnote)
                }
            }
        }
    }
}

@Composable
private fun HelpEntry(title: String, body: String) {
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(title, style = NoopType.subhead, color = Palette.textPrimary)
        Text(body, style = NoopType.footnote, color = Palette.textSecondary)
    }
}

private const val WHOOP_PACKAGE = "com.whoop.android"

/** True if [pkg] is installed (used to detect the official WHOOP app). */
private fun packageInstalled(ctx: Context, pkg: String): Boolean =
    try { ctx.packageManager.getPackageInfo(pkg, 0); true } catch (e: Exception) { false }

/** Open an installed app's info screen (where the user can tap Force stop). */
private fun openAppInfo(ctx: Context, pkg: String) {
    runCatching {
        ctx.startActivity(
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", pkg, null))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
    }
}
