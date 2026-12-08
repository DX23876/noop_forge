package com.noop.push

import com.noop.core.CoreDb

import com.noop.data.WhoopDatabase

/** SQL-side upper bound evaluated before Android materializes any unrestricted TEXT value. */
internal object PushSnapshotPreflight {
    // 4 KiB per row conservatively covers maps, entries, boxed scalars and fixed JSON syntax. The
    // remaining budget covers text at 6x its UTF-8 byte length, the maximum JSON string expansion.
    const val FIXED_ROW_OVERHEAD_BYTES = 4 * 1024L
    const val MAX_ESTIMATED_SNAPSHOT_BYTES = 48 * 1024 * 1024L

    fun rowEstimateExpression(columns: List<String>): String = buildString {
        append(FIXED_ROW_OVERHEAD_BYTES)
        columns.forEach { column ->
            append(" + (CASE WHEN $column IS NULL THEN 4 ")
            append("WHEN typeof($column) = 'text' THEN length(CAST($column AS BLOB)) * 6 + 2 ")
            append("WHEN typeof($column) = 'blob' THEN ${MAX_ESTIMATED_SNAPSHOT_BYTES + 1} ")
            append("ELSE 32 END)")
        }
    }

    fun query(table: String, columns: List<String>, predicate: String, orderBy: String): String =
        "SELECT COALESCE(SUM(${rowEstimateExpression(columns)}), 0) FROM " +
            "(SELECT ${columns.joinToString()} FROM $table WHERE $predicate ORDER BY $orderBy LIMIT ?)"
}

internal object PushDeviceDiscovery {
    fun query(supportedSqlTables: List<String>): String = buildString {
        append("SELECT id AS deviceId FROM device WHERE id <> ''")
        supportedSqlTables.distinct().forEach { table ->
            append(" UNION SELECT deviceId FROM $table WHERE deviceId <> ''")
        }
        append(" ORDER BY deviceId")
    }
}

/**
 * The keyset page statement of `RawPushCursor.pageSQL` in the core (WhoopStore), text for text: the bucket
 * log `rawStreamBucket` as the outer loop in bucket order, each bucket one range of the stream's own
 * `(deviceId, ts, …)` key. Binds deviceId, doneSeq, first bucket, deviceId, the last key (when resuming),
 * limit. The core's tests pin its rows, its paging and its query plan; keep the two in step.
 */
internal object RawPushSql {
    const val BUCKET_SHIFT = 12
    const val FRONTIER = "SELECT COALESCE(MAX(inserted), 0) FROM rawStreamCounter WHERE tableName = ?"

    fun page(table: String, keyColumns: List<String>, columns: List<String>, afterKey: Boolean): String {
        val selected = columns.joinToString(", ") { "s.\"$it\"" }
        val key = keyColumns.map { "s.\"$it\"" }
        val sql = StringBuilder(
            "SELECT $selected FROM rawStreamBucket AS b CROSS JOIN $table AS s " +
                "WHERE b.tableName = '$table' AND b.deviceId = ? AND b.seq > ? AND b.bucket >= ? " +
                "AND s.deviceId = ? AND s.ts >= (b.bucket << $BUCKET_SHIFT) AND s.ts < ((b.bucket + 1) << $BUCKET_SHIFT)",
        )
        if (afterKey) {
            val placeholders = keyColumns.joinToString(", ") { "?" }
            sql.append(
                if (key.size == 1) " AND ${key[0]} > ?" else " AND (${key.joinToString(", ")}) > ($placeholders)",
            )
        }
        sql.append(" ORDER BY b.bucket, ${key.joinToString(", ")} LIMIT ?")
        return sql.toString()
    }

    fun arguments(keyColumns: List<String>, deviceId: String, sweep: PushSweep, limit: Int): List<Any?> {
        val lastTs = sweep.lastKey?.get("ts") as? Long
        val firstBucket = if (lastTs != null) lastTs shr BUCKET_SHIFT else Long.MIN_VALUE shr BUCKET_SHIFT
        val lastKey = sweep.lastKey?.let { last -> keyColumns.map { last[it] } }.orEmpty()
        return listOf<Any?>(deviceId, sweep.doneSeq, firstBucket, deviceId) + lastKey + listOf<Any?>(limit)
    }
}

/**
 * Narrow, read-only Room snapshot adapter. SQL identifiers come exclusively from the closed enums below;
 * user/config input is always a bind argument. Every cursor is consumed and closed inside [withTransaction].
 */
class PushDao internal constructor(@Suppress("unused") private val db: WhoopDatabase) : PushSnapshotSource {
    override suspend fun knownDeviceIds(capabilities: PushCapabilities): List<String> {
        val supportedTables = capabilities.appendTables.map(::appendSpec) +
            capabilities.mutableTables.map(::mutableSpec)
        val sql = PushDeviceDiscovery.query(supportedTables.map(TableSpec::sqlName))
        return CoreDb.queryPositional(sql, emptyList()).mapNotNull { row ->
            row.stringOrNull("deviceId")?.takeIf { it.isNotBlank() }
        }
    }

