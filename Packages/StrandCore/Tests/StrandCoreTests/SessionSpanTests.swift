import StrandAnalytics
import StrandTraining
import WhoopProtocol
import WhoopStore
import XCTest
@testable import StrandCore

/// A shortened workout and its way back, over a real store.
final class SessionSpanTests: XCTestCase {
    /// 2026-08-20 18:00 UTC.
    private let t0 = 1_787_248_800
    private let strap = "my-whoop"
    private let profile = UserProfile(weightKg: 75, heightCm: 180, age: 35, sex: "male", maxHR: 185)

    private func reader(_ store: WhoopStore) -> StoreReader { StoreReader(store: store, activeDeviceId: strap, registeredWhoopIds: [strap]) }

    /// An hour's run with its points, laps, speed, heights and barometer climb: forty minutes at 3 m/s and 150 bpm, then twenty minutes on a
    /// bench at 80 bpm.
    private func run(_ store: WhoopStore, minutes: Int = 60, moving: Int = 40) async throws -> WorkoutKey {
        let key = WorkoutKey(deviceId: strap, startTs: t0, sport: "Running"), way = Double(moving * 60 * 3)
        try await store.upsertWorkouts([WorkoutRow(startTs: t0, endTs: t0 + minutes * 60, sport: "Running", source: "manual", durationS: Double(minutes * 60), energyKcal: 700,
                                                   avgHr: 127, maxHr: 155, strain: 9, distanceM: way, zonesJSON: nil, notes: "by the river", steps: nil)], deviceId: strap)
        try await store.setWorkoutEnergySource(.computed, for: key, at: t0)
        let hr = (0..<(minutes * 60)).map { HRSample(ts: t0 + $0, bpm: $0 < moving * 60 ? 150 + $0 % 5 : 80) }
        _ = try await store.insert(Streams(hr: hr), deviceId: strap)
        try await RouteDigests.put((0..<(minutes * 6)).map { i in
            TimedFix(lat: 48 + Double(min(i * 10, moving * 60) * 3) / 111_195, lon: 11, ts: Double(t0 + i * 10))
        }, for: key, store: store, now: 1)
        try await store.upsertWorkoutElevations([WorkoutElevationRow(key: key, ascentM: 120, descentM: 118, source: WorkoutElevationSource.barometer, updatedAtTs: 1)])
        try await store.replaceWorkoutLaps((0..<minutes / 10).map { StoredWorkoutLap(index: $0, kind: "work", seconds: 600, meters: 1_800, skipped: false, targetZone: 3) }, key: key)
        try await store.saveSessionSeries([SessionSeries(kind: .cadence, source: .bluetooth, grid: SecondGrid(firstTs: t0, values: (0..<minutes * 60).map { $0 < moving * 60 ? 170 : nil }))], for: key)
        return key
    }

    private func rows(_ store: WhoopStore) async throws -> [WorkoutRow] {
        await TrainingSessionResolver.read(reader: reader(store), from: t0 - 86_400, to: t0 + 86_400, dismissedDetectedSpans: []).sessions.map(\.row)
    }

