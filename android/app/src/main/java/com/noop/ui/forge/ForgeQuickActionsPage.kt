package com.noop.ui.forge

import android.app.StatusBarManager
import android.content.ComponentName
import android.content.Context
import android.graphics.drawable.Icon as SystemIcon
import android.os.Build
import androidx.annotation.RequiresApi
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import com.noop.R
import com.noop.core.StudioText
import com.noop.tiles.CounterTileService
import com.noop.tiles.FastTileService
import com.noop.tiles.LiveHeartRateTileService
import com.noop.tiles.LogFoodTileService
import com.noop.tiles.LogWaterTileService
import com.noop.tiles.MarkMomentTileService
import com.noop.tiles.StartWorkoutTileService
import com.noop.tiles.SyncStrapTileService

/** One quick settings tile the app offers. */
internal class OfferedTile(val service: Class<*>, val name: Int, val icon: Int)

/** Every tile of the manifest, in the order the page lists them; `QuickActionsTest` compares the two. */
internal val OFFERED_TILES = listOf(
    OfferedTile(StartWorkoutTileService::class.java, R.string.forge_qa_start_workout, R.drawable.ic_quick_workout),
    OfferedTile(FastTileService::class.java, R.string.w23_fasting, R.drawable.ic_quick_fast),
    OfferedTile(LogWaterTileService::class.java, R.string.w2_shortcut_water, R.drawable.ic_shortcut_water),
    OfferedTile(LogFoodTileService::class.java, R.string.food_log_food, R.drawable.ic_quick_food),
    OfferedTile(CounterTileService::class.java, R.string.rc_widget_name, R.drawable.ic_quick_counter),
    OfferedTile(MarkMomentTileService::class.java, R.string.fsp3_dt_mark_moment, R.drawable.ic_quick_moment),
    OfferedTile(SyncStrapTileService::class.java, R.string.w23_tile_sync, R.drawable.ic_stat_heart),
    OfferedTile(LiveHeartRateTileService::class.java, R.string.w23_tile_live_hr, R.drawable.ic_stat_heart),
)

/**
 * What works without opening Forge first: the quick settings tiles, each with a button that asks Android to add it, and
 * the app icon's menu. The iPhone lists its spoken actions and controls on "Siri & Shortcuts".
 */
@Composable
internal fun ForgeQuickActionsPage(onBack: () -> Unit) {
    val context = LocalContext.current
    // The system asks the wearer itself and answers; what is in the panel already it answers without asking.
    var added by rememberSaveable { mutableStateOf("") }
    val canAsk = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU
    SettingsColumn {
        PageTitle(stringResource(R.string.forge_db_quick_actions), onBack)
        SettingsCard(StudioText.t("Quick settings"),
                     if (canAsk) StudioText.t("Buttons for the panel you pull down from the top of the screen.")
                     else StudioText.t("Pull down the panel from the top of the screen, tap the pencil and drag a button up.")) {
            OFFERED_TILES.forEachIndexed { index, tile ->
                if (index > 0) RowDivider()
                val key = tile.service.simpleName
                TileRow(tile, canAsk = canAsk, added = key in added.split(",")) {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) requestTile(context, tile) { added = "$added,$key" }
                }
            }
        }
        SettingsCard(StudioText.t("App icon"), null) {
            Text(StudioText.t("Hold the Forge icon to start a workout, log food or water, or rate your last workout."),
                 style = Forge.type.body, color = Forge.colors.text, modifier = Modifier.padding(vertical = ForgeMetrics.space2))
        }
    }
}

@Composable
private fun TileRow(tile: OfferedTile, canAsk: Boolean, added: Boolean, onAdd: () -> Unit) {
    val name = stringResource(tile.name)
    Row(Modifier.fillMaxWidth().heightIn(min = ForgeMetrics.minHitTarget), verticalAlignment = Alignment.CenterVertically) {
        Icon(painterResource(tile.icon), contentDescription = null, tint = Forge.colors.textSecondary,
             modifier = Modifier.size(ForgeMetrics.space5))
        Spacer(Modifier.width(ForgeMetrics.space3))
        Text(name, style = Forge.type.body, color = Forge.colors.text, modifier = Modifier.weight(1f))
        if (added) {
            Text(StudioText.t("Added"), style = Forge.type.footnote, color = Forge.colors.textSecondary)
        } else if (canAsk) {
            val add = StudioText.t("Add")
            TextButton(onClick = onAdd, modifier = Modifier.semantics { contentDescription = listOf(add, name).joinToString() }) {
                Text(add, color = Forge.colors.accent, modifier = Modifier.clearAndSetSemantics { })
            }
        }
    }
}

@RequiresApi(Build.VERSION_CODES.TIRAMISU)
private fun requestTile(context: Context, tile: OfferedTile, onAdded: () -> Unit) {
    val manager = context.getSystemService(StatusBarManager::class.java) ?: return
    manager.requestAddTileService(ComponentName(context, tile.service), context.getString(tile.name),
                                  SystemIcon.createWithResource(context, tile.icon), context.mainExecutor) { result ->
        if (result == StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ADDED ||
            result == StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ALREADY_ADDED) onAdded()
    }
}
