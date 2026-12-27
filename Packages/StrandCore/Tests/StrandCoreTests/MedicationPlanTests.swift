import XCTest
import WhoopStore
@testable import StrandCore

final class MedicationPlanTests: XCTestCase {
    private let berlin = TimeZone(identifier: "Europe/Berlin")!
    private let newYork = TimeZone(identifier: "America/New_York")!
    private let tokyo = TimeZone(identifier: "Asia/Tokyo")!

    private func at(_ day: String, _ hour: Int, _ minute: Int = 0, _ zone: TimeZone? = nil) -> Int {
        WallClock.moment(day: day, minute: hour * 60 + minute, timeZone: zone ?? berlin)!
    }
    private func med(_ id: String = "m", times: [Int], weekdays: [Int] = Array(1...7), start: String = "2026-01-01",
                     end: String? = nil, remind: Bool = true) -> Medication {
        Medication(id: id, name: "Secret \(id)", times: times, weekdays: weekdays, startDay: start, endDay: end, remind: remind, createdTs: 0)
    }
    private func taken(_ id: String = "m", _ day: String, _ minute: Int, _ state: String = "taken") -> MedicationDose {
        MedicationDose(medicationId: id, day: day, minute: minute, state: state, answeredTs: 1)
    }
    private func refusal<T>(_ result: Result<T, MedicationPlan.Refusal>) -> MedicationPlan.Refusal? {
        if case .failure(let r) = result { return r }
        return nil
    }

    // MARK: The clock