    func testAForgottenTailIsCutAndComesBackUnchanged() async throws {
        let store = try await WhoopStore.inMemory(), r = reader(store), key = try await run(store)
        let before = try await store.workoutCopy(key), hr = try await store.hrSamples(deviceId: strap, from: t0, to: t0 + 3_600, limit: 10_000).count
        let end = t0 + 2_400

        let seen = try await SessionSpan.preview(startTs: t0, sport: "Running", source: "manual", from: t0, to: end, profile: profile, reader: r)
        let untouched = try await store.workoutCopy(key)
        XCTAssertEqual(untouched, before, "a preview writes nothing")

        let change = try await SessionSpan.set(startTs: t0, sport: "Running", source: "manual", from: t0, to: end, profile: profile, reader: r, now: 5)
        XCTAssertTrue(change.state.isShortened)
        XCTAssertEqual(change.analyse, ["\(t0):\(t0 + 3_600)", "\(t0):\(end)"])
        let shown = try await rows(store)
        XCTAssertEqual(shown.count, 1)
        let row = try XCTUnwrap(shown.first)
        XCTAssertEqual(row.endTs, end); XCTAssertEqual(row.durationS, 2_400)
        XCTAssertEqual(row.avgHr, 152); XCTAssertEqual(row.maxHr, 154)
        XCTAssertEqual(row.avgHr, seen.avgHr); XCTAssertEqual(row.strain, seen.strain); XCTAssertEqual(row.energyKcal, seen.energyKcal)
        XCTAssertEqual(try XCTUnwrap(row.distanceM), 7_200, accuracy: 20, "nothing was run on the bench")
        XCTAssertEqual(seen.climbM, 120, "and nothing climbed")
        XCTAssertEqual(seen.unknown, []); XCTAssertEqual(row.notes, "by the river")
        let laps = try await store.workoutLaps(key: key), series = try await store.sessionSeries(for: key)
        XCTAssertEqual(laps.map(\.seconds), [600, 600, 600, 600])
        XCTAssertEqual(series.first?.grid.endTs, end)
        let left = try await store.hrSamples(deviceId: strap, from: t0, to: t0 + 3_600, limit: 10_000).count
        XCTAssertEqual(left, hr, "the strap's readings are never cut")

        let back = try await SessionSpan.restore(startTs: t0, sport: "Running", source: "manual", reader: r, now: 6)
        XCTAssertFalse(back.state.isShortened)
        let after = try await store.workoutCopy(key), documents = try await store.raceRecordIds(.workoutSpan)
        XCTAssertEqual(after, before, "byte for byte")
        XCTAssertEqual(documents, [])
    }

    /// Laps of a running track that lie in the shorter workout stay, the one the cut goes through is none, and the way back brings all.
    func testTheLapsOfATrackFollowTheShorterWorkout() async throws {
        let store = try await WhoopStore.inMemory(), r = reader(store), key = try await run(store)
        var t = TrackLaps(TrackLane(lane: 1))
        t.begin(at: Double(t0))
        for i in 1...24 { _ = t.tap(at: Double(t0 + i * 100)) }
        try await store.replaceWorkoutLaps([], key: key)
        let saved = await IntervalLibrary.recordTrackLaps(t.laps, key: key, store: store)
        XCTAssertTrue(saved)

        _ = try await SessionSpan.set(startTs: t0, sport: "Running", source: "manual", from: t0, to: t0 + 1_250, profile: profile, reader: r, now: 5)
        let kept = try await store.workoutLaps(key: key)
        XCTAssertEqual(kept.map(\.index), Array(0..<12))
        XCTAssertEqual(Set(kept.map(\.meters)), [400]); XCTAssertEqual(Set(kept.map(\.seconds)), [100])

        _ = try await SessionSpan.restore(startTs: t0, sport: "Running", source: "manual", reader: r, now: 6)
        let back = try await store.workoutLaps(key: key)
        XCTAssertEqual(back.count, 24)
    }

    /// "Keep these apart" and "it was hot" hang on the start. Both hold for the new one, and after the way back.
    func testWhatTheWearerAnsweredMovesWithTheStart() async throws {
        let store = try await WhoopStore.inMemory(), r = reader(store), key = try await run(store), from = t0 + 1_200
        let mine = "manual|\(t0)|\(WorkoutSource.sportKey("Running"))", other = "apple-health|\(t0 + 60)|\(WorkoutSource.sportKey("Running"))"
        try await store.upsertTrainingSessionPairDecision(TrainingSessionPairDecisionRow(leftKey: mine, rightKey: other, decision: "separate", updatedAtTs: 1))
        try await HeatBook.answer(true, for: key, store: store, now: 1)
        try await SessionSpan.set(startTs: t0, sport: "Running", source: "manual", from: from, to: t0 + 3_600, profile: profile, reader: r, now: 5)
        let cut = "manual|\(from)|\(WorkoutSource.sportKey("Running"))"
        let decisions = try await store.trainingSessionPairDecisions()
        XCTAssertTrue(decisions.contains { Set([$0.leftKey, $0.rightKey]) == [cut, other] && $0.decision == "separate" }, "\(decisions)")
        let answers = try await store.raceRecordIds(.heatAnswer)
        XCTAssertTrue(answers.contains("\(strap)|\(from)|Running"), "\(answers)")
        // An answer changed on the shortened one is the one that counts afterwards.
        try await HeatBook.answer(false, for: WorkoutKey(deviceId: strap, startTs: from, sport: "Running"), store: store, now: 6)
        try await SessionSpan.restore(startTs: from, sport: "Running", source: "manual", reader: r, now: 7)
        let back = try await store.raceRecord(.heatAnswer, id: "\(strap)|\(t0)|Running")
        XCTAssertEqual(back?.json.contains("false"), true, "\(String(describing: back))")
        let kept = try await store.trainingSessionPairDecisions().filter { Set([$0.leftKey, $0.rightKey]) == [mine, other] }
        XCTAssertEqual(kept.count, 1)
    }

