import StrandCore
import XCTest
@testable import Strand

/// Starting and finishing a workout with the strap, driven tap by tap against a stand-in for the app: what is started,
/// held, resumed, saved and thrown away, and what the strap answers.
@MainActor
final class StrapWorkoutControlTests: XCTestCase {
    @MainActor
    private final class Phone: StrapWorkoutHost {
        var strapWorkoutClock: StrapWorkoutClock?
        var strapWorkoutBusy = false
        var refusesStart = false
        var now = Date(timeIntervalSince1970: 1_766_000_000)
        var started: [(sport: String, gps: Bool)] = []
        var savedAt: [Date] = []
        var discarded = 0
        var standingBy = false
        var buzzes: [Int] = []

        func startStrapWorkout(_ sport: WorkoutCatalog.Sport, _ settings: WorkoutStartSettings) -> Bool {
            guard !refusesStart else { return false }
            started.append((sport.name, settings.gpsEnabled))
            strapWorkoutClock = .init(start: now, pausedAt: nil, pausedAutomatically: false, pausedDuration: 0)
            return true
        }
        func holdStrapWorkout(at now: Date) -> Date? {
            if strapWorkoutClock?.pausedAt == nil { strapWorkoutClock?.pausedAt = now }
            strapWorkoutClock?.pausedAutomatically = false
            return strapWorkoutClock?.pausedAt
        }
        func resumeStrapWorkout() {
            guard let since = strapWorkoutClock?.pausedAt else { return }
            strapWorkoutClock?.pausedDuration += now.timeIntervalSince(since)
            strapWorkoutClock?.pausedAt = nil
        }
        func finishStrapWorkout(at end: Date) { savedAt.append(end); strapWorkoutClock = nil }
        func discardStrapWorkout() { discarded += 1; strapWorkoutClock = nil }
        func standByForStrapWorkout(_ on: Bool) { standingBy = on }
        func strapWorkoutAppOpened() {}
        func strapWorkoutBuzz(_ times: Int) { buzzes.append(times) }
        func strapWorkoutLog(_ line: String) {}
    }

    private var phone: Phone!
    private var defaults: UserDefaults!
    private var control: StrapWorkoutControl!

    override func setUp() async throws {
        let name = "test.strapWorkout.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: name)
        defaults.removePersistentDomain(forName: name)
        phone = Phone()
        control = StrapWorkoutControl(defaults: defaults, sleeps: false)
        control.attach(phone)
    }

    private func tap(after seconds: TimeInterval = 0) {
        phone.now += seconds
        control.tap(at: phone.now)
    }

    func testARunIsStartedAndSavedAtTheTapNotAtTheEndOfTheTenSeconds() {
        tap()
        XCTAssertEqual(phone.started.map(\.sport), ["Running"])
        tap(after: 1_800)
        let finished = phone.now
        XCTAssertNotNil(phone.strapWorkoutClock, "still there while it can be taken back")
        control.settle(at: finished + 9)
        XCTAssertTrue(phone.savedAt.isEmpty)
        control.settle(at: finished + 11)
        XCTAssertEqual(phone.savedAt, [finished])
        XCTAssertEqual(phone.buzzes, [1, 3])
        XCTAssertNil(control.pendingStop)
    }

    func testAMistakenFinishGoesOnWithTheSameWorkout() {
        tap(); tap(after: 600)
        let start = phone.strapWorkoutClock?.start
        tap(after: 5)
        XCTAssertEqual(phone.strapWorkoutClock?.start, start)
        XCTAssertNil(phone.strapWorkoutClock?.pausedAt)
        control.settle(at: phone.now + 60)
        XCTAssertTrue(phone.savedAt.isEmpty, "the finish was taken back")
        tap(after: 600)
        control.settle(at: phone.now + 11)
        XCTAssertEqual(phone.savedAt.count, 1)
        XCTAssertEqual(phone.buzzes, [1, 3, 1, 3])
    }

    func testAMistakenStartLeavesNothing() {
        tap(); tap(after: 4)
        XCTAssertEqual(phone.discarded, 1)
        XCTAssertNil(phone.strapWorkoutClock)
        XCTAssertTrue(phone.savedAt.isEmpty)
    }

    func testAWorkoutStartedOnThePhoneIsNeverTakenBack() {
        phone.strapWorkoutClock = .init(start: phone.now, pausedAt: nil, pausedAutomatically: false, pausedDuration: 0)
        tap(after: 3)
        XCTAssertEqual(phone.discarded, 0)
        XCTAssertNotNil(control.pendingStop)
    }

