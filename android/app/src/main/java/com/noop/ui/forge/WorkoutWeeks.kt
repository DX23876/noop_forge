package com.noop.ui.forge

import java.time.Instant
import java.time.ZoneId
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.flow

/** An instant and the time zone it is read in. */
internal data class LocalMoment(val epochSec: Long, val zone: ZoneId) {
    companion object {
        fun now() = LocalMoment(System.currentTimeMillis() / 1000, ZoneId.systemDefault())
    }
}

/** The local moment now and every minute, so a screen left open follows midnight and a new time zone. */
internal fun localMoments(read: () -> LocalMoment = { LocalMoment.now() }): Flow<LocalMoment> = flow {
    while (true) {
        emit(read())
        delay(60_000)
    }
}
