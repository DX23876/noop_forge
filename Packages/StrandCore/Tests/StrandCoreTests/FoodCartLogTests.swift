import XCTest
@testable import StrandCore
import WhoopStore

/// Logging a cart is one sequence in the core (`FoodCartLog`), run by the iOS add sheet and by Android through
/// `food.logCart`, so the two phones store the same entry for the same cart (code-health 2026-12-08, item 7).
final class FoodCartLogTests: XCTestCase {
    private let at = Date(timeIntervalSince1970: 1_762_600_000)
    private let oats = FoodItem(id: "bls:C133000", source: .bls, name: "Haferflocken",
                                per100g: NutrientAmounts([.energyKcal: 370, .proteinG: 13]))
    private let porridge = FoodItem(id: "recipe:abc", source: .recipe, name: "Porridge",
                                    per100g: NutrientAmounts([.energyKcal: 120]))
    private let found = FoodItem(id: "off:4000000000001", source: .online, name: "EIWEISS BROT",
                                 per100g: NutrientAmounts([.energyKcal: 260, .proteinG: 24]), barcode: "4000000000001",
                                 ingredients: "Weizeneiweiß, Sojaschrot")

    // MARK: The origin rule

    func testACartWithARecipeIsStoredAsRecipe() async throws {
        let store = try await WhoopStore.inMemory()
        let logged = await FoodCartLog.log([.init(item: oats, grams: 50), .init(item: porridge, grams: 300)],
                                           at: at, meal: .breakfast, store: store)
        XCTAssertEqual(logged?.entries.map(\.origin), [.recipe, .recipe])
        XCTAssertEqual(logged?.entries.last?.recipeId, "abc")
    }

    func testACartFromTheSearchIsStoredAsSearch() async throws {
        let store = try await WhoopStore.inMemory()
        let logged = await FoodCartLog.log([.init(item: oats, grams: 50)], at: at, meal: nil, store: store)
        XCTAssertEqual(logged?.entries.map(\.origin), [.search])
    }

    func testTheOriginRuleReadsTheItemsAsLogged() {
        XCTAssertEqual(FoodCartLog.origin(of: [oats, porridge]), .recipe)
        XCTAssertEqual(FoodCartLog.origin(of: [oats, found]), .search)
        XCTAssertEqual(FoodCartLog.origin(of: []), .search)
    }

    // MARK: The meal photo

    func testThePhotoOfALineIsKeptOnItsEntry() async throws {
        let store = try await WhoopStore.inMemory()
        let logged = await FoodCartLog.log([.init(item: oats, grams: 50, portionLabel: "1 bowl", photoId: "p1"),
                                            .init(item: porridge, grams: 300)],
                                           at: at, meal: .breakfast, store: store)
        XCTAssertEqual(logged?.entries.map(\.photoId), ["p1", nil])
        XCTAssertEqual(logged?.entries.first?.portionLabel, "1 bowl")
        let stored = try await store.foodLogEntries(from: "0000-00-00", to: "9999-99-99")
        XCTAssertEqual(Set(stored.compactMap(\.photoId)), ["p1"], "the photo id reaches the store, not only the reply")
    }

    // MARK: Online results kept as the wearer's own

    func testAnOnlineResultIsKeptAsTheWearersOwnFoodAndLoggedUnderIt() async throws {
        let store = try await WhoopStore.inMemory()
        let result = await FoodCartLog.log([.init(item: found, grams: 60)], at: at, meal: nil, store: store)
        let logged = try XCTUnwrap(result)
        let own = try await store.customFoods()
        XCTAssertEqual(own.count, 1)
        XCTAssertEqual(own.first?.origin, .online)
        XCTAssertEqual(own.first?.sourceId, found.id)
        XCTAssertEqual(logged.entries.first?.foodId, own.first?.id, "the entry names the kept copy, not the online row")
        XCTAssertEqual(logged.kept.first?.source, .own)
        XCTAssertEqual(logged.originals, [found], "the found product, with its ingredients, for the coach")
    }

    func testTheSameOnlineResultLoggedTwiceIsKeptOnce() async throws {
        let store = try await WhoopStore.inMemory()
        let first = await FoodCartLog.log([.init(item: found, grams: 60)], at: at, meal: nil, store: store)
        let second = await FoodCartLog.log([.init(item: found, grams: 30)], at: at.addingTimeInterval(3_600),
                                           meal: nil, store: store)
        let own = try await store.customFoods()
        XCTAssertEqual(own.count, 1, "a second log of the same product does not keep a second copy")
        XCTAssertEqual(first?.entries.first?.foodId, second?.entries.first?.foodId)
    }

    // MARK: The coach's part