    func testAWorkoutPausedByHandStaysPausedWhenItsFinishIsTakenBack() {
        tap()
        phone.now += 300
        phone.strapWorkoutClock?.pausedAt = phone.now
        tap(after: 100); tap(after: 3)
        XCTAssertNotNil(phone.strapWorkoutClock?.pausedAt)
        XCTAssertTrue(phone.savedAt.isEmpty)
    }

    func testAWorkoutPausedByStandingStillRunsAgainWhenItsFinishIsTakenBack() {
        tap()
        phone.now += 300
        phone.strapWorkoutClock?.pausedAt = phone.now
        phone.strapWorkoutClock?.pausedAutomatically = true
        tap(after: 20); tap(after: 3)
        XCTAssertNil(phone.strapWorkoutClock?.pausedAt)
    }

    func testResumedOnThePhoneTheTapHasNoSayAnyMore() {
        tap(); tap(after: 600)
        phone.now += 3
        phone.resumeStrapWorkout()
        control.settle(at: phone.now + 60)
        XCTAssertTrue(phone.savedAt.isEmpty)
        XCTAssertNil(control.pendingStop)
        XCTAssertNotNil(phone.strapWorkoutClock)
    }

    func testAnAppEndedInBetweenSavesAtTheTap() {
        tap(); tap(after: 900)
        let finished = phone.now
        let relaunched = StrapWorkoutControl(defaults: defaults, sleeps: false)
        relaunched.attach(phone)
        relaunched.settle(at: finished + 7_200)
        XCTAssertEqual(phone.savedAt, [finished])
    }

    func testUnderAMinuteIsNotKept() {
        tap(); tap(after: 40)
        control.settle(at: phone.now + 11)
        XCTAssertTrue(phone.savedAt.isEmpty)
        XCTAssertEqual(phone.discarded, 1)
    }

    func testTheStrapStaysQuietWhenNothingHappened() {
        phone.strapWorkoutBusy = true
        tap()
        phone.strapWorkoutBusy = false
        phone.refusesStart = true
        tap(after: 5)
        XCTAssertTrue(phone.started.isEmpty)
        XCTAssertTrue(phone.buzzes.isEmpty)
    }

    func testTheChosenSportAndItsRememberedRouteAreStarted() throws {
        let cycling = try XCTUnwrap(WorkoutCatalog.sport(named: "Cycling"))
        WorkoutStartSettings.record(.init(gpsEnabled: false, targetZone: nil), for: cycling, in: defaults)
        defaults.set("Cycling", forKey: StrapWorkoutControl.sportKey)
        tap()
        XCTAssertEqual(phone.started.map(\.sport), ["Cycling"])
        XCTAssertEqual(phone.started.map(\.gps), [false])
        XCTAssertEqual(RecentSportsPrefs.recent(defaults), ["Cycling"])
    }

    func testAWorkoutOpenedOnThePhoneWaitsWithGPSAndStartsWithTheTap() throws {
        let hiking = try XCTUnwrap(WorkoutCatalog.sport(named: "Hiking"))
        control.getReady(hiking, .init(gpsEnabled: true, targetZone: nil), at: phone.now)
        XCTAssertTrue(phone.standingBy)
        tap(after: 120)
        XCTAssertEqual(phone.started.map(\.sport), ["Hiking"])
        XCTAssertNil(control.ready)
    }

    func testWaitingEndsByItselfAndStopsGPS() throws {
        let hiking = try XCTUnwrap(WorkoutCatalog.sport(named: "Hiking"))
        control.getReady(hiking, .init(gpsEnabled: true, targetZone: nil), at: phone.now)
        control.expireReady(at: phone.now + StrapWorkoutTap.readySeconds - 1)
        XCTAssertNotNil(control.ready)
        control.expireReady(at: phone.now + StrapWorkoutTap.readySeconds)
        XCTAssertNil(control.ready)
        XCTAssertFalse(phone.standingBy)
    }

    func testStrengthNeverWaitsForATap() throws {
        let strength = try XCTUnwrap(WorkoutCatalog.all.first { WorkoutCatalog.isStrength($0.name) })
        control.getReady(strength, .init(gpsEnabled: false, targetZone: nil))
        XCTAssertNil(control.ready)
    }
}
