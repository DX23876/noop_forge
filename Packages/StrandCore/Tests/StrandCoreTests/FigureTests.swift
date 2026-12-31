import StrandAnalytics
import StrandTraining
import WhoopStore
import XCTest
@testable import StrandCore

final class FigureTests: XCTestCase {
    private let day = "2026-08-17"
    private func facts(_ change: (inout Figure.Facts) -> Void) -> Figure.Facts { var f = Figure.Facts(); change(&f); return f }

    func testSilenceIsTheUsualAnswer() {
        XCTAssertNil(Figure.sentence(.init(), said: [], today: day)); XCTAssertEqual(Figure.pose(.init()), .calm)
        XCTAssertNil(Figure.sentence(facts { $0.nightDelta = 30; $0.stance = .steady }, said: [], today: day))
        // Something is always true here, and still it speaks on four days of seven at most and never twice the same within six weeks.
        var said: [Figure.Said] = []
        for n in 0..<120 {
            let today = StudioDay.add(day, n)
            let f = facts { $0.newMedal = n % 2 == 0; $0.nightDelta = n % 3 == 0 ? -90 : 60; $0.stance = n % 5 == 0 ? .push : .rest }
            if let s = Figure.sentence(f, said: said, today: today) { said.append(.init(day: today, sentence: s.id)) }
        }
        for n in 0..<113 { XCTAssertLessThanOrEqual(said.filter { $0.day >= StudioDay.add(day, n) && $0.day < StudioDay.add(day, n + 7) }.count, 4) }
        for (i, a) in said.enumerated() { for b in said[(i + 1)...] where a.sentence == b.sentence { XCTAssertGreaterThanOrEqual(StudioDay.days(from: a.day, to: b.day)!, 42) } }
        XCTAssertGreaterThan(said.count, 20)
    }

    func testTheMostImportantFactSpeaksOnce() {
        let f = facts { $0.raceIn = 7; $0.newMedal = true; $0.nightDelta = -90 }
        XCTAssertEqual(Figure.sentence(f, said: [], today: day)?.topic, .race)
        XCTAssertNil(Figure.sentence(f, said: [.init(day: day, sentence: "medal.1")], today: day), "one sentence a day")
        XCTAssertEqual(Figure.sentence(facts { $0.raceIn = 6; $0.newMedal = true }, said: [], today: day)?.topic, .medal, "six days are no day to count")
        XCTAssertEqual(Figure.sentence(facts { $0.newMedal = true }, said: [.init(day: StudioDay.add(day, -10), sentence: "medal.1")], today: day)?.id, "medal.2")
        XCTAssertEqual(Figure.sentence(f, said: [], taken: [.race, .medal], today: day)?.topic, .shortNight)
    }

    func testItNeverContradictsTheAdviceAndRestsWithTheWearer() {
        XCTAssertNil(Figure.sentence(facts { $0.nightDelta = -90; $0.stance = .push; $0.newMedal = false }, said: [.init(day: StudioDay.add(day, -2), sentence: "ready.1")], today: day))
        XCTAssertNil(Figure.sentence(facts { $0.stance = .rest; $0.planned = true }, said: [], today: day), "a planned session is not talked away")
        XCTAssertEqual(Figure.sentence(facts { $0.stance = .rest }, said: [], today: day)?.topic, .restDay)
        let ill = facts { $0.quiet = true; $0.newMedal = true; $0.raceIn = 1; $0.back = true }
        XCTAssertNil(Figure.sentence(ill, said: [], today: day)); XCTAssertEqual(Figure.pose(ill), .resting)
        XCTAssertNil(Figure.sentence(facts { $0.workout = .daysInRow(9) }, said: [], today: day), "no days in a row")
        XCTAssertEqual(Figure.pose(facts { $0.workout = .daysInRow(9) }), .calm)
    }

