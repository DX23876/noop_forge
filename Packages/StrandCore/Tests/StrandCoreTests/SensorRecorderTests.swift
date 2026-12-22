import StrandTraining
import WhoopStore
import XCTest
@testable import StrandCore

/// Sensor packets of a workout: decoded, kept by sensor, one series each, and safe across a crash. The packets are built
/// from the Bluetooth SIG field tables; no real sensor was involved.
final class SensorRecorderTests: XCTestCase {
    private let t0 = 1_790_000_000.0

    private func le16(_ v: Int) -> [UInt8] { [UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF)] }
    /// 2A63: watts, and crank counts when given.
    private func power(_ watts: Int, crank: (Int, Int)? = nil) -> [UInt8] {
        le16(crank == nil ? 0 : 0x20) + le16(watts) + (crank.map { le16($0.0) + le16($0.1) } ?? [])
    }
    /// 2A53: speed and cadence.
    private func pod(_ speed: Double, _ cadence: Int) -> [UInt8] { [0x04] + le16(Int(speed * 256)) + [UInt8(cadence)] }
    /// 2AD2 with instantaneous speed, cadence and power.
    private func bike(_ kmh: Double, _ rpm: Double, _ watts: Int) -> [UInt8] {
        le16(0x44) + le16(Int(kmh * 100)) + le16(Int(rpm * 2)) + le16(watts)
    }

    func testAPowerMeterEndsUpInTheSavedWorkoutWithoutThePauses() async throws {
        let store = try await WhoopStore.inMemory()
        let row = WorkoutRow(startTs: Int(t0), endTs: Int(t0) + 120, sport: "Cycling", source: "manual", durationS: 120,
                             energyKcal: nil, avgHr: nil, maxHr: nil, strain: nil, distanceM: nil, zonesJSON: nil, notes: nil, steps: nil)
        try await store.upsertWorkouts([row], deviceId: "strap")
        let recording = SensorRecording()
        recording.packet(sensor: "A", uuid16: "2A63", power(400), at: t0 - 5)       // before the start: shown, not kept
        XCTAssertEqual(recording.live(at: t0 - 5).watts, 400)
        recording.begin(startTs: Int(t0), file: nil)
        for s in 0..<60 { recording.packet(sensor: "A", uuid16: "2A63", power(200), at: t0 + Double(s)) }
        recording.setPaused(true, at: t0 + 60)
        for s in 60..<90 { recording.packet(sensor: "A", uuid16: "2A63", power(0), at: t0 + Double(s)) }
        recording.setPaused(false, at: t0 + 90)
        for s in 90..<120 { recording.packet(sensor: "A", uuid16: "2A63", power(220), at: t0 + Double(s)) }
        let key = WorkoutKey(deviceId: "strap", startTs: Int(t0), sport: "Cycling")
        let kinds = try await recording.finish(for: key, endTs: Int(t0) + 120, store: store)
        XCTAssertEqual(kinds, [.power])
        let saved = try await store.sessionSeries(for: key)
        XCTAssertEqual(saved.first?.source, .bluetooth)
        XCTAssertEqual(saved.first?.grid.measuredSeconds, 90)
        XCTAssertNil(saved.first?.grid.value(at: Int(t0) + 70))
        XCTAssertFalse(recording.isRecording)
    }

    func testCadenceOutOfCrankTurnsAndStandingStillIsZero() {
        var r = SensorRecorder(isRecording: true)
        var turns = 0
        for s in 0..<20 {                                   // a turn and a half a second: 90 a minute
            turns += s % 2 == 0 ? 1 : 2
            r.packet(sensor: "A", uuid16: "2A63", power(150, crank: (turns, turns * 683 % 65_536)), at: t0 + Double(s))
        }
        XCTAssertEqual(r.live(at: t0 + 19).cadence ?? 0, 90, accuracy: 1)
        for s in 20..<100 { r.packet(sensor: "A", uuid16: "2A63", power(0, crank: (turns, turns * 683 % 65_536)), at: t0 + Double(s)) }
        XCTAssertEqual(r.live(at: t0 + 99).cadence, 0)
        // The first turn after a stop has no usable interval (the sensor's clock wraps after 64 seconds).
        r.packet(sensor: "A", uuid16: "2A63", power(150, crank: (turns + 1, 5)), at: t0 + 100)
        XCTAssertEqual(r.live(at: t0 + 100).cadence, 0)
        XCTAssertNil(r.live(at: t0 + 120).cadence, "an old value is not the value now")
    }

    func testAPodThatCountsOneFootIsDoubled() {
        var r = SensorRecorder(isRecording: true)
        for s in 0..<30 { r.packet(sensor: "P", uuid16: "2A53", pod(3, 85), at: t0 + Double(s)) }
        XCTAssertEqual(r.live(at: t0 + 29).cadence, 170)
        XCTAssertEqual(Set(r.readings()[.cadence]?.map(\.value) ?? []), [170])
        XCTAssertEqual(r.readings()[.speed]?.first?.value ?? 0, 3, accuracy: 0.01)
        var walk = SensorRecorder(isRecording: true)
        for s in 0..<30 { walk.packet(sensor: "P", uuid16: "2A53", pod(1.4, 105), at: t0 + Double(s)) }
        XCTAssertEqual(walk.readings()[.cadence]?.first?.value, 105, "a walk's steps are steps")
    }

    func testThePowerMeterGoesBeforeTheTrainerAndNothingIsAveraged() {
        var r = SensorRecorder(isRecording: true)
        for s in 0..<100 {
            r.packet(sensor: "trainer", uuid16: "2AD2", bike(30, 88, 190), at: t0 + Double(s))
            r.packet(sensor: "meter", uuid16: "2A63", power(204), at: t0 + Double(s))
        }
        XCTAssertEqual(Set(r.readings()[.power]?.map(\.value) ?? []), [204])
        XCTAssertEqual(r.readings()[.cadence]?.first?.value, 88)
        XCTAssertEqual(r.live(at: t0 + 99).watts, 204)
        // A meter that dropped out early leaves the ride to the trainer.
        for s in 100..<200 { r.packet(sensor: "trainer", uuid16: "2AD2", bike(30, 88, 190), at: t0 + Double(s)) }
        XCTAssertEqual(r.readings()[.power]?.count, 200)
    }

    func testAWheelSpeedIsShownAsAnEstimateAndNotStored() {
        var r = SensorRecorder(isRecording: true)
        for s in 0..<10 {
            let n = UInt32(s * 4)
            r.packet(sensor: "C", uuid16: "2A5B", [0x01] + [UInt8(n), 0, 0, 0] + le16(s * 1_024), at: t0 + Double(s))
        }
        let live = r.live(at: t0 + 9)
        XCTAssertEqual(live.speed ?? 0, 4 * 2.105, accuracy: 0.01)
        XCTAssertTrue(live.speedFromWheel)
        XCTAssertNil(r.readings()[.speed])
    }

    func testAfterACrashTheValuesAreThereAgain() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("sensors.txt")
        let first = SensorRecording()
        first.begin(startTs: Int(t0), file: file)
        for s in 0..<61 { first.packet(sensor: "5F-secret-name", uuid16: "2A63", power(210), at: t0 + Double(s)) }
        let text = try String(contentsOf: file, encoding: .utf8)
        XCTAssertFalse(text.contains("secret"), "the file names no device")
        // The app died here. A half-written last line is skipped.
        try (text + "P 0 2A63 17900").write(to: file, atomically: true, encoding: .utf8)
        let second = SensorRecording()
        XCTAssertTrue(second.restore(startTs: Int(t0), file: file))
        second.packet(sensor: "5F-secret-name", uuid16: "2A63", power(210), at: t0 + 90)
        XCTAssertTrue(second.isRecording)
        let replayed = SensorRecording.replay(try String(contentsOf: file, encoding: .utf8))
        XCTAssertGreaterThanOrEqual(replayed.readings()[.power]?.count ?? 0, 55)
        // Another workout's file is not taken over.
        let third = SensorRecording()
        XCTAssertFalse(third.restore(startTs: Int(t0) + 999, file: file))
        third.discard()
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }
}
