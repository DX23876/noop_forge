package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.Needs
import com.noop.core.CoreAsk.args

/** The year in sport (`year.read`; core-year-routes.md). */
object CoreYear {
    /** The running year without [year]. For a picture [forSharing]; heart values only with [includeHealth]. A map comes from [CoreWays.map] alone. */
    suspend fun read(context: Context, year: Int? = null, forSharing: Boolean = false, includeHealth: Boolean = false): CoreAnswer =
        CoreAsk.ask(context, "year.read", args("year" to year, "forSharing" to forSharing, "includeHealth" to includeHealth), Needs.Dismissed)
}