    // The core's raw streams have no rowid since migrations v104 to v111, so append streams page by key.
    override val pagesByKey: Boolean get() = true

    override suspend fun appendRecordAt(
        table: PushAppendTable,
        deviceId: String,
        rowId: Long,
    ): PushAppendRecord? = throw PushProtocolException("append streams page by key since core v104")

    override suspend fun appendRows(
        table: PushAppendTable,
        deviceId: String,
        afterRowId: Long,
        limit: Int,
    ): List<PushAppendRecord> = throw PushProtocolException("append streams page by key since core v104")

    override suspend fun sweepIsValid(table: PushAppendTable, deviceId: String, sweep: PushSweep): Boolean {
        val spec = appendSpec(table)
        if (frontier(spec) < maxOf(sweep.doneSeq, sweep.targetSeq ?: 0L)) return false
        val last = sweep.lastKey ?: return true
        if (last.keys.toList() != spec.keyColumns) return false
        val match = spec.keyColumns.joinToString(" AND ") { "$it = ?" }
        val sql = "SELECT EXISTS(SELECT 1 FROM ${spec.sqlName} WHERE deviceId = ? AND $match)"
        return (CoreDb.scalarLong(CoreDb.queryPositional(sql, listOf<Any?>(deviceId) + spec.keyColumns.map { last[it] }))
            ?: 0L) != 0L
    }

    override suspend fun appendPage(
        table: PushAppendTable,
        deviceId: String,
        sweep: PushSweep,
        afterPosition: Long,
        limit: Int,
    ): PushAppendPage {
        require(limit in 1..PushProtocol.MAX_RECORDS + 1)
        require(afterPosition >= 0)
        val spec = appendSpec(table)
        var current = sweep
        // `RawPushCursor.page`: a sweep that finds nothing completes, and the next starts at once when rows
        // arrived meanwhile, so an empty page means nothing at all is waiting.
        repeat(2) {
            if (current.targetSeq == null) {
                val frontier = frontier(spec)
                if (frontier <= current.doneSeq) return PushAppendPage(emptyList(), current)
                current = PushSweep(current.doneSeq, frontier, null)
            }
            val sql = RawPushSql.page(spec.sqlName, spec.keyColumns, spec.columns, afterKey = current.lastKey != null)
            val args = RawPushSql.arguments(spec.keyColumns, deviceId, current, limit)
            ensureSnapshotBounded(
                "SELECT COALESCE(SUM(${PushSnapshotPreflight.rowEstimateExpression(spec.columns)}), 0) FROM ($sql)",
                args,
            )
            val rows = CoreDb.queryPositional(sql, args)
            if (rows.isNotEmpty()) {
                return PushAppendPage(rows.mapIndexed { i, row -> row.appendRecord(spec, afterPosition + i + 1) }, current)
            }
            current = PushSweep(current.targetSeq ?: current.doneSeq, null, null)
        }
        return PushAppendPage(emptyList(), current)
    }

    private suspend fun frontier(spec: TableSpec): Long =
        CoreDb.scalarLong(CoreDb.queryPositional(RawPushSql.FRONTIER, listOf(spec.sqlName))) ?: 0L

    override suspend fun mutableRows(
        table: PushMutableTable,
        deviceId: String,
        window: PushWindow,
        limit: Int,
    ): List<PushMutableRecord> {
        require(limit in 1..(PushProtocol.MAX_MUTABLE_SNAPSHOT_RECORDS + 1))
        val spec = mutableSpec(table)
        val (predicate, bounds) = when (table) {
            PushMutableTable.DAILY_METRIC, PushMutableTable.JOURNAL ->
                "day >= ? AND day <= ?" to listOf<Any?>(window.fromDay, window.toDay)
            PushMutableTable.SLEEP_SESSION, PushMutableTable.WORKOUT ->
                "startTs >= ? AND startTs < ?" to listOf<Any?>(window.startTsInclusive, window.endTsExclusive)
        }
        val sql = "SELECT ${spec.columns.joinToString()} FROM ${spec.sqlName} " +
            "WHERE deviceId = ? AND $predicate ORDER BY ${spec.keyColumns.joinToString()} ASC LIMIT ?"
        val args = listOf<Any?>(deviceId) + bounds + listOf(limit)
        ensureSnapshotBounded(
            PushSnapshotPreflight.query(
                spec.sqlName,
                spec.columns,
                "deviceId = ? AND $predicate",
                "${spec.keyColumns.joinToString()} ASC",
            ),
            args,
        )
        return CoreDb.queryPositional(sql, args).map { it.mutableRecord(spec) }
    }

    private suspend fun ensureSnapshotBounded(sql: String, args: List<Any?>) {
        val estimate = CoreDb.scalarLong(CoreDb.queryPositional(sql, args)) ?: 0L
        if (estimate > PushSnapshotPreflight.MAX_ESTIMATED_SNAPSHOT_BYTES) {
            throw PushProtocolException("snapshot exceeds local memory limit")
        }
    }