    func testACutStartMovesEverythingWithItAndCanBeWidenedAgain() async throws {
        let store = try await WhoopStore.inMemory(), r = reader(store), key = try await run(store), before = try await store.workoutCopy(key)
        let from = t0 + 1_200
        let a = try await SessionSpan.set(startTs: t0, sport: "Running", source: "manual", from: from, to: t0 + 2_400, profile: profile, reader: r, now: 5)
        XCTAssertEqual(a.startTs, from); XCTAssertEqual(a.filesFromStartTs, t0)
        var shown = try await rows(store)
        XCTAssertEqual(shown.map(\.startTs), [from])
        XCTAssertEqual(try XCTUnwrap(shown.first?.distanceM), 3_600, accuracy: 30)
        let gone = try await store.workoutCopy(key)
        XCTAssertNil(gone)

        // The best times are those of the part, also after the phone hands over the whole recording again.
        let moved = WorkoutKey(deviceId: strap, startTs: from, sport: "Running")
        func meters() async throws -> Double {
            let all = try await RouteDigests.sessions(store: store, tracks: true, timeZone: TimeZone(identifier: "UTC")!)
            return try XCTUnwrap(all.first { $0.key == moved }?.track).meters
        }
        let cut = try await meters()
        XCTAssertEqual(cut, 3_600, accuracy: 60)
        try await RouteDigests.put((0..<360).map { TimedFix(lat: 48 + Double(min($0 * 10, 2_400) * 3) / 111_195, lon: 11, ts: Double(t0 + $0 * 10)) }, for: moved, store: store, now: 7)
        let again = try await meters()
        XCTAssertEqual(again, 3_600, accuracy: 60)

        // Wider again, from the original and not from the cut.
        let b = try await SessionSpan.set(startTs: from, sport: "Running", source: "manual", from: t0 + 600, to: t0 + 3_000, profile: profile, reader: r, now: 8)
        XCTAssertEqual(b.state.originalStartTs, t0); XCTAssertEqual(b.state.originalEndTs, t0 + 3_600)
        shown = try await rows(store)
        XCTAssertEqual(shown.map(\.startTs), [t0 + 600])
        XCTAssertEqual(try XCTUnwrap(shown.first?.distanceM), 5_400, accuracy: 30)
        let documents = try await store.raceRecordIds(.workoutSpan)
        XCTAssertEqual(documents.count, 1)

        // The whole span is the way back.
        try await SessionSpan.set(startTs: t0 + 600, sport: "Running", source: "manual", from: t0, to: t0 + 3_600, profile: profile, reader: r, now: 9)
        let after = try await store.workoutCopy(key)
        XCTAssertEqual(after, before)
    }

    func testRefusals() async throws {
        let store = try await WhoopStore.inMemory(), r = reader(store)
        _ = try await run(store)
        func refusal(_ from: Int, _ to: Int, start: Int? = nil, source: String = "manual") async -> SessionSpan.Refusal? {
            do { _ = try await SessionSpan.set(startTs: start ?? t0, sport: "Running", source: source, from: from, to: to, profile: profile, reader: r, now: 1); return nil }
            catch { return error as? SessionSpan.Refusal }
        }
        let short = await refusal(t0, t0 + 30), early = await refusal(t0 - 60, t0 + 600), late = await refusal(t0, t0 + 3_601), none = await refusal(t0, t0 + 600, start: 5)
        XCTAssertEqual([short, early, late, none], [.tooShort, .outside, .outside, .notFound])
        try await store.upsertWorkouts([WorkoutRow(startTs: t0 + 20_000, endTs: t0 + 22_000, sport: "Running", source: "hevy", durationS: 2_000, energyKcal: nil, avgHr: nil,
                                                   maxHr: nil, strain: nil, distanceM: nil, zonesJSON: nil, notes: nil, steps: nil)], deviceId: "hevy")
        let other = await refusal(t0 + 20_000, t0 + 21_000, start: t0 + 20_000, source: "hevy")
        XCTAssertEqual(other, .elsewhere)
    }

