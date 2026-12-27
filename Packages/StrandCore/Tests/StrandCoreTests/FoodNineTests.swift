import Foundation
import XCTest
@testable import StrandCore
import WhoopStore

/// The nine additions of 2026-12-26: foods by nutrient, own targets, ratios, net carbohydrate, pasted recipes, cooked
/// weight, companions, charts and the report.
final class FoodNineTests: XCTestCase {
    private static let directory = FileManager.default.temporaryDirectory.appendingPathComponent("food-nine-\(UUID().uuidString)")
    private static let catalog = FoodCatalog(directory: directory)
    override class func tearDown() { try? FileManager.default.removeItem(at: directory); super.tearDown() }
    private func prepared() async throws -> FoodCatalog {
        try await Self.catalog.prepareBundled()
        return Self.catalog
    }

    private func entry(_ id: String, day: String = "2026-12-01", hour: Int = 8, food: String? = nil, name: String = "Food",
                       grams: Double? = 100, meal: String? = "breakfast", keys: [String] = [], _ totals: [FoodNutrient: Double]) -> FoodLogEntry {
        let noon = WeightSeries.date(forDay: day)!
        let at = Int(Calendar.current.startOfDay(for: noon).timeIntervalSince1970) + hour * 3_600
        var out = FoodLogEntry(id: id, loggedAt: at, day: day, foodId: food, name: name, grams: grams, per100g: NutrientAmounts(totals).stored,
                               totals: NutrientAmounts(totals).stored, origin: .search, createdAt: at, updatedAt: at)
        out.meal = meal
        out.estimatedKeys = keys
        return out
    }

    // MARK: 1. Foods by nutrient

    func testRichestIsSortedAndListsAFoodOnce() async throws {
        let catalog = try await prepared()
        for basis in FoodRichestBasis.allCases {
            let rows = await catalog.richest(in: .vitaminCMg, per: basis)
            XCTAssertGreaterThan(rows.count, 20, basis.rawValue)
            XCTAssertEqual(rows.map(\.amount), rows.map(\.amount).sorted(by: >), basis.rawValue)
            XCTAssertEqual(Set(rows.map { FoodCatalog.sameFoodKey($0.item) }).count, rows.count, basis.rawValue)
            XCTAssertTrue(rows.allSatisfy { ($0.portionLabel != nil) == (basis == .portion) })
        }
    }

    func testRichestPer100KcalLeavesOutNearlyEmptyDrinksAndScales() async throws {
        let catalog = try await prepared()
        let rows = await catalog.richest(in: .potassiumMg, per: .per100kcal, limit: 500)
        for row in rows {
            let kcal = try XCTUnwrap(row.item.per100g[.energyKcal])
            XCTAssertGreaterThanOrEqual(kcal, FoodCatalog.richestMinimumKcal)
            XCTAssertEqual(row.grams * kcal / 100, 100, accuracy: 1e-6)
            XCTAssertEqual(row.amount, row.item.per100g[.potassiumMg]! * row.grams / 100, accuracy: 1e-6)
        }
    }

    func testRichestNarrowsToAName() async throws {
        let catalog = try await prepared()
        let rows = await catalog.richest(in: .ironMg, per: .per100g, matching: "linsen")
        XCTAssertFalse(rows.isEmpty)
        XCTAssertTrue(rows.allSatisfy { $0.item.name.lowercased().contains("linse") }, "\(rows.map(\.item.name))")
        let none = await catalog.richest(in: .ironMg, per: .per100g, matching: "xyzzy")
        XCTAssertTrue(none.isEmpty)
    }

    // MARK: 2. Own targets

