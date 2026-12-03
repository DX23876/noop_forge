import XCTest
import StrandAnalytics
import StrandCore
import WhoopProtocol
import WhoopStore

/// What the strap's steps look like on their way into a health store.
final class StrapStepExportTests: XCTestCase {
    private var dir: URL!
    private let day = 1_760_918_400   // 2025-10-20 00:00 UTC
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    /// Two steps a second for `seconds`, walking.
    private func walk(_ start: Int, seconds: Int, from counter: Int = 0) -> [StepSample] {
        (0..<seconds).map { StepSample(ts: start + $0, counter: counter + 2 * $0, activityClass: 1) }
    }

    private func changed(_ store: WhoopStore, now: Int, written: [String: String] = [:],
                         scale: Double = 1) async throws -> [StrapStepExport.Day] {
        try await StrapStepExport.changedDays(store: store, activeDeviceId: "my-whoop", ticksPerStep: scale,
                                              fromTs: day, nowTs: now, written: written, calendar: utc)
    }

    func testADayIsWrittenOnceAndAgainOnlyWhenItsDataOrItsCorrectionMoves() async throws {
        let store = try await WhoopStore(path: dir.appendingPathComponent("s.sqlite").path)
        _ = try await store.insert(Streams(steps: walk(day + 36_000, seconds: 600)), deviceId: "my-whoop")
        let first = try await changed(store, now: day + 80_000)
        XCTAssertEqual(first.map(\.day), ["2025-10-20"])
        XCTAssertEqual(first[0].slots.map(\.startTs), [day + 36_000, day + 36_300])
        XCTAssertEqual(first[0].slots.map(\.steps), [598, 600])

        let written = [first[0].day: first[0].witness]
        let again = try await changed(store, now: day + 80_000, written: written)
        XCTAssertEqual(again, [])
        let rescaled = try await changed(store, now: day + 80_000, written: written, scale: 2)
        XCTAssertEqual(rescaled.first?.slots.reduce(0) { $0 + $1.steps }, 599)

        _ = try await store.insert(Streams(steps: walk(day + 50_000, seconds: 300, from: 1_198)), deviceId: "my-whoop")
        let late = try await changed(store, now: day + 80_000, written: written)
        XCTAssertEqual(late.map(\.day), ["2025-10-20"])
        XCTAssertGreaterThan(late[0].slots.count, 2)
    }

    func testTheSlotStillBeingWalkedWaits() async throws {
        let store = try await WhoopStore(path: dir.appendingPathComponent("s.sqlite").path)
        _ = try await store.insert(Streams(steps: walk(day + 36_000, seconds: 450)), deviceId: "my-whoop")
        let days = try await changed(store, now: day + 36_450)
        XCTAssertEqual(days[0].slots.map(\.startTs), [day + 36_000])
    }

    func testAStrapWithoutAStepStreamPlansNoSteps() async throws {
        let store = try await WhoopStore(path: dir.appendingPathComponent("s.sqlite").path)
        _ = try await store.insert(Streams(hr: (0..<600).map { HRSample(ts: day + $0, bpm: 60) }), deviceId: "my-whoop")
        let days = try await changed(store, now: day + 80_000)
        XCTAssertTrue(days.allSatisfy { $0.slots.isEmpty })
    }
}