    func testAWatchCopyIsKeptAwayAndLetInAgain() async throws {
        let store = try await WhoopStore.inMemory(), r = reader(store), key = try await run(store)
        let copy = WorkoutRow(startTs: t0 + 20, endTs: t0 + 3_610, sport: "Running", source: "apple-health", durationS: 3_590, energyKcal: 650, avgHr: 126, maxHr: 156, strain: nil,
                              distanceM: 7_300, zonesJSON: nil, notes: nil, steps: nil)
        try await store.upsertWorkouts([copy], deviceId: "apple-health")
        var shown = try await rows(store)
        XCTAssertEqual(shown.count, 1)
        let session = try XCTUnwrap(shown.first)
        let change = try await SessionSpan.set(startTs: session.startTs, sport: "Running", source: session.source, from: t0 + 60, to: t0 + 2_400, profile: profile, reader: r, now: 5)
        // The next sync brings the long one, and it stays out.
        try await store.upsertWorkouts([copy], deviceId: "apple-health")
        shown = try await rows(store)
        XCTAssertEqual(shown.map(\.endTs), [t0 + 2_400], "one session, and a short one")
        try await SessionSpan.restore(startTs: change.startTs, sport: change.sport, source: change.source, reader: r, now: 6)
        let own = try await store.workouts(deviceId: strap, from: t0, to: t0 + 100, limit: 5), watch = try await store.workouts(deviceId: "apple-health", from: t0, to: t0 + 100, limit: 5)
        XCTAssertEqual(own.map(\.startTs), [key.startTs]); XCTAssertEqual(watch, [copy])
        shown = try await rows(store)
        XCTAssertEqual(shown.count, 1, "still one session")
    }

    /// A copy that comes after the cut is nobody's to delete: Apple Health does not deliver it again, a file never.
    func testACopyThatArrivesAfterTheCutSurvivesTheWayBackAndASecondCut() async throws {
        let store = try await WhoopStore.inMemory(), r = reader(store), key = try await run(store), before = try await store.workoutCopy(key)
        func late(_ start: Int, _ source: String) -> WorkoutRow {
            WorkoutRow(startTs: start, endTs: t0 + 3_600, sport: "Running", source: source, durationS: Double(t0 + 3_600 - start), energyKcal: 650, avgHr: 126, maxHr: 156, strain: nil,
                       distanceM: 7_300, zonesJSON: nil, notes: nil, steps: nil)
        }
        func watch() async throws -> [WorkoutRow] { try await store.workouts(deviceId: "apple-health", from: t0, to: t0 + 4_000, limit: 5) }
        func set(_ end: Int, _ now: Int) async throws -> SessionSpan.Change {
            try await SessionSpan.set(startTs: t0, sport: "Running", source: "manual", from: t0, to: end, profile: profile, reader: r, now: now)
        }
        // Cut, the watch's copy arrives, back.
        _ = try await set(t0 + 2_400, 5)
        try await store.upsertWorkouts([late(t0 + 20, "apple-health")], deviceId: "apple-health")
        try await store.upsertWorkoutElevations([WorkoutElevationRow(key: WorkoutKey(deviceId: "apple-health", startTs: t0 + 20, sport: "Running"), ascentM: 90, descentM: 90,
                                                                     source: WorkoutElevationSource.barometer, updatedAtTs: 1)])
        let whole = try await store.workoutCopy(WorkoutKey(deviceId: "apple-health", startTs: t0 + 20, sport: "Running"))
        var shown = try await rows(store)
        XCTAssertEqual(shown.map(\.endTs), [t0 + 2_400], "the shortened row still speaks for the session")
        try await SessionSpan.restore(startTs: t0, sport: "Running", source: "manual", reader: r, now: 6)
        var there = try await watch(), own = try await store.workoutCopy(key)
        XCTAssertEqual(there, [late(t0 + 20, "apple-health")]); XCTAssertEqual(own, before)

        // Cut with that copy, a file arrives, cut again: both are kept away, and both come back whole.
        _ = try await set(t0 + 2_400, 7)
        try await store.upsertWorkouts([late(t0 + 40, "activity-file")], deviceId: "activity-file")
        _ = try await set(t0 + 1_800, 8)
        shown = try await rows(store)
        XCTAssertEqual(shown.map(\.endTs), [t0 + 1_800])
        try await store.upsertWorkouts([late(t0 + 40, "activity-file")], deviceId: "activity-file")
        let hidden = try await store.workouts(deviceId: "activity-file", from: t0, to: t0 + 4_000, limit: 5)
        XCTAssertEqual(hidden, [], "the next import does not bring the long one back beside the short one")
        try await SessionSpan.restore(startTs: t0, sport: "Running", source: "manual", reader: r, now: 9)
        there = try await watch(); own = try await store.workoutCopy(key)
        let file = try await store.workouts(deviceId: "activity-file", from: t0, to: t0 + 4_000, limit: 5)
        let again = try await store.workoutCopy(WorkoutKey(deviceId: "apple-health", startTs: t0 + 20, sport: "Running"))
        XCTAssertEqual(there.count, 1); XCTAssertEqual(again, whole, "with everything that hangs on it")
        XCTAssertEqual(file, [late(t0 + 40, "activity-file")]); XCTAssertEqual(own, before)
        shown = try await rows(store)
        XCTAssertEqual(shown.count, 1)
    }

