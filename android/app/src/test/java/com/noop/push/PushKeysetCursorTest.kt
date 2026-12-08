package com.noop.push

import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.time.ZoneId

/**
 * The append path over the core store, whose raw streams have no rowid since core migrations v104 to
 * v111. The sweep itself (`RawPushCursor`) is tested in WhoopStore against SQLite; these tests pin what
 * Android adds around it: wire positions, the saved sweep, the rowid carry-over and the reset.
 */
class PushKeysetCursorTest {
    private val pinnedToday = { LocalDate.of(2026, 8, 18) }
    private val hrKey = key(PushAppendTable.HR_SAMPLE, "a")

    private fun fp(ts: Long) = PushProtocol.keyFingerprint(PushAppendTable.HR_SAMPLE, "a", linkedMapOf("ts" to ts))

    @Test
    fun positionsContinueFromTheSavedCursorAndTheSweepIsSavedWithTheAck() = runBlocking {
        val source = KeyedFakeSource(listOf(100L, 200L, 300L))
        val progress = SweepMemoryProgress().apply {
            cursors[hrKey] = PushCursor(41, fp(50))
            sweeps[hrKey] = PushSweep(7, null, null)
        }
        val transport = AckingTransport()

        val result = PushCoordinator(source, transport, progress, SOURCE_A, pinnedToday, ZoneId.of("UTC"))
            .pushAppend(PushAppendTable.HR_SAMPLE, "a")

        assertTrue(result is PushResult.Accepted)
        val batch = transport.batches.single()
        assertEquals(PushCursor(41, fp(50)), batch.startCursor)
        assertEquals(PushCursor(44, fp(300)), batch.endCursor)
        assertEquals(PushCursor(44, fp(300)), progress.cursors[hrKey])
        assertEquals(PushSweep(7, 9, linkedMapOf<String, Any?>("ts" to 300L)), progress.sweeps[hrKey])
        assertEquals(listOf(PushSweep(7, null, null)), source.sweepsAsked)
    }

    @Test
    fun aRejectedBatchKeepsCursorAndSweep() = runBlocking {
        val source = KeyedFakeSource(listOf(100L))
        val progress = SweepMemoryProgress().apply {
            cursors[hrKey] = PushCursor(41, fp(50))
            sweeps[hrKey] = PushSweep(7, null, null)
        }
        val transport = object : PushTransport {
            override suspend fun post(batch: PushBatch) = PushTransportResponse(503, ByteArray(0))
        }

        PushCoordinator(source, transport, progress, SOURCE_A, pinnedToday, ZoneId.of("UTC"))
            .pushAppend(PushAppendTable.HR_SAMPLE, "a")

        assertEquals(PushCursor(41, fp(50)), progress.cursors[hrKey])
        assertEquals(PushSweep(7, null, null), progress.sweeps[hrKey])
    }

    @Test
    fun anEmptyPageSavesTheCompletedSweepAndSendsNothing() = runBlocking {
        val source = KeyedFakeSource(emptyList(), completed = PushSweep(9, null, null))
        val progress = SweepMemoryProgress().apply {
            cursors[hrKey] = PushCursor(44, fp(300))
            sweeps[hrKey] = PushSweep(7, 9, linkedMapOf<String, Any?>("ts" to 300L))
        }
        val transport = AckingTransport()

        val result = PushCoordinator(source, transport, progress, SOURCE_A, pinnedToday, ZoneId.of("UTC"))
            .pushAppend(PushAppendTable.HR_SAMPLE, "a")

        assertEquals(PushResult.NoData, result)
        assertTrue(transport.batches.isEmpty())
        assertEquals(PushCursor(44, fp(300)), progress.cursors[hrKey])
        assertEquals(PushSweep(9, null, null), progress.sweeps[hrKey])
    }

    @Test
    fun aSweepTheStoreNoLongerMatchesStartsOver() = runBlocking {
        val source = KeyedFakeSource(listOf(100L), valid = false)
        val progress = SweepMemoryProgress().apply {
            cursors[hrKey] = PushCursor(41, fp(50))
            sweeps[hrKey] = PushSweep(7, null, null)
        }
        val transport = AckingTransport()

        PushCoordinator(source, transport, progress, SOURCE_A, pinnedToday, ZoneId.of("UTC"))
            .pushAppend(PushAppendTable.HR_SAMPLE, "a")

        assertNull(transport.batches.single().startCursor)
        assertEquals(PushCursor(1, fp(100)), progress.cursors[hrKey])
        assertEquals(listOf(PushSweep.START), source.sweepsAsked)
    }

