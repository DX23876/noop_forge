import Foundation
import XCTest
@testable import StrandCore
import WhoopStore

/// Typical caffeine for coffee, tea, cola and chocolate (2026-12-27).
final class FoodCaffeineTests: XCTestCase {
    private static let directory = FileManager.default.temporaryDirectory.appendingPathComponent("food-caffeine-\(UUID().uuidString)")
    private static let catalog = FoodCatalog(directory: directory)
    override class func tearDown() { try? FileManager.default.removeItem(at: directory); super.tearDown() }

    func testEveryRowOfTheTableIsAFoodThatGetsItMarked() async throws {
        try await Self.catalog.prepareBundled()
        for (code, mg) in FoodCaffeine.typical {
            let found = await Self.catalog.item(id: "bls:" + code)
            let item = try XCTUnwrap(found, code)
            XCTAssertEqual(item.per100g[.caffeineMg], mg, item.name)
            XCTAssertEqual(item.estimatedKeys, [FoodCaffeine.mark], item.name)
            XCTAssertNil(item.estimatedFrom, "no borrowed vitamins")
            XCTAssertFalse(item.name.lowercased().contains("koffeinfrei"), item.name)
        }
        let milk = await Self.catalog.item(id: "bls:M111300")
        XCTAssertNil(milk?.per100g[.caffeineMg])
        XCTAssertNil(milk?.estimatedKeys)
    }

    func testAStatedValueStaysAndIsNotMarked() {
        let stated = FoodItem(id: "bls:N410100", source: .bls, name: "Kaffee", per100g: NutrientAmounts([.caffeineMg: 55]))
        let item = FoodCaffeine.filled(stated)
        XCTAssertEqual(item.per100g[.caffeineMg], 55)
        XCTAssertFalse(FoodCaffeine.isTypical(item.estimatedKeys))
        let own = FoodItem(id: "own:N410100", source: .own, name: "Kaffee", per100g: NutrientAmounts([.energyKcal: 1]))
        XCTAssertNil(FoodCaffeine.filled(own).per100g[.caffeineMg])
    }

    func testTheMarkReachesTheEntryARecipeAndASavedMeal() async throws {
        try await Self.catalog.prepareBundled()
        let found = await Self.catalog.item(id: "bls:N411100")
        let espresso = try XCTUnwrap(found)
        let now = Date(timeIntervalSince1970: 1_798_000_000)
        let entry = FoodLog.entry(for: espresso, grams: 30, at: now, origin: .search, meal: nil, now: now)
        XCTAssertEqual(entry.totals["caffeine_mg"] ?? 0, 63.6, accuracy: 1e-9)
        XCTAssertTrue(FoodCaffeine.isTypical(entry.estimatedKeys))
        // A meal saved before the values existed gets them when it is logged again.
        let meal = FoodSavedMeal(id: "m", name: "Frühstück", items: [.init(foodId: "bls:N410100", name: "Kaffee", grams: 200, per100g: ["energy_kcal": 1])],
                                 createdAt: 1, updatedAt: 1)
        let again = FoodLog.entries(of: meal, at: now, kind: nil, now: now)
        XCTAssertEqual(again.first?.totals["caffeine_mg"], 80)
        XCTAssertTrue(FoodCaffeine.isTypical(again.first?.estimatedKeys))
        let recipe = FoodRecipe(id: "r", name: "Tiramisu", servings: 2, items: [.init(foodId: espresso.id, name: "Espresso", grams: 100, per100g: espresso.per100g.stored),
                                                                    .init(foodId: "bls:M111300", name: "Milch", grams: 100, per100g: ["energy_kcal": 62])],
                                createdAt: 1, updatedAt: 1)
        let dish = FoodLog.item(for: recipe)
        XCTAssertEqual(dish?.per100g[.caffeineMg] ?? 0, 106, accuracy: 1e-9)
        XCTAssertTrue(FoodCaffeine.isTypical(dish?.estimatedKeys))
    }

    // MARK: The journal

    private let day = "2026-12-05"
    private func ts(_ hour: Double) -> Int { Int(StoreReader.localDay(fromKey: day)!.timeIntervalSince1970) + Int(hour * 3600) }

    private func food(_ id: String, _ hour: Double, _ mg: Double, typical: Bool = true) -> FoodLogEntry {
        FoodLogEntry(id: id, loggedAt: ts(hour), day: day, foodId: nil, name: id, grams: 100, per100g: nil, totals: ["caffeine_mg": mg],
                     origin: .search, createdAt: 1, updatedAt: 1, estimatedKeys: typical ? [FoodCaffeine.mark] : [])
    }

    private func noted(_ hour: Double, _ mg: Double) -> JournalEvent {
        JournalSources.event("caffeine", ts: ts(hour), amount: mg, unit: .mg, source: JournalEvent.Source.manual, externalId: "x", onsets: [:], now: 1)
    }

    private func caffeine(_ entries: [FoodLogEntry], _ others: [JournalEvent]) -> [JournalEvent] {
        JournalSources.foodEvents(entries, onsets: [:], now: 1).filter { $0.behaviourId == "caffeine" } + others
    }

    func testASquareOfChocolateIsNoCaffeineInTheJournal() {
        XCTAssertEqual(caffeine([food("chocolate", 21, 4), food("decaf", 20, 2)], []).count, 0)
        XCTAssertEqual(caffeine([food("coffee", 8, 60)], []).count, 1)
        XCTAssertEqual(caffeine([food("label", 8, 5, typical: false)], []).count, 1, "a stated value counts as before")
    }

    func testOneCoffeeLoggedAsFoodAndAsCaffeineCountsOnce() {
        func total(_ events: [JournalEvent]) -> Double? {
            JournalObservations.merged(day: day, id: "caffeine", events: events, provenance: .measured).amount
        }
        XCTAssertEqual(total(caffeine([food("coffee", 8, 60)], [noted(8.2, 95)])), 95, "the wearer's amount stays")
        XCTAssertEqual(total(caffeine([food("coffee", 8, 60)], [noted(12, 95)])), 155, "another time is another coffee")
        XCTAssertEqual(total(caffeine([food("coffee", 8, 60), food("cola", 8.1, 30)], [])), 90, "two foods add up")
        XCTAssertEqual(total(caffeine([food("coffee", 8, 60, typical: false)], [noted(8.2, 95)])), 155, "a stated amount that differs is another one")
    }
}