    func testTheWallClockAgreesWithFoundationOverYearsOfDays() {
        for zone in [berlin, newYork, tokyo, TimeZone(identifier: "Australia/Lord_Howe")!, TimeZone(identifier: "America/St_Johns")!] {
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = zone
            for step in stride(from: 0, to: 3 * 365 * 86_400, by: 86_400 + 5_400) {
                let ts = 1_767_225_600 + step
                let c = cal.dateComponents([.year, .month, .day, .hour, .minute, .weekday], from: Date(timeIntervalSince1970: TimeInterval(ts)))
                let r = WallClock.reading(ts, timeZone: zone)
                XCTAssertEqual(r.day, String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!))
                XCTAssertEqual(r.minute, c.hour! * 60 + c.minute!)
                XCTAssertEqual(WallClock.weekday(r.day), c.weekday)
                let back = WallClock.moment(day: r.day, minute: r.minute, timeZone: zone)
                XCTAssertTrue(back == ts || back == ts - 3600 || back == ts - 1800, "\(zone.identifier) \(r)")
            }
        }
        XCTAssertNil(WallClock.moment(day: "2026-02-30", minute: 0, timeZone: berlin))
        XCTAssertEqual(WallClock.shift("2028-02-28", by: 1), "2028-02-29")
        XCTAssertEqual(WallClock.shift("2026-01-01", by: -1), "2025-12-31")
    }

    func testAClockChangeMovesTheMomentAndNeitherDoublesNorLosesADose() {
        // Forward on 2027-03-28 at 02:00: 08:00 comes 23 hours after the day before, 02:30 does not exist and is 03:30.
        XCTAssertEqual(at("2027-03-28", 8) - at("2027-03-27", 8), 23 * 3600)
        XCTAssertEqual(at("2027-03-28", 2, 30), at("2027-03-28", 3, 30))
        // Back on 2026-10-25 at 03:00: 02:30 comes twice and means the first.
        XCTAssertEqual(at("2026-10-25", 2, 30) + 3600 + 1800, at("2026-10-25", 3))
        for (day, before) in [("2027-03-28", "2027-03-27"), ("2026-10-25", "2026-10-24")] {
            let m = med(times: [150, 480])
            let list = MedicationPlan.reminders(medications: [m], answers: [], now: at(before, 20), timeZone: berlin, days: 1)
            XCTAssertEqual(list.map(\.minute), [150, 480], day)
            XCTAssertEqual(list.map(\.day), [day, day])
        }
    }

    // MARK: What is planned and due

    func testADayListsItsDosesByTimeWithTheirState() {
        let a = med("a", times: [480, 1200]), b = med("b", times: [480], weekdays: [2])   // Mondays
        let monday = "2026-12-28", now = at(monday, 9)
        let doses = MedicationPlan.doses(on: monday, medications: [a, b], answers: [taken("a", monday, 480)], now: now, timeZone: berlin)
        XCTAssertEqual(doses.map(\.medicationId), ["a", "b", "a"])
        XCTAssertEqual(doses.map(\.state), [.taken, .open, .open])
        XCTAssertEqual(doses.map(\.isDue), [false, true, false])
        let tuesday = MedicationPlan.doses(on: "2026-12-29", medications: [a, b], answers: [], now: now, timeZone: berlin)
        XCTAssertEqual(tuesday.map(\.medicationId), ["a", "a"])
        XCTAssertTrue(MedicationPlan.doses(on: monday, medications: [med(times: [1], start: "2026-12-29")], answers: [], now: now, timeZone: berlin).isEmpty)
        XCTAssertTrue(MedicationPlan.doses(on: monday, medications: [med(times: [1], end: "2026-12-27")], answers: [], now: now, timeZone: berlin).isEmpty)
    }

    func testTheNextReminderGathersOneMomentAndSkipsWhatIsAnswered() {
        let day = "2026-12-28", now = at(day, 7)
        let meds = [med("a", times: [480, 1200]), med("b", times: [480]), med("quiet", times: [450], remind: false)]
        let next = MedicationPlan.next(medications: meds, answers: [], now: now, timeZone: berlin)
        XCTAssertEqual(next?.at, at(day, 8))
        XCTAssertEqual(next?.doses.map(\.medicationId), ["a", "b"])
        let early = MedicationPlan.next(medications: meds, answers: [taken("a", day, 480), taken("b", day, 480, "skipped")], now: now, timeZone: berlin)
        XCTAssertEqual(early?.at, at(day, 20))
        // At the moment itself the reminder has fired; it does not come a second time.
        XCTAssertEqual(MedicationPlan.next(medications: meds, answers: [], now: at(day, 8), timeZone: berlin)?.at, at(day, 20))
        XCTAssertNil(MedicationPlan.next(medications: [], answers: [], now: now, timeZone: berlin))
        let weekly = med(times: [480], weekdays: [2])
        XCTAssertEqual(MedicationPlan.next(medications: [weekly], answers: [], now: at(day, 9), timeZone: berlin)?.day, "2027-01-04")
    }

    func testATripAsksForNoDoseTwiceAndFollowsTheLocalClock() {
        let m = med(times: [480, 1200]), day = "2026-06-10"
        // Taken at 08:00 in Berlin; in New York the same day reads 04:00 on landing.
        let landed = at(day, 10)
        XCTAssertEqual(WallClock.reading(landed, timeZone: newYork).minute, 4 * 60)
        let west = MedicationPlan.next(medications: [m], answers: [taken(day, 480)], now: landed, timeZone: newYork)
        XCTAssertEqual(west?.at, at(day, 20, 0, newYork))
        // To the east the day jumps ahead, and the next dose is the next one on the new clock.
        let east = MedicationPlan.next(medications: [m], answers: [taken(day, 480)], now: at(day, 14), timeZone: tokyo)
        XCTAssertEqual(east?.at, at("2026-06-11", 8, 0, tokyo))
    }
    private func taken(_ day: String, _ minute: Int) -> MedicationDose { taken("m", day, minute) }

    // MARK: Changing the plan

    func testWhatIsEnteredIsChecked() throws {
        let now = at("2026-12-28", 15)
        func save(_ e: MedicationPlan.Entry) -> Result<Medication, MedicationPlan.Refusal> {
            MedicationPlan.save(e, now: now, timeZone: berlin)
        }
        XCTAssertEqual(refusal(save(.init(name: " ", times: [1]))), .nameMissing)
        XCTAssertEqual(refusal(save(.init(name: "x", times: [1440, -1]))), .timesMissing)
        XCTAssertEqual(refusal(save(.init(name: "x", times: [1], weekdays: [0, 8]))), .weekdaysMissing)
        XCTAssertEqual(refusal(save(.init(name: "x", times: [1], startDay: "2026-12-30", endDay: "2026-12-29"))), .dates)
        XCTAssertEqual(refusal(save(.init(name: "x", times: [1], startDay: "soon"))), .dates)
        let m = try save(.init(name: " x ", note: " ", times: [1200, 480, 480], weekdays: [7, 1])).get()
        XCTAssertEqual(m.name, "x")
        XCTAssertNil(m.note)
        XCTAssertEqual(m.times, [480, 1200])
        XCTAssertEqual(m.weekdays, [1, 7])
        XCTAssertEqual(m.startDay, "2026-12-28")
    }

    func testATimeThatHadPassedWhenThePlanWasEnteredIsNotMissed() throws {
        let day = "2026-12-28", now = at(day, 15)
        let m = try MedicationPlan.save(.init(name: "x", times: [480, 1200], startDay: "2026-12-01"), now: now, timeZone: berlin).get()
        func open(_ day: String) -> [Int] {
            MedicationPlan.doses(on: day, medications: [m], answers: [], now: now, timeZone: berlin).map(\.minute)
        }
        XCTAssertEqual(open(day), [1200])
        XCTAssertEqual(open("2026-12-27"), [], "the days before the list was kept are not open doses")
        XCTAssertEqual(open("2026-12-29"), [480, 1200])
    }

    func testMovingADoseAlreadyTakenTodayDoesNotAskForItAgain() throws {
        let day = "2026-12-28", now = at(day, 8, 30)
        let old = med(times: [480, 1200])
        var answers = [taken("m", day, 480), taken("m", "2026-12-27", 480)]
        let moved = try MedicationPlan.save(.init(name: "x", times: [540, 1260]), existing: old, now: now, timeZone: berlin).get()
        answers += MedicationPlan.marks(from: old, to: moved, answers: answers, now: now, timeZone: berlin)
        XCTAssertEqual(moved.id, "m")
        XCTAssertEqual(moved.startDay, "2026-01-01")
        let today = MedicationPlan.doses(on: day, medications: [moved], answers: answers, now: now, timeZone: berlin)
        XCTAssertEqual(today.map(\.minute), [480, 1260])
        XCTAssertEqual(today.map(\.state), [.taken, .open])
        XCTAssertEqual(MedicationPlan.next(medications: [moved], answers: answers, now: now, timeZone: berlin)?.minute, 1260)
        // The day before keeps its answer and gets no new open dose.
        XCTAssertEqual(MedicationPlan.doses(on: "2026-12-27", medications: [moved], answers: answers, now: now, timeZone: berlin).map(\.minute), [480])
        // Later in the day the first new time is past, and the evening dose still comes.
        let late = try MedicationPlan.save(.init(name: "x", times: [540, 1260]), existing: old, now: at(day, 15), timeZone: berlin).get()
        XCTAssertEqual(MedicationPlan.next(medications: [late], answers: answers, now: at(day, 15), timeZone: berlin)?.minute, 1260)
        // A new name alone leaves the plan as it is.
        let renamed = try MedicationPlan.save(.init(name: "y", times: [480, 1200]), existing: old, now: now, timeZone: berlin).get()
        XCTAssertEqual(renamed.planSince, old.planSince)
    }

    func testTakingATimeOffThePlanLeavesTheDosesStillToCome() async throws {
        let day = "2026-12-28", now = at(day, 12)
        let old = med(times: [480, 1200]), answers = [taken("m", day, 480)]
        let changed = try MedicationPlan.save(.init(name: "x", times: [1200]), existing: old, now: now, timeZone: berlin).get()
        let today = MedicationPlan.doses(on: day, medications: [changed], answers: answers, now: now, timeZone: berlin)
        XCTAssertEqual(today.map(\.minute), [480, 1200])
        XCTAssertEqual(today.map(\.state), [.taken, .open])
        XCTAssertEqual(MedicationPlan.next(medications: [changed], answers: answers, now: now, timeZone: berlin)?.at, at(day, 20))
        XCTAssertNil(refusal(MedicationPlan.answer(.taken, medication: changed, day: day, minute: 1200, answers: answers, now: now, timeZone: berlin)))
    }

    /// Every change of a day with 08:00 and 20:00, as both phones make it: what the list says afterwards, and what is next.
    func testWhatAChangeOfThePlanLeavesOfTheDay() async throws {
        let day = "2026-12-28"
        func list(answer: MedicationPlan.Answer?, times: [Int], at hour: Int, then: [Int]? = nil, reopen: Bool = false) async throws -> (doses: [String], next: Int?) {
            let store = try await WhoopStore.inMemory()
            func doses(_ now: Int) async throws -> [MedicationPlan.Dose] {
                MedicationPlan.doses(on: day, medications: try await store.medications(), answers: try await store.medicationDoses(from: day, to: day), now: now, timeZone: berlin)
            }
            let m = try await MedicationPlan.save(.init(name: "x", times: [480, 1200], startDay: "2026-12-01"), store: store, now: at("2026-12-20", 7), timeZone: berlin)
            if let answer { try await store.saveMedicationDoses([try MedicationPlan.answer(answer, medication: m, day: day, minute: 480, answers: [], now: at(day, 8, 1), timeZone: berlin).get()]) }
            var now = at(day, hour)
            for t in [times] + (then.map { [$0] } ?? []) {
                _ = try await MedicationPlan.save(.init(name: "x", times: t, startDay: "2026-12-01"), id: m.id, store: store, now: now, timeZone: berlin)
                now += 60
            }
            if reopen { try await MedicationPlan.reopen(medicationId: m.id, day: day, minute: 480, store: store, now: now) }
            let next = try await MedicationPlan.reminders(store: store, now: now, timeZone: berlin).first
            return (try await doses(now).map { "\($0.minute) \($0.state.rawValue)" }, next.map { $0.day == day ? $0.minute : nil } ?? nil)
        }
        // 08:00 taken off the plan after it was answered.
        var r = try await list(answer: .taken, times: [1200], at: 12)
        XCTAssertEqual(r.doses, ["480 taken", "1200 open"]); XCTAssertEqual(r.next, 1200)
        // 08:00 moved to 09:00 before nine: the same dose, not asked for again.
        r = try await list(answer: .taken, times: [540, 1200], at: 8)
        XCTAssertEqual(r.doses, ["480 taken", "1200 open"]); XCTAssertEqual(r.next, 1200)
        // The same with one more change, and with the answer taken back: then nine o'clock is asked for.
        r = try await list(answer: .taken, times: [540, 1200], at: 8, then: [570, 1200])
        XCTAssertEqual(r.doses, ["480 taken", "1200 open"])
        r = try await list(answer: .taken, times: [540, 1200], at: 8, reopen: true)
        XCTAssertEqual(r.doses, ["540 open", "1200 open"]); XCTAssertEqual(r.next, 540)
        // Only the evening changed: the open dose of the morning stays on the list.
        r = try await list(answer: nil, times: [480, 1260], at: 12)
        XCTAssertEqual(r.doses, ["480 open", "1260 open"]); XCTAssertEqual(r.next, 1260)
        r = try await list(answer: .skipped, times: [480, 1260], at: 12, reopen: true)
        XCTAssertEqual(r.doses, ["480 open", "1260 open"], "an answer taken back after the change")
        // A dose more is a dose more, and one from the morning to the evening is asked for again.
        r = try await list(answer: .taken, times: [480, 780, 1200], at: 12)
        XCTAssertEqual(r.doses, ["480 taken", "780 open", "1200 open"])
        r = try await list(answer: .taken, times: [1080, 1200], at: 12)
        XCTAssertEqual(r.doses, ["480 taken", "1080 open", "1200 open"])
        // A new time that had passed was never asked for.
        r = try await list(answer: nil, times: [420, 480, 1200], at: 12)
        XCTAssertEqual(r.doses, ["480 open", "1200 open"])
    }

    func testOnlyListedDosesOfTodayAndBeforeCanBeAnswered() {
        let m = med(times: [480]), now = at("2026-12-28", 7)
        func answer(_ day: String, _ minute: Int) -> Result<MedicationDose, MedicationPlan.Refusal> {
            MedicationPlan.answer(.taken, medication: m, day: day, minute: minute, answers: [], now: now, timeZone: berlin)
        }
        XCTAssertNil(refusal(answer("2026-12-28", 480)), "ahead of its time on the day itself")
        XCTAssertNil(refusal(answer("2026-12-20", 480)))
        XCTAssertEqual(refusal(answer("2026-12-28", 481)), .notPlanned)
        XCTAssertEqual(refusal(answer("2026-12-29", 480)), .notPlanned)
    }

    // MARK: Words

    /// An open dose an hour after its time gets the one line that sends to the leaflet, and no answered one does.
    func testALateDoseSendsToTheLeafletAndAdvisesNothing() {
        func dose(_ state: MedicationPlan.DoseState, isDue: Bool, at: Int) -> MedicationPlan.Dose {
            .init(medicationId: "a", name: "A", day: "2026-12-28", minute: 480, at: at, state: state, isDue: isDue, answeredTs: nil)
        }
        XCTAssertNil(MedicationText.late([dose(.open, isDue: true, at: 0)], now: MedicationText.lateAfter - 1))
        XCTAssertNil(MedicationText.late([dose(.taken, isDue: false, at: 0), dose(.skipped, isDue: false, at: 0)], now: 9_999))
        let said = MedicationText.late([dose(.taken, isDue: false, at: 0), dose(.open, isDue: true, at: 0)], now: MedicationText.lateAfter)
        XCTAssertTrue(said?.english.contains("leaflet") == true)
        XCTAssertFalse(said?.english.lowercased().contains("double") == true)
    }

    func testNoWordOutsideTheAppSaysWhatItIsAbout() {
        for count in 1...3 {
            let words = MedicationText.reminder(count: count)
            let text = (words.title.english + words.body.english).lowercased()
            for secret in ["secret", "medic", "dose", "pill", "take"] { XCTAssertFalse(text.contains(secret), text) }
        }
        XCTAssertEqual(MedicationText.reminder(count: 2).body.english, "2 entries on your list are due.")
    }
}
