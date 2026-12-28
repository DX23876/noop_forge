import XCTest
@testable import StrandCore
import WhoopStore

/// The log arranged by day answers exactly what the plain functions answer over the whole log, and the badges of a
/// long log no longer cost its square.
final class FoodDayIndexTests: XCTestCase {
    private let calendar = FoodBadges.isoCalendar
    private let foods = ["bls:G000000", "bls:F000000", "bls:B000000", "own:1", "recipe:2"]

    /// A log with gaps, thin days and days that overlap in time, the same on every run.
    private func log(days: Int, perDay: Int) -> [FoodLogEntry] {
        var seed: UInt64 = 42
        func next(_ bound: Int) -> Int { seed = seed &* 6_364_136_223_846_793_005 &+ 1; return Int((seed >> 33) % UInt64(bound)) }
        var out: [FoodLogEntry] = []
        for offset in 0..<days where next(9) != 0 {
            let day = FoodQuality.shifted("2025-01-06", by: offset, calendar: calendar)!
            for meal in 0..<(next(12) == 0 ? 1 : perDay) {
                let kcal = Double(100 + next(500)) + 0.1
                let totals: FoodNutrientValues = ["energy_kcal": kcal, "protein_g": Double(next(40)), "fiber_g": Double(next(9)) + 0.3]
                let at = offset * 86_400 + meal * 9_000 + next(20_000)
                out.append(FoodLogEntry(id: "\(offset)-\(meal)", loggedAt: at, day: day, foodId: foods[next(foods.count)], name: "Gemüse",
                                        grams: 150, per100g: totals, totals: totals, origin: .search, createdAt: 0, updatedAt: 0))
            }
        }
        return out.sorted { $0.loggedAt < $1.loggedAt }
    }

    func testEveryAnswerIsThatOfThePlainFunctions() {
        let entries = log(days: 120, perDay: 4)
        let index = FoodDayIndex(entries)
        let today = "2025-05-05"
        XCTAssertEqual(index.days, Set(entries.map(\.day)).sorted())
        for offset in -3..<125 {
            let day = FoodQuality.shifted("2025-01-06", by: offset, calendar: calendar)!
            let usual = FoodQuality.usualKcal(entries: entries, before: day)
            XCTAssertEqual(index.usualKcal(before: day), usual, day)
            XCTAssertEqual(try? index.day(day, male: true, usualKcal: usual, today: today).get(),
                           try? FoodQuality.day(day, entries: entries, male: true, usualKcal: usual, today: today).get(), day)
            for span in [FoodQuality.weekSpan, FoodQuality.monthSpan] {
                XCTAssertEqual(index.period(span: span, lastDay: day, male: nil, today: today),
                               FoodQuality.period(span: span, lastDay: day, entries: entries, male: nil, today: today), day)
            }
        }
    }

    func testAnEmptyLogHasNoAnswers() {
        let index = FoodDayIndex([])
        XCTAssertTrue(index.entries(from: "2025-01-01", to: "2025-12-31").isEmpty)
        XCTAssertNil(index.usualKcal(before: "2025-01-01"))
    }

    /// Four times the days must cost about four times as much. The old way cost sixteen times as much; ten leaves
    /// room for a busy machine.
    func testTheBadgesOfALongLogDoNotCostItsSquare() {
        func seconds(_ days: Int) -> Double {
            let entries = log(days: days, perDay: 6)
            let today = entries.last!.day
            return (0..<3).map { _ in
                let start = ContinuousClock.now
                _ = FoodBadges.summary(entries: entries, male: true, usualFallbackKcal: 2_000, today: today)
                let took = (ContinuousClock.now - start).components
                return Double(took.seconds) + Double(took.attoseconds) / 1e18
            }.min()!
        }
        let short = seconds(150), long = seconds(600)
        print("badges: 150 days \(short) s, 600 days \(long) s")
        XCTAssertLessThan(long, short * 10)
    }

    func testThePageNotesAreThoseOfTheirResolvers() async {
        let entries = log(days: 80, perDay: 4)
        let day = "2025-03-20", today = "2025-03-22"
        let notes = await FoodPageNotes.read(entries, day: day, facts: [:], male: nil, options: .init(), usualFallbackKcal: 2_000, today: today)
        XCTAssertEqual(notes.week, FoodQuality.period(span: 7, lastDay: day, entries: entries, male: nil, today: today))
        XCTAssertEqual(notes.month, FoodQuality.period(span: 28, lastDay: day, entries: entries, male: nil, today: today))
        XCTAssertEqual(notes.trend.last, notes.week)
        XCTAssertEqual(notes.badges, FoodBadges.summary(entries: entries, male: nil, usualFallbackKcal: 2_000, today: today))
        let week = Set(entries.map(\.day)).filter { $0 >= "2025-03-14" && $0 <= day }
        XCTAssertEqual(notes.finishedWeekKcal.count, week.count)
    }

    func testTheFactsOfManyFoodsAreThoseOfEachAlone() async throws {
        let store = try await WhoopStore.inMemory()
        let bar = FoodItem(id: "off:1", source: .online, name: "Bar", group: "Süßwaren", nova: 4, per100g: NutrientAmounts([.energyKcal: 400]))
        let kept = await FoodLibrary.saveOwn(store: store, bar, origin: .online)
        let own = try XCTUnwrap(kept).id
        let all = await FoodLibrary.scoreFacts(store: store, ids: [own, "off:1", "bls:G000000", "own:gone", "recipe:gone"])
        XCTAssertEqual(Set(all.keys), [own, "off:1"])
        for id in all.keys {
            let alone = await FoodLibrary.item(store: store, id: id)?.scoreFacts
            XCTAssertEqual(all[id], alone)
        }
    }
}
