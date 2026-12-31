import XCTest
@testable import Strand
import WhoopProtocol

/// A 5/MG's answer about its stored alarm, through the whole envelope and into what the screens read.
@MainActor
final class Whoop5AlarmReadbackTests: XCTestCase {
    private static let keys = ["alarm.lastReportedEpoch", "alarm.lastReportedDeviceId", "alarm.lastReportedRaw",
                               "alarm.lastReportedAt", "alarm.rejectStreak", FrameRouter.alarmReadbackOwedKey]
    private var before: [String: Any] = [:]

    override func setUp() {
        super.setUp()
        for k in Self.keys { before[k] = UserDefaults.standard.object(forKey: k); UserDefaults.standard.removeObject(forKey: k) }
    }

    override func tearDown() {
        for k in Self.keys { UserDefaults.standard.set(before[k], forKey: k) }
        super.tearDown()
    }

    /// A COMMAND_RESPONSE (36) to GET_ALARM_TIME (67), result 1.
    private func answer(_ payload: [UInt8]) -> [UInt8] {
        puffinCommandFrame(cmd: 67, seq: 1, payload: [1, 1] + payload, type: 36)
    }

    private func route(_ frame: [UInt8]) -> LiveState {
        let live = LiveState(), router = FrameRouter(state: live)
        router.family = .whoop5
        router.handle(frame: frame)
        return live
    }

    func testTheAnswerIsReadAtTheFiveMgLength() {
        let record = AlarmPayload.setAlarmRev4(wakeEpochMs: 1_800_000_000_000) + [0]
        let frame = answer(record)
        XCTAssertTrue(verifyFrame(frame, family: .whoop5).ok)
        XCTAssertEqual(FrameRouter.commandResponsePayload(in: frame, family: .whoop5).map { Array($0.prefix(21)) }, record)
    }

    func testAStoredTimeIsKeptForTheScreens() {
        _ = route(answer(AlarmPayload.setAlarmRev4(wakeEpochMs: 1_800_000_000_000) + [0]))
        XCTAssertEqual(UserDefaults.standard.integer(forKey: "alarm.lastReportedEpoch"), 1_800_000_000)
    }

    func testAZeroOrAnUnknownFormClaimsNothing() {
        _ = route(answer([4, 1] + [UInt8](repeating: 0, count: 19)))
        _ = route(answer([4, 10]))
        XCTAssertNil(UserDefaults.standard.object(forKey: "alarm.lastReportedEpoch"))
        XCTAssertEqual(UserDefaults.standard.integer(forKey: "alarm.rejectStreak"), 0)
    }
}
