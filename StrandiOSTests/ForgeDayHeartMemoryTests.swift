#if os(iOS)
import StrandAnalytics
import StrandDesign
import XCTest
@testable import NOOP_Staging

/// The pulse card opens on the curve it last drew, of this day and this strap only.
@MainActor
final class ForgeDayHeartMemoryTests: XCTestCase {
    private let noon = Calendar.current.startOfDay(for: Date(timeIntervalSince1970: 1_790_000_000)).addingTimeInterval(12 * 3_600)
    private let standardFile = ForgeDayHeartMemory.file

    override func setUp() async throws {
        ForgeDayHeartMemory.file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).json")
        await ForgeDayHeartMemory.startAnew()
    }

    override func tearDown() async throws {
        await ForgeDayHeartMemory.startAnew()
        try? FileManager.default.removeItem(at: ForgeDayHeartMemory.file)
        ForgeDayHeartMemory.file = standardFile
    }

    private func reading() -> ForgeDayHeartReading {
        let from = noon.addingTimeInterval(-13 * 3_600), t = Int(from.timeIntervalSince1970)
        return .init(samples: [(t, 52), (t + 300, 61.5)], night: .init(start: from, end: from.addingTimeInterval(3_600), label: "1:00"),
                     workouts: [.init(start: noon, end: noon, symbol: "figure.run")], window: from...noon,
                     summary: .init(restingBpm: 50, asleepLowBpm: 47, peakBpm: 61.5, peakTs: t + 300, stressNow: 1.2, highStressMinutes: 30),
                     gaps: [.init(from: 1, to: 2, isEstimated: false, note: "No data")])
    }

    func testTheCurveStandsAgainAfterANewStart() async throws {
        ForgeDayHeartMemory.keep(reading(), strap: "a", now: noon)
        await ForgeDayHeartMemory.startAnew()
        let last = try XCTUnwrap(ForgeDayHeartMemory.last(strap: "a", now: noon.addingTimeInterval(60)))
        XCTAssertEqual(last.samples.map(\.bpm), [52, 61.5])
        XCTAssertEqual(last.window, reading().window)
        XCTAssertEqual(last.summary, reading().summary)
        XCTAssertEqual(last.gaps, reading().gaps)
        XCTAssertEqual(last.night?.label, "1:00")
        XCTAssertEqual(last.workouts.map(\.symbol), ["figure.run"])
    }

    func testAnotherDayOrStrapStartsEmpty() {
        ForgeDayHeartMemory.keep(reading(), strap: "a", now: noon)
        XCTAssertNil(ForgeDayHeartMemory.last(strap: "b", now: noon.addingTimeInterval(60)))
        XCTAssertNil(ForgeDayHeartMemory.last(strap: "a", now: noon.addingTimeInterval(86_400)))
    }

    func testAReadingWithoutACurveDoesNotReplaceTheLastOne() {
        ForgeDayHeartMemory.keep(reading(), strap: "a", now: noon)
        ForgeDayHeartMemory.keep(.init(samples: [], night: nil, workouts: [], window: noon...noon, summary: nil), strap: "a", now: noon)
        XCTAssertEqual(ForgeDayHeartMemory.last(strap: "a", now: noon)?.samples.count, 2)
    }

    func testStressOfHoursAgoIsNotNow() {
        ForgeDayHeartMemory.keep(reading(), strap: "a", now: noon)
        let last = ForgeDayHeartMemory.last(strap: "a", now: noon.addingTimeInterval(3 * 3_600))
        XCTAssertNil(last?.summary?.stressNow)
        XCTAssertEqual(last?.summary?.highStressMinutes, 30)
    }
}
#endif
