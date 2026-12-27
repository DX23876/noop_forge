import XCTest
import WhoopStore
@testable import StrandCore

final class MedicationJournalTests: XCTestCase {
    private let zone = TimeZone(identifier: "Europe/Berlin")!
    private let today = "2026-12-20"
    private func at(_ day: String, _ hour: Int, _ minute: Int = 0) -> Int { WallClock.moment(day: day, minute: hour * 60 + minute, timeZone: zone)! }
    private var now: Int { at(today, 12) }
    private func reader(_ s: WhoopStore) -> StoreReader { StoreReader(store: s, activeDeviceId: "my-whoop", registeredWhoopIds: []) }

    /// Ibuprofen on nine days around eight in the morning, 400 mg, entered by the wearer.
    private func logged(_ store: WhoopStore, minutes: [Int] = [0, 5, -10, 15, 0, 20, -5, 10, 0], id: String = "ibuprofen") async throws {
        try await store.upsertJournalEvents(minutes.enumerated().map { i, m in
            let day = WallClock.shift(today, by: -1 - i), ts = at(day, 8) + m * 60
            return JournalEvent(id: "e\(id)\(i)", behaviourId: id, day: day, ts: ts, amount: 400, unit: "mg", answer: true, createdTs: ts, updatedTs: ts)
        })
    }
    private func entry(_ name: String = "Ibuprofen", times: [Int] = [480]) -> MedicationPlan.Entry { .init(name: name, times: times) }
    private func medicine(_ store: WhoopStore) async throws -> String {
        let found = await JournalBook.entries(reader: reader(store), today: today, languageTag: "en").first { $0.category == "medication" }
        return try XCTUnwrap(found).id
    }

    func testAMedicineOfTheJournalIsOfferedOnceWithTheTimeItWasLoggedAt() async throws {
        let store = try await WhoopStore.inMemory(), id = try await medicine(store)
        var o = try await MedicationJournal.toTake(reader: reader(store), languageTag: "en", now: now, timeZone: zone)
        XCTAssertTrue(o.items.isEmpty); XCTAssertFalse(o.offer, "nothing logged, nothing to offer")
        try await logged(store, id: id)
        o = try await MedicationJournal.toTake(reader: reader(store), languageTag: "en", now: now, timeZone: zone)
        XCTAssertTrue(o.offer)
        XCTAssertEqual(o.items.map(\.behaviourId), [id])
        XCTAssertEqual(o.items[0].days, 9)
        XCTAssertEqual(try XCTUnwrap(o.items[0].minute), 480, accuracy: 10)
        XCTAssertEqual(o.items[0].amountText, "400 mg")

        try await OfferAnswers.set(.no, for: .medicationJournal, store: store, now: now)
        o = try await MedicationJournal.toTake(reader: reader(store), languageTag: "en", now: now, timeZone: zone)
        XCTAssertFalse(o.offer, "asked once"); XCTAssertEqual(o.items.count, 1, "still to be found in the list")
    }

    /// Vitamin D in the medication list and as a supplement: asked for there alone, counted once, gone with the tick.
    func testASupplementOnTheListIsAskedForOnceAndCountsOnce() async throws {
        let store = try await WhoopStore.inMemory()
        let when = Date(timeIntervalSince1970: TimeInterval(now))
        let kept = await FoodSupplements.save(store: store, id: nil, name: "Vitamin D3", doseLabel: nil, perDose: ["vitamin_d_ug": 25], now: when)
        let product = try XCTUnwrap(kept)
        await FoodSupplements.save(store: store, id: nil, name: "Zink", doseLabel: nil, perDose: ["zinc_mg": 10], now: when)
        let m = try await MedicationPlan.save(entry("vitamin d3 1000 IE"), store: store, now: at("2026-12-19", 12), timeZone: zone)
        var rows = await FoodSupplements.day(store: store, today)
        XCTAssertEqual(rows.filter(\.onMedicationList).map(\.id), [product.id])
        XCTAssertFalse(FoodSupplements.offersAll(rows), "one is open here, the other is ticked in the list")
        let all = await FoodSupplements.takeAll(store: store, day: today, now: when)
        XCTAssertEqual(all.map(\.name), ["Zink"])

        let tick = MedicationJournal.Tick(medicationId: m.id, day: today, minute: 480)
        for _ in 0..<2 { _ = try await MedicationJournal.answer(.taken, [tick], store: store, now: now, timeZone: zone) }
        rows = await FoodSupplements.day(store: store, today)
        XCTAssertEqual(rows.first { $0.id == product.id }?.doses, 1, "a second tap counts nothing twice")
        let page = await FoodSupplements.entries(store: store, from: today, to: today)
        XCTAssertEqual(page.count, 2)
        let coach = await FoodSupplements.entries(store: store, from: today, to: today, forCoach: true)
        XCTAssertEqual(coach.map(\.name), ["Zink"], "the medication list never reaches the coach")
        let board = await QuickLog.board(reader: reader(store), languageTag: "en", water: nil, now: when)
        XCTAssertFalse(board.items.contains { ["vitamin_d", "zinc"].contains($0.id) }, "both are marked elsewhere")

        _ = try await MedicationJournal.answer(nil, [tick], store: store, now: now, timeZone: zone)
        rows = await FoodSupplements.day(store: store, today)
        XCTAssertEqual(rows.first { $0.id == product.id }?.doses, 0)
    }