    func testNoWordItMustNotSay() {
        var all = Figure.raceWords.values.map(\.english)
        for t in Figure.Topic.allCases { all += Figure.phrases(t, facts { $0.raceIn = 1; $0.workout = .longest(previous: 4) }).map(\.english) }
        all += [LivelyMoments.Highlight.farthest(previous: 3, km: 5), .hardest(previous: 5), .calmer(bpm: 4, similar: 3)].compactMap { Figure.words($0)?.english }
        for p in Figure.Person.allCases {
            for g in Figure.Remark.allCases { all += p.remarks(g).map(\.english) }
            for t in Figure.Topic.allCases { for race in [0, 1] { for f in [facts { $0.raceIn = race }] { all += p.phrases(t, f).map(\.english) } } }
        }
        XCTAssertGreaterThan(all.count, 90)
        for s in all { for w in ["weight", "food", "eat", "calorie", "sober", "alcohol", "medic", "pill", "cycle", "period", "should", "must", "forgot", "missed", "streak", "—", "–", " - "] {
            let plain = ["heart", "dismissed", "shoulders"].reduce(s.lowercased()) { $0.replacingOccurrences(of: $1, with: "") }
            XCTAssertFalse(plain.contains(w), "\(w): \(s)")
        } }
    }

    func testItExistsOnlyAfterAYesAndKeepsItsSentence() async throws {
        let store = try await WhoopStore.inMemory(), f = facts { $0.newMedal = true }, now = 1_786_948_200
        let before = try await Figure.now(f, store: store, today: day, now: now); XCTAssertNil(before)
        try await Figure.setAnswer(.yes, store: store)
        // The app says something there already: the pose alone, and the sentence stays free.
        let pose = try await Figure.now(f, store: store, today: day, now: now, poseOnly: true)
        XCTAssertEqual(pose, .init(pose: .proud))
        let none = try await store.conversationEntries(fromDay: day); XCTAssertTrue(none.isEmpty)
        let first = try await Figure.now(f, store: store, today: day, now: now)
        XCTAssertEqual(first?.sentence?.id, "figure.medal.svea1", "the first of the three, whose own words come first")
        let again = try await Figure.now(f, store: store, today: day, now: now + 9_000); XCTAssertEqual(again, first)
        // Seen meanwhile: the words are no longer true, and no second sentence takes their place.
        let later = try await Figure.now(facts { $0.nightDelta = 90 }, store: store, today: day, now: now + 9_500); XCTAssertEqual(later, .init(pose: .calm))
        await ConversationLedger.Book(store: store).putAway(try XCTUnwrap(first?.entryId), now: now + 9_600)
        let away = try await Figure.now(f, store: store, today: day, now: now + 9_700); XCTAssertNil(away?.sentence)
        let next = StudioDay.add(day, 4)
        await ConversationLedger.Book(store: store).setLevel(.quiet)
        let quiet = try await Figure.now(f, store: store, today: next, now: now + 4 * 86_400); XCTAssertEqual(quiet, .init(pose: .proud), "the dial holds it")
        await ConversationLedger.Book(store: store).setLevel(.companion)
        let second = try await Figure.now(f, store: store, today: next, now: now + 4 * 86_400); XCTAssertEqual(second?.sentence?.id, "figure.medal.1")
        try await Figure.setAnswer(.no, store: store)
        let gone = try await Figure.now(f, store: store, today: next, now: now + 4 * 86_400); XCTAssertNil(gone)
    }

    func testNobodyIsChosenUntilSomebodyIs() async throws {
        let store = try await WhoopStore.inMemory()
        let before = try await Figure.person(store); XCTAssertNil(before)
        try await Figure.choose(.grist, store: store)
        let grist = try await Figure.person(store); XCTAssertEqual(grist, .grist)
        try await Figure.choose(nil, store: store)
        let none = try await Figure.person(store); XCTAssertNil(none)
        let answer = try await Figure.answer(store); XCTAssertEqual(answer, .no, "declining ends the asking")
    }