    func testTargetsRoundTripAndReplaceTheReference() {
        var targets = FoodNutrientTargets(stored: nil)
        XCTAssertEqual(targets.stored, "")
        targets.set(.vitaminDUg, to: .init(amount: 25, kind: .atLeast))
        targets.set(.saltG, to: .init(amount: 3.5, kind: .atMost))
        targets.set(.proteinG, to: .init(amount: 90, kind: .atLeast))
        targets.set(.ironMg, to: .init(amount: -1, kind: .atLeast))
        XCTAssertEqual(Set(targets.values.keys), [.vitaminDUg, .saltG], "protein has its own goal; an amount below zero is none")
        XCTAssertEqual(FoodNutrientTargets(stored: targets.stored), targets)

        let plain = FoodReference.values(sex: .male, age: 35, weightKg: 80, heightCm: 180, energyKcal: 2_400)
        let over = targets.over(plain)
        XCTAssertEqual(over[.vitaminDUg], .init(amount: 25, kind: .atLeast, source: "own"))
        XCTAssertEqual(over[.saltG]?.amount, 3.5)
        XCTAssertEqual(over[.ironMg], plain[.ironMg])
        targets.set(.vitaminDUg, to: nil)
        XCTAssertEqual(targets.over(plain)[.vitaminDUg], plain[.vitaminDUg])
    }

    func testDamagedTargetsAreSkippedAndTypedAmountsRead() {
        XCTAssertEqual(FoodNutrientTargets(stored: "salt_g:max:nan,nope:min:2,iron_mg:min,zinc_mg:min:12").values.keys.map { $0 }, [.zincMg])
        XCTAssertEqual(FoodNutrientTargets.amount(typed: "2,5", .saltG), 2.5)
        XCTAssertEqual(FoodNutrientTargets.amount(typed: "500", .epaG), 0.5, "typed in milligrams, stored in grams")
        XCTAssertNil(FoodNutrientTargets.amount(typed: "0", .saltG))
        XCTAssertNil(FoodNutrientTargets.amount(typed: "viel", .saltG))
    }

    func testTheReportJudgesAgainstTheOwnTarget() {
        let list = [entry("a", [.energyKcal: 500, .saltG: 4])]
        var targets = FoodNutrientTargets(stored: nil)
        targets.set(.saltG, to: .init(amount: 3, kind: .atMost))
        let who = FoodReference.values(sex: .male, age: 35, weightKg: nil, heightCm: nil, energyKcal: nil)
        func status(_ r: [FoodNutrient: FoodReference.Value]) -> FoodNutrientReport.Status? {
            FoodNutrientReport.report(entries: list, from: "2026-12-01", to: "2026-12-01", references: r).rows.first { $0.nutrient == .saltG }?.status
        }
        XCTAssertEqual(status(who), .fine)
        XCTAssertEqual(status(targets.over(who)), .attention)
    }

    // MARK: 3 and 4. Ratios and net carbohydrate

    func testARatioCountsOnlyFoodsStatingBothSides() throws {
        let rows = FoodNutrientRatio.rows(entries: [
            entry("a", [.energyKcal: 800, .polyFatG: 11, .omega3G: 1, .potassiumMg: 3_000, .sodiumMg: 1_500]),
            entry("b", [.energyKcal: 200, .polyFatG: 50, .potassiumMg: 9_000]),
        ])
        let omega = try XCTUnwrap(rows.first { $0.kind == .omega6ToOmega3 })
        XCTAssertEqual(omega.value, 10, accuracy: 1e-9)
        XCTAssertEqual(omega.coverage, 0.8, accuracy: 1e-9)
        XCTAssertTrue(omega.enough)
        XCTAssertEqual(try XCTUnwrap(rows.first { $0.kind == .potassiumToSodium }).value, 2, accuracy: 1e-9)
        XCTAssertNil(rows.first { $0.kind == .zincToCopper }, "nothing states it")
        XCTAssertFalse(try XCTUnwrap(FoodNutrientRatio.rows(entries: [entry("a", [.energyKcal: 100, .zincMg: 8, .copperMg: 1]),
                                                                      entry("b", [.energyKcal: 900])]).first).enough)
    }

