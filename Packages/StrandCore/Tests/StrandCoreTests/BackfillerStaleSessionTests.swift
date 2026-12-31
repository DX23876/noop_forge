import XCTest
import StrandCore
import WhoopProtocol
import WhoopStore

/// An END whose session ended while its writes were suspended must not ack, write the cursor, or count its rows
/// into the next session: an ack frees strap flash, and on a new link it would reach the strap out of sequence.
/// The idle timeout is not such a boundary. A restore that replaced the store under the process holds every ack.
@MainActor
final class BackfillerStaleSessionTests: XCTestCase {
    @MainActor private final class CursorStore: BackfillStoreWriting {
        var cursors: [Int] = []

        func insert(_ streams: Streams, deviceId: String) async throws
            -> (hr: Int, rr: Int, events: Int, battery: Int,
                spo2: Int, skinTemp: Int, resp: Int, gravity: Int) {
            (0, 0, 0, 0, 0, 0, 0, 0)
        }
        #if canImport(Compression)
        func enqueueRawBatch(_ meta: RawBatchMeta, frames: [[UInt8]]) async throws {}
        #endif
        func setCursor(_ name: String, _ value: Int) async throws { cursors.append(value) }
        func cursor(_ name: String) async throws -> Int? { cursors.last }
    }

    @MainActor private final class ArchiveGate {
        let entered = XCTestExpectation(description: "archive has started")
        var continuation: CheckedContinuation<Bool, Never>?

        func wait() async -> Bool {
            await withCheckedContinuation { continuation = $0; entered.fulfill() }
        }
        func finish(_ success: Bool) { continuation?.resume(returning: success); continuation = nil }
    }

    private func historyEnd(trim: UInt32) -> [UInt8] {
        func le32(_ value: UInt32) -> [UInt8] {
            [UInt8(value & 0xff), UInt8((value >> 8) & 0xff),
             UInt8((value >> 16) & 0xff), UInt8((value >> 24) & 0xff)]
        }
        return frameFromPayload(le32(1_700_000_000) + [0, 0] + le32(0) + le32(trim),
                                type: 49, seq: 0, cmd: 2)
    }

    /// A record that needs archiving, so the END suspends in the archive sink where the test holds it.
    private func rejectedRecord() -> [UInt8] {
        var frame = frameFromPayload([1, 2, 3], type: 47, seq: 25)
        frame[frame.count - 1] ^= 0xff
        return frame
    }

    private struct Rig {
        let store: CursorStore
        let gate: ArchiveGate
        let backfiller: Backfiller
        let acked: () -> [UInt32]
        let lines: () -> [String]
    }

    private func rig() -> Rig {
        let store = CursorStore()
        let gate = ArchiveGate()
        var acked: [UInt32] = []
        var lines: [String] = []
        let backfiller = Backfiller(store: store, deviceId: "test",
                                    ackTrim: { trim, _ in acked.append(trim) },
                                    log: { lines.append($0) },
                                    rejectedSink: { _, _, _ in await gate.wait() })
        return Rig(store: store, gate: gate, backfiller: backfiller, acked: { acked }, lines: { lines })
    }

    /// Starts an END that suspends in the archive, runs `boundary` while it waits, then lets the archive succeed.
    private func endAcross(_ r: Rig, boundary: () -> Void) async {
        r.backfiller.begin(family: .whoop4)
        await r.backfiller.ingest(rejectedRecord())
        let pending = Task { await r.backfiller.ingest(historyEnd(trim: 42)) }
        await fulfillment(of: [r.gate.entered], timeout: 2)
        boundary()
        r.gate.finish(true)
        await pending.value
    }

    func testAnEndWhoseLinkEndedDuringItsWritesIsNotAcked() async {
        let r = rig()
        await endAcross(r) { r.backfiller.linkEnded() }
        XCTAssertTrue(r.acked().isEmpty, r.lines().joined(separator: "\n"))
        XCTAssertTrue(r.store.cursors.isEmpty, "the cursor must not advance for a chunk the strap keeps")
        XCTAssertEqual(r.lines().filter { $0.contains("offload session ended while chunk trim=42") }.count, 1)
    }

    func testAnEndWhoseSessionWasReplacedByTheNextOneIsNotAcked() async {
        let r = rig()
        await endAcross(r) { r.backfiller.begin(family: .whoop4) }
        XCTAssertTrue(r.acked().isEmpty)
        XCTAssertTrue(r.store.cursors.isEmpty)
    }

    /// An END still writing when the idle watchdog fires is on the same link with no session after it: its ack is
    /// honest, and holding it would re-send the chunk into the same slow write every session.
    func testTheIdleTimeoutDoesNotStrandAnEndStillWriting() async {
        let r = rig()
        await endAcross(r) { r.backfiller.timeoutFired() }
        XCTAssertEqual(r.acked(), [42])
        XCTAssertEqual(r.store.cursors, [42])
    }

    func testAnEndOnTheSameSessionStillAcks() async {
        let r = rig()
        await endAcross(r) {}
        XCTAssertEqual(r.acked(), [42])
        XCTAssertEqual(r.store.cursors, [42])
        XCTAssertTrue(r.lines().filter { $0.contains("offload session ended") }.isEmpty)
    }

    func testAReplacedStoreHoldsEveryAck() async {
        let store = CursorStore()
        var acked: [UInt32] = []
        var lines: [String] = []
        let backfiller = Backfiller(store: store, deviceId: "test",
                                    ackTrim: { trim, _ in acked.append(trim) },
                                    log: { lines.append($0) })
        backfiller.storeReplaced = { true }
        backfiller.begin(family: .whoop4)
        await backfiller.ingest(historyEnd(trim: 42))
        await backfiller.ingest(historyEnd(trim: 43))
        XCTAssertTrue(acked.isEmpty)
        XCTAssertTrue(store.cursors.isEmpty)
        XCTAssertEqual(lines.filter { $0.contains("replaced by a restore") }.count, 1, "said once per session")
    }