    /// Fifteen minutes cut from the start: the copy of the whole run starts more than ten minutes before the row that is left.
    func testACopyThatArrivesAfterALongCutAtTheStartIsTheSameSession() async throws {
        for cut in [420, 900, 1_800] {
            let store = try await WhoopStore.inMemory(), r = reader(store); _ = try await run(store)
            let change = try await SessionSpan.set(startTs: t0, sport: "Running", source: "manual", from: t0 + cut, to: t0 + 3_600, profile: profile, reader: r, now: 5)
            for (n, source) in ["apple-health", "activity-file"].enumerated() {
                try await store.upsertWorkouts([WorkoutRow(startTs: t0 + 20 + n * 20, endTs: t0 + 3_600, sport: "Running", source: source, durationS: 3_580, energyKcal: 650, avgHr: 126, maxHr: 156,
                                                           strain: nil, distanceM: 7_300, zonesJSON: nil, notes: nil, steps: nil)], deviceId: source)
                let read = await TrainingSessionResolver.read(reader: r, from: t0 - 100, to: t0 + 10_000, dismissedDetectedSpans: [])
                XCTAssertEqual(read.sessions.map(\.row.startTs), [t0 + cut], "\(cut) s cut, \(source): one session, and the shortened one"); XCTAssertTrue(read.ambiguous.isEmpty)
            }
            // Another run in the same hour is still another run.
            try await store.upsertWorkouts([WorkoutRow(startTs: t0 + 5_000, endTs: t0 + 6_000, sport: "Running", source: "apple-health", durationS: 1_000, energyKcal: nil, avgHr: nil, maxHr: nil,
                                                       strain: nil, distanceM: 3_000, zonesJSON: nil, notes: nil, steps: nil)], deviceId: "apple-health")
            var shown = try await rows(store); XCTAssertEqual(shown.count, 2)
            // Cut once more, and back: everything that came is there.
            let again = try await SessionSpan.set(startTs: change.startTs, sport: change.sport, source: change.source, from: t0 + cut, to: t0 + 3_000, profile: profile, reader: r, now: 6)
            shown = try await rows(store); XCTAssertEqual(shown.count, 2)
            try await SessionSpan.restore(startTs: again.startTs, sport: again.sport, source: again.source, reader: r, now: 7)
            shown = try await rows(store); XCTAssertEqual(shown.count, 2)
            let watch = try await store.workouts(deviceId: "apple-health", from: t0, to: t0 + 4_000, limit: 5), file = try await store.workouts(deviceId: "activity-file", from: t0, to: t0 + 4_000, limit: 5)
            XCTAssertEqual(watch.count, 1); XCTAssertEqual(file.count, 1)
        }
    }