    func testCarbohydrateIsAlreadyNet() throws {
        let net = try XCTUnwrap(FoodNetCarbs(entries: [entry("a", [.energyKcal: 400, .carbsG: 60, .fiberG: 10]),
                                                       entry("b", day: "2026-12-02", [.energyKcal: 400, .carbsG: 40, .fiberG: 6])]))
        XCTAssertEqual(net.net, 50, "the log's carbohydrate, nothing taken off")
        XCTAssertEqual(net.withFiber, 58)
        XCTAssertTrue(net.fiberKnown)
        XCTAssertNil(FoodNetCarbs(entries: [entry("a", [.energyKcal: 400])]))
        XCTAssertEqual(try JSONDecoder().decode(FoodNetCarbs.self, from: JSONEncoder().encode(net)), net)
    }

    // MARK: 5. A pasted recipe

    func testAGermanRecipeIsReadLineByLine() {
        let sheet = FoodRecipeText.parse("""
        Linsensuppe für 4 Personen

        Zutaten:
        250 g Linsen, braun
        • 2 große Zwiebeln, fein gewürfelt
        2-3 Zehen Knoblauch
        1 ½ EL Olivenöl
        1 Dose Tomaten (400 g)
        2 Dosen Mais (à 140 g)
        Salz und Pfeffer
        Für das Topping:
        1/2 Becher Joghurt
        1 Prise Zucker

        Zubereitung:
        1. Die 250 g Linsen waschen.
        """)
        XCTAssertEqual(sheet.name, "Linsensuppe")
        XCTAssertEqual(sheet.servings, 4)
        XCTAssertEqual(sheet.ingredients.map(\.part), [
            .init(food: "linsen", measure: .mass(250)), .init(food: "zwiebeln", measure: .count(2)),
            .init(food: "knoblauch", measure: .household(2.5, .clove)), .init(food: "olivenöl", measure: .household(1.5, .tbsp)),
            .init(food: "tomaten", measure: .mass(400)), .init(food: "mais", measure: .mass(280)),
            .init(food: "salz", measure: .none), .init(food: "pfeffer", measure: .none),
            .init(food: "joghurt", measure: .household(0.5, .cup)), .init(food: "zucker", measure: .none),
        ])
    }

    func testAnEnglishRecipeAndABareListAreRead() {
        let sheet = FoodRecipeText.parse("Pancakes\nServes 2\nIngredients\n2 cups flour\n8 oz butter\n1 tbsp sugar\nMethod\nMix 2 eggs.")
        XCTAssertEqual(sheet.name, "Pancakes")
        XCTAssertEqual(sheet.servings, 2)
        XCTAssertEqual(sheet.ingredients.map(\.part.food), ["flour", "butter", "sugar"])
        XCTAssertEqual(sheet.ingredients[1].part.measure, .mass(227))
        let bare = FoodRecipeText.parse("200 g Mehl\n3 Eier")
        XCTAssertNil(bare.name)
        XCTAssertEqual(bare.ingredients.map(\.part), [.init(food: "mehl", measure: .mass(200)), .init(food: "eier", measure: .count(3))])
        XCTAssertTrue(FoodRecipeText.parse("").ingredients.isEmpty)
        XCTAssertEqual(FoodRecipeText.parse(Array(repeating: "1 Ei", count: 200).joined(separator: "\n")).ingredients.count, FoodRecipeText.maxLines)
    }

    func testAPastedRecipeFindsItsFoodsAndLeavesTheRestOpen() async throws {
        let catalog = try await prepared()
        let store = try await WhoopStore.inMemory()
        let read = await FoodRecipeText.read(store: store, catalog: catalog,
                                             "Rührei\nZutaten für 2 Portionen\n4 Eier\n20 g Butter\n5 g Qwertzuiopü\nSalz")
        XCTAssertEqual(read.name, "Rührei")
        XCTAssertEqual(read.servings, 2)
        XCTAssertEqual(read.lines.count, 2)
        XCTAssertTrue(read.lines[0].item.name.hasPrefix("Hühnerei"), read.lines[0].item.name)
        XCTAssertGreaterThan(read.lines[0].grams, 150)
        XCTAssertEqual(read.lines[1].grams, 20)
        XCTAssertFalse(read.lines[1].alternatives.isEmpty)
        XCTAssertEqual(read.unmatched, ["5 g Qwertzuiopü"])
        XCTAssertEqual(read.withoutAmount, ["salz"])
        let saved = await FoodPot.save(store: store, name: "Rührei", servings: 2, items: FoodRecipeText.items(read.lines.map { ($0.item, $0.grams) }))
        XCTAssertEqual(saved?.items.count, 2)
    }

