import Foundation
import StrandImport
import WhoopStore
import XCTest
@testable import StrandCore

/// A triathlon file imported before 13.3.1 stands there as its last leg alone (issue 211). The same file again puts the whole
/// race in that place, not beside it.
final class ActivityFileTriathlonTests: XCTestCase {
    private let start = 1_781_085_600   // 2026-06-10 10:00:00 UTC
    private let source = ActivityFileImporter.sourceId

    func testTheWholeRaceTakesThePlaceOfItsLastLeg() async throws {
        let store = try await WhoopStore.inMemory()
        let day = Date(timeIntervalSince1970: TimeInterval(start))
        func row(_ sport: String, at ts: Int, steps: Int?) -> WorkoutRow {
            WorkoutRow(startTs: ts, endTs: ts + 600, sport: sport, source: source, durationS: 600, energyKcal: nil, avgHr: nil,
                       maxHr: nil, strain: nil, distanceM: nil, zonesJSON: nil, notes: nil, steps: steps)
        }
        // What the old import left, and a walk of the same day that is none of this file's business.
        try await ActivityFileImport.upsertKeepingDaySteps(row("Running", at: start, steps: 2_000), start: day, store: store)
        try await ActivityFileImport.upsertKeepingDaySteps(row("Walking", at: start + 9_000, steps: 500), start: day, store: store)

        for _ in 0..<2 {
            let outcome = await ActivityFileImport.importFile(.init(name: "race.fit", data: race()), store: store)
            XCTAssertTrue(outcome.succeeded)
            let stored = try await store.workouts(deviceId: source, from: 0, to: .max, limit: 10).sorted { $0.startTs < $1.startTs }
            XCTAssertEqual(stored.map(\.sport), ["Triathlon", "Walking"])
            XCTAssertEqual(stored.first?.startTs, start)
            XCTAssertEqual(stored.first?.steps, 2_000)
            let key = StoreReader.localDayKey(day)
            let steps = try await store.dailyMetrics(deviceId: source, from: key, to: key).first?.steps
            XCTAssertEqual(steps, 2_500, "the run's steps are counted once")
        }
    }

    /// Swim, ride and run of ten minutes each, with one pulse reading at the very start.
    private func race() -> Data {
        func bytes(_ v: UInt32) -> [UInt8] { (0..<4).map { UInt8(truncatingIfNeeded: v >> ($0 * 8)) } }
        let from = UInt32(start - 631_065_600)
        var body: [UInt8] = [0x40, 0, 0, 20, 0, 2, 253, 4, 0x86, 3, 1, 0x02, 0]
        body += bytes(from)
        body.append(120)
        body += [0x41, 0, 0, 18, 0, 4, 2, 4, 0x86, 7, 4, 0x86, 10, 4, 0x86, 5, 1, 0]
        for (leg, sport) in [UInt8(5), 2, 1].enumerated() {
            body.append(1)
            for value in [from + UInt32(leg * 600), 600_000, 1_000] { body += bytes(value) }
            body.append(sport)
        }
        var file: [UInt8] = [12, 0x10, 0, 0]
        file += bytes(UInt32(body.count))
        file += Array(".FIT".utf8)
        file += body
        return Data(file + [0, 0])
    }
}