    @Test
    fun aRowidCursorCarriesOverAsTheSweepDoneUpToIt() {
        assertEquals(PushSweep(48_119, null, null), PushSweepPrefs.read(false, 0, null, null, legacyRowId = 48_119))
        assertNull(PushSweepPrefs.read(false, 0, null, null, legacyRowId = 0))
        val saved = PushSweepPrefs.read(true, 9, 12, PushSweepPrefs.encodeKey(linkedMapOf("ts" to 5L, "kind" to "wrist")), 44)
        assertEquals(PushSweep(9, 12, linkedMapOf<String, Any?>("ts" to 5L, "kind" to "wrist")), saved)
        assertEquals(listOf("ts", "kind"), saved?.lastKey?.keys?.toList())
    }

    @Test
    fun keysetPageStatementMatchesTheCore() {
        // Text of `RawPushCursor.pageSQL(spec: rrInterval, afterKey: true)` in WhoopStore.
        assertEquals(
            "SELECT s.\"ts\", s.\"rrMs\", s.\"seq\", s.\"ord\" FROM rawStreamBucket AS b CROSS JOIN rrInterval AS s " +
                "WHERE b.tableName = 'rrInterval' AND b.deviceId = ? AND b.seq > ? AND b.bucket >= ? " +
                "AND s.deviceId = ? AND s.ts >= (b.bucket << 12) AND s.ts < ((b.bucket + 1) << 12) " +
                "AND (s.\"ts\", s.\"rrMs\", s.\"seq\") > (?, ?, ?) ORDER BY b.bucket, s.\"ts\", s.\"rrMs\", s.\"seq\" LIMIT ?",
            RawPushSql.page("rrInterval", listOf("ts", "rrMs", "seq"), listOf("ts", "rrMs", "seq", "ord"), afterKey = true),
        )
        assertEquals(
            listOf<Any?>("d", 3L, 8_191L shr 12, "d", 8_191L, 800L, 0L, 5),
            RawPushSql.arguments(
                listOf("ts", "rrMs", "seq"), "d",
                PushSweep(3, 9, linkedMapOf<String, Any?>("ts" to 8_191L, "rrMs" to 800L, "seq" to 0L)), 5,
            ),
        )
    }
}

/** Pages the given heart-rate timestamps once, as one sweep from whatever sweep it is asked with. */
private class KeyedFakeSource(
    private val stamps: List<Long>,
    private val valid: Boolean = true,
    private val completed: PushSweep = PushSweep(9, null, null),
) : PushSnapshotSource {
    val sweepsAsked = mutableListOf<PushSweep>()

    override val pagesByKey: Boolean get() = true

    override suspend fun sweepIsValid(table: PushAppendTable, deviceId: String, sweep: PushSweep): Boolean = valid

    override suspend fun appendPage(
        table: PushAppendTable,
        deviceId: String,
        sweep: PushSweep,
        afterPosition: Long,
        limit: Int,
    ): PushAppendPage {
        sweepsAsked += sweep
        if (stamps.isEmpty()) return PushAppendPage(emptyList(), completed)
        val records = stamps.mapIndexed { i, ts ->
            PushAppendRecord(afterPosition + i + 1, linkedMapOf("ts" to ts), linkedMapOf("bpm" to 60L))
        }
        return PushAppendPage(records, PushSweep(sweep.doneSeq, 9, null))
    }

    override suspend fun knownDeviceIds(capabilities: PushCapabilities): List<String> = listOf("a")
    override suspend fun appendRecordAt(table: PushAppendTable, deviceId: String, rowId: Long): PushAppendRecord? =
        throw AssertionError("rowid paging used")
    override suspend fun appendRows(
        table: PushAppendTable,
        deviceId: String,
        afterRowId: Long,
        limit: Int,
    ): List<PushAppendRecord> = throw AssertionError("rowid paging used")
    override suspend fun mutableRows(
        table: PushMutableTable,
        deviceId: String,
        window: PushWindow,
        limit: Int,
    ): List<PushMutableRecord> = emptyList()
}

private class SweepMemoryProgress : PushProgressStore {
    val cursors = mutableMapOf<String, PushCursor>()
    val sweeps = mutableMapOf<String, PushSweep>()

    override suspend fun knownDeviceIds(): Set<String> = emptySet()
    override suspend fun rememberDeviceId(deviceId: String) = Unit
    override suspend fun cursor(table: PushAppendTable, deviceId: String): PushCursor? = cursors[key(table, deviceId)]
    override suspend fun saveCursor(table: PushAppendTable, deviceId: String, cursor: PushCursor) {
        cursors[key(table, deviceId)] = cursor
    }
    override suspend fun sweep(table: PushAppendTable, deviceId: String): PushSweep? = sweeps[key(table, deviceId)]
    override suspend fun saveProgress(table: PushAppendTable, deviceId: String, cursor: PushCursor?, sweep: PushSweep) {
        cursor?.let { cursors[key(table, deviceId)] = it }
        sweeps[key(table, deviceId)] = sweep
    }
    override suspend fun window(table: PushMutableTable, deviceId: String): PushWindowProgress? = null
    override suspend fun saveWindow(table: PushMutableTable, deviceId: String, progress: PushWindowProgress) = Unit
}
