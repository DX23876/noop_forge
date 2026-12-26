import StrandTraining
import WhoopProtocol
import WhoopStore
import XCTest
@testable import StrandCore

/// The reserve over a real store and a running recording.
final class ReserveBookTests: XCTestCase {
    /// 2026-08-20 12:00 UTC.
    private let t0 = 1_787_227_200

    @discardableResult
    private func ride(_ back: Int, _ parts: [(Int, Double, Double)], _ store: WhoopStore) async throws -> WorkoutKey {
        let start = t0 - back * 86_400, seconds = parts.reduce(0) { $0 + $1.0 }
        try await store.upsertWorkouts([WorkoutRow(startTs: start, endTs: start + seconds, sport: "Cycling", source: "manual", durationS: Double(seconds),
                                                   energyKcal: nil, avgHr: nil, maxHr: nil, strain: nil, distanceM: nil, zonesJSON: nil, notes: nil, steps: nil)], deviceId: "my-whoop")
        let key = WorkoutKey(deviceId: "my-whoop", startTs: start, sport: "Cycling")
        try await store.saveSessionSeries([SessionSeries(kind: .power, source: .bluetooth, grid: SecondGrid(firstTs: start, values: parts.flatMap { Array(repeating: $0.1, count: $0.0) }))], for: key)
        let hr = parts.flatMap { Array(repeating: Int($0.2), count: $0.0) }.enumerated().map { HRSample(ts: start + $0.offset, bpm: $0.element) }
        try await store.insert(Streams(hr: hr), deviceId: "my-whoop")
        return key
    }

    func testAStoredRideNeedsHardRidesAndThenShowsItsIntervals() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: ["my-whoop"])
        // Three all-out efforts of somebody with 250 W and 20 kJ.
        let easy = (600, 140.0, 130.0)
        let last = try await ride(1, [easy, (120, 330, 170), (240, 120, 150), (120, 330, 172), easy], store)
        guard case .failure(.threshold(let why)) = await ReserveBook.ride(last, reader: reader, maxHeartRate: 190) else { return XCTFail("one ride is not enough") }
        XCTAssertEqual(why, .tooFewEfforts)
        for (back, seconds) in [(20, 180), (14, 360), (8, 720)] { try await ride(back, [easy, (seconds, 250 + 20_000 / Double(seconds), 184), easy], store) }
        guard case .success(let r) = await ReserveBook.ride(last, reader: reader, maxHeartRate: 190) else { return XCTFail("enough now") }
        XCTAssertEqual(r.reserve.lastingW, 250, accuracy: 5)
        XCTAssertEqual(r.course.efforts.count, 2)
        XCTAssertEqual(r.course.efforts[0].used, 120 * 80 / 20_000.0, accuracy: 0.06)
        let early = try await ride(60, [easy], store)
        guard case .failure(.threshold) = await ReserveBook.ride(early, reader: reader, maxHeartRate: 190) else { return XCTFail("what came later says nothing about that day") }
        try await store.upsertWorkouts([WorkoutRow(startTs: 1_700_000_000, endTs: 1_700_003_600, sport: "Cycling", source: "manual", durationS: 3_600, energyKcal: nil,
                                                   avgHr: nil, maxHr: nil, strain: nil, distanceM: nil, zonesJSON: nil, notes: nil, steps: nil)], deviceId: "my-whoop")
        guard case .failure(.noPower) = await ReserveBook.ride(WorkoutKey(deviceId: "my-whoop", startTs: 1_700_000_000, sport: "Cycling"), reader: reader, maxHeartRate: 190) else {
            return XCTFail("no meter")
        }
    }

    func testLiveReadsTheRecording() throws {
        let recording = SensorRecording(), reserve = try XCTUnwrap(EffortReserve(lastingW: 250, capacityJ: 20_000))
        XCTAssertNil(ReserveBook.live(reserve, recording: recording, at: Double(t0)))
        recording.begin(startTs: t0, file: nil)
        XCTAssertNil(ReserveBook.live(reserve, recording: recording, at: Double(t0)))
        // Cycling Power Measurement: flags, then 350 W.
        for s in 0..<100 { recording.packet(sensor: "A", uuid16: "2A63", [0, 0, 0x5E, 0x01], at: Double(t0 + s)) }
        let now = try XCTUnwrap(ReserveBook.live(reserve, recording: recording, at: Double(t0 + 99)))
        XCTAssertEqual(now.watts, 350)
        XCTAssertEqual(now.left.last ?? 0, 0.5, accuracy: 0.02)
        XCTAssertEqual(try XCTUnwrap(reserve.secondsLeft(now.tank, at: 350)), 100, accuracy: 3)
        // Paused: no readings, the reserve fills up.
        recording.setPaused(true, at: Double(t0 + 100))
        for s in 100..<200 { recording.packet(sensor: "A", uuid16: "2A63", [0, 0, 0x5E, 0x01], at: Double(t0 + s)) }
        let rested = try XCTUnwrap(ReserveBook.live(reserve, recording: recording, at: Double(t0 + 199)))
        XCTAssertNil(rested.watts)
        XCTAssertGreaterThan(rested.left.last ?? 0, 0.75)
    }

    func testTheWordsArePlain() {
        let all: [CatalogPhrase] = [ReserveText.title, ReserveText.explain, ReserveText.about, ReserveText.left(0), ReserveText.left(0.4), ReserveText.tooLow, ReserveText.silent, ReserveText.notEnough]
            + ThresholdRefusal.allCases.map { ReserveText.missing(.threshold($0)) } + [ReserveText.missing(.noPower)]
        for p in all { XCTAssertFalse(p.key.contains("W'") || p.key.lowercased().contains("prime") || p.key.contains("critical"), p.key) }
        XCTAssertNil(ReserveText.lasts(nil)); XCTAssertNil(ReserveText.lasts(2_000))
        XCTAssertEqual(ReserveText.lasts(44)?.args, [.int(45)])
        XCTAssertEqual(ReserveText.lasts(70)?.id, "reserve.lasts.minute")
    }
}
