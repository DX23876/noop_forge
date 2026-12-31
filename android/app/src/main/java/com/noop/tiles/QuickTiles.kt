package com.noop.tiles

import android.app.PendingIntent
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import android.widget.Toast
import com.noop.NoopApplication
import com.noop.R
import com.noop.core.CoreFasting
import com.noop.core.StudioText
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * Fork (DX23876): the everyday actions as quick settings tiles ([QuickActions]), beside the two for the strap
 * (`StrapTiles.kt`). Three open the app on their page; water, fasting and a moment are stored without opening it.
 */
abstract class QuickTileService : TileService() {
    protected abstract val name: Int

    override fun onStartListening() {
        super.onStartListening()
        draw()
    }

    protected fun draw(state: Int = Tile.STATE_INACTIVE, detail: String? = null) {
        qsTile?.apply {
            this.state = state
            label = getString(name)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) subtitle = detail
            updateTile()
        }
    }

    /** [work] off the main thread, then [then] on it; a failure is null. */
    protected fun <T> background(work: suspend () -> T?, then: (T?) -> Unit) {
        QuickActions.scope.launch {
            val result = withContext(Dispatchers.IO) {
                try { work() } catch (e: CancellationException) { throw e } catch (_: Exception) { null }
            }
            then(result)
        }
    }

    protected fun say(text: String) = Toast.makeText(applicationContext, text, Toast.LENGTH_LONG).show()

    internal fun openPage(page: QuickActionPage) {
        val intent = QuickActionNavigation.intent(this, page)
        if (Build.VERSION.SDK_INT >= 34) {
            startActivityAndCollapse(PendingIntent.getActivity(this, page.ordinal, intent,
                                                               PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
        } else {
            @Suppress("DEPRECATION")
            startActivityAndCollapse(intent)
        }
    }
}

/** Starts the activity used last, named under the tile, or opens the start page before the first one. */
class StartWorkoutTileService : QuickTileService() {
    override val name = R.string.forge_qa_start_workout

    override fun onStartListening() {
        super.onStartListening()
        background({ QuickActions.lastSport(applicationContext) }) { sport -> if (sport != null) draw(detail = sport) }
    }

    override fun onClick() {
        super.onClick()
        openPage(QuickActionPage.StartWorkout)
    }
}

class LogFoodTileService : QuickTileService() {
    override val name = R.string.food_log_food
    override fun onClick() {
        super.onClick()
        openPage(QuickActionPage.LogFood)
    }
}

class CounterTileService : QuickTileService() {
    override val name = R.string.rc_widget_name
    override fun onClick() {
        super.onClick()
        openPage(QuickActionPage.Counter)
    }
}

/** One cup in the wearer's unit. Cannot be tapped while water is switched off in the app. */
class LogWaterTileService : QuickTileService() {
    override val name = R.string.w2_shortcut_water
    private var storing = false

    override fun onStartListening() {
        super.onStartListening()
        if (!QuickActions.waterOn(this)) draw(Tile.STATE_UNAVAILABLE, getString(R.string.forge_hub_off))
    }

    override fun onClick() {
        super.onClick()
        if (storing || !QuickActions.waterOn(this)) return
        storing = true
        background({ QuickActions.logCup(applicationContext as NoopApplication) }) { said ->
            storing = false
            say(said ?: getString(R.string.w2_shortcut_not_saved))
        }
    }
}

/** The fasting timer as a switch: lit while a fast runs, with its length so far. */
class FastTileService : QuickTileService() {
    override val name = R.string.w23_fasting
    private var switching = false

    override fun onStartListening() {
        super.onStartListening()
        background({ CoreFasting.state(applicationContext)?.running }, ::show)
    }

    override fun onClick() {
        super.onClick()
        if (switching) return
        switching = true
        // Read again rather than trusted from the tile: the fast may have ended in the app meanwhile.
        background({
            CoreFasting.state(applicationContext)?.let { state ->
                val wanted = state.running == null
                val runs = QuickActions.turnFast(applicationContext, on = wanted)
                Switched(runs, done = (runs != null) == wanted)
            }
        }) { switched ->
            switching = false
            if (switched != null) show(switched.runs)
            if (switched?.done != true) say(getString(R.string.w2_shortcut_not_saved))
        }
    }

    private class Switched(val runs: CoreFasting.Running?, val done: Boolean)

    private fun show(running: CoreFasting.Running?) =
        draw(if (running == null) Tile.STATE_INACTIVE else Tile.STATE_ACTIVE, running?.elapsedText)
}

class MarkMomentTileService : QuickTileService() {
    override val name = R.string.fsp3_dt_mark_moment
    private var storing = false

    override fun onClick() {
        super.onClick()
        if (storing) return
        storing = true
        background({ QuickActions.markMoment(applicationContext); StudioText.t("Moment marked.") }) { said ->
            storing = false
            say(said ?: getString(R.string.w2_shortcut_not_saved))
        }
    }
}
