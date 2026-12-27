package com.noop.ui.forge

import android.graphics.Picture
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import com.noop.core.StudioText
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

/** Something that may stand on a shared picture, with its switch. Heart values and names start off. */
internal class ForgePictureOption(val id: String, val label: String, val startsOn: Boolean)

internal enum class ForgePictureFormat(val size: DpSize, private val key: String) {
    tall(DpSize(340.dp, 510.dp), "Tall"), square(DpSize(340.dp, 340.dp), "Square");
    val label: String get() = StudioText.t(key)
}

/**
 * One sheet for every picture that leaves the app: the preview, what may stand on it, its format, and the share button. The wearer
 * sees the picture before anybody else does. The [picture] is the caller's; it gets the options that are on and the format, fills
 * the box it stands in, and is drawn at a fixed text size, so that it looks the same from every phone. A line of a way may only
 * come from `CoreWays.shareLine` or `CoreShare.picture`. [onOptions] hears what is on, for a picture that is read anew for it. [note] says why something is missing, or why nothing may leave the phone when [allowed] is false.
 *
 * Analysis migration required: no. Presentation only.
 */
@Composable
internal fun ForgeShareSheet(fileName: String, onDismiss: () -> Unit, options: List<ForgePictureOption> = emptyList(), title: String = StudioText.t("Share a picture"),
                             formats: List<ForgePictureFormat> = ForgePictureFormat.entries, note: String? = null, allowed: Boolean = true, onOptions: (Set<String>) -> Unit = {},
                             picture: @Composable (Set<String>, ForgePictureFormat) -> Unit) {
    val context = LocalContext.current
    var on by rememberSaveable { mutableStateOf(options.filter { it.startsOn }.map { it.id }) }
    var format by rememberSaveable { mutableStateOf(formats.first()) }
    val recording = remember { Picture() }
    // Once at the start too: a sheet that comes back after the phone was turned keeps its switches.
    LaunchedEffect(Unit) { onOptions(on.toSet()) }
    val formatWord = StudioText.t("Format")
    StrengthSheet(title, onDismiss, confirm = StudioText.t("Share"), canConfirm = allowed, onConfirm = {
        // Outlives the sheet, which closes with the press.
        CoroutineScope(Dispatchers.Main.immediate).launch { sharePicture(context, recording, fileName) }
    }) {
        Box(Modifier.align(Alignment.CenterHorizontally).clip(RoundedCornerShape(ForgeMetrics.featureRadius)).recordInto(recording).size(format.size)) {
            CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, fontScale = 1f)) { picture(on.toSet(), format) }
        }
        note?.let { ForgeQuietText(it) }
        if (formats.size > 1) ForgeSegmented(formats.map { it.label }, formats.indexOf(format), Modifier.fillMaxWidth().semantics { contentDescription = formatWord }) { format = formats[it] }
        if (options.isNotEmpty()) ForgeCard(Modifier.fillMaxWidth()) {
            options.forEachIndexed { i, option ->
                if (i > 0) RowDivider()
                ToggleRow(option.label, null, option.id in on) { wanted -> on = if (wanted) on + option.id else on - option.id; onOptions(on.toSet()) }
            }
        }
    }
}
