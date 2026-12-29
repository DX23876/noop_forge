package com.noop.alarm

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.noop.NoopApplication
import com.noop.ui.reconcileStrapAlarmFromSettings
import com.noop.widget.TonightWidget
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

/**
 * Plans every alarm again when what the system or the strap holds may be gone or wrong (#207):
 *
 *  - after a restart, which clears AlarmManager;
 *  - after the time zone or the clock changed. The phone alarm and the strap's alarm are both one moment, so after a
 *    flight they would go off at the old zone's time while the page names the new one.
 *
 * The medication reminder's own alarm ([com.noop.notif.MedicationReminder.DUE]) comes in here too, as does that of the wearer's
 * own plans ([com.noop.notif.DayPlanReminder.DUE]); both are planned again on the same occasions.
 *
 * Each is computed from the wake times the wearer set, by the same functions that arm it otherwise. A strap that is not
 * connected gets its time with the next connection, as after any other change.
 */
class SmartAlarmBootReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        if (action == com.noop.notif.MedicationReminder.DUE) {
            val due = goAsync()
            com.noop.notif.MedicationReminder.refreshSoon(context) { due.finish() }
            return
        }
        if (action == com.noop.notif.DayPlanReminder.DUE) {
            val due = goAsync()
            com.noop.notif.DayPlanReminder.refreshSoon(context) { due.finish() }
            return
        }
        val restarted = action in RESTARTS
        if (!restarted && action != Intent.ACTION_TIMEZONE_CHANGED && action != Intent.ACTION_TIME_CHANGED) return
        val store = SmartAlarmStore.from(context)
        runCatching { SmartAlarmScheduler.replan(context, store) }
        // Re-schedule the (non-critical) wind-down nudge too — inexact repeating alarms are
        // cleared by a reboot on many OEMs, so re-arm from the user's earliest wake time.
        runCatching {
            val wind = WindDownStore.from(context)
            if (wind.enabled) {
                // #1858: the per-day overrides go through here too. This is the ONE call site that
                // reschedules without a user action, so dropping them here does not fail loudly —
                // it quietly collapses seven weekday nudges back to one daily nudge on the default
                // wake time, and stays that way until the user next edits a setting.
                WindDownScheduler.schedule(context, wind, store.targetMinutes, store.targetOverrides)
            }
        }
        if (restarted) {
            val planned = goAsync()
            com.noop.notif.MedicationReminder.refreshSoon(context) { com.noop.notif.DayPlanReminder.refreshSoon(context) { planned.finish() } }
            return
        }
        val ble = (context.applicationContext as? NoopApplication)?.bleIfBuilt?.takeIf { it.state.value.bonded }
        // Without a link the next connection does it, also one the service makes with no page open.
        store.strapReplanDue = ble == null
        val pending = goAsync()
        CoroutineScope(SupervisorJob() + Dispatchers.Main).launch {
            try {
                if (ble != null) runCatching { reconcileStrapAlarmFromSettings(context.applicationContext, ble) }
                runCatching { TonightWidget.refreshSoon(context.applicationContext) }
            } finally {
                com.noop.notif.MedicationReminder.refreshSoon(context) { com.noop.notif.DayPlanReminder.refreshSoon(context) { pending.finish() } }
            }
        }
    }

    private companion object {
        val RESTARTS = setOf(Intent.ACTION_BOOT_COMPLETED, "android.intent.action.QUICKBOOT_POWERON",
                             "com.htc.intent.action.QUICKBOOT_POWERON")
    }
}