    /// Both apps carry these pictures under these names (`Tools/test_figure_pictures.py`).
    func testEveryPoseHasAPicture() {
        let looks = [Figure.Outfit?.none] + Figure.Outfit.allCases
        let names = Set(Figure.Person.allCases.flatMap { p in Figure.Pose.allCases.flatMap { pose in looks.flatMap { p.stills(pose, $0) } } })
        XCTAssertEqual(names, [
            "figure_svea", "figure_svea_action", "figure_svea_calm", "figure_svea_calm2", "figure_svea_proud", "figure_svea_waving", "figure_svea_sleepy", "figure_svea_morning", "figure_svea_morning2", "figure_svea_training", "figure_svea_training2", "figure_svea_after", "figure_svea_after2", "figure_svea_rest", "figure_svea_rest2", "figure_svea_night", "figure_svea_night2",
            "figure_grist", "figure_grist_calm", "figure_grist_calm2", "figure_grist_proud", "figure_grist_waving", "figure_grist_sleepy", "figure_grist_morning", "figure_grist_morning2", "figure_grist_training", "figure_grist_training2", "figure_grist_after", "figure_grist_after2", "figure_grist_rest", "figure_grist_rest2", "figure_grist_night", "figure_grist_night2",
            "figure_marv", "figure_marv_action", "figure_marv_calm", "figure_marv_calm2", "figure_marv_proud", "figure_marv_waving", "figure_marv_sleepy", "figure_marv_morning", "figure_marv_morning2", "figure_marv_training", "figure_marv_training2", "figure_marv_after", "figure_marv_after2", "figure_marv_rest", "figure_marv_rest2", "figure_marv_night", "figure_marv_night2"])
    }

    /// The pictures of the gestures, beside those of the poses above.
    func testEveryGestureHasItsPictures() {
        let looks = [Figure.Outfit?.none] + Figure.Outfit.allCases
        let poses = Set(Figure.Person.allCases.flatMap { p in Figure.Pose.allCases.flatMap { pose in looks.flatMap { p.stills(pose, $0) } } })
        let shown = Set(Figure.Person.allCases.flatMap { p in Figure.Gesture.allCases.flatMap { g in p.scene(g).steps.map(\.picture) } })
        XCTAssertEqual(shown.subtracting(poses), [
            "figure_svea_cheer1", "figure_svea_cheer2", "figure_svea_stretch1", "figure_svea_stretch2", "figure_svea_yawn", "figure_svea_run1", "figure_svea_run2", "figure_svea_relax", "figure_svea_fun1", "figure_svea_fun2",
            "figure_grist_cheer1", "figure_grist_cheer2", "figure_grist_stretch1", "figure_grist_stretch2", "figure_grist_yawn", "figure_grist_run1", "figure_grist_run2", "figure_grist_relax", "figure_grist_fun1", "figure_grist_fun2",
            "figure_marv_cheer1", "figure_marv_cheer2", "figure_marv_stretch1", "figure_marv_stretch2", "figure_marv_yawn", "figure_marv_run1", "figure_marv_run2", "figure_marv_relax", "figure_marv_fun1", "figure_marv_fun2"])
        for p in Figure.Person.allCases { for g in Figure.Gesture.allCases {
            let scene = p.scene(g)
            XCTAssertTrue(scene.steps.allSatisfy { $0.ms > 0 && (0...8).contains($0.lift) && abs($0.lean) <= 3 }, "\(g)")
            XCTAssertTrue((500...3_600).contains(scene.steps.map(\.ms).reduce(0, +)), "\(g) is short")
            XCTAssertEqual(scene.end, scene.steps.last?.picture); XCTAssertEqual(scene.steps.last?.lift, 0, "it lands")
        } }
    }

    /// What the clips begin and end in, beside the pictures above.
    func testAClipBeginsAndEndsInAPicture() {
        func standing(_ p: Figure.Person) -> Set<String> { Set(Figure.Gesture.allCases.map { p.scene($0).stand }) }
        XCTAssertEqual(standing(.svea), ["figure_svea", "figure_svea_morning2", "figure_svea_training2", "figure_svea_after2", "figure_svea_rest2", "figure_svea_night2", "figure_svea_relax"])
        XCTAssertEqual(standing(.marv), ["figure_marv", "figure_marv_morning0", "figure_marv_training0", "figure_marv_after0", "figure_marv_rest0", "figure_marv_night0"])
        XCTAssertEqual(standing(.grist), ["figure_grist", "figure_grist_morning0", "figure_grist_training0", "figure_grist_after0", "figure_grist_rest0", "figure_grist_night0"])
        for p in Figure.Person.allCases {
            let scene = p.scene(.training)
            XCTAssertEqual(scene.rests(moving: false), scene.end)
            XCTAssertEqual(scene.rests(moving: true), p == .svea ? "figure_svea_training2" : "figure_\(p.rawValue)_training0")
        }
    }