    /// A coach that fills in iron and notes what it was asked.
    private func filling(_ seen: Recorder, before: @escaping @Sendable () async -> Void = {}) -> FoodCartLog.Coach {
        FoodCartLog.Coach(
            fillGaps: { items in
                await seen.note("fill \(items.map(\.source.rawValue).joined(separator: ","))")
                await before()
                return items.map { var item = $0; item.per100g[.ironMg] = 2; item.estimatedKeys = ["iron_mg"]; return item }
            },
            classify: { kept, originals in
                await seen.note("classify \(kept.first?.per100g[.ironMg] ?? 0) \(originals.first?.ingredients ?? "-")")
                return kept.count
            })
    }

    func testTheCartIsSavedBeforeTheCoachIsAskedAndFilledAfterIt() async throws {
        let store = try await WhoopStore.inMemory()
        let seen = Recorder()
        let result = await FoodCartLog.log([.init(item: found, grams: 150, amountEstimated: true)], at: at, meal: nil, store: store)
        let logged = try XCTUnwrap(result)
        let id = try XCTUnwrap(logged.entries.first?.id)
        let first = try await store.foodLogEntry(id: id)
        XCTAssertEqual(first?.totals["energy_kcal"], 390, "the meal counts at once")
        XCTAssertNil(first?.totals["iron_mg"])

        try await store.setFoodLogHealthId(entryId: id, healthId: "record")
        let done = await FoodCartLog.complete(logged, store: store, coach: filling(seen))
        let stored = try await store.foodLogEntry(id: id)
        XCTAssertEqual(stored?.totals["iron_mg"], 3, "the filled values reach the stored entry")
        XCTAssertEqual(stored?.totals["energy_kcal"], 390)
        XCTAssertEqual(Set(stored?.estimatedKeys ?? []), ["iron_mg", FoodEstimate.amountMark])
        XCTAssertEqual(done.restated.map(\.new), [stored].compactMap { $0 })
        XCTAssertEqual(done.restated.first?.old.healthId, "record", "the record to replace")
        XCTAssertEqual(done.classified, 1)
        let notes = await seen.notes
        XCTAssertEqual(notes, ["fill own", "classify 2.0 Weizeneiweiß, Sojaschrot"],
                       "the gaps are filled on the kept copy; the classification gets the filled one and the found ingredients")
    }

    func testWhatTheWearerDidMeanwhileStands() async throws {
        let store = try await WhoopStore.inMemory()
        let result = await FoodCartLog.log([.init(item: oats, grams: 50), .init(item: porridge, grams: 300), .init(item: found, grams: 60)],
                                           at: at, meal: nil, store: store)
        let logged = try XCTUnwrap(result)
        let ids = logged.entries.map(\.id)
        let coach = filling(Recorder()) {
            // While the model answers: one amount changed, one entry deleted, one given its own values.
            let amount = FoodLog.edited(logged.entries[0], grams: 100)
            var values = logged.entries[2]
            values.per100g?["energy_kcal"] = 999
            _ = try? await store.saveFoodLogEntries([amount, values])
            _ = try? await store.deleteFoodLogEntries(ids: [ids[1]])
        }
        let done = await FoodCartLog.complete(logged, store: store, coach: coach)
        XCTAssertEqual(done.restated.map(\.new.id), [ids[0]])
        let left = try await store.foodLogEntries(ids: ids)
        XCTAssertEqual(Set(left.map(\.id)), [ids[0], ids[2]], "a deleted entry does not come back")
        XCTAssertEqual(left.first { $0.id == ids[0] }?.totals["iron_mg"], 2, "filled at the new amount of 100 g")
        XCTAssertEqual(left.first { $0.id == ids[0] }?.grams, 100)
        XCTAssertEqual(left.first { $0.id == ids[2] }?.per100g?["energy_kcal"], 999)
    }

    func testWithoutGapFillingTheCoachOnlyClassifies() async throws {
        let store = try await WhoopStore.inMemory()
        let seen = Recorder()
        let coach = FoodCartLog.Coach(fillGaps: nil, classify: { kept, _ in await seen.note("classify"); return kept.count })
        let result = await FoodCartLog.log([.init(item: oats, grams: 50)], at: at, meal: nil, store: store)
        let done = await FoodCartLog.complete(try XCTUnwrap(result), store: store, coach: coach)
        XCTAssertTrue(done.restated.isEmpty)
        let notes = await seen.notes
        XCTAssertEqual(notes, ["classify"])
    }

    // MARK: Refusals

    func testAnEmptyCartLogsNothing() async throws {
        let store = try await WhoopStore.inMemory()
        let logged = await FoodCartLog.log([], at: at, meal: nil, store: store)
        XCTAssertNil(logged)
    }
}

private actor Recorder {
    private(set) var notes: [String] = []
    func note(_ text: String) { notes.append(text) }
}