    // MARK: 6. Cooked weight

    func testACookedWeightChangesThePortionNotTheNutrients() async throws {
        let store = try await WhoopStore.inMemory()
        let items = [FoodRecipe.Item(foodId: "bls:X", name: "Raw", grams: 1_000, per100g: ["energy_kcal": 150])]
        let saved = await FoodPot.save(store: store, name: "Stew", servings: 4, items: items, cookedGrams: 800)
        let pot = try XCTUnwrap(saved)
        let stored = try await store.foodRecipes()
        XCTAssertEqual(stored.first?.cookedGrams, 800)
        let item = try XCTUnwrap(FoodLog.item(for: pot))
        XCTAssertEqual(try XCTUnwrap(item.servingG), 200, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(item.per100g[.energyKcal]), 187.5, accuracy: 1e-9)
        XCTAssertEqual(item.per100g[.energyKcal]! * item.servingG! / 100, 375, accuracy: 1e-9, "a portion holds a quarter of what went in")
        XCTAssertEqual(try XCTUnwrap(FoodPot.servings(forGrams: 300, in: pot)), 1.5, accuracy: 1e-9)
        XCTAssertNil(FoodPot.servings(forGrams: 0, in: pot))
        var raw = pot; raw.cookedGrams = nil
        XCTAssertEqual(FoodPot.weight(of: raw), 1_000)
        raw.cookedGrams = -5
        let refused = try await store.saveFoodRecipe(raw)
        XCTAssertFalse(refused)
    }

    // MARK: 7. Companions

    func testOnlyAHabitIsOffered() {
        var history: [FoodLogEntry] = []
        for i in 1...5 {
            let day = "2026-12-0\(i)"
            history.append(entry("c\(i)", day: day, food: "bls:coffee", [.energyKcal: 2]))
            if i <= 4 { history.append(entry("m\(i)", day: day, food: "bls:milk", grams: Double(i * 10), [.energyKcal: 20])) }
            if i <= 2 { history.append(entry("s\(i)", day: day, food: "bls:sugar", [.energyKcal: 20])) }
            history.append(entry("l\(i)", day: day, hour: 13, food: "bls:rice", meal: "lunch", [.energyKcal: 300]))
        }
        let found = FoodCompanions.candidates(history: history, added: ["bls:coffee"], present: ["bls:coffee"])
        XCTAssertEqual(found, [.init(foodId: "bls:milk", grams: 40, together: 4, meals: 5)], "twice is no habit and lunch is another meal")
        XCTAssertTrue(FoodCompanions.candidates(history: history, added: ["bls:coffee"], present: ["bls:coffee", "bls:milk"]).isEmpty)
        XCTAssertTrue(FoodCompanions.candidates(history: history, added: ["bls:tea"], present: []).isEmpty)
        XCTAssertTrue(FoodCompanions.candidates(history: history, added: [], present: []).isEmpty)
    }