    /// Svea's painted clothes and her blanket have no clip: no scene mixes them with the shirt and leggings of her clips.
    func testPaintedClothesAreNeverMixedWithClips() {
        XCTAssertEqual(Set(Figure.Person.svea.clips), ["walkL", "halt", "start", "walkR", "cheer", "proud", "wave", "idea", "listen", "stretch", "yawn", "warmUp", "playful", "funny"])
        for p in [Figure.Person.marv, .grist] { XCTAssertEqual(Set(p.clips).count, 4 + Figure.Gesture.allCases.count) }
        let clothes = Set(Figure.Outfit.allCases.flatMap { Figure.Person.svea.stills(.calm, $0) } + ["figure_svea_relax"])
        for p in Figure.Person.allCases { for g in Figure.Gesture.allCases {
            let scene = p.scene(g)
            XCTAssertEqual(scene.painted, !p.clips.contains(g.rawValue), "\(p) \(g)")
            XCTAssertEqual(p.leaving(nil, after: scene).isEmpty, scene.painted)
            guard p == .svea else { continue }
            for picture in scene.steps.map(\.picture) + [scene.end, scene.stand] { XCTAssertEqual(clothes.contains(picture), scene.painted, "\(g): \(picture)") }
        } }
        for outfit in Figure.Outfit.allCases {
            XCTAssertTrue(clothes.contains(Figure.Person.svea.standing(outfit)))
            XCTAssertEqual(Figure.Person.svea.entering(outfit), []); XCTAssertEqual(Figure.Person.svea.leaving(outfit, after: nil), [])
        }
        XCTAssertEqual(Figure.Person.svea.leaving(nil, after: nil), ["start", "walkR"])
    }

    func testItReactsToTheDay() {
        func first(_ f: Figure.Facts) -> Figure.Gesture? { Figure.gestures(f).first }
        XCTAssertEqual(first(facts { $0.newMedal = true; $0.nightDelta = -90 }), .cheer)
        XCTAssertEqual(first(facts { $0.workout = .longest(previous: 4); $0.justTrained = true }), .cheer)
        XCTAssertEqual(first(facts { $0.workout = .daysInRow(9); $0.justTrained = true }), .after)
        XCTAssertEqual(first(facts { $0.nightDelta = -90 }), .yawn)
        XCTAssertEqual(first(facts { $0.nightDelta = -90; $0.planned = true }), .yawn)
        XCTAssertNotEqual(first(facts { $0.nightDelta = -30 }), .yawn, "about as usual")
        XCTAssertEqual(first(facts { $0.planned = true }), .warmUp); XCTAssertEqual(first(facts { $0.stance = .push }), .warmUp)
        XCTAssertNotEqual(first(facts { $0.planned = true; $0.trained = true }), .warmUp, "done for today")
        XCTAssertEqual(first(facts { $0.stance = .rest }), .stretch)
        XCTAssertEqual(first(facts { $0.stance = .rest; $0.planned = true }), .warmUp, "a planned session stands")
        XCTAssertEqual(first(facts { $0.late = true; $0.planned = true; $0.nightDelta = -90 }), .relax)
        XCTAssertFalse(Figure.gestures(facts { $0.stance = .push; $0.easing = true }).contains(.warmUp), "nobody is sent out hard on the way back")
    }

    /// Whatever else is true, nobody ill or on a break sees it cheer, warm up or play the fool.
    func testWithSomebodyIllItOnlyRests() {
        for spot in Figure.Spot.allCases { for late in [false, true] {
            let ill = facts { $0.quiet = true; $0.late = late; $0.newMedal = true; $0.planned = true; $0.justTrained = true; $0.nightDelta = -200; $0.workout = .longest(previous: 4) }
            XCTAssertTrue(Set(Figure.gestures(ill, at: spot)).isSubset(of: [.restDay, .night, .relax]), "\(spot)")
        } }
    }

