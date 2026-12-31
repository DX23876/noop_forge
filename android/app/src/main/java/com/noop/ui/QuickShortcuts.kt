package com.noop.ui

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.widget.Toast
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.drawable.IconCompat
import com.noop.NoopApplication
import com.noop.R
import com.noop.tiles.QuickActionNavigation
import com.noop.tiles.QuickActionPage
import com.noop.tiles.QuickActions
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * The app icon's menu, the four entries a launcher shows: start a workout and log food open their page, "Log water" logs
 * one cup without opening the app, and "Rate workout" opens the rating of the session that ended last within a day and a
 * half (`SessionRatingReminders.latestToRate` in the core). An Android shortcut cannot carry a number, so the rating
 * itself is given on that session's page. While water is switched off the quick counter takes its place. Dynamic
 * shortcuts, because the application id changes with the build flavour and a static `shortcuts.xml` names it.
 */
object QuickShortcuts {
    const val ACTION_WATER = "com.noop.shortcut.LOG_WATER"
    const val ACTION_RATE = "com.noop.shortcut.RATE_WORKOUT"
    const val ACTION_WORKOUT = "com.noop.shortcut.START_WORKOUT"
    const val ACTION_FOOD = "com.noop.shortcut.LOG_FOOD"
    const val ACTION_COUNTER = "com.noop.shortcut.COUNTER"

    fun publish(context: Context) {
        runCatching {
            // Through the invisible page, which stamps the time of the press on what it opens.
            fun entry(id: String, action: String, icon: Int, short: String, long: String = short) =
                ShortcutInfoCompat.Builder(context, id).setShortLabel(short).setLongLabel(long)
                    .setIcon(IconCompat.createWithResource(context, icon))
                    .setIntent(Intent(context, QuickLogActivity::class.java).setAction(action))
            val second = if (QuickActions.waterOn(context)) {
                val units = UnitPrefs.system(context)
                val cup = com.noop.core.CoreWater.drink(com.noop.core.CoreWater.quick(units).cupMl.toDouble(), units).text
                entry("log-water", ACTION_WATER, R.drawable.ic_shortcut_water, context.getString(R.string.w2_shortcut_water),
                      com.noop.core.StudioText.t("Log %@ of water", cup))
            } else {
                entry("counter", ACTION_COUNTER, R.drawable.ic_quick_counter, context.getString(R.string.rc_widget_name))
            }
            val shown = listOf(
                entry("start-workout", ACTION_WORKOUT, R.drawable.ic_quick_workout, context.getString(R.string.forge_qa_start_workout)),
                entry("log-food", ACTION_FOOD, R.drawable.ic_quick_food, context.getString(R.string.food_log_food)),
                second,
                entry("rate-workout", ACTION_RATE, R.drawable.ic_widget_effort, context.getString(R.string.w2_shortcut_rate),
                      context.getString(R.string.w2_shortcut_rate_long)),
            )
            ShortcutManagerCompat.setDynamicShortcuts(context, shown.mapIndexed { rank, entry -> entry.setRank(rank).build() })
        }
    }
}

/**
 * Runs one launcher shortcut and closes: no page of its own, a toast says what happened, as the iPhone's shortcut
 * answers in a dialog. "Rate workout" hands over to the app on the session's page.
 */
class QuickLogActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val app = applicationContext
        val action = intent?.action
        // The work outlives this invisible page, so it runs on a scope of its own rather than the page's.
        CoroutineScope(SupervisorJob() + Dispatchers.Main).launch {
            when (action) {
                QuickShortcuts.ACTION_WATER -> {
                    // A menu entry the wearer pinned stays on the home screen after water was switched off.
                    val said = if (!QuickActions.waterOn(app)) {
                        com.noop.core.StudioText.t("Water is switched off in Forge, so nothing was logged.")
                    } else {
                        withContext(Dispatchers.IO) { runCatching { QuickActions.logCup(app as NoopApplication) }.getOrNull() }
                    }
                    Toast.makeText(app, said ?: app.getString(R.string.w2_shortcut_not_saved), Toast.LENGTH_LONG).show()
                }
                QuickShortcuts.ACTION_WORKOUT -> open(app, QuickActionPage.StartWorkout)
                QuickShortcuts.ACTION_FOOD -> open(app, QuickActionPage.LogFood)
                QuickShortcuts.ACTION_COUNTER -> open(app, QuickActionPage.Counter)
                QuickShortcuts.ACTION_RATE -> {
                    val session = withContext(Dispatchers.IO) {
                        runCatching {
                            com.noop.core.CoreTrainingReminders.latestToRate(
                                app, com.noop.ui.forge.dismissedTrainingWorkouts(app))
                        }.getOrNull()
                    }
                    if (session == null) {
                        Toast.makeText(app, R.string.w2_shortcut_rate_none, Toast.LENGTH_LONG).show()
                    } else {
                        startActivity(Intent(app, MainActivity::class.java)
                            .putExtra(com.noop.notif.SessionRatingNavigation.EXTRA, session)
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP))
                    }
                }
            }
        }
        finish()
    }

    private fun open(app: Context, page: QuickActionPage) = app.startActivity(QuickActionNavigation.intent(app, page))
}
