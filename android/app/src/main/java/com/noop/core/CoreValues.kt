package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.args

/** Why a curve has gaps (`values.curve`; core-training-care.md, 6). Why a single value is missing answers [CoreCharts.state]. */
object CoreValues {
    /** [ts] and [values] of equal length; [to] is now for today. [masked]: the minutes left out for movement, stress only. */
    suspend fun curve(context: Context, signal: String, from: Long, to: Long, ts: List<Long>, values: List<Double>, masked: List<Long>? = null): CoreAnswer =
        CoreAsk.ask(context, "values.curve", args("signal" to signal, "from" to from, "to" to to, "ts" to ts, "values" to values, "masked" to masked))
}

/** The order of Today after the setup's question about goals (`onboarding.today`; core-training-care.md, 7). */
object CoreTodayStart {
    /**
     * [layout]: Today's tiles by their catalogue key, missing when none was ever stored. The caller saves only when `arrange` is true.
     * Without [save] nothing is kept: the priorities page shows what the picks would lay out.
     */
    suspend fun read(context: Context, picked: List<String>, dropped: List<String>, layout: List<String>?, save: Boolean = true): CoreAnswer =
        CoreAsk.ask(context, "onboarding.today", args("picked" to picked, "dropped" to dropped, "layout" to layout, "save" to save))
}

/** Numbers in a reply of the coach, held against what it was given (`check.coach`; core-coach-check.md, 1). */
object CoreCoachCheck {
    suspend fun check(context: Context, reply: String, given: String, tools: List<String>, wearer: List<String>, earlier: List<String>, today: String,
                      wide: Boolean = false): CoreAnswer =
        CoreAsk.ask(context, "check.coach", args("reply" to reply, "context" to given, "tools" to tools, "wearer" to wearer, "earlier" to earlier,
            "today" to today, "wide" to wide))
}

/** What a file of another app holds, before anything is written (`import.preview`; core-coach-check.md, 2). */
object CoreImportPreview {
    suspend fun read(context: Context, path: String): CoreAnswer = CoreAsk.ask(context, "import.preview", args("path" to path))
}