    func testNeverTheSameTwiceInARow() {
        let days: [Figure.Facts] = [.init(), facts { $0.quiet = true }, facts { $0.newMedal = true }, facts { $0.back = true }, facts { $0.late = true }, facts { $0.justTrained = true },
                                    facts { $0.nightDelta = -90 }, facts { $0.nightDelta = -90; $0.planned = true }, facts { $0.planned = true }, facts { $0.stance = .rest }, facts { $0.morning = true }]
        var last: String?
        for turn in 0..<14 { for f in days { for spot in Figure.Spot.allCases {
            let scenes = Figure.scenes(f, at: spot, by: .marv, turn: turn)
            XCTAssertGreaterThanOrEqual(scenes.count, 2); XCTAssertEqual(Set(scenes.map(\.gesture)).count, scenes.count)
            XCTAssertEqual(scenes.first?.gesture, Figure.gestures(f, at: spot).first, "the reaction leads every day")
            let came = Figure.arrival(scenes, last: last)
            XCTAssertNotNil(came); XCTAssertNotEqual(came?.gesture.rawValue, last); last = came?.gesture.rawValue
            for _ in 0..<(2 * scenes.count) {
                let tapped = Figure.next(scenes, last: last)
                XCTAssertNotEqual(tapped?.gesture.rawValue, last); last = tapped?.gesture.rawValue
            }
        } } }
        let calm = (0..<5).map { Figure.scenes(.init(), by: .svea, turn: $0)[1].gesture }
        XCTAssertEqual(Set(calm).count, 5, "another order every day")
        let all = Figure.scenes(.init(), by: .svea, turn: 3)
        var seen: Set<Figure.Gesture> = [], at: String? = "cheer"
        for _ in all { let s = Figure.next(all, last: at); s.map { seen.insert($0.gesture) }; at = s?.gesture.rawValue }
        XCTAssertEqual(seen.count, all.count, "taps go through all of them")
        let none: [Figure.Scene] = []
        XCTAssertNil(Figure.arrival(none, last: nil)); XCTAssertNil(Figure.next(none, last: nil))
    }

    /// Beside a value it never answers the value, and an empty list is no failure.
    func testABadNightChangesNothingBesideCoreBattery() {
        for spot in [Figure.Spot.battery, .empty, .medal] {
            XCTAssertEqual(Figure.gestures(facts { $0.nightDelta = -200; $0.stance = .rest }, at: spot), Figure.gestures(.init(), at: spot))
        }
    }

    func testTurnedOffAndOnAgainItIsTheSamePerson() async throws {
        let store = try await WhoopStore.inMemory()
        let first = try await Figure.lastPerson(store); XCTAssertEqual(first, .svea)
        let unasked = try await Figure.person(store); XCTAssertNil(unasked, "without an answer nobody stands there")
        try await Figure.choose(.marv, store: store)
        try await Figure.choose(nil, store: store)
        let off = try await Figure.person(store); XCTAssertNil(off)
        let back = try await Figure.lastPerson(store); XCTAssertEqual(back, .marv)
    }

    func testItLooksDifferentTomorrowAndTheSameAllDay() {
        let a = Figure.turn(on: day), b = Figure.turn(on: StudioDay.add(day, 1))
        XCTAssertEqual(b, a + 1); XCTAssertEqual(Figure.turn(on: "2025-12-30"), 2)
        for p in Figure.Person.allCases {
            for o in Figure.Outfit.allCases { XCTAssertNotEqual(p.still(.calm, o, turn: a), p.still(.calm, o, turn: b)) }
            XCTAssertEqual(Set((0..<3).map { p.still(.calm, turn: a + $0) }).count, 3, "taps go through all of them")
        }
    }