    func testAStrengthIsNoPartOfTheName() {
        XCTAssertEqual(FoodSupplements.plainName(" Vitamin D3 1000 IU"), "vitamin d3")
        XCTAssertEqual(FoodSupplements.plainName("Magnesium 400mg abends"), "magnesium")
        XCTAssertNotEqual(FoodSupplements.plainName("Vitamin B12"), FoodSupplements.plainName("Vitamin B6"))
    }

    func testTheUsualTimeIsLeftOpenWhenItVaries() {
        XCTAssertNil(MedicationJournal.usual([480, 485]))
        XCTAssertNil(MedicationJournal.usual([60, 400, 800, 1_200]))
        XCTAssertEqual(MedicationJournal.usual([1_435, 5, 10, 0]), 0, "around midnight")
        XCTAssertEqual(MedicationJournal.usual([1_262, 1_270, 1_255, 300]), 1_260)
    }

    func testTakenOverItIsAskedForOnceAndTheOldEntriesStay() async throws {
        let store = try await WhoopStore.inMemory(), id = try await medicine(store)
        try await logged(store, id: id)
        let noon = Date(timeIntervalSince1970: TimeInterval(now))
        var board = await QuickLog.board(reader: reader(store), languageTag: "en", water: nil, now: noon)
        XCTAssertTrue(board.items.contains { $0.id == id })
        let link = MedicationJournal.Link(behaviourId: id, amount: 400, unit: "mg")
        let m = try await MedicationJournal.take(link, as: entry(), store: store, now: now, timeZone: zone)
        let again = try await MedicationJournal.take(link, as: entry("Twice"), store: store, now: now, timeZone: zone)
        XCTAssertEqual(m, again, "a second tap adds nothing")
        let all = try await store.medications()
        XCTAssertEqual(all.count, 1)
        board = await QuickLog.board(reader: reader(store), languageTag: "en", water: nil, now: noon)
        XCTAssertFalse(board.items.contains { $0.id == id })
        let events = try await store.journalEvents(from: "2026-01-01", to: today)
        XCTAssertEqual(events.count, 9, "nothing is deleted")
        let o = try await MedicationJournal.toTake(reader: reader(store), languageTag: "en", now: now, timeZone: zone)
        XCTAssertTrue(o.items.isEmpty)
        // Out of the list again, the journal asks again.
        _ = try await store.deleteMedication(id: m.id)
        board = await QuickLog.board(reader: reader(store), languageTag: "en", water: nil, now: noon)
        XCTAssertTrue(board.items.contains { $0.id == id })
    }

    func testATickWritesTheMarkAndTakingItBackRemovesIt() async throws {
        let store = try await WhoopStore.inMemory(), id = try await medicine(store)
        let started = at("2026-12-10", 7)
        let m = try await MedicationJournal.take(.init(behaviourId: id, amount: 400, unit: "mg"), as: entry(times: [480, 60]), store: store, now: started, timeZone: zone)
        func marks() async throws -> [JournalEvent] { try await store.journalEvents(from: "2026-12-01", to: "2026-12-31") }
        let tick = MedicationJournal.Tick(medicationId: m.id, day: today, minute: 480)
        // Ticked four hours late: the dose counts for its own time.
        for _ in 0..<2 {
            let n = try await MedicationJournal.answer(.taken, [tick], store: store, now: now, timeZone: zone)
            XCTAssertEqual(n, 1)
        }
        var all = try await marks()
        XCTAssertEqual(all.count, 1)
        XCTAssertEqual(all[0].behaviourId, id); XCTAssertEqual(all[0].day, today); XCTAssertEqual(all[0].ts, at(today, 8)); XCTAssertEqual(all[0].amount, 400)
        XCTAssertTrue(JournalObservations.isWearer(all[0].source), "the wearer said so, so it counts like an own entry")

        _ = try await MedicationJournal.answer(.skipped, [tick], store: store, now: now, timeZone: zone)
        all = try await marks(); XCTAssertTrue(all.isEmpty, "skipped is not taken")
        _ = try await MedicationJournal.answer(.taken, [tick], store: store, now: now, timeZone: zone)
        _ = try await MedicationJournal.answer(nil, [tick], store: store, now: now, timeZone: zone)
        all = try await marks(); XCTAssertTrue(all.isEmpty)
        let doses = try await store.medicationDoses(from: today, to: today)
        XCTAssertTrue(doses.allSatisfy { $0.state != "taken" })

        // One in the morning belongs to the evening before, as everything in the journal.
        _ = try await MedicationJournal.answer(.taken, [.init(medicationId: m.id, day: today, minute: 60)], store: store, now: now, timeZone: zone)
        all = try await marks(); XCTAssertEqual(all.map(\.day), ["2026-12-19"])
    }

