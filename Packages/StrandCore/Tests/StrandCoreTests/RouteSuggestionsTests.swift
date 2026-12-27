import StrandTraining
import WhoopStore
import XCTest
@testable import StrandCore

/// Own routes for the session of the day over a real store, with made-up ways.
final class RouteSuggestionsTests: XCTestCase {
    private let utc = TimeZone(identifier: "UTC")!
    private let t0 = 1_787_248_800

    private func add(_ start: Int, _ meters: Double, _ direction: Double, climb: Double? = nil, device: String = "strap", to store: WhoopStore) async throws {
        let seconds = Int(meters / 3), key = WorkoutKey(deviceId: device, startTs: start, sport: "Running"), r = meters / 2 / .pi, a = direction * .pi / 180
        try await store.upsertWorkouts([WorkoutRow(startTs: start, endTs: start + seconds, sport: "Running", source: "manual", durationS: Double(seconds), energyKcal: nil, avgHr: nil,
                                                   maxHr: nil, strain: nil, distanceM: meters, zonesJSON: nil, notes: nil, steps: nil)], deviceId: device)
        let ok = try await RouteDigests.put((0...seconds / 5).map { i in
            let t = a + .pi + Double(i * 5) * 3 / r
            return TimedFix(lat: 48 + (r * cos(a) + r * cos(t)) / 111_195, lon: 11 + (r * sin(a) + r * sin(t)) / 74_404, ts: Double(start + i * 5))
        }, for: key, store: store, now: 1)
        XCTAssertTrue(ok)
        if let climb {
            try await store.upsertWorkoutElevations([WorkoutElevationRow(key: key, ascentM: climb, descentM: nil, source: WorkoutElevationSource.barometer, updatedAtTs: 1)])
        }
    }

    func testAPlannedRunGetsOwnRoutesAndASentence() async throws {
        let store = try await WhoopStore.inMemory(), day = 86_400
        try await add(t0 - 30 * day, 9_000, 0, climb: 30, to: store)
        try await add(t0 - 20 * day, 9_000, 0, climb: 40, to: store)
        // A second copy of the same run counts once.
        try await add(t0 - 20 * day + 5, 9_000, 0, device: "other", to: store)
        try await add(t0 - 10 * day, 9_200, 180, to: store)
        let session = StudioSession(family: .running, effort: .easy, title: "", weekday: .monday, minutes: 50,
                                    content: .endurance(StudioEndurance(steps: [StudioStep(role: .steady, length: .seconds(3_000), target: .effort(.easy))])))
        let r = try await RouteSuggestions.read(.session(session), store: store, now: t0, timeZone: utc)
        XCTAssertEqual(r.suggestions.count, 2)
        let known = try XCTUnwrap(r.suggestions.first { $0.climbM != nil })
        XCTAssertEqual(known.times, 2); XCTAssertEqual(known.distanceM, 9_000, accuracy: 100); XCTAssertNotNil(known.fromSeconds)
        XCTAssertEqual(RouteSuggestionText.why(known, try XCTUnwrap(r.way)).id, "ownRoutes.why.easy.flat")

        // What leaves the app keeps the marked places out.
        _ = try await WayBook.savePlace(name: "Home", lat: 48, lon: 11, store: store, now: 1)
        let shown = try await WayBook.shared(known.line, store: store, now: t0 + 86_400, timeZone: utc)
        XCTAssertFalse(shown.isEmpty)
        XCTAssertFalse(shown.joined().contains { RouteMatch.length([$0, RouteFix(lat: 48, lon: 11)]) < 200 })
    }

    func testNothingFitsIsSaidPlainly() async throws {
        let store = try await WhoopStore.inMemory()
        func missing(_ ask: RouteSuggestions.Ask) async throws -> OwnRoutes.Missing? { try await RouteSuggestions.read(ask, store: store, now: t0, timeZone: utc).missing }
        let none = try await missing(.length(.easy, .running, meters: nil, seconds: 3_000)), other = try await missing(.length(.easy, .swimming, meters: 2_000, seconds: nil))
        XCTAssertEqual(none, .noRoutes); XCTAssertEqual(other, .noSession)
        try await add(t0 - 86_400, 5_000, 0, to: store)
        let short = try await RouteSuggestions.read(.length(.long, .running, meters: 20_000, seconds: nil), store: store, now: t0, timeZone: utc)
        XCTAssertEqual(short.missing, .noneThisLong); XCTAssertEqual(short.nearestM ?? 0, 5_000, accuracy: 60)
        XCTAssertEqual(Set(OwnRoutes.Missing.allCases.map { RouteSuggestionText.missing($0).id }).count, OwnRoutes.Missing.allCases.count)
    }
}