    func testEachTalksInItsOwnWay() async throws {
        let rest = facts { $0.stance = .rest }
        XCTAssertEqual(Figure.sentence(rest, said: [], today: day, by: .grist)?.id, "restDay.grist1")
        XCTAssertEqual(Figure.sentence(rest, said: [], today: day, by: .svea)?.phrase.english, "Sofa day! I brought the blanket.")
        // Its own two were said: the shared ones follow. Another one chosen meanwhile starts with its own.
        let said = [Figure.Said(day: StudioDay.add(day, -20), sentence: "restDay.grist1"), .init(day: StudioDay.add(day, -10), sentence: "restDay.grist2")]
        XCTAssertEqual(Figure.sentence(rest, said: said, today: day, by: .grist)?.id, "restDay.1")
        XCTAssertEqual(Figure.sentence(rest, said: said, today: day, by: .marv)?.id, "restDay.marv1")
        XCTAssertNil(Figure.sentence(rest, said: [.init(day: StudioDay.add(day, -2), sentence: "restDay.grist1")], today: day, by: .grist), "the topic rests as before")
        for p in Figure.Person.allCases {
            let evening = Figure.phrases(.shortNight, facts { $0.nightDelta = -90; $0.late = true }, by: p)
            XCTAssertEqual(evening.map(\.id), ["figure.shortNight.\(p.rawValue)2", "figure.shortNight.2"], "only what looks ahead")
            XCTAssertEqual(Figure.phrases(.race, facts { $0.raceIn = 7 }, by: p).map(\.id), ["figure.race.7"])
            XCTAssertEqual(Figure.phrases(.race, facts { $0.raceIn = 1 }, by: p).map(\.id), ["figure.race.1.\(p.rawValue)1", "figure.race.1"])
        }
        // The store keeps its sentence for the day.
        let store = try await WhoopStore.inMemory(), now = 1_786_948_200
        try await Figure.choose(.marv, store: store)
        let first = try await Figure.now(rest, store: store, today: day, now: now)
        XCTAssertEqual(first?.sentence?.english, "Rest day. I saved you a spot.")
        let again = try await Figure.now(rest, store: store, today: day, now: now + 9_000); XCTAssertEqual(again, first)
        let ill = try await Figure.now(facts { $0.quiet = true }, store: store, today: day, now: now); XCTAssertEqual(ill?.quiet, true)
    }

    func testARemarkOnlyUnderWhatItSaysAndNeverUnderBadNews() {
        for k in ["battery-low", "illness", "advice.safety", "advice.illness", "state.unwell", "advice.noNight", "stepGoal", "week-recap", "weightMilestone"] {
            XCTAssertNil(Figure.remark(k, by: .svea, on: day), k)
        }
        for p in Figure.Person.allCases {
            let all = Figure.remarks(by: p, on: day)
            XCTAssertTrue(all.keys.allSatisfy { MessageKinds.figureSays($0, warning: false) }); XCTAssertNotNil(all["workoutMoment"])
            XCTAssertNotEqual(all["advice.planned"], Figure.remark("advice.planned", by: p, on: StudioDay.add(day, 1)))
            for g in Figure.Remark.allCases { XCTAssertFalse(p.remarks(g).isEmpty); XCTAssertTrue(p.remarks(g).allSatisfy { $0.english.count <= 40 }, "\(p) \(g)") }
        }
        XCTAssertEqual(Set(Figure.Person.allCases.map { Figure.remark("bedtimeTarget", by: $0, on: day)?.english }).count, 3)
    }

    func testItIsOfferedAfterSevenNightsAndOnlyOnce() async throws {
        let store = try await WhoopStore.inMemory(), reader = StoreReader(store: store, activeDeviceId: "strap", registeredWhoopIds: ["strap"])
        func rows(_ n: Int) -> [DailyMetric] { (0..<n).map { DailyMetric(day: StudioDay.add(day, -$0), totalSleepMin: 430, efficiency: nil, deepMin: nil, remMin: nil, lightMin: nil, disturbances: nil, restingHr: nil, avgHrv: nil, recovery: nil, strain: nil, exerciseCount: nil) } }
        _ = try await store.upsertDailyMetrics(rows(6), deviceId: "strap-noop")
        let early = try await Figure.offerDue(reader: reader, today: day); XCTAssertFalse(early)
        _ = try await store.upsertDailyMetrics(rows(7), deviceId: "strap-noop")
        let due = try await Figure.offerDue(reader: reader, today: day); XCTAssertTrue(due)
        try await Figure.choose(nil, store: store)
        let again = try await Figure.offerDue(reader: reader, today: day); XCTAssertFalse(again)
    }

