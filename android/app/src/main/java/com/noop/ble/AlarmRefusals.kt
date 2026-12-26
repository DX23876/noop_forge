package com.noop.ble

import android.content.SharedPreferences
import com.noop.analytics.AlarmReadback

/**
 * How many times in a row the strap answered an alarm we sent with another time, or with none. The Alarms screen
 * warns from [WARN_AT] on, as the iPhone does (`alarm.rejectStreak`, counted there in `FrameRouter`).
 *
 * It only reports: nothing here decides whether an alarm is sent. Whether a readback can be judged at all is
 * [AlarmReadback]'s to say. On top of that a refusal counts once per alarm, and only for one that reached the strap:
 * a write Bluetooth dropped leaves the old alarm standing, which is no refusal, and a check the wearer asks for later
 * may find the alarm gone because it already rang.
 */
internal object AlarmRefusals {
    const val KEY = "alarm.rejectStreak"
    const val WARN_AT = 2
    private const val OWED = "alarm.readbackOwed"

    fun shouldWarn(prefs: SharedPreferences): Boolean = prefs.getInt(KEY, 0) >= WARN_AT

    /**
     * An alarm goes out to [deviceId]. Call before `alarm.lastArmDeviceId` is rewritten: a count belongs to one strap,
     * and a 5/MG is never read back, so a count carried over from a 4.0 could not end. [answerExpected] is false where
     * no readback will answer this alarm.
     */
    fun onArm(prefs: SharedPreferences, editor: SharedPreferences.Editor, deviceId: String, answerExpected: Boolean) {
        if (prefs.getString("alarm.lastArmDeviceId", null) != deviceId) editor.remove(KEY)
        editor.putBoolean(OWED, answerExpected)
    }

    /** The refused alarm is sent once more on the same link, and its own readback answers it. */
    fun onRepeat(prefs: SharedPreferences) = prefs.edit().putBoolean(OWED, true).apply()

    /** The alarm write never reached the strap, so the readback behind it does not answer it. */
    fun onArmDropped(prefs: SharedPreferences) = prefs.edit().putBoolean(OWED, false).apply()

    /** Nothing is armed any more, so there is nothing to refuse. */
    fun onDisarm(prefs: SharedPreferences) = prefs.edit().remove(KEY).putBoolean(OWED, false).apply()

    /** The strap [deviceId] reports [reportedEpoch], null for "no alarm stored". True when it counted as a refusal. */
    fun onReadback(prefs: SharedPreferences, reportedEpoch: Long?, deviceId: String, nowMs: Long): Boolean {
        val sent = prefs.getLong("alarm.lastArmSentEpoch", 0L)
        val owed = prefs.getBoolean(OWED, false)
        val editor = prefs.edit().putBoolean(OWED, false)
        if (sent <= 0L) {
            editor.apply()
            return false
        }
        val armDevice = prefs.getString("alarm.lastArmDeviceId", null)
        val sentAt = prefs.getLong("alarm.lastArmAt", 0L)
        val verdict = if (reportedEpoch == null) {
            AlarmReadback.noAlarmVerdict(armDevice, deviceId, sentAt, nowMs)
        } else {
            AlarmReadback.verdict(sent, reportedEpoch, armDevice, deviceId, sentAt = sentAt, reportedAt = nowMs)
        }
        val refused = owed && AlarmReadback.countsAsRejection(verdict)
        if (refused) editor.putInt(KEY, prefs.getInt(KEY, 0) + 1)
        else if (AlarmReadback.clearsRejectionStreak(verdict)) editor.remove(KEY)
        editor.apply()
        return refused
    }
}