    func testCompanionsComeBackAsFoods() async throws {
        let catalog = try await prepared()
        let store = try await WhoopStore.inMemory()
        var history: [FoodLogEntry] = []
        for i in 1...3 {
            history.append(entry("a\(i)", day: "2026-12-0\(i)", food: "bls:C133000", [.energyKcal: 200]))
            history.append(entry("b\(i)", day: "2026-12-0\(i)", food: "bls:M111300", grams: 180, [.energyKcal: 100]))
        }
        let saved = try await store.saveFoodLogEntries(history)
        XCTAssertTrue(saved)
        let offered = await FoodCompanions.suggest(store: store, catalog: catalog, cart: ["bls:C133000"], day: "2026-12-05", meal: .breakfast)
        XCTAssertEqual(offered.map(\.item.id), ["bls:M111300"])
        XCTAssertEqual(offered.first?.grams, 180)
        let old = await FoodCompanions.suggest(store: store, catalog: catalog, cart: ["bls:C133000"], day: "2027-06-01", meal: nil)
        XCTAssertTrue(old.isEmpty)
    }

    // MARK: 8. Charts

    func testSavedChartsRoundTripAndSkipDamage() {
        let charts = [FoodChart(nutrient: .saltG, beside: .measure(.weight), days: 90), FoodChart(nutrient: .energyKcal, beside: nil, days: 30),
                      FoodChart(nutrient: .fiberG, beside: .nutrient(.sugarG), days: 365)]
        XCTAssertEqual(FoodChart.saved(FoodChart.stored(charts)), charts)
        XCTAssertEqual(FoodChart.saved("salt_g|weight|90,nope||30,salt_g|weight|90,iron_mg|future|77,x"),
                       [charts[0], FoodChart(nutrient: .ironMg, beside: nil, days: 90)])
        XCTAssertEqual(FoodChart.saved(nil), [])
    }

    func testAChartSetsANutrientBesideTheWeight() async throws {
        let store = try await WhoopStore.inMemory()
        let saved = try await store.saveFoodLogEntries([
            entry("a", day: "2026-12-01", [.energyKcal: 1_000, .saltG: 5]), entry("b", day: "2026-12-02", [.energyKcal: 900, .saltG: 7]),
            entry("c", day: "2026-12-02", [.energyKcal: 100]), entry("d", day: "2026-12-03", [.energyKcal: 1_000]),
            entry("e", day: "2026-12-04", [.energyKcal: 10, .saltG: 1]), entry("f", day: "2026-12-04", [.energyKcal: 990]),
            entry("g", day: "2026-12-05", [.energyKcal: 1_000, .saltG: 9]),
        ])
        XCTAssertTrue(saved)
        try await store.upsertMetricSeries([MetricPoint(day: "2026-12-01", key: WhoopStore.bodyWeightMetricKey, value: 80),
                                            MetricPoint(day: "2026-12-04", key: WhoopStore.bodyWeightMetricKey, value: 79)],
                                           deviceId: WhoopStore.noopWeightSourceId)
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let content = await FoodChart.content(FoodChart(nutrient: .saltG, beside: .measure(.weight), days: 30), reader: reader,
                                              dailyRows: [], today: "2026-12-05")
        XCTAssertEqual(content.first, [.init(day: "2026-12-01", value: 5), .init(day: "2026-12-02", value: 7)], "today and thin days are out")
        XCTAssertEqual(content.incompleteDays, 2)
        XCTAssertEqual(content.firstMean, 6)
        XCTAssertEqual(content.second.map(\.value), [80, 79])
        let energy = await FoodChart.content(FoodChart(nutrient: .energyKcal, beside: .nutrient(.saltG), days: 30), reader: reader,
                                             dailyRows: [], today: "2026-12-05")
        XCTAssertEqual(energy.first.map(\.value), [1_000, 1_000, 1_000, 1_000])
        XCTAssertEqual(energy.second.map(\.value), [5, 7])
    }

    func testLongChartsUseWeeklyMeans() {
        let points: [FoodChart.Point] = [.init(day: "2026-12-01", value: 1), .init(day: "2026-12-07", value: 3), .init(day: "2026-12-08", value: 10)]
        XCTAssertEqual(FoodChart.weeks(points, from: "2026-12-01"), [.init(day: "2026-12-01", value: 2), .init(day: "2026-12-08", value: 10)])
    }

    // MARK: 9. The report

