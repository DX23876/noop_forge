import Foundation
import XCTest
@testable import NoopCore

/// The target zone's answer carries where the heart rate stands, also while no buzz is due or allowed.
final class CoreZoneHapticStateTests: XCTestCase {
    private func state(bpm: Int?, target: Int?, enabled: Bool) -> String? {
        var args: [String: Any] = ["now": 1_000.0, "enabled": enabled,
                                   "lower": [100.0, 120.0, 140.0, 160.0, 180.0], "upper": [120.0, 140.0, 160.0, 180.0, 200.0]]
        if let bpm { args["bpm"] = bpm }
        if let target { args["targetZone"] = target }
        guard let answer = CoreWorkoutVoice.run("workout.voice.zoneHaptic", args),
              let object = try? JSONSerialization.jsonObject(with: Data(answer.utf8)) as? [String: Any] else { return nil }
        return object["state"] as? String
    }

    func testTheStateFollowsTheHeartRate() {
        XCTAssertEqual(state(bpm: 110, target: 3, enabled: false), "below")
        XCTAssertEqual(state(bpm: 150, target: 3, enabled: true), "in")
        XCTAssertEqual(state(bpm: 190, target: 3, enabled: false), "above")
    }

    func testNoReadingOrNoTargetSaysNothing() {
        XCTAssertNil(state(bpm: nil, target: 3, enabled: true))
        XCTAssertNil(state(bpm: 150, target: nil, enabled: true))
        _ = CoreWorkoutVoice.run("workout.voice.zoneHaptic", ["reset": true])
    }
}