    private fun CoreDb.Row.appendRecord(spec: TableSpec, position: Long): PushAppendRecord {
        val values = values(spec)
        return PushAppendRecord(
            position,
            spec.keyColumns.associateWith(values::get),
            spec.dataColumns.associateWith(values::get),
        )
    }

    private fun CoreDb.Row.mutableRecord(spec: TableSpec): PushMutableRecord {
        val values = values(spec)
        return PushMutableRecord(
            spec.keyColumns.associateWith(values::get),
            spec.dataColumns.associateWith(values::get),
        )
    }

    private fun CoreDb.Row.values(spec: TableSpec): Map<String, Any?> = buildMap {
        for (name in spec.columns) {
            if (!has(name)) throw PushProtocolException("missing column ${spec.sqlName}.$name")
            val value: Any? = when (val v = value(name)) {
                null -> null
                is Int, is Long -> {
                    val n = (v as Number).toLong()
                    if (name in spec.booleanColumns) n != 0L else n
                }
                is Number -> v.toDouble()
                is String -> v
                else -> throw PushProtocolException("unsupported SQLite type in ${spec.sqlName}.$name")
            }
            put(name, value)
        }
    }

    private data class TableSpec(
        val sqlName: String,
        val keyColumns: List<String>,
        val dataColumns: List<String>,
        val booleanColumns: Set<String> = emptySet(),
    ) {
        val columns: List<String> = keyColumns + dataColumns
    }

    private fun appendSpec(table: PushAppendTable): TableSpec = when (table) {
        PushAppendTable.HR_SAMPLE -> HR
        PushAppendTable.RR_INTERVAL -> RR
        PushAppendTable.EVENT -> EVENT
        PushAppendTable.BATTERY -> BATTERY
        PushAppendTable.SPO2_SAMPLE -> SPO2
        PushAppendTable.SKIN_TEMP_SAMPLE -> SKIN_TEMP
        PushAppendTable.RESP_SAMPLE -> RESP
        PushAppendTable.GRAVITY_SAMPLE -> GRAVITY
    }

    private fun mutableSpec(table: PushMutableTable): TableSpec = when (table) {
        PushMutableTable.DAILY_METRIC -> DAILY
        PushMutableTable.SLEEP_SESSION -> SLEEP
        PushMutableTable.WORKOUT -> WORKOUT
        PushMutableTable.JOURNAL -> JOURNAL
    }

    private companion object {
        val HR = TableSpec("hrSample", listOf("ts"), listOf("bpm"))
        val RR = TableSpec(
            "rrInterval",
            listOf("ts", "rrMs", "seq"),
            listOf("ord", "srcChannel", "tsSuspect"),
        )
        val EVENT = TableSpec(
            "event", listOf("ts", "kind"), listOf("payloadJSON"),
        )
        val BATTERY = TableSpec(
            "battery", listOf("ts"), listOf("soc", "mv", "charging"),
            booleanColumns = setOf("charging"),
        )
        val SPO2 = TableSpec(
            "spo2Sample", listOf("ts"), listOf("red", "ir"),
        )
        val SKIN_TEMP = TableSpec(
            "skinTempSample", listOf("ts"), listOf("raw", "aux1Raw", "aux2Raw"),
        )
        val RESP = TableSpec("respSample", listOf("ts"), listOf("raw"))
        val GRAVITY = TableSpec(
            "gravitySample", listOf("ts"), listOf("x", "y", "z", "dynAccel"),
        )
        val DAILY = TableSpec(
            "dailyMetric",
            listOf("day"),
            listOf(
                "totalSleepMin", "efficiency", "deepMin", "remMin", "lightMin",
                "disturbances", "restingHr", "avgHrv", "recovery", "strain", "exerciseCount", "spo2Pct",
                "skinTempDevC", "respRateBpm", "steps", "activeKcalEst", "spo2Red", "spo2Ir",
            ),
        )
        val SLEEP = TableSpec(
            "sleepSession",
            listOf("startTs"),
            listOf(
                "endTs", "efficiency", "restingHr", "avgHrv", "stagesJSON",
                "userEdited", "startTsAdjusted", "motionJSON", "sleepStateJSON", "stagingSparse",
            ),
            booleanColumns = setOf("userEdited", "stagingSparse"),
        )
        val WORKOUT = TableSpec(
            "workout",
            listOf("startTs", "sport"),
            listOf(
                "endTs", "source", "durationS", "energyKcal", "avgHr",
                "maxHr", "strain", "distanceM", "zonesJSON", "notes", "routePolyline", "steps",
            ),
        )
        val JOURNAL = TableSpec(
            "journal", listOf("day", "question"), listOf("answeredYes", "notes", "numericValue"),
            booleanColumns = setOf("answeredYes"),
        )
    }
}
