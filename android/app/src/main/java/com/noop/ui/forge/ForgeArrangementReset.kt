package com.noop.ui.forge

import android.content.Context
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.stringResource
import com.noop.R
import com.noop.core.CorePageLayout
import com.noop.core.StudioText
import com.noop.ui.KeyMetricPrefs
import com.noop.ui.NoopPrefs

/**
 * Everything the wearer can arrange, back to how the app came (iOS `ArrangementReset`): the top of Today, its tiles, cards
 * and timeline, the free tab, and the order and tiles of Training, Sleep and Health. Never data, and never what is a
 * matter of look or feel (theme, colours, rings, vibration).
 * Analysis migration required: no.
 */
internal object ArrangementReset {
    /** Moves with every reset: a page open under Settings reads its arrangement again. */
    var count by mutableIntStateOf(0)
        private set

    fun run(context: Context) {
        TodayHeaderPref.set(context, null)
        TodayScoreOrderPref.set(context, null)
        FreeTab.clear(context)
        TodayWidgets.startOver(context)
        KeyMetricPrefs.clearColumns(context)
        VitalTilePrefs.clear(context)
        listOf(CorePageLayout.SLEEP, CorePageLayout.TRAINING, CorePageLayout.HEALTH).forEach { clearPageArrange(context, it) }
        count++
    }
}

/** Settings › Today & Trends, at the foot: the way back, asked once more before it runs. */
@Composable
internal fun ArrangementResetCard() {
    val context = LocalContext.current
    val view = LocalView.current
    val colors = Forge.colors
    var asking by remember { mutableStateOf(false) }
    SettingsCard(title = StudioText.t("Arrangement"), blurb = StudioText.t("You arrange each page on the page itself: hold a section there for a moment. Your data, your theme and all other settings stay as they are.")) {
        ActionRow(null, StudioText.t("Reset the arrangement"), destructive = true) { asking = true }
    }
    if (asking) AlertDialog(
        onDismissRequest = { asking = false },
        containerColor = colors.surface,
        title = { Text(StudioText.t("Reset the arrangement?"), style = Forge.type.title2, color = colors.text) },
        text = { Text(StudioText.t("Today, the tab bar and the order of Training, Sleep and Health go back to how they came. Your data stays."),
                      style = Forge.type.subhead, color = colors.textSecondary) },
        confirmButton = {
            TextButton(onClick = {
                asking = false
                ArrangementReset.run(context)
                ForgeHaptic.COMMIT.play(view)
            }) { Text(StudioText.t("Reset"), color = ForgeTokens.StrandPalette.statusCritical.resolve()) }
        },
        dismissButton = {
            TextButton(onClick = { asking = false }) { Text(stringResource(R.string.forge_cancel), color = colors.textSecondary) }
        },
    )
}