    func testATypedTreadmillDistanceStaysTyped() async throws {
        let store = try await WhoopStore.inMemory(), r = reader(store)
        var t = WorkoutRecordingTimeline(splitLengthM: 1_000)
        t.startUnixSeconds = Double(t0); t.endUnixSeconds = Double(t0 + 3_000)
        for s in stride(from: 0, through: 3_000, by: 5) { t.recordHeartRate(150, at: Double(s)) }
        struct Envelope: Encodable { let timeline: WorkoutRecordingTimeline }
        try await store.saveWorkoutRecording(WorkoutRow(startTs: t0, endTs: t0 + 3_000, sport: "Running", source: "manual", durationS: 3_000, energyKcal: nil, avgHr: 150, maxHr: 150, strain: 8,
                                                        distanceM: 8_000, zonesJSON: nil, notes: nil, steps: nil), deviceId: strap,
                                             payloadJSON: String(decoding: try JSONEncoder().encode([Envelope(timeline: t)]), as: UTF8.self))
        let v = try await SessionSpan.preview(startTs: t0, sport: "Running", source: "manual", from: t0, to: t0 + 2_700, profile: profile, reader: r)
        XCTAssertEqual(v.distanceM, 8_000); XCTAssertEqual(v.typed, [.distance]); XCTAssertFalse(v.unknown.contains(.distance))
    }

    func testANoteOnAShortenedImportComesAlong() async throws {
        let store = try await WhoopStore.inMemory(), r = reader(store)
        func ride(_ end: Int, _ source: String, note: String?) -> WorkoutRow {
            WorkoutRow(startTs: t0, endTs: end, sport: "Cycling", source: source, durationS: Double(end - t0), energyKcal: 500, avgHr: nil, maxHr: nil, strain: nil,
                       distanceM: 20_000, zonesJSON: nil, notes: note, steps: nil)
        }
        try await store.upsertWorkouts([ride(t0 + 3_600, "apple-health", note: nil)], deviceId: "apple-health")
        try await SessionSpan.set(startTs: t0, sport: "Cycling", source: "apple-health", from: t0, to: t0 + 1_800, profile: profile, reader: r, now: 5)
        try await store.upsertWorkouts([ride(t0 + 1_800, "manual", note: "felt good")], deviceId: strap)
        try await SessionSpan.restore(startTs: t0, sport: "Cycling", source: "manual", reader: r, now: 6)
        let back = try await store.workouts(deviceId: "apple-health", from: t0, to: t0, limit: 5)
        XCTAssertEqual(back, [ride(t0 + 3_600, "apple-health", note: "felt good")])
    }

    func testAnImportAloneBecomesTheWearersOwnRowUntilItIsRestored() async throws {
        let store = try await WhoopStore.inMemory(), r = reader(store)
        let copy = WorkoutRow(startTs: t0, endTs: t0 + 3_600, sport: "Cycling", source: "apple-health", durationS: 3_600, energyKcal: 500, avgHr: nil, maxHr: nil, strain: nil,
                              distanceM: 20_000, zonesJSON: nil, notes: nil, steps: 40)
        try await store.upsertWorkouts([copy], deviceId: "apple-health")
        let v = try await SessionSpan.preview(startTs: t0, sport: "Cycling", source: "apple-health", from: t0, to: t0 + 1_800, profile: profile, reader: r)
        XCTAssertNil(v.distanceM); XCTAssertNil(v.energyKcal)
        XCTAssertEqual(Set(v.unknown), [.distance, .energy, .steps], "measured as one number, so half of it is not known")
        let c = try await SessionSpan.set(startTs: t0, sport: "Cycling", source: "apple-health", from: t0, to: t0 + 1_800, profile: profile, reader: r, now: 5)
        XCTAssertEqual(c.source, "manual")
        XCTAssertTrue(c.state.isFromHealth)
        let mine = try await store.workouts(deviceId: strap, from: t0, to: t0, limit: 5), kept = try await SessionSpan.shortenedFromHealth(mine, store: store)
        XCTAssertEqual(kept, [t0], "the full ride is in Apple Health already")
        try await SessionSpan.restore(startTs: t0, sport: "Cycling", source: "manual", reader: r, now: 6)
        let own = try await store.workouts(deviceId: strap, from: t0, to: t0, limit: 5), back = try await store.workouts(deviceId: "apple-health", from: t0, to: t0, limit: 5)
        XCTAssertEqual(own, []); XCTAssertEqual(back, [copy])
    }

