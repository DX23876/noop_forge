package com.noop.tiles

import android.content.Context
import android.content.Intent
import android.net.Uri
import com.noop.NoopApplication
import com.noop.analytics.HydrationStore
import com.noop.core.CoreFasting
import com.noop.core.CoreMoments
import com.noop.core.CoreQuickAction
import com.noop.core.CoreQuickLog
import com.noop.core.CoreRead
import com.noop.core.CoreWater
import com.noop.core.StudioText
import com.noop.ui.MainActivity
import com.noop.ui.MomentsStore
import com.noop.ui.NoopPrefs
import com.noop.ui.ProfileStore
import com.noop.ui.RecentSportsPrefs
import com.noop.ui.UnitPrefs
import com.noop.ui.forge.FastingNotification
import com.noop.widget.QuickLogWidgets
import java.util.UUID
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow

/**
 * Fork (DX23876): the everyday actions outside the app, Android's side of the iPhone's Control Center controls and
 * spoken actions (`QuickControlIntents`, `QuickActionIntents`). The quick settings tiles and the app icon's menu share
 * them; each stores through the function its page uses, so there is one way of storing.
 */
internal object QuickActions {
    /** Outlives the tile or the invisible page that asked. */
    val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    /** One cup of water in the wearer's unit: what to say about it, null when it was not stored. Off the main thread. */
    suspend fun logCup(app: NoopApplication): String? {
        CoreRead.open(app)
        val units = UnitPrefs.system(app)
        val ml = CoreWater.quick(units).cupMl
        CoreQuickLog.log(app, CoreQuickLog.WATER, UUID.randomUUID().toString(), ml.toDouble(), null, null) ?: return null
        val total = HydrationStore.total(app.repository)
        // Beside the goal, as on every page: it reads as the goal only once that is reached.
        val strain = app.repository.daysMerged(app.activeDeviceId).lastOrNull { it.day == HydrationStore.dayKey() }?.strain
        val goalMl = com.noop.analytics.HydrationGoal.dailyGoalMl(ProfileStore.from(app).sex, strain)
        QuickLogWidgets.refreshSoon(app)
        return StudioText.t("Logged %@ of water. Today: %@.", CoreWater.drink(ml.toDouble(), units).text,
                            CoreWater.total(total, units, goalMl.toDouble()).text)
    }

    /** Brings the fasting timer to [on]; its notification follows. The fast that runs then. Off the main thread. */
    fun turnFast(context: Context, on: Boolean): CoreFasting.Running? {
        CoreFasting.turn(context, on)
        return CoreFasting.state(context)?.running.also { FastingNotification.follow(context, it) }
    }

    /** A moment for the timeline, kept at once and then moved into the core. The strap stays still. */
    fun markMoment(context: Context) {
        MomentsStore.add(context, System.currentTimeMillis())
        CoreMoments.takeOver(context)
    }

    fun waterOn(context: Context): Boolean = NoopPrefs.hydrationTracking(context)

    /** The activity "Start workout" starts, in the wearer's language; null before the first one. Off the main thread. */
    fun lastSport(context: Context): String? =
        CoreQuickAction.workout(RecentSportsPrefs.recent(context), running = false)?.sport?.let(com.noop.core.CoreSportName::name)
}

/** The pages an action opens, named as the core names them (`QuickActionRequest.Page`). */
internal enum class QuickActionPage(val raw: String) { StartWorkout("startWorkout"), LogFood("logFood"), Counter("counter") }

/**
 * The page a tile or the app icon asked for, on its way to the plus's host (`ForgeLogHost`), which opens it as the plus
 * does. It carries the time it was asked: Android hands an old intent over again when the app returns from the list of
 * recent apps, and that must not start a workout.
 */
internal object QuickActionNavigation {
    private const val EXTRA = "noop.quickAction"
    private const val EXTRA_AT = "noop.quickActionAt"

    data class Request(val page: QuickActionPage, val atMs: Long)

    val open = MutableStateFlow<Request?>(null)

    fun intent(context: Context, page: QuickActionPage): Intent = Intent(context, MainActivity::class.java)
        .putExtra(EXTRA, page.raw).putExtra(EXTRA_AT, System.currentTimeMillis())
        // A distinct data per page, so two tiles' taps stay two intents.
        .setData(Uri.parse("noop://quick/${page.raw}"))
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)

    fun accept(intent: Intent?) {
        val raw = intent?.getStringExtra(EXTRA) ?: return
        val at = intent.getLongExtra(EXTRA_AT, 0L)
        intent.removeExtra(EXTRA)
        QuickActionPage.entries.firstOrNull { it.raw == raw }?.let { open.value = Request(it, at) }
    }
}