    func testAMedicationWithoutAJournalEntryWritesNoMark() async throws {
        let store = try await WhoopStore.inMemory()
        let m = try await MedicationPlan.save(entry(), store: store, now: at("2026-12-10", 7), timeZone: zone)
        let n = try await MedicationJournal.answer(.taken, [.init(medicationId: m.id, day: today, minute: 480), .init(medicationId: m.id, day: today, minute: 481)], store: store, now: now, timeZone: zone)
        XCTAssertEqual(n, 1, "only what is planned")
        let events = try await store.journalEvents(from: "2026-01-01", to: "2026-12-31")
        XCTAssertTrue(events.isEmpty)
    }

    func testAnEndedMedicationIsLoggedInTheJournalAgain() async throws {
        let store = try await WhoopStore.inMemory(), id = try await medicine(store)
        var e = entry(); e.startDay = "2026-12-10"; e.endDay = "2026-12-15"
        _ = try await MedicationJournal.take(.init(behaviourId: id), as: e, store: store, now: at("2026-12-10", 7), timeZone: zone)
        let during = try await MedicationJournal.covered(on: "2026-12-15", store: store), after = try await MedicationJournal.covered(on: "2026-12-16", store: store)
        XCTAssertEqual(during, [id]); XCTAssertTrue(after.isEmpty)
    }

    func testMarksStayAndCanBeEditedOnceTheMedicationIsGone() async throws {
        let store = try await WhoopStore.inMemory(), id = try await medicine(store)
        var e = entry(); e.startDay = "2026-12-10"
        let m = try await MedicationJournal.take(.init(behaviourId: id), as: e, store: store, now: at("2026-12-10", 7), timeZone: zone)
        _ = try await MedicationJournal.answer(.taken, [.init(medicationId: m.id, day: today, minute: 480)], store: store, now: now, timeZone: zone)
        let before = try await store.journalEvents(from: today, to: today, behaviourId: id).filter { $0.source == JournalEvent.Source.medicationPlan }
        XCTAssertEqual(before.count, 1)
        let gone = try await MedicationJournal.delete(m.id, store: store, now: now); XCTAssertTrue(gone)
        let after = try await store.journalEvents(ids: before.map(\.id))
        XCTAssertEqual(after.map(\.source), [JournalEvent.Source.manual])
        let links = try await store.raceRecords(.medicationLink); XCTAssertTrue(links.isEmpty)
        let covered = try await MedicationJournal.covered(on: today, store: store); XCTAssertTrue(covered.isEmpty)
    }

    func testAMedicineOfTheListIsLeftOutOfTheJournalPageAndOfHabitGoals() async throws {
        let store = try await WhoopStore.inMemory(), id = try await medicine(store)
        try await store.upsertJournalBehaviourSettings([.init(id: id, active: true, updatedTs: now)])
        func asks() async -> Bool {
            let page = await JournalBook.dayPage(reader: reader(store), day: today, today: today, languageTag: "en")
            return (page.mostlySame + page.groups.flatMap(\.rows)).contains { $0.id == id }
        }
        func habit() async -> Bool {
            await JournalBook.entries(reader: reader(store), today: today, languageTag: "en").first { $0.id == id }?.canBeHabit == true
        }
        var asked = await asks(), counts = await habit()
        XCTAssertTrue(asked); XCTAssertTrue(counts)
        _ = try await MedicationJournal.take(.init(behaviourId: id), as: entry(), store: store, now: now, timeZone: zone)
        asked = await asks(); counts = await habit()
        XCTAssertFalse(asked, "ticked in the list, not asked for again"); XCTAssertFalse(counts, "the coach reads the names of goals")

        // Switched off, the journal asks again and nothing is reminded of; the coach still hears no name.
        try await MedicationPlan.setOn(false, store: store)
        asked = await asks(); counts = await habit()
        let quiet = try await MedicationPlan.reminders(store: store, now: now, timeZone: zone)
        XCTAssertTrue(asked); XCTAssertFalse(counts); XCTAssertTrue(quiet.isEmpty)
        try await MedicationPlan.setOn(true, store: store)
        let back = try await MedicationPlan.reminders(store: store, now: now, timeZone: zone)
        asked = await asks()
        XCTAssertFalse(asked); XCTAssertFalse(back.isEmpty)
    }
}
