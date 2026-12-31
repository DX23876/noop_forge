import XCTest
@testable import NoopCore
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopStore

/// The running features and the session without a plan through the operations Android calls.
@MainActor
final class CoreRunningTests: XCTestCase {
    private func call(_ op: String, _ args: [String: Any] = [:], _ reader: StoreReader) async throws -> [String: Any] {
        let text = await CoreStudio.run(op, args, reader: reader)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any], text)
    }

    private func reader() async throws -> StoreReader {
        let r = StoreReader(store: try await WhoopStore.inMemory(), activeDeviceId: "my-whoop", registeredWhoopIds: [])
        try await r.store.upsertTrainingExercises(TrainingStarterCatalog.exercises + BundledExerciseCatalog.exercises, nowTs: 1)
        _ = try await call("studio.load", [:], r)
        return r
    }

    private func run(daysAgo: Int, meters: Double, mps: Double, hr: Int, _ r: StoreReader) async throws {
        let start = Int(Date().timeIntervalSince1970) - daysAgo * 86_400, s = Int(meters / mps)
        try await r.store.upsertWorkouts([WorkoutRow(startTs: start, endTs: start + s, sport: "Running", source: "manual", durationS: Double(s), energyKcal: nil,
                                                     avgHr: hr, maxHr: nil, strain: nil, distanceM: meters, zonesJSON: nil, notes: nil, steps: nil)], deviceId: "my-whoop")
    }

    func testTheOutlookSaysWhatItRestsOn() async throws {
        let r = try await reader()
        let empty = try await call("studio.running.outlook", [:], r)
        XCTAssertEqual(empty["state"] as? String, "nothing")
        XCTAssertNotNil(empty["text"])
        try await run(daysAgo: 4, meters: 8_000, mps: 3, hr: 175, r)
        let o = try await call("studio.running.outlook", [:], r)
        XCTAssertEqual(o["state"] as? String, "rows", "\(o)")
        let rows = try XCTUnwrap(o["rows"] as? [[String: Any]])
        XCTAssertEqual(rows.count, 4)
        XCTAssertNotNil(rows[0]["lowS"]); XCTAssertNil(rows[3]["lowS"])
        XCTAssertTrue(rows.allSatisfy { ($0["text"] as? String)?.isEmpty == false })
        XCTAssertTrue((o["basis"] as? String)?.contains("8") ?? false, "\(o)")

        let answer = try await call("studio.running.answer", [:], r)
        XCTAssertEqual((answer["text"] as? String)?.isEmpty, false)
        let paces = try await call("studio.running.paces", [:], r)
        XCTAssertEqual(paces["fromRuns"] as? Bool, true)
        XCTAssertEqual((paces["paces"] as? [Any])?.count, 4)
    }

    func testMeasuredFitnessAloneStillGivesPaces() async throws {
        let r = try await reader()
        let none = await CoreStudio.run("studio.running.paces", [:], reader: r)
        XCTAssertEqual(none, "null")
        let day = StoreReader.localDayKey(Date().addingTimeInterval(-3 * 86_400))
        let paces = try await call("studio.running.paces", ["manualVO2max": 48, "manualVO2maxDay": day], r)
        XCTAssertEqual(paces["fromRuns"] as? Bool, false)
        XCTAssertFalse((paces["predictions"] as? [Any])?.isEmpty ?? true)
    }

    func testFitnessAndTheBeat() async throws {
        let r = try await reader()
        let f = try await call("studio.running.fitness", [:], r)
        XCTAssertEqual(f["state"] as? String, "nothing")
        XCTAssertNotNil(f["caveat"])
        let bad = try await call("studio.running.fitness", ["weather": [["lat": "x"]]], r)
        XCTAssertEqual(bad["error"] as? String, "args", "weather that cannot be read is no missing weather")
        let ask = try await call("studio.running.cadence", [:], r)
        XCTAssertEqual(ask["state"] as? String, "count")
        let counted = try await call("studio.running.cadence", ["counted": 41, "oneFoot": true], r)
        XCTAssertEqual(counted["usual"] as? Int, 164)
        let target = try XCTUnwrap(counted["target"] as? Int)
        XCTAssertTrue((165...170).contains(target))
        let quiet = try await call("studio.running.beat", ["target": target, "running": false, "secondsInStep": 20], r)
        let beat = try await call("studio.running.beat", ["target": target, "running": true, "secondsInStep": 40], r)
        XCTAssertNotEqual("\(quiet)", "\(beat)")
    }

    func testARouteIsFollowedByItsToken() async throws {
        let r = try await reader()
        let line = RouteMatch.encode((0...100).map { RouteFix(lat: 48 + Double($0) * 10 / 111_195, lon: 11) })
        let open = try await call("studio.running.follow.open", ["line": line], r)
        let token = try XCTUnwrap(open["token"] as? String, "\(open)")
        XCTAssertEqual((open["reading"] as? [String: Any])?["state"] as? String, "toStart")
        func fixes(_ range: ClosedRange<Int>, east: Double = 0) -> [[String: Any]] {
            range.map { (i: Int) -> [String: Double] in
                let lat: Double = 48.0 + Double(i) * 3.0 / 111_195.0, lon: Double = 11.0 + east / 74_400.0
                return ["lat": lat, "lon": lon, "ts": Double(1_000 + i), "accuracyM": 5]
            }
        }
        let on = try await call("studio.running.follow.fix", ["token": token, "fixes": fixes(0...60)], r)
        XCTAssertEqual((on["events"] as? [[String: Any]])?.first?["key"] as? String, "follow.say.started")
        let off = try await call("studio.running.follow.fix", ["token": token, "fixes": fixes(61...100, east: 70)], r)
        XCTAssertEqual((off["reading"] as? [String: Any])?["state"] as? String, "off", "\(off)")
        XCTAssertEqual((off["events"] as? [[String: Any]])?.count, 1)
        XCTAssertNil(on["raceText"], "nothing to race yet"); XCTAssertNil(on["next"], "a straight line has no turn")
        let race = try await call("studio.running.follow.race", ["token": token, "family": "running"], r)
        XCTAssertNotNil(race["reading"], "\(race)"); XCTAssertNil(race["raceText"])
        let back = try await call("studio.running.follow.back", ["token": token, "family": "running", "lat": 48.0 + 300 / 111_195, "lon": 11.0, "folder": NSTemporaryDirectory() + "none"], r)
        XCTAssertNil(back["error"], "\(back)")
        XCTAssertEqual((back["ways"] as? [Any])?.isEmpty, back["text"] != nil, "a way or the reason why there is none: \(back)")
        _ = try await call("studio.running.follow.close", ["token": token], r)
        let gone = try await call("studio.running.follow.tick", ["token": token], r)
        XCTAssertEqual(gone["error"] as? String, "token")
        let none = try await call("studio.running.follow.open", ["courseId": "gone"], r)
        XCTAssertEqual(none["error"] as? String, "route")
    }

    func testTrackLapsByTap() async throws {
        let r = try await reader()
        let open = try await call("studio.running.track.open", ["lane": 2, "start": 1_000.0], r)
        let token = try XCTUnwrap(open["token"] as? String)
        XCTAssertEqual(try XCTUnwrap(open["lapMeters"] as? Double), 407.04, accuracy: 0.05)
        let lap = try await call("studio.running.track.tap", ["token": token, "ts": 1_100.0], r)
        XCTAssertEqual((lap["laps"] as? [[String: Any]])?.count, 1)
        XCTAssertEqual(lap["events"] as? [String], ["lap"])
        let undone = try await call("studio.running.track.undo", ["token": token], r)
        XCTAssertEqual((undone["laps"] as? [[String: Any]])?.count, 0)
        let ended = try await call("studio.running.track.finish", ["token": token, "ts": 1_200.0], r)
        XCTAssertEqual(ended["token"] as? String, token)
    }

    func testAnotherLaneAndTheLapsBesideTheWorkout() async throws {
        let r = try await reader()
        let open = try await call("studio.running.track.open", ["lane": 1, "start": 1_000.0], r)
        let token = try XCTUnwrap(open["token"] as? String)
        _ = try await call("studio.running.track.tap", ["token": token, "ts": 1_100.0], r)
        let lane = try await call("studio.running.track.lane", ["token": token, "lane": 2, "ts": 1_110.0], r)
        XCTAssertEqual(try XCTUnwrap(lane["lapMeters"] as? Double), 407.04, accuracy: 0.05)
        XCTAssertNotNil(lane["laneText"])
        _ = try await call("studio.running.track.tap", ["token": token, "ts": 1_210.0], r)
        let key: [String: Any] = ["token": token, "ts": 1_220.0, "deviceId": "phone", "startTs": 1_000, "sport": "Running"]
        let saved = try await call("studio.running.track.save", key, r)
        XCTAssertEqual(saved["saved"] as? Bool, true)
        XCTAssertEqual(saved["laps"] as? Int, 2)
        let again = try await call("studio.running.track.save", key, r)
        XCTAssertEqual(again["error"] as? String, "token", "the counting is over once it is stored")
    }

    func testATestWeekFromTheStartToConfirmedWeights() async throws {
        let r = try await reader()
        let offer = try await call("studio.strengthTest.offer", [:], r)
        XCTAssertEqual(offer["running"] as? Bool, false); XCTAssertNotNil(offer["safety"])
        XCTAssertEqual(offer["asks"] as? Bool, false, "without a plan nobody is asked by the app itself")
        XCTAssertEqual((offer["places"] as? [[String: Any]])?.count, 2)
        XCTAssertEqual((offer["freeDays"] as? [Int])?.count, 7)
        let today = StudioDay.weekday(StoreReader.localDayKey(Date()))!.rawValue
        let refused = try await call("studio.strengthTest.start", ["days": [today]], r)
        XCTAssertEqual(refused["error"] as? String, "days"); XCTAssertNotNil(refused["text"])
        let week = try await call("studio.strengthTest.start", ["days": [today, (today + 1) % 7 + 1, (today + 3) % 7 + 1], "place": "gym"], r)
        XCTAssertEqual(week["standing"] as? String, "today", "\(week)")
        let lifts = try XCTUnwrap((week["days"] as? [[String: Any]])?.first?["lifts"] as? [[String: Any]])
        let first = try XCTUnwrap(lifts.first), id = try XCTUnwrap(first["exerciseId"] as? String)
        XCTAssertEqual(first["step"] as? String, "set")
        var kg = try XCTUnwrap(first["weightKg"] as? Double)
        func lift(_ state: [String: Any]) -> [String: Any]? {
            (state["days"] as? [[String: Any]])?.flatMap { $0["lifts"] as? [[String: Any]] ?? [] }.first { $0["exerciseId"] as? String == id }
        }
        let next = try await call("studio.strengthTest.set", ["exerciseId": id, "weightKg": kg, "reps": 8, "left": "more"], r)
        let heavier = try XCTUnwrap(lift(next)?["weightKg"] as? Double, "\(next)")
        XCTAssertGreaterThan(heavier, kg)
        kg = heavier
        let done = try await call("studio.strengthTest.set", ["exerciseId": id, "weightKg": kg, "reps": 8, "left": "twoOrThree"], r)
        XCTAssertEqual(lift(done)?["step"] as? String, "done")
        let suggested = try XCTUnwrap((lift(done)?["suggestion"] as? [String: Any])?["weightKg"] as? Double)
        XCTAssertLessThanOrEqual(suggested, kg * 1.05)
        let logged = try await r.store.nativeWorkouts(from: 0, to: Int(Date().timeIntervalSince1970) + 86_400)
        XCTAssertEqual(logged.count, 1, "the sets of one day are one workout")
        let taken = try await call("studio.strengthTest.confirm", ["weights": [id: suggested, "nobody": 50]], r)
        XCTAssertEqual(lift(taken)?["confirmedKg"] as? Double, suggested); XCTAssertNotNil(taken["taken"])
        let weights = (lift(done)?["suggestion"] as? [String: Any])?["weights"] as? [[String: Any]] ?? []
        XCTAssertTrue(weights.contains { $0["kg"] as? Double == suggested }, "the suggestion is one of the weights to choose from")
        let hurt = try await call("studio.strengthTest.hurts", ["exerciseId": id], r)
        XCTAssertEqual(lift(hurt)?["step"] as? String, "pain"); XCTAssertNil(lift(hurt)?["suggestion"])
        _ = try await call("studio.strengthTest.end", [:], r)
        let none = try await call("studio.strengthTest.state", [:], r)
        XCTAssertEqual(none["standing"] as? String, "none")
    }

    func testATestWeekWaitsWhileTheTrainingIsPaused() async throws {
        let r = try await reader(), today = StoreReader.localDayKey(Date()), now = Int(Date().timeIntervalSince1970)
        let weekday = StudioDay.weekday(today)!.rawValue
        let week = try await call("studio.strengthTest.start", ["days": [weekday, (weekday + 1) % 7 + 1, (weekday + 3) % 7 + 1], "place": "gym"], r)
        XCTAssertEqual(week["standing"] as? String, "today", "\(week)")
        let lift = try XCTUnwrap(((week["days"] as? [[String: Any]])?.first?["lifts"] as? [[String: Any]])?.first)
        let set: [String: Any] = ["exerciseId": lift["exerciseId"] as Any, "weightKg": lift["weightKg"] as Any, "reps": 8, "left": "more"]
        _ = try await PlanPauseBook.set(PlanPause(id: "p", reason: .ill, from: today, back: nil), store: r.store, today: today, now: now)

        let waits = try await call("studio.strengthTest.state", [:], r)
        XCTAssertEqual(waits["standing"] as? String, "waits", "\(waits)")
        XCTAssertEqual(waits["wait"] as? String, "paused"); XCTAssertEqual((waits["text"] as? String)?.isEmpty, false)
        let refused = try await call("studio.strengthTest.set", set, r)
        XCTAssertEqual(refused["error"] as? String, "waits")
        let logged = try await r.store.nativeWorkouts(from: 0, to: now + 86_400)
        XCTAssertTrue(logged.isEmpty)

        try await PlanPauseBook.undo(id: "p", store: r.store, today: today, now: now)
        let on = try await call("studio.strengthTest.set", set, r)
        XCTAssertNil(on["error"], "\(on)")
    }

    func testTheTestTakesTheStrengthDayOfThePlanAndGivesItBack() async throws {
        let r = try await reader(), today = StoreReader.localDayKey(Date())
        let weekday = StudioDay.weekday(today)!
        let ids = ["noop:back-squat", "noop:barbell-bench-press", "noop:barbell-row"]
        let s = StudioSession(id: "s", family: .strength, effort: .steady, title: "Strength", weekday: weekday, minutes: 40,
                              content: .strength(StudioStrength(exercises: ids.map { StudioExercise(id: $0, exerciseId: $0, sets: [StudioSet(repsMin: 8)]) })))
        let plan = StudioPlan(id: "P", title: "T", goals: StudioGoalStack([StudioGoal(id: "g", kind: .strength)]),
                              availability: StudioAvailability(days: TrainingWeekday.allCases.map { .init(weekday: $0, minutes: 60) }), setup: StudioSetup(), startDay: today,
                              phases: [StudioPhase(id: "b", kind: .base, weeks: 3, template: [s])], createdAt: 0)
        try await r.store.saveStudioPlan(plan)
        _ = try await StudioPlanSync.activate(store: r.store, planId: "P", today: today, now: 10)
        _ = try await call("studio.load", [:], r)
        func row() async throws -> PlannedDay? { try await r.store.plannedDays(from: today, to: today, source: .studio).first { $0.family == .strength } }
        let before = try await row()
        XCTAssertEqual(before?.status.isOpen, true)
        let offer = try await call("studio.strengthTest.offer", [:], r)
        XCTAssertEqual(offer["asks"] as? Bool, true, "the plan has lifts nobody knows a weight for")
        XCTAssertEqual((offer["places"] as? [Any])?.count, 0, "the plan says which exercises")
        let rest = [(weekday.rawValue + 1) % 7 + 1, (weekday.rawValue + 3) % 7 + 1]
        let week = try await call("studio.strengthTest.start", ["days": [weekday.rawValue] + rest, "place": "gym"], r)
        XCTAssertEqual(week["standing"] as? String, "today", "\(week)")
        let held = try await row()
        XCTAssertEqual(held?.status.isOpen, false, "nobody is asked for both")
        let second = try await call("studio.strengthTest.start", ["days": rest, "place": "gym"], r)
        XCTAssertEqual(second["error"] as? String, "running", "the running test and the days it holds stay")
        _ = try await call("studio.strengthTest.end", [:], r)
        let back = try await row()
        XCTAssertEqual(back?.status.isOpen, true)
    }

    func testTheSessionOfADayWithoutAPlan() async throws {
        let r = try await reader()
        for d in [3, 6, 9, 12] { try await run(daysAgo: d, meters: 6_000, mps: 2.8, hr: 140, r) }
        let day = try await call("studio.day.today", ["place": "gym"], r)
        let state = try XCTUnwrap(day["state"] as? String, "\(day)")
        XCTAssertTrue(["session", "rest", "waiting"].contains(state), state)
        for c in ([day["session"]].compactMap { $0 as? [String: Any] } + (day["others"] as? [[String: Any]] ?? [])) {
            for k in ["what", "howLong", "howHard", "why"] { XCTAssertEqual((c[k] as? String)?.isEmpty, false, "\(k) \(c)") }
            let session = try XCTUnwrap(CoreStudio.decode(StudioSession.self, c["session"]))
            if case .strength(let s) = session.content { XCTAssertFalse(s.exercises.isEmpty, "a strength session comes with its exercises") }
        }
        // The Training tab's head offers the same sessions, each by its own id, so a chosen one never means another later.
        let options = try XCTUnwrap((day["hero"] as? [String: Any])?["options"] as? [[String: Any]])
        if state == "session" {
            let all = [day["session"]].compactMap { $0 as? [String: Any] } + (day["others"] as? [[String: Any]] ?? [])
            XCTAssertEqual(options.map { $0["title"] as? String }, all.map { $0["what"] as? String })
            XCTAssertEqual(Set(options.compactMap { $0["id"] as? String }).count, all.count)
            XCTAssertTrue(options.allSatisfy { $0["start"] as? String == "suggested" && $0["session"] != nil })
        } else { XCTAssertTrue(options.isEmpty) }
        let bad = try await call("studio.day.start", ["session": ["x": 1]], r)
        XCTAssertEqual(bad["error"] as? String, "session")
        // A strength session becomes a routine that no list shows.
        let s = StudioSession(id: "d", family: .strength, effort: .steady, title: "Strength", weekday: .monday, minutes: 40,
                              content: .strength(StudioStrength(exercises: [StudioExercise(exerciseId: "noop:back-squat", sets: [])])))
        let started = try await call("studio.day.start", ["session": CoreStudio.encode(s) as Any], r)
        if started["start"] as? String == "routine" {
            let programmes = try await r.store.trainingPrograms()
            XCTAssertTrue(programmes.contains { StudioPlanSync.isCarrier($0) && !$0.isActive })
            XCTAssertEqual(programmes.filter { !StudioPlanSync.isCarrier($0) && $0.kind == .strength && $0.title == s.title }.count, 0)
        } else { XCTAssertEqual(started["error"] as? String, "session") }
    }

    func testAPlanSpeaksForItsDays() async throws {
        let r = try await reader()
        let weekday = StudioDay.weekday(StoreReader.localDayKey(Date()))!.rawValue
        _ = try await call("studio.runWalk.start", ["now": "runFive", "days": [weekday, (weekday + 1) % 7 + 1, (weekday + 3) % 7 + 1]], r)
        let day = try await call("studio.day.today", [:], r)
        XCTAssertEqual(day["state"] as? String, "planned", "\(day)")
        XCTAssertNil(day["session"])
        // The page names today's session of the plan with its length and starts it.
        XCTAssertEqual(day["plan"] as? String, "sessions", "\(day)")
        let planned = try XCTUnwrap((day["planned"] as? [[String: Any]])?.first)
        XCTAssertEqual((planned["title"] as? String)?.isEmpty, false)
        XCTAssertNotNil(planned["howLong"])
        XCTAssertEqual(planned["start"] as? String, "guided")
        // The Training tab's head leads with it and starts the same row.
        let hero = try XCTUnwrap(day["hero"] as? [String: Any])
        let lead = try XCTUnwrap((hero["options"] as? [[String: Any]])?.first)
        XCTAssertEqual(lead["id"] as? String, planned["id"] as? String)
        XCTAssertEqual(lead["start"] as? String, "planned")
        XCTAssertEqual(hero["source"] as? String, "Today in your plan")
    }

    func testTheHeadOfTheTrainingTab() async throws {
        let session = StudioSession(id: "s", family: .running, effort: .easy, title: "", weekday: .thursday, minutes: 30,
                                    content: .endurance(StudioEndurance(steps: [])))
        // In the plan what can be started leads, and a practice without a start of its own asks for the free choice.
        let practice = PlannedDaySession.Item(id: "a", title: "Football", minutes: 60, family: .other, start: .none)
        let run = PlannedDaySession.Item(id: "b", title: "Easy run", minutes: 30, family: .running, start: .guided(session))
        let plan = TrainingHero.read(.planned, planned: .sessions([practice, run]))
        XCTAssertEqual(plan.options.map(\.id), ["b", "a"])
        XCTAssertEqual(plan.options.map(\.needsChoice), [false, true])
        // The week's line counts the day as open while the plan still offers a session, whatever else was trained.
        XCTAssertTrue(plan.planIsOpen)
        XCTAssertFalse(TrainingHero.read(.planned, planned: .done).planIsOpen)
        // One name stands once.
        XCTAssertEqual(TrainingHero.namedOnce(plan.options + plan.options).map(\.id), ["b", "a"])
        // A day off says so and offers nothing by name.
        for day in [StudioDaySession.Day.rest([]), .paused(.away), .waiting, .done, .stop] {
            let hero = TrainingHero.read(day, planned: nil)
            XCTAssertTrue(hero.options.isEmpty)
            XCTAssertEqual(hero.words?.isEmpty, false, "\(day)")
        }
        XCTAssertNil(TrainingHero.read(nil, planned: nil).words)
    }
}
