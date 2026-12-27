package com.noop.core

import android.content.Context
import org.json.JSONObject

/**
 * What to try when the strap does not connect (`strap.help`, `strap.helpTick`; core-training-care.md, 8, and core-gaps.md, 5). [facts] are
 * the arguments of `strap.health` with `WhoopBleClient.putPairingSeen` and `backgroundLimited`.
 */
object CoreStrapHelp {
    /** The page (`StrapHelpPage`); without a `reason` when nothing is wrong. */
    suspend fun read(context: Context, facts: JSONObject): CoreAnswer = CoreAsk.ask(context, "strap.help", facts)
    /** Ticks a step and answers the page after it. */
    suspend fun tick(context: Context, facts: JSONObject, step: String, done: Boolean): CoreAnswer =
        CoreAsk.ask(context, "strap.helpTick", facts.put("step", step).put("done", done))
}
