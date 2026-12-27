package com.noop.ui.forge

import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Apps
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import androidx.core.graphics.drawable.toBitmap
import com.noop.R
import com.noop.core.CoreAppIcons
import com.noop.ui.LauncherIcon
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * The app icon's part of the Appearance page (iOS `AppIconPart`): the icons with their names, the chosen one outlined,
 * from the shared core's list and in the shape the phone gives its icons. A tap asks before it changes anything, because
 * Android may close the app while the launcher takes the new icon; while a workout runs it only says to finish that first.
 */
@Composable
internal fun AppIconPart(open: Boolean, onToggle: () -> Unit, workoutRunning: Boolean) {
    val context = LocalContext.current
    val colors = Forge.colors
    val scope = rememberCoroutineScope()
    val table by produceState<CoreAppIcons.Table?>(null) { value = withContext(Dispatchers.IO) { CoreAppIcons.read() } }
    var chosen by remember { mutableStateOf(LauncherIcon.current(context)) }
    var asked by remember { mutableStateOf<CoreAppIcons.Icon?>(null) }
    val words = table

    val icons = words?.icons.orEmpty().filter { it.alias in LauncherIcon.aliases }
    SettingsFold(Icons.Rounded.Apps, MenuHue.pink.color(), stringResource(R.string.l10n_settings_screen_app_icon_abde7a74),
                 icons.firstOrNull { it.alias == chosen }?.name, open, onToggle) {
        PictureTiles(icons, selected = { it.alias == chosen }, tint = colors.accent, label = { it.name },
                     onSelect = { asked = it }, columns = if (LocalDensity.current.fontScale >= 1.5f) 2 else 4) { icon ->
            val px = with(LocalDensity.current) { 56.dp.roundToPx() }
            val picture = remember(icon.alias, px) {
                ContextCompat.getDrawable(context, LauncherIcon.aliases.getValue(icon.alias))?.toBitmap(px, px)?.asImageBitmap()
            }
            picture?.let { Image(it, contentDescription = null, modifier = Modifier.size(56.dp)) }
        }
    }

    val icon = asked
    if (words != null && icon != null) {
        AlertDialog(
            onDismissRequest = { asked = null },
            containerColor = colors.surface,
            title = { Text(words.question, style = Forge.type.title2, color = colors.text) },
            text = {
                Text(if (workoutRunning) words.workoutRunning else words.whatHappens, style = Forge.type.body,
                     color = colors.textSecondary)
            },
            confirmButton = {
                if (!workoutRunning) {
                    TextButton(onClick = {
                        asked = null
                        chosen = icon.alias
                        scope.launch(Dispatchers.IO) {
                            runCatching { LauncherIcon.set(context, icon.alias) }
                            withContext(Dispatchers.Main) { chosen = LauncherIcon.current(context) }
                        }
                    }) { Text(words.change, color = colors.accent) }
                }
            },
            dismissButton = {
                TextButton(onClick = { asked = null }) { Text(words.cancel, color = colors.textSecondary) }
            },
        )
    }
}
