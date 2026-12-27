import WhoopProtocol
import WhoopStore
import XCTest
@testable import StrandCore

/// What both phones show of a marked moment: its time, a short note and the pulse around it.
final class MarkedMomentsTests: XCTestCase {
    private let at = 1_766_000_000

    func testThePulseIsTheMeanAroundTheMomentAndNothingWhereThereIsNone() async throws {
        let store = try await WhoopStore.inMemory()
        let hr = [HRSample(ts: at - 40, bpm: 200), HRSample(ts: at - 30, bpm: 90), HRSample(ts: at, bpm: 0),
                  HRSample(ts: at + 20, bpm: 101)]
        _ = try await store.insert(Streams(hr: hr), deviceId: "my-whoop")
        try await MarkedMoments.add(store: store, seconds: [Double(at) + 0.7, Double(at) + 7_200])
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let lines = await MarkedMoments.lines(reader: reader, from: at - 60, to: at + 10_000)
        XCTAssertEqual(lines, [.init(ts: at + 7_200, note: nil, pulse: nil), .init(ts: at, note: nil, pulse: 96)])
    }

    func testTheOldListIsTakenOverOnceAndNonsenseIsLeftOut() async throws {
        let store = try await WhoopStore.inMemory()
        let old: [Double] = [Double(at), Double(at) + 60, .nan, -4, 0]
        try await MarkedMoments.add(store: store, seconds: old)
        try await MarkedMoments.setNote(store: store, ts: at, note: " headache\nstarted ")
        try await MarkedMoments.add(store: store, seconds: old)
        let all = try await store.markedMoments(from: 0, to: at * 2)
        XCTAssertEqual(all, [MarkedMoment(ts: at + 60), MarkedMoment(ts: at, note: "headache started")])
    }

    func testANoteIsOneShortLine() {
        XCTAssertNil(MarkedMoments.cleaned(" \n "))
        XCTAssertNil(MarkedMoments.cleaned(nil))
        XCTAssertEqual(MarkedMoments.cleaned(String(repeating: "a", count: 400))?.count, MarkedMoments.noteLimit)
    }

    func testAMomentGoesToTheUndoBarWithoutAQuestionAndIntoTheExport() {
        XCTAssertFalse(UndoDelete.needsConfirmation(.moment, count: 1))
        XCTAssertTrue(ReadableExport.readableFiles.contains { $0.name == "moments.csv" && $0.table == "event" })
    }
}