    func testWhatAnotherCardSaidStaysThere() async throws {
        let store = try await WhoopStore.inMemory(), now = 1_786_948_200
        try await Figure.setAnswer(.yes, store: store)
        await ConversationLedger.Book(store: store).ask(.init(id: "morningTalk.\(day)", kind: MomentumKind.morningTalk.rawValue, topic: "night", moment: .morning, channel: .card, sort: .task), today: day, now: now)
        let shown = try await Figure.now(facts { $0.nightDelta = -90 }, store: store, today: day, now: now + 60)
        XCTAssertEqual(shown, .init(pose: .sleepy))
    }

    func testNobodyIsSentOutHardOnTheWayBack() {
        let f = facts { $0.easing = true; $0.stance = .push; $0.raceIn = 1 }
        XCTAssertEqual(Figure.topics(f), []); XCTAssertEqual(Figure.pose(f), .calm)
        XCTAssertEqual(Figure.topics(facts { $0.stance = .push; $0.raceIn = 1 }), [.race, .ready])
        for d in Figure.raceWords.values { XCTAssertFalse(d.english.contains("legs"), "nobody knows whether there was any training") }
    }

    func testTheFactsKnowIllnessPausesAndTheWayBack() async throws {
        let store = try await WhoopStore.inMemory(), now = 1_786_948_200, utc = TimeZone(identifier: "UTC")!, today = WallClock.reading(1_786_948_200, timeZone: utc).day
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = utc
        let reader = StoreReader(store: store, activeDeviceId: "strap", registeredWhoopIds: ["strap"])
        func advice(_ change: (inout Figure.Advice) -> Void = { _ in }) -> Figure.Advice {
            var a = Figure.Advice(stance: .push, reason: nil, noCelebrations: false, stop: false, away: false, lightWeek: false); change(&a); return a
        }
        func read(_ a: Figure.Advice) async throws -> Figure.Facts { try await Figure.facts(reader: reader, advice: a, now: now, calendar: calendar, dismissedDetectedSpans: []) }
        for a in [advice { $0.reason = .illness }, advice { $0.stop = true }, advice { $0.away = true }, advice { $0.noCelebrations = true }] {
            let f = try await read(a); XCTAssertTrue(f.quiet); XCTAssertEqual(Figure.topics(f), [])
        }
        let plain = try await read(advice()); XCTAssertFalse(plain.quiet || plain.easing || plain.back)
        XCTAssertFalse(plain.planned)
        let routine = try await read(advice { $0.stance = .rest; $0.planned = true })
        XCTAssertTrue(routine.planned, "a routine of the plan's week is a session too"); XCTAssertEqual(Figure.topics(routine), [])
        let light = try await read(advice { $0.lightWeek = true }); XCTAssertTrue(light.easing)

        // Twelve days with an injured knee, back since yesterday, and a holiday planned for next month.
        _ = try await PlanPauseBook.set(PlanPause(id: "knee", reason: .injured, from: StudioDay.add(today, -13), back: StudioDay.add(today, -1), parts: [BodyCare.Part.allCases[0]]), store: store, today: today, now: now)
        _ = try await PlanPauseBook.set(PlanPause(id: "trip", reason: .travelling, from: StudioDay.add(today, 30), back: StudioDay.add(today, 40)), store: store, today: today, now: now)
        let back = try await read(advice())
        XCTAssertTrue(back.easing); XCTAssertTrue(back.back, "a planned holiday hides no welcome"); XCTAssertEqual(Figure.pose(back), .waving)
        XCTAssertEqual(Figure.topics(back), [.welcomeBack])
        _ = try await PlanPauseBook.set(PlanPause(id: "ill", reason: .ill, from: today, back: StudioDay.add(today, 5)), store: store, today: today, now: now)
        let ill = try await read(advice()); XCTAssertTrue(ill.quiet)
    }

    func testItWalksInAndOutInItsUsualClothes() {
        XCTAssertEqual(Figure.Person.grist.entering(nil), ["walkL", "halt"])
        XCTAssertEqual(Figure.Person.grist.leaving(nil), ["start", "walkR"])
    }

