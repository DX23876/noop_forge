package com.noop.ui.forge

import android.content.Context
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.mutableStateOf
import com.noop.core.CoreTraining

/**
 * The rest of the running strength workout. It outlives the logger's page and the process, as the iPhone's timer in its
 * draft does: folding the logger away left no rest and no alarm behind. Kept with its absolute end, so whoever comes back
 * reads the time that is really left. Touched on the main thread only.
 *
 * Analysis migration required: no.
 */
internal object KeptRest {
    private const val KEY = "rest"
    private const val PAST_ZERO = "countsPastZero"
    private val held = mutableStateOf<RunningRest?>(null)
    private var read = false

    private fun store(context: Context) = context.getSharedPreferences("running_rest", Context.MODE_PRIVATE)

    /** The rest as the logger's own state: reading it draws, writing it keeps it. */
    fun of(context: Context): MutableState<RunningRest?> {
        val app = context.applicationContext
        if (!read) {
            read = true
            // Whether it counts past zero is read from the core only later.
            RestRules.presume(store(app).getBoolean(PAST_ZERO, false))
            held.value = store(app).getString(KEY, null)?.let(::parse)
        }
        // One that ran out while nobody looked is over: its notification was the end of it.
        if (held.value?.let { ranOut(it, System.currentTimeMillis(), RestRules.countsPastZero) } == true) keep(app, null)
        return object : MutableState<RunningRest?> {
            override var value: RunningRest?
                get() = held.value
                set(new) = keep(app, new)
            override fun component1() = value
            override fun component2(): (RunningRest?) -> Unit = { value = it }
        }
    }

    private fun keep(context: Context, rest: RunningRest?) {
        held.value = rest
        store(context).edit().apply { if (rest == null) remove(KEY) else putString(KEY, text(rest)).putBoolean(PAST_ZERO, RestRules.countsPastZero) }.apply()
    }

    /** The band that draws [rest] goes: whether the workout still counts it. */
    fun holds(rest: RunningRest) = held.value == rest

    /** Drops a rest that follows a set the open workout does not have. */
    fun belongsTo(context: Context, draft: CoreTraining.Draft?) {
        val rest = held.value ?: return
        if (draft == null || draft.exercises.none { e -> e.sets.any { it.id == rest.setId } }) end(context)
    }

    /** The workout is over, however it ended: nothing of it counts or rings any more. */
    fun end(context: Context) {
        val rest = of(context).value
        if (rest != null) {
            keep(context.applicationContext, null)
            RestNotification.cancel(context)
        } else RestNotification.cancelTimedSet(context)
    }

    internal fun ranOut(rest: RunningRest, nowMs: Long, countsPastZero: Boolean) =
        rest.pausedLeftMs == null && rest.endsAtMs <= nowMs && !countsPastZero

    internal fun text(rest: RunningRest): String = RunningRest.toSaved(rest).joinToString("|")

    internal fun parse(text: String): RunningRest? {
        val parts = text.split("|")
        if (parts.size != 4) return null
        return RunningRest.fromSaved(listOf(parts[0], parts[1].toLongOrNull(), parts[2].toLongOrNull(), parts[3].toLongOrNull()))
    }

    /** For tests: as after the process was gone. */
    internal fun forgetMemory() { read = false; held.value = null }
}
