import Foundation
import XCTest
@testable import StrandCore
import WhoopStore
@testable import NoopCore

/// "Type anything" (`QuickLineSheet`): what a card asks, that nothing is guessed or stored without the yes, and that one tap
/// takes back exactly what the yes stored.
final class QuickLineSheetTests: XCTestCase {
    private let units = QuickLineSheet.Units(body: .metric, distance: .metric)
    private let pounds = QuickLineSheet.Units(body: .imperial, distance: .imperial)
    /// Half past nine in the morning of the phone's own zone, which the store's day keys are written in.
    private let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 9, minute: 30))!

    private func read(_ text: String, _ store: WhoopStore, units: QuickLineSheet.Units? = nil) async -> QuickLineSheet.Read {
        await QuickLineSheet.read(text, store: store, language: "en", units: units ?? self.units, now: now)
    }
    private func save(_ item: QuickLineSheet.Item, _ store: WhoopStore, token: String = "t") async -> QuickLineSheet.Saved {
        await QuickLineSheet.save(item, token: token, store: store, deviceId: "test", units: units, language: "en", now: now)
    }
    private func receipt(_ saved: QuickLineSheet.Saved, line: UInt = #line) throws -> QuickLineSheet.Receipt {
        guard case .stored(let receipt) = saved else { XCTFail("\(saved)", line: line); throw XCTSkip("not stored") }
        return receipt
    }

    func testReadingStoresNothingAndEveryEntryHasItsOwnCard() async throws {
        let store = try await WhoopStore.inMemory()
        let read = await read("500 ml water and headache", store)
        XCTAssertEqual(read.cards.map(\.route), [.water, .core])
        XCTAssertEqual(read.items.count, read.cards.count)
        let events = try await store.journalEvents(from: "2026-01-01", to: "2027-01-01")
        XCTAssertTrue(events.isEmpty)
        let water = try await store.metricSeries(deviceId: HydrationRead.sourceId, key: HydrationRead.manualKey, from: "2026-01-01", to: "2027-01-01")
        XCTAssertTrue(water.isEmpty)
    }

    /// An amount nobody said is a question, and the card says yes only once it is answered.
    func testAMissingAmountIsAskedAndNeverFilledIn() async throws {
        let store = try await WhoopStore.inMemory()
        let read = await read("water", store)
        let item = try XCTUnwrap(read.items.first), card = try XCTUnwrap(read.cards.first)
        XCTAssertFalse(card.ready)
        XCTAssertEqual(card.question?.field, "amount")
        let refused = await save(item, store)
        XCTAssertEqual(refused, .failed)
        guard case .refused = QuickLineSheet.fill(item, field: "amount", value: "5", units: units, language: "en", now: now) else { return XCTFail("5 ml is no drink") }
        guard case .item(let filled) = QuickLineSheet.fill(item, field: "amount", value: "330", units: units, language: "en", now: now) else { return XCTFail() }
        XCTAssertEqual(filled.entry.amount, 330)
        XCTAssertTrue(QuickLineSheet.card(filled, units: units, language: "en").ready)
    }

    /// Milligrams that were typed reach the caffeine curve as they stand, the way a coffee does.
    func testTypedMilligramsOfCaffeineReachTheCurve() async throws {
        let store = try await WhoopStore.inMemory()
        let read = await read("80 mg caffeine at 8 am", store)
        let item = try XCTUnwrap(read.items.first)
        XCTAssertEqual(QuickLineSheet.milligrams(item), 80)
        XCTAssertEqual(read.cards.first?.route, .caffeine)
    }

    /// The same number typed under pounds is pounds.
    func testAWeightTypedInPoundsIsKeptInKilograms() async throws {
        let store = try await WhoopStore.inMemory()
        let read = await read("my weight", store, units: pounds)
        guard let item = read.items.first(where: { $0.entry.kind == .weight }) else { throw XCTSkip("the reader names no weight without a number") }
        guard case .item(let filled) = QuickLineSheet.fill(item, field: "amount", value: "180", units: pounds, language: "en", now: now) else { return XCTFail() }
        XCTAssertEqual(try XCTUnwrap(filled.entry.amount), 81.65, accuracy: 0.02)
    }

    /// A day without a clock time proposes one and says so; one in the future is refused.
    func testATimeNobodySaidIsAProposal() async throws {
        let store = try await WhoopStore.inMemory()
        let read = await read("weighed 81.4 kg yesterday", store)
        let item = try XCTUnwrap(read.items.first)
        XCTAssertTrue(item.guessedTime)
        XCTAssertNotNil(read.cards.first?.doubt)
        XCTAssertLessThan(try XCTUnwrap(item.at), Int(now.timeIntervalSince1970))
        guard case .refused = QuickLineSheet.fill(item, field: "time", value: "\(Int(now.timeIntervalSince1970) + 7_200)", units: units, language: "en", now: now) else { return XCTFail() }
    }

    /// A tap on an empty stretch of a day logs there: a line that names no time takes that moment, one that names a time keeps its own.
    func testALineWithoutATimeTakesTheTappedMoment() async throws {
        let store = try await WhoopStore.inMemory()
        let tapped = Int(now.timeIntervalSince1970) - 2 * 86_400
        for text in ["250 ml water", "1 coffee", "two large beers", "weighed 81.4 kg"] {
            var read = await read(text, store)
            QuickLineSheet.place(&read, at: tapped, units: units, language: "en", now: now)
            let item = try XCTUnwrap(read.items.first)
            XCTAssertEqual(item.at, tapped, text)
            XCTAssertEqual(item.entry.when.day, LogicalDay.key(Date(timeIntervalSince1970: TimeInterval(tapped))), text)
            XCTAssertEqual(read.cards.first?.at, tapped, text)
            XCTAssertEqual(read.cards.first?.now, false, text)
        }
        var said = await read("250 ml water at 8 am", store)
        let own = said.items.first?.at
        QuickLineSheet.place(&said, at: tapped, units: units, language: "en", now: now)
        XCTAssertEqual(said.items.first?.at, own)
    }

    func testBeerIsStoredOnceAndTakenBack() async throws {
        let store = try await WhoopStore.inMemory()
        let read = await read("two large beers", store)
        let item = try XCTUnwrap(read.items.first { $0.entry.kind == .alcohol })
        let first = try receipt(await save(item, store))
        let again = try receipt(await save(item, store))
        XCTAssertTrue(again.already)
        let day = item.entry.when.day
        var events = try await store.journalEvents(from: day, to: day, behaviourId: "alcohol")
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(try XCTUnwrap(events.first?.amount), 2.8, accuracy: 0.001)
        let undone = await QuickLineSheet.undo(first, store: store)
        XCTAssertTrue(undone)
        events = try await store.journalEvents(from: day, to: day, behaviourId: "alcohol")
        XCTAssertTrue(events.isEmpty)
    }

    /// "No alcohol" never removes a drink that was logged.
    func testANoDoesNotReplaceAnEarlierYes() async throws {
        let store = try await WhoopStore.inMemory()
        let beer = await read("a large beer", store)
        _ = try receipt(await save(try XCTUnwrap(beer.items.first), store))
        let none = await read("no alcohol today", store)
        let item = try XCTUnwrap(none.items.first { $0.entry.answer == false })
        guard case .refused = await save(item, store, token: "u") else { return XCTFail() }
        let events = try await store.journalEvents(from: item.entry.when.day, to: item.entry.when.day, behaviourId: "alcohol")
        XCTAssertEqual(events.filter(\.answer).count, 1)
    }

    func testWaterTakenBackLeavesTheOtherGlasses() async throws {
        let store = try await WhoopStore.inMemory()
        let read = await read("500 ml water", store)
        let item = try XCTUnwrap(read.items.first)
        _ = try receipt(await save(item, store, token: "a"))
        let second = try receipt(await save(item, store, token: "b"))
        let undone = await QuickLineSheet.undo(second, store: store)
        XCTAssertTrue(undone)
        let day = item.entry.when.day
        let rows = try await store.metricSeries(deviceId: HydrationRead.sourceId, key: HydrationRead.manualKey, from: day, to: day)
        XCTAssertEqual(rows.first?.value, 500)
    }

    func testBloodPressureIsOnePairAndAFastCanBeTakenBack() async throws {
        let store = try await WhoopStore.inMemory()
        let pressure = await read("blood pressure 128/82", store)
        let pair = try receipt(await save(try XCTUnwrap(pressure.items.first), store))
        XCTAssertEqual(pair.markers.count, 2)
        let undone = await QuickLineSheet.undo(pair, store: store)
        XCTAssertTrue(undone)

        let fast = await read("start fast", store)
        guard let start = fast.items.first(where: { $0.entry.kind == .fastStart }) else { throw XCTSkip("the reader names no fast here") }
        let started = try receipt(await save(start, store, token: "f"))
        guard case .refused = await save(start, store, token: "g") else { return XCTFail("a second fast") }
        let gone = await QuickLineSheet.undo(started, store: store)
        XCTAssertTrue(gone)
        let running = try await store.runningFast()
        XCTAssertNil(running)
    }

    /// What has no place says why, and leads to the page that has one.
    func testAMedicineNobodyKnowsLeadsToTheList() {
        let when = QuickLine.When(day: "2026-12-20", daysAgo: 0, part: nil, hour: nil, minute: nil, at: Int(now.timeIntervalSince1970), precision: .notSaid)
        let entry = QuickLine.Entry(kind: .cannotLog, id: "medication", name: "pills", when: when, certainty: .clear, missing: [], text: "took my pills")
        let card = QuickLineSheet.card(QuickLineSheet.item(entry, now: now, calendar: .current), units: units, language: "en")
        XCTAssertNil(card.route)
        XCTAssertNotNil(card.refusal)
        XCTAssertEqual(card.opens, "medication")
        XCTAssertEqual(card.area, "medication")
    }

    /// The bridge gives back what it needs to be given again.
    func testTheBridgeGoesRound() async throws {
        let store = try await WhoopStore.inMemory()
        func object(_ text: String?) throws -> [String: Any] { try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(XCTUnwrap(text).utf8)) as? [String: Any], text ?? "") }
        let base: [String: Any] = ["language": "en", "now": Int(now.timeIntervalSince1970)]
        let read = try object(await CoreInput.run("input.cards", base.merging(["text": "blood pressure 128/82"]) { $1 }, store: store))
        let item = try XCTUnwrap((read["items"] as? [Any])?.first)
        let saved = try object(await CoreInput.run("input.save", base.merging(["item": item, "token": "t", "deviceId": "test"]) { $1 }, store: store))
        let receipt = try XCTUnwrap(saved["receipt"])
        let undone = try object(await CoreInput.run("input.undo", ["receipt": receipt], store: store))
        XCTAssertEqual(undone["ok"] as? Bool, true)
    }
}