    /// After a session and in the evening nobody is sent to a hard one, and a race that was run is not wished well.
    func testItKnowsWhenTheDayIsOver() {
        for over in [facts { $0.trained = true }, facts { $0.late = true }] {
            var f = over; f.stance = .push
            XCTAssertEqual(Figure.topics(f), []); XCTAssertEqual(Figure.pose(f), .calm)
            f.raceIn = 0; XCTAssertEqual(Figure.topics(f), []); XCTAssertEqual(Figure.pose(f), .calm)
            f.raceIn = 1; XCTAssertEqual(Figure.topics(f), [.race], "tomorrow is still ahead")
        }
        XCTAssertEqual(Figure.topics(facts { $0.stance = .rest; $0.trained = true }), [])
        let evening = facts { $0.nightDelta = -90; $0.late = true }
        XCTAssertEqual(Figure.phrases(.shortNight, evening).map(\.id), ["figure.shortNight.2"], "no afternoon in the evening")
    }

    func testItDressesForTheMoment() {
        XCTAssertNil(Figure.outfit(.init()), "its usual clothes")
        XCTAssertEqual(Figure.outfit(facts { $0.morning = true; $0.planned = true }), .morning)
        XCTAssertEqual(Figure.outfit(facts { $0.planned = true; $0.stance = .rest }), .training, "a planned session stands")
        XCTAssertEqual(Figure.outfit(facts { $0.stance = .push }), .training)
        XCTAssertNil(Figure.outfit(facts { $0.stance = .push; $0.easing = true }), "nobody is sent out hard on the way back")
        XCTAssertNil(Figure.outfit(facts { $0.planned = true; $0.trained = true }), "done for today, the towel is put away")
        XCTAssertEqual(Figure.outfit(facts { $0.trained = true; $0.justTrained = true; $0.morning = true }), .after)
        XCTAssertEqual(Figure.outfit(facts { $0.late = true; $0.justTrained = true }), .after)
        XCTAssertEqual(Figure.outfit(facts { $0.late = true; $0.planned = true }), .night)
        XCTAssertEqual(Figure.outfit(facts { $0.stance = .rest }), .rest)
        XCTAssertEqual(Figure.outfit(facts { $0.quiet = true; $0.planned = true; $0.morning = true; $0.justTrained = true }), .rest, "with somebody ill it rests")
        XCTAssertEqual(Figure.outfit(facts { $0.quiet = true; $0.late = true }), .night)
        XCTAssertNil(Figure.outfit(facts { $0.newMedal = true; $0.morning = true }))
    }

    /// The clips show the usual clothes.
    func testAnOutfitHasNoWalk() {
        for p in Figure.Person.allCases { for o in Figure.Outfit.allCases {
            XCTAssertEqual(p.entering(o), []); XCTAssertEqual(p.leaving(o), [])
        } }
    }

    func testTheMorningIsTwoHoursFromGettingUp() {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!
        func morning(_ wake: Int, _ now: Int) -> Bool { Figure.isMorning(wakeMinute: wake, now: now * 60, calendar: c) }
        XCTAssertFalse(morning(420, 419)); XCTAssertTrue(morning(420, 420)); XCTAssertTrue(morning(420, 539)); XCTAssertFalse(morning(420, 540))
        XCTAssertTrue(morning(960, 1_000), "after a night shift")
    }

    func testTheEveningFollowsTheWearersBedtime() {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!
        func late(_ bed: Int, _ wake: Int, _ hour: Int, _ minute: Int = 0) -> Bool {
            Figure.isLate(SleepWindow(bedtimeMinute: bed * 60, wakeMinute: wake * 60, source: .measured), now: (hour * 60 + minute) * 60, calendar: c)
        }
        XCTAssertFalse(late(23, 7, 19, 59)); XCTAssertTrue(late(23, 7, 20)); XCTAssertTrue(late(23, 7, 1))
        XCTAssertFalse(late(23, 7, 5), "up early, the day is ahead")
        XCTAssertTrue(late(1, 9, 22)); XCTAssertFalse(late(1, 9, 21))
        XCTAssertTrue(late(8, 16, 6), "after a night shift"); XCTAssertFalse(late(8, 16, 17))
    }
}
