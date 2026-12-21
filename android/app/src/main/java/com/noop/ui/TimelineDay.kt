package com.noop.ui

import java.time.Instant
import java.time.ZoneId

/** The day stepper and the edges of the chart must agree even on a 23 or 25 hour day. */
internal fun timelineDayStart(epochSec: Long, days: Long, zone: ZoneId = ZoneId.systemDefault()): Long =
    Instant.ofEpochSecond(epochSec).atZone(zone).toLocalDate().plusDays(days).atStartOfDay(zone).toEpochSecond()

/** The start in [to] of the local date [dayStartSec] begins in [from]: a new time zone keeps the shown date. */
internal fun timelineDayInZone(dayStartSec: Long, from: ZoneId, to: ZoneId): Long =
    Instant.ofEpochSecond(dayStartSec).atZone(from).toLocalDate().atStartOfDay(to).toEpochSecond()