    func testWhatTheWearerTypedAndCorrectedStays() async throws {
        let store = try await WhoopStore.inMemory(), r = reader(store)
        let key = WorkoutKey(deviceId: strap, startTs: t0, sport: "Runing")
        func row(_ sport: String, _ end: Int, _ note: String?) -> WorkoutRow {
            WorkoutRow(startTs: t0, endTs: end, sport: sport, source: "manual", durationS: Double(end - t0), energyKcal: 300, avgHr: 140, maxHr: nil, strain: nil, distanceM: 5_000,
                       zonesJSON: nil, notes: note, steps: nil)
        }
        try await store.upsertWorkouts([row("Runing", t0 + 3_600, nil)], deviceId: strap)
        try await store.setWorkoutEnergySource(.entered, for: key, at: 1)
        let v = try await SessionSpan.preview(startTs: t0, sport: "Runing", source: "manual", from: t0, to: t0 + 1_800, profile: profile, reader: r)
        XCTAssertEqual(Set(v.typed), [.heartRate, .energy, .distance])
        XCTAssertEqual(v.distanceM, 5_000); XCTAssertEqual(v.energyKcal, 300); XCTAssertEqual(v.avgHr, 140)
        try await SessionSpan.set(startTs: t0, sport: "Runing", source: "manual", from: t0, to: t0 + 1_800, profile: profile, reader: r, now: 5)
        // The sport is corrected afterwards, as the edit sheet does it.
        try await store.upsertWorkouts([row("Running", t0 + 1_800, "felt good")], deviceId: strap)
        _ = try await store.deleteWorkouts(deviceId: strap, sport: "Runing", from: t0, to: t0)
        let state = try await SessionSpan.state(startTs: t0, sport: "Running", source: "manual", reader: r)
        XCTAssertEqual(state.originalEndTs, t0 + 3_600)
        try await SessionSpan.restore(startTs: t0, sport: "Running", source: "manual", reader: r, now: 6)
        let after = try await store.workouts(deviceId: strap, from: t0, to: t0, limit: 5)
        XCTAssertEqual(after, [row("Running", t0 + 3_600, "felt good")])
    }

    func testAStrengthLogKeepsItsSetsAndItsRating() async throws {
        let store = try await WhoopStore.inMemory(), r = reader(store)
        let log = NativeWorkout(id: UUID(), title: "Push", startedAt: t0, endedAt: t0 + 7_200, plannedDay: "2026-08-20", routineIds: [], exercises: [], tracker: nil)
        try await store.upsertNativeWorkouts([log])
        let source = NativeTrainingProjection.workoutRow(log).source
        func session() async -> UnifiedTrainingSession? {
            await TrainingSessionResolver.read(reader: r, from: t0 - 86_400, to: t0 + 86_400, dismissedDetectedSpans: []).sessions.first
        }
        let id = await session()?.id
        let c = try await SessionSpan.set(startTs: t0, sport: "Strength Training", source: source, from: t0 + 300, to: t0 + 3_600, profile: profile, reader: r, now: 5)
        var now = try await store.nativeWorkouts(from: 0, to: t0 + 86_400)
        XCTAssertEqual(now.map(\.startedAt), [t0 + 300]); XCTAssertEqual(now.map(\.endedAt), [t0 + 3_600])
        let same = await session()?.id
        XCTAssertEqual(same, id, "what hangs on the session stays with it")
        try await SessionSpan.restore(startTs: c.startTs, sport: c.sport, source: c.source, reader: r, now: 6)
        now = try await store.nativeWorkouts(from: 0, to: t0 + 86_400)
        XCTAssertEqual(now, [log])
        let links = try await store.trainingSessionLinks()
        XCTAssertEqual(links, [])
    }