    func testTheReportAveragesLoggedDaysOnly() throws {
        let list = [
            entry("a", day: "2026-12-01", name: "Bread", [.energyKcal: 1_000, .proteinG: 50, .carbsG: 100, .fatG: 20, .fiberG: 10]),
            entry("b", day: "2026-12-03", name: "Bread", [.energyKcal: 1_000, .proteinG: 50, .carbsG: 100, .fatG: 20, .fiberG: 10]),
            entry("c", day: "2026-12-03", name: "Soup", keys: ["ai:energy_kcal"], [.energyKcal: 1_000, .proteinG: 0, .carbsG: 100, .fatG: 20]),
        ]
        let content = FoodReport.content(entries: list, completeDays: ["2026-12-03", "2026-12-09"],
                                         weights: [("2026-12-01", 80), ("2026-12-03", 79)], from: "2026-12-01", to: "2026-12-07", days: 7, references: [:])
        XCTAssertEqual(content.loggedDays, 2)
        XCTAssertEqual(content.completeDays, 1)
        let energy = try XCTUnwrap(content.energy)
        XCTAssertEqual(energy.kcal, 1_500)
        XCTAssertEqual(energy.lowKcal, 1_000); XCTAssertEqual(energy.highKcal, 2_000)
        XCTAssertEqual(try XCTUnwrap(energy.proteinPercent) + (energy.carbsPercent ?? 0) + (energy.fatPercent ?? 0), 100, accuracy: 1e-9)
        XCTAssertEqual(content.foods.map(\.name), ["Bread", "Soup"])
        XCTAssertEqual(content.foods.first?.days, 2)
        XCTAssertEqual(content.estimatedShare, 1.0 / 3, accuracy: 1e-9)
        XCTAssertEqual(content.nutrients.netCarbs?.net, 150)
        XCTAssertEqual(content.weight?.lastKg, 79)
        let empty = FoodReport.content(entries: [], completeDays: [], weights: [], from: "2026-12-01", to: "2026-12-07", days: 7, references: [:])
        XCTAssertNil(empty.energy); XCTAssertEqual(empty.loggedDays, 0); XCTAssertNil(empty.weight)
    }

    // MARK: Found in review, 2026-12-26

    private func own(_ store: WhoopStore, _ name: String, kcal: Double = 480) async {
        let food = FoodItem(id: "own:\(name)", source: .own, name: name, per100g: NutrientAmounts([.energyKcal: kcal]))
        let saved = await FoodLibrary.saveOwn(store: store, food, origin: .own)
        XCTAssertNotNil(saved)
    }

    func testMixedFractionsAreOneNumber() {
        for (text, number) in [("1¼ Tassen Milch", 1.25), ("1 ¾ Tassen Milch", 1.75), ("1 1/2 Tassen Milch", 1.5), ("2 3/4 Tassen Milch", 2.75),
                               ("1 1/3 Tassen Milch", 1.333), ("½ Tasse Milch", 0.5), ("3/4 Tasse Milch", 0.75), ("1,5 Tassen Milch", 1.5)] {
            let wanted = FoodPhrase.Part(food: "milch", measure: .household(number, .cup))
            XCTAssertEqual(FoodPhrase.parse(text), [wanted], text)
            XCTAssertEqual(FoodRecipeText.ingredient(text), [wanted], text)
        }
        XCTAssertEqual(FoodRecipeText.ingredient("1-1 1/2 cups flour"), [.init(food: "flour", measure: .household(1.25, .cup))])
        XCTAssertEqual(FoodPhrase.decimals("24/7 und 4/2"), "24/7 und 4/2")
    }

    func testGrIsGramsAfterANumber() {
        XCTAssertEqual(FoodRecipeText.ingredient("200 gr Butter"), [.init(food: "butter", measure: .mass(200))])
        XCTAssertEqual(FoodRecipeText.ingredient("200gr. Butter"), [.init(food: "butter", measure: .mass(200))])
        XCTAssertEqual(FoodRecipeText.ingredient("5 gr Salz"), [.init(food: "salz", measure: .mass(5))])
        XCTAssertEqual(FoodRecipeText.ingredient("2 gr. Zwiebeln"), [.init(food: "zwiebeln", measure: .count(2))])
    }

