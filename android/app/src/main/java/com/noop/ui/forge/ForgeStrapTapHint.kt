package com.noop.ui.forge

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Info
import androidx.compose.material.icons.rounded.TouchApp
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.noop.ui.legibleText
import com.noop.core.StudioText
import com.noop.ui.NoopPrefs

/**
 * Introduces the strap double-tap in a running strength session (iOS `StrapTapHint`): a card with the explanation
 * until it is put away or a set was logged from the strap, then one line whose info button brings the card back.
 */
@Composable
internal fun StrapTapHint() {
    val context = LocalContext.current
    var expanded by remember {
        mutableStateOf(!NoopPrefs.of(context).getBoolean(RestTimerPrefs.STRAP_TAP_TIP_DONE, false))
    }
    if (!expanded) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            Icon(Icons.Rounded.TouchApp, contentDescription = null, tint = Forge.colors.textSecondary)
            Text(StudioText.t("Double-tap the strap: next set"), style = Forge.type.footnote, color = Forge.colors.textSecondary,
                 modifier = Modifier.weight(1f))
            IconButton(onClick = { expanded = true }) {
                Icon(Icons.Rounded.Info, contentDescription = StudioText.t("How strap logging works"), tint = Forge.colors.trainingAccent)
            }
        }
        return
    }
    ForgeTitledCard(StudioText.t("Log sets with the strap"), null) {
        Text(StudioText.t("Double-tap the strap to complete the next set with the numbers in its row. Change a number first and the sets after it follow."),
             style = Forge.type.subhead, color = Forge.colors.text)
        listOf("1×" to "Set logged", "2×" to "Timed set over", "0×" to "Not logged, the phone says why").forEach { (count, meaning) ->
            Row(Modifier.semantics(mergeDescendants = true) {}, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                Text(count, style = Forge.type.subhead.copy(fontFeatureSettings = "tnum"), color = Forge.colors.trainingAccent.legibleText(),
                     modifier = Modifier.widthIn(min = 24.dp))
                Text(StudioText.t(meaning), style = Forge.type.subhead, color = Forge.colors.textSecondary)
            }
        }
        Text(StudioText.t("Turn it off in Settings › Training."), style = Forge.type.caption, color = Forge.colors.textSecondary)
        TextButton(onClick = { expanded = false; RestTimerPrefs.strapTapTipDone(context) }, modifier = Modifier.align(Alignment.End)) {
            Text(StudioText.t("Got it"), color = Forge.colors.trainingAccent.legibleText())
        }
    }
}
