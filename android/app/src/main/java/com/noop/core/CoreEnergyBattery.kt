package com.noop.core

import android.content.Context

/** Forgecore (`energyBattery.read`; core-everyday.md, 1): worked out when it is read, stored nowhere. */
object CoreEnergyBattery {
    /** Either the reading or `missing` with the reason. */
    suspend fun read(context: Context): CoreAnswer = CoreAsk.ask(context, "energyBattery.read")
}