    func testIngredientsAfterACommaAreKept() {
        func parts(_ text: String) -> [FoodPhrase.Part] { FoodRecipeText.parse(text).ingredients.map(\.part) }
        let three: [FoodPhrase.Part] = [.init(food: "mehl", measure: .mass(500)), .init(food: "eier", measure: .count(2)), .init(food: "zucker", measure: .mass(100))]
        XCTAssertEqual(parts("500 g Mehl, 2 Eier, 100 g Zucker"), three)
        XCTAssertEqual(parts("Zutaten: 500 g Mehl, 2 Eier, 100 g Zucker"), three)
        XCTAssertEqual(parts("500 g Mehl, Salz, 2 Eier").map(\.food), ["mehl", "salz", "eier"])
        XCTAssertEqual(parts("Zutaten\nSalz, Pfeffer").map(\.food), ["salz", "pfeffer"])
        XCTAssertEqual(parts("2 Zwiebeln, 1 cm dick geschnitten"), [.init(food: "zwiebeln", measure: .count(2))])
        XCTAssertEqual(parts("1 Dose Tomaten, 400 g"), [.init(food: "tomaten", measure: .mass(400))])
        XCTAssertEqual(parts("1 Dose Tomaten (gehackt, 400 g), 2 Eier"), [.init(food: "tomaten", measure: .mass(400)), .init(food: "eier", measure: .count(2))])
        XCTAssertEqual(parts("1,5 kg Kartoffeln, geschält"), [.init(food: "kartoffeln", measure: .mass(1_500))])
    }

    func testARecipeTakesTheRawFood() async throws {
        let catalog = try await prepared()
        let store = try await WhoopStore.inMemory()
        func ids(_ text: String) async -> [String] { await FoodRecipeText.read(store: store, catalog: catalog, text).lines.map(\.item.id) }
        let raw = await ids("500 g Reis\n500 g Nudeln\n1 kg Kartoffeln\n250 g Linsen\n400 g Hähnchenbrust\n200 g Kichererbsen\n100 g Couscous\n100 g Bulgur\n100 g Quinoa")
        XCTAssertEqual(raw.prefix(8), ["bls:C352000", "bls:E401000", "bls:K110100", "bls:H725100", "bls:V416100", "bls:G770400", "bls:C119200", "bls:C119100"])
        XCTAssertTrue(["bls:C118000", "bls:C118100"].contains(raw.last), "\(raw)")
        let cooked = await ids("500 g gekochter Reis\n1 Dose Kichererbsen (240 g)\n1 Glas Linsen")
        XCTAssertFalse(cooked.contains { ["bls:C352000", "bls:G770400", "bls:H725100"].contains($0) }, "\(cooked)")
        let read = await FoodRecipeText.read(store: store, catalog: catalog, "500 g Reis")
        XCTAssertEqual(read.lines.first?.alternatives.first?.id, "bls:X820162", "the cooked one stays a tap away")
        // A plate is not a pot.
        let plate = await FoodPhrase.read(store: store, catalog: catalog, "150 g Reis")
        XCTAssertEqual(plate.lines.first?.item.id, "bls:X820162")
    }

    func testAnOwnFoodLeadsOnlyUnderItsOwnName() async throws {
        let catalog = try await prepared()
        let store = try await WhoopStore.inMemory()
        for name in ["Butterkeks", "Milchreis", "Reis mit Huhn"] { await own(store, name) }
        let typed = await FoodPhrase.read(store: store, catalog: catalog, "10 g Butter, 200 ml Milch, 150 g Reis")
        XCTAssertEqual(typed.lines.map(\.item.id), ["bls:Q611000", "bls:M111300", "bls:X820162"])
        let pasted = await FoodRecipeText.read(store: store, catalog: catalog, "10 g Butter\n200 ml Milch")
        XCTAssertEqual(pasted.lines.map(\.item.id), ["bls:Q611000", "bls:M111300"])
        await own(store, "Kerrygold Butter")
        await own(store, "Bananen Bio")
        let named = await FoodPhrase.read(store: store, catalog: catalog, "10 g Butter, 2 Bananen, 5 g Butterkeks")
        XCTAssertEqual(named.lines.map(\.item.name), ["Kerrygold Butter", "Bananen Bio", "Butterkeks"])
    }