    /// The edit form saves whole rows; its times must not write the shorter workout over the full one.
    func testTheEditFormShortensAndNeverLosesTheOriginal() async throws {
        let store = try await WhoopStore.inMemory(), r = reader(store), key = try await run(store), before = try await store.workoutCopy(key)
        func form(_ old: WorkoutRow, from: Int? = nil, to: Int? = nil, avgHr: Int? = nil) -> WorkoutRow {
            WorkoutRow(startTs: from ?? old.startTs, endTs: to ?? old.endTs, sport: old.sport, source: "manual", durationS: 60, energyKcal: old.energyKcal.map { $0.rounded() },
                       avgHr: avgHr ?? old.avgHr, maxHr: old.maxHr, strain: old.strain, distanceM: old.distanceM.map { $0 + 3 }, zonesJSON: nil, notes: old.notes, steps: nil)
        }
        let shown = try await rows(store), old = try XCTUnwrap(shown.first)
        let untouched = try await SessionSpan.edit(form(old, avgHr: 140), of: old, profile: profile, reader: r, now: 5)
        XCTAssertNil(untouched, "without new times the edit is saved as ever")
        let beyond = try await SessionSpan.edit(form(old, to: t0 + 4_000), of: old, profile: profile, reader: r, now: 5)
        XCTAssertNil(beyond, "a full workout made longer has nothing to keep")

        let end = t0 + 2_400
        let cut = try await SessionSpan.edit(form(old, to: end), of: old, profile: profile, reader: r, now: 5)
        XCTAssertNil(try XCTUnwrap(cut).save, "the times were all")
        XCTAssertEqual(cut?.over?.avgHr, 152, "scored for the shorter span, not kept from the form")

        let now = try XCTUnwrap(cut?.over)
        let typed = try await SessionSpan.edit(form(now, to: end - 60, avgHr: 149), of: now, profile: profile, reader: r, now: 6)
        XCTAssertEqual(typed?.save?.avgHr, 149)
        XCTAssertEqual(typed?.save?.endTs, end - 60)
        XCTAssertEqual(typed?.save?.distanceM, typed?.over?.distanceM, "a distance rounded by the form is no correction")

        let last = try XCTUnwrap(typed?.over)
        let longer = try await SessionSpan.edit(form(last, to: t0 + 4_000), of: last, profile: profile, reader: r, now: 7)
        let after = try await store.workoutCopy(key)
        XCTAssertEqual(after, before, "whole again before it is made longer")
        XCTAssertEqual(longer?.save?.endTs, t0 + 4_000)
        XCTAssertEqual(longer?.save?.strain, 9)
    }

    func testTheOriginalGoesWithItsWorkout() async throws {
        let store = try await WhoopStore.inMemory(), r = reader(store)
        _ = try await run(store)
        try await SessionSpan.set(startTs: t0, sport: "Running", source: "manual", from: t0, to: t0 + 600, profile: profile, reader: r, now: 5)
        _ = try await store.deleteWorkouts(deviceId: strap, sport: "Running", from: t0, to: t0)
        try await RouteDigests.refresh(store: store, now: 6)
        let documents = try await store.raceRecordIds(.workoutSpan)
        XCTAssertEqual(documents, [])
    }

    func testTheRecordingIsCutWithItsSplitsAndPauses() throws {
        var t = WorkoutRecordingTimeline(splitLengthM: 1_000, zoneUpperBPM: [100, 120, 140, 160, 180])
        t.startUnixSeconds = 1_000
        for s in stride(from: 0.0, through: 1_000, by: 5) { t.recordHeartRate(150, at: s); t.recordDistance(s * 4, at: s, segment: 0) }
        t.beginPause(atUnixSeconds: 1_600); t.endPause(atUnixSeconds: 1_700); t.endUnixSeconds = 2_100
        XCTAssertEqual(t.activeSeconds(atUnixSeconds: 1_650), 600, "a pause does not count")
        XCTAssertEqual(t.timedReadings.last?.ts, 2_100)
        let end = try XCTUnwrap(t.part(from: 1_000, to: 1_800, distanceM: 2_800, ascentM: 10, descentM: nil))
        XCTAssertEqual(end.splits.count, 2); XCTAssertEqual(end.distanceM, 2_800); XCTAssertEqual(end.readings.last?.seconds, 695)
        XCTAssertEqual(end.pauses?.count, 1); XCTAssertEqual(end.ascentM, 10)
        let start = try XCTUnwrap(t.part(from: 1_100, to: 2_100, distanceM: 3_600, ascentM: nil, descentM: nil))
        XCTAssertEqual(start.splits, [], "no split begins where a kilometre did not")
        XCTAssertEqual(start.readings.first?.seconds, 0)
        XCTAssertNil(WorkoutRecordingTimeline().part(from: 0, to: 10, distanceM: nil, ascentM: nil, descentM: nil))
    }
}
