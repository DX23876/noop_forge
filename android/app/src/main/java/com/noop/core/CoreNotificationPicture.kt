package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.args

/** The picture beside the morning or the weekly message (`picture.*`; core-sharing-and-voice.md, 2). Workers ask, so all of it blocks. */
object CoreNotificationPicture {
    /** [voice] is the voice about to post; `night`, or `nothing` with the reason. */
    fun night(context: Context, voice: String, privacyLock: Boolean, weekNotifies: Boolean): CoreAnswer =
        CoreAsk.now(context, "picture.night", args("voice" to voice, "privacyLock" to privacyLock, "weekNotifies" to weekNotifies))

    /** [dismissed]: the workouts put away, `"start:end"`. */
    fun week(context: Context, privacyLock: Boolean, dismissed: List<String>): CoreAnswer =
        CoreAsk.now(context, "picture.week", args("privacyLock" to privacyLock, "dismissedWorkouts" to dismissed))

    /** Only after a message went out with its picture. */
    fun shown(context: Context): CoreAnswer = CoreAsk.now(context, "picture.shown")
}