    /// A restore that swaps the file while an END is still writing: the rows went into the removed file, so the
    /// ack must still be held although the check on entry passed.
    func testAStoreReplacedWhileAnEndWritesHoldsItsAck() async {
        let r = rig()
        var replaced = false
        r.backfiller.storeReplaced = { replaced }
        await endAcross(r) { replaced = true }
        XCTAssertTrue(r.acked().isEmpty, r.lines().joined(separator: "\n"))
        await r.backfiller.ingest(historyEnd(trim: 43))
        XCTAssertTrue(r.acked().isEmpty, "a later END of the same session is held too")
        XCTAssertEqual(r.lines().filter { $0.contains("replaced by a restore") }.count, 1, "said once per session")
    }

    /// A strap that is no longer the active one gets no ack for what it still sends, so it keeps it.
    func testAStrapThatIsLeftGetsNoAck() async {
        let r = rig()
        r.backfiller.begin(family: .whoop4)
        await r.backfiller.ingest(historyEnd(trim: 1))
        XCTAssertEqual(r.acked(), [1])
        XCTAssertEqual(r.lines().filter { $0.contains("before this session saw a HISTORY_START") }.count, 1)
        r.backfiller.strapChanges(to: "other")
        await r.backfiller.ingest(historyEnd(trim: 2))
        XCTAssertEqual(r.acked(), [1])
        r.backfiller.begin(family: .whoop4)
        await r.backfiller.ingest(historyEnd(trim: 3))
        XCTAssertEqual(r.acked(), [1, 3])
    }

    /// The strap's entry takes on its serial number while a chunk is being written: the rows are written under the new id
    /// too before the ack, for the old one is read by nobody any more.
    func testAChunkFollowsAnEntryThatIsRenamedWhileItIsWritten() async {
        @MainActor final class RenamingStore: BackfillStoreWriting {
            var owners: [String] = []
            var onInsert: (() -> Void)?
            func insert(_ streams: Streams, deviceId: String) async throws
                -> (hr: Int, rr: Int, events: Int, battery: Int, spo2: Int, skinTemp: Int, resp: Int, gravity: Int) {
                owners.append(deviceId)
                onInsert?()
                onInsert = nil
                return (0, 0, 0, 0, 0, 0, 0, 0)
            }
            #if canImport(Compression)
            func enqueueRawBatch(_ meta: RawBatchMeta, frames: [[UInt8]]) async throws {}
            #endif
            func setCursor(_ name: String, _ value: Int) async throws {}
            func cursor(_ name: String) async throws -> Int? { nil }
        }
        let store = RenamingStore()
        var ownersAtAck: [String] = []
        let backfiller = Backfiller(store: store, deviceId: "my-whoop", ackTrim: { _, _ in ownersAtAck = store.owners },
                                    rejectedSink: { _, _, _ in true })
        store.onInsert = { backfiller.deviceId = "whoop-serial" }
        backfiller.begin(family: .whoop4)
        await backfiller.ingest(rejectedRecord())
        await backfiller.ingest(historyEnd(trim: 42))
        XCTAssertEqual(ownersAtAck, ["my-whoop", "whoop-serial"])
    }

    /// An END whose chunk this session never saw begin frees records that never came: held, and only for so long.
    func testAnEndWithoutItsChunkIsHeldOnAFive() {
        func holds(_ family: DeviceFamily, _ sawStart: Bool, _ trim: UInt32, _ held: Int) -> Bool {
            Backfiller.holdsStartlessEnd(family: family, sawStart: sawStart, trim: trim, heldSessions: held)
        }
        XCTAssertTrue(holds(.whoop5, false, 7, 0))
        XCTAssertTrue(holds(.whoop5, false, 7, Backfiller.startlessLimit - 1))
        XCTAssertFalse(holds(.whoop5, false, 7, Backfiller.startlessLimit))
        XCTAssertFalse(holds(.whoop5, true, 7, 0))
        XCTAssertFalse(holds(.whoop5, false, 0xFFFFFFFF, 0))
        XCTAssertFalse(holds(.whoop4, false, 7, 0))
    }

    /// The same with real 5.0 frames: only the END after a quick restart is held, the whole chunk is acked.
    func testAFiveAcksOnlyAChunkItSawBegin() async {
        func bytes(_ hex: String) -> [UInt8] {
            stride(from: 0, to: hex.count, by: 2).map { at in
                let start = hex.index(hex.startIndex, offsetBy: at)
                return UInt8(hex[start..<hex.index(start, offsetBy: 2)], radix: 16)!
            }
        }
        let end = bytes("aa011c00010023d1316a0284a3266a0a373d00000041b601001000000000000044d21e3d")
        let start = bytes("aa012c0001002cd1312c0184a3266ad7230d0000005200000000000000320000002600000001000000000000000b010034497926")
        let r = rig()
        r.backfiller.begin(family: .whoop5)
        await r.backfiller.ingest(end)
        await r.backfiller.ingest(end)
        XCTAssertEqual(r.acked(), [])
        await r.backfiller.ingest(start)
        await r.backfiller.ingest(end)
        XCTAssertEqual(r.acked(), [112_193])
        // Never a START: the third session in a row still holds, the fourth moves on.
        for _ in 0..<Backfiller.startlessLimit {
            r.backfiller.begin(family: .whoop5)
            await r.backfiller.ingest(end)
        }
        XCTAssertEqual(r.acked().count, 1)
        r.backfiller.begin(family: .whoop5)
        await r.backfiller.ingest(end)
        XCTAssertEqual(r.acked().count, 2)
    }
}
