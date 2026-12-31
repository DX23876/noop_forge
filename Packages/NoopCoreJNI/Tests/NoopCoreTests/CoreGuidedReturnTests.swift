import Foundation
import XCTest
@testable import NoopCore
import StrandCore
import StrandTraining
import WhoopStore

/// A guided session outlives its screen: it is written down while it runs and offered again after the app was closed.
@MainActor
final class CoreGuidedReturnTests: XCTestCase {
    override func setUp() async throws { forget() }
    override func tearDown() async throws { forget() }

    private func forget() {
        StudioGuidedKeep.onScreen = 0
        StudioGuidedKeep.clear()
    }

    private func reader() async throws -> StoreReader {
        StoreReader(store: try await WhoopStore.inMemory(), activeDeviceId: "my-whoop", registeredWhoopIds: [])
    }

    private func call(_ op: String, _ args: [String: Any] = [:], _ r: StoreReader) async throws -> [String: Any] {
        let text = await CoreStudio.run("studio.session." + op, args, reader: r)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any], text)
    }

    private var session: StudioSession {
        StudioSession(id: "easy", family: .running, effort: .easy, title: "Easy run", weekday: .monday, minutes: 20,
                      content: .endurance(StudioEndurance(steps: [
                        StudioStep(role: .warmup, length: .seconds(300)), StudioStep(role: .work, length: .seconds(600)),
                        StudioStep(role: .cooldown, length: .seconds(300))])))
    }

    private func start(_ r: StoreReader, seconds: Int) async throws -> String {
        let page = try await call("guidedStart", ["script": ["session": try XCTUnwrap(CoreStudio.encode(session))]], r)
        let token = try XCTUnwrap(page["token"] as? String, "\(page)")
        var left = seconds
        while left > 0 {
            _ = try await call("guidedTick", ["token": token, "seconds": min(60, left)], r)
            left -= 60
        }
        return token
    }

    private func workouts(_ r: StoreReader) async throws -> [WorkoutRow] {
        try await r.store.workouts(deviceId: "my-whoop", from: 0, to: Int.max / 2, limit: 100)
    }

    func testItComesBackPausedAtItsStep() async throws {
        let r = try await reader()
        let token = try await start(r, seconds: 420)
        let none = try await call("guidedWaiting", [:], r)
        XCTAssertNil(none["waiting"], "nothing is offered over a running session")
        _ = try await call("guidedPark", ["token": token], r)

        let answer = try await call("guidedWaiting", [:], r)
        let waiting = try XCTUnwrap(answer["waiting"] as? [String: Any], "\(answer)")
        XCTAssertEqual(waiting["canGoOn"] as? Bool, true)
        XCTAssertEqual((waiting["body"] as? String)?.contains("7"), true, "\(waiting)")

        let back = try await call("guidedResume", [:], r)
        XCTAssertEqual(back["paused"] as? Bool, true)
        XCTAssertEqual(back["current"] as? Int, 1)
        XCTAssertEqual(back["stepSeconds"] as? Int, 120)
        XCTAssertEqual(back["seconds"] as? Int, 420)
        let key = try XCTUnwrap(back["token"] as? String)
        // Paused means paused: the seconds that pass count only once the wearer goes on.
        let still = try await call("guidedTick", ["token": key, "seconds": 5], r)
        XCTAssertEqual(still["seconds"] as? Int, 420)
        _ = try await call("guidedPause", ["token": key], r)
        let on = try await call("guidedTick", ["token": key, "seconds": 5], r)
        XCTAssertEqual(on["seconds"] as? Int, 425)
        _ = try await call("guidedEnd", ["token": key], r)
    }

    /// The app was closed without a word to the core: what stands in the store is what it had written on the way.
    func testAClosedAppLosesSecondsNotTheSession() async throws {
        let r = try await reader()
        let token = try await start(r, seconds: 420)
        StudioGuidedKeep.onScreen = 0
        let left = try XCTUnwrap(StudioGuidedKeep.waiting())
        XCTAssertGreaterThan(left.restored.player.totalSeconds, 420 - 60)
        XCTAssertTrue(left.restored.player.paused)
        // This process lives on, so its session is let go for the tests after this one.
        _ = try await call("guidedEnd", ["token": token], r)
    }

    func testTheXAsksOnlyWhenThereIsSomethingToKeep() async throws {
        let r = try await reader()
        let token = try await start(r, seconds: 30)
        let early = try await call("guidedPage", ["token": token], r)
        XCTAssertEqual(early["worthSaving"] as? Bool, false)
        _ = try await call("guidedPark", ["token": token], r)
        let none = try await call("guidedWaiting", [:], r)
        XCTAssertNil(none["waiting"], "under a minute is no session")

        let long = try await start(r, seconds: 60)
        let page = try await call("guidedPage", ["token": long], r)
        XCTAssertEqual(page["worthSaving"] as? Bool, true)
        // The question pauses it, whatever the button showed before, and going on takes that back.
        let paused = try await call("guidedPause", ["token": long, "paused": true], r)
        XCTAssertEqual(paused["paused"] as? Bool, true)
        let twice = try await call("guidedPause", ["token": long, "paused": true], r)
        XCTAssertEqual(twice["paused"] as? Bool, true)
        let on = try await call("guidedPause", ["token": long, "paused": false], r)
        XCTAssertEqual(on["paused"] as? Bool, false)
        _ = try await call("guidedEnd", ["token": long], r)
        XCTAssertNil(StudioGuidedKeep.waiting(), "discarded is gone")
    }

    func testSavingWhatWasDoneKeepsTheMinutesAndNotTheRest() async throws {
        let r = try await reader()
        let token = try await start(r, seconds: 420)
        let page = try await call("guidedStop", ["token": token], r)
        XCTAssertEqual(page["finished"] as? Bool, true)
        XCTAssertEqual(page["seconds"] as? Int, 420)
        let out = try await call("guidedFinish", ["token": token], r)
        XCTAssertEqual(out["recorded"] as? Bool, true)
        let rows = try await workouts(r)
        XCTAssertEqual(rows.map(\.durationS), [420])
        XCTAssertNil(StudioGuidedKeep.waiting())
    }

    func testStepsNotReachedDoNotCountAsDone() {
        var run = StudioGuidedRun(session: session, profile: nil)
        _ = run.tick(heartRate: nil, seconds: 420)
        run.endHere()
        XCTAssertTrue(run.player.isFinished)
        XCTAssertEqual(run.player.skippedSteps, 2, "one step of three was done")
    }

    /// Hours later it ends with its last minute, not with the answer.
    func testAnOldOneCanOnlyBeSavedAndEndsWhereItStopped() async throws {
        let r = try await reader()
        let long = Date().addingTimeInterval(-5 * 3_600)
        var run = StudioGuidedRun(session: session, profile: nil)
        _ = run.tick(heartRate: nil, seconds: 420, now: long)
        StudioGuidedKeep.note(UUID(), run, planId: nil, week: nil)
        let answer = try await call("guidedWaiting", [:], r)
        XCTAssertEqual((answer["waiting"] as? [String: Any])?["canGoOn"] as? Bool, false, "\(answer)")
        _ = try await call("guidedSettle", ["save": true], r)
        let rows = try await workouts(r)
        XCTAssertEqual(rows.map(\.endTs), [Int(long.timeIntervalSince1970)])
        XCTAssertNil(StudioGuidedKeep.waiting())
    }

    func testDroppingAWaitingOneRecordsNothing() async throws {
        let r = try await reader()
        let token = try await start(r, seconds: 420)
        _ = try await call("guidedPark", ["token": token], r)
        let settled = try await call("guidedSettle", ["save": false], r)
        XCTAssertEqual(settled["settled"] as? Bool, true)
        let rows = try await workouts(r)
        XCTAssertTrue(rows.isEmpty)
        XCTAssertNil(StudioGuidedKeep.waiting())
    }

    /// Another session is started without the waiting one having been answered for: it is saved, not lost.
    func testStartingAnotherSavesTheWaitingOne() async throws {
        let r = try await reader()
        let token = try await start(r, seconds: 420)
        _ = try await call("guidedPark", ["token": token], r)
        let next = try await start(r, seconds: 0)
        let rows = try await workouts(r)
        XCTAssertEqual(rows.map(\.durationS), [420])
        _ = try await call("guidedEnd", ["token": next], r)
    }

    /// The iPhone clears a session once it is stored; one begun meanwhile stays.
    func testAStoredSessionClearsOnlyItself() {
        var run = StudioGuidedRun(session: session, profile: nil)
        _ = run.tick(heartRate: nil, seconds: 420)
        let first = UUID(), second = UUID()
        StudioGuidedKeep.note(first, run, planId: nil, week: nil)
        XCTAssertNil(StudioGuidedKeep.leftBehind(by: first))
        XCTAssertEqual(StudioGuidedKeep.leftBehind(by: second)?.id, first)
        StudioGuidedKeep.note(second, run, planId: nil, week: nil)
        StudioGuidedKeep.clear(first)
        XCTAssertEqual(StudioGuidedKeep.waiting()?.id, second)
        StudioGuidedKeep.clear(second)
        XCTAssertNil(StudioGuidedKeep.waiting())
    }

    /// A demo page records nothing, so nothing of it is offered later.
    func testADemoLeavesNothingBehind() async throws {
        let r = try await reader()
        let script: [String: Any] = ["session": try XCTUnwrap(CoreStudio.encode(session)), "records": false]
        let page = try await call("guidedStart", ["script": script], r)
        let token = try XCTUnwrap(page["token"] as? String)
        _ = try await call("guidedTick", ["token": token, "seconds": 60], r)
        _ = try await call("guidedTick", ["token": token, "seconds": 60], r)
        _ = try await call("guidedPark", ["token": token], r)
        XCTAssertNil(StudioGuidedKeep.waiting())
    }
}