    func testAGuessedMeasureIsMarked() async throws {
        let catalog = try await prepared()
        let store = try await WhoopStore.inMemory()
        let read = await FoodPhrase.read(store: store, catalog: catalog, "1 Stück Butter, 2 Butter, 3 Erdbeeren, 2 Eier, 2 Scheiben Toast")
        XCTAssertEqual(read.lines.map(\.assumed), [true, true, false, false, false])
        XCTAssertEqual(read.lines[2].grams, 36, "three strawberries, not three bowls")
    }

    func testThePartsOfAPotAreNoCompanions() {
        var history: [FoodLogEntry] = []
        for i in 1...4 {
            history.append(entry("b\(i)", day: "2026-12-0\(i)", food: "bls:bread", [.energyKcal: 100]))
            var onion = entry("o\(i)", day: "2026-12-0\(i)", food: "bls:onion", [.energyKcal: 20])
            onion.portionId = "p\(i)"
            history.append(onion)
        }
        XCTAssertTrue(FoodCompanions.candidates(history: history, added: ["bls:bread"], present: []).isEmpty)
    }

    func testAChartStaysInsideItsDays() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let rows = [("2026-10-01", 90), ("2026-12-01", 50), ("2026-12-04", 60), ("2026-12-05", 99)].map { day, rhr in
            DailyMetric(day: day, totalSleepMin: 400, efficiency: 0.9, deepMin: 80, remMin: 90, lightMin: 230, disturbances: 3,
                        restingHr: rhr, avgHrv: 60, recovery: 70, strain: 40, exerciseCount: 0)
        }
        let content = await FoodChart.content(FoodChart(nutrient: .energyKcal, beside: .measure(.rhr), days: 30), reader: reader,
                                              dailyRows: rows, today: "2026-12-05")
        XCTAssertEqual(content.second.map(\.value), [50, 60])
        XCTAssertEqual(content.secondMean, 55)
    }

    func testACaffeineChartIsNotHeldToTheEnergyShare() {
        let list = [entry("a", [.energyKcal: 2, .caffeineMg: 80]), entry("b", [.energyKcal: 600]), entry("c", day: "2026-12-02", [.energyKcal: 600])]
        let caffeine = FoodChart.perDay(.caffeineMg, entries: list)
        XCTAssertEqual(caffeine.days, [.init(day: "2026-12-01", value: 80)])
        XCTAssertEqual(caffeine.incomplete, 1)
    }

    func testTheReportEndsBeforeAnUnfinishedToday() async throws {
        let store = try await WhoopStore.inMemory()
        let saved = try await store.saveFoodLogEntries([entry("a", day: "2026-12-04", [.energyKcal: 2_200]), entry("b", day: "2026-12-05", [.energyKcal: 300])])
        XCTAssertTrue(saved)
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let open = await FoodReport.read(reader: reader, days: 7, today: "2026-12-05", references: [:])
        XCTAssertEqual([open.from, open.to], ["2026-11-28", "2026-12-04"])
        XCTAssertEqual(open.energy?.lowKcal, 2_200)
        try await store.setFoodDayComplete("2026-12-05", true)
        let done = await FoodReport.read(reader: reader, days: 7, today: "2026-12-05", references: [:])
        XCTAssertEqual([done.from, done.to], ["2026-11-29", "2026-12-05"])
        XCTAssertEqual(done.loggedDays, 2)
    }
}
