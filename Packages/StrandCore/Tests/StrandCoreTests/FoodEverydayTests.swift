import Foundation
import XCTest
@testable import StrandCore
import WhoopStore

/// The everyday words, amounts and typed meals (2026-12-26), against the bundled BLS table itself.
final class FoodEverydayTests: XCTestCase {
    private static let directory = FileManager.default.temporaryDirectory.appendingPathComponent("food-everyday-\(UUID().uuidString)")
    private static let catalog = FoodCatalog(directory: directory)
    override class func tearDown() { try? FileManager.default.removeItem(at: directory); super.tearDown() }

    private func prepared() async throws -> FoodCatalog {
        try await Self.catalog.prepareBundled()
        return Self.catalog
    }

    func testEveryListedFoodIsInTheBundledTable() async throws {
        let catalog = try await prepared()
        XCTAssertGreaterThan(FoodEveryday.foods.count, 100)
        for food in FoodEveryday.foods {
            let found = await catalog.item(id: food.id)
            XCTAssertNotNil(found, food.id)
            XCTAssertFalse(food.terms.contains(""), food.id)
            XCTAssertTrue(food.portions.allSatisfy { (1...600).contains($0.grams) }, food.id)
        }
        for (copy, source) in FoodEveryday.sameAs {
            let found = await catalog.item(id: copy)
            XCTAssertNotNil(found, copy)
            XCTAssertNotNil(FoodEveryday.byId[source], "\(copy) takes its amounts from an unlisted \(source)")
        }
    }

    /// Before this list each of these led with something else or found nothing.
    func testAnEverydayWordFindsTheFoodItMeansFirst() async throws {
        let catalog = try await prepared()
        let expected = [
            "ei": "Hühnerei", "Eier": "Hühnerei", "milch": "Vollmilch", "Bananen": "Banane roh", "banane": "Banane roh",
            "apfel": "Apfel roh", "Äpfel": "Apfel roh", "Brokkoli": "Broccoli", "hühnchen": "Hähnchen Brustfilet",
            "käse": "Schnittkäse", "brot": "Roggenmischbrot", "butter": "Butter mild", "quark": "Speisequark",
            "joghurt": "Joghurt mild", "nudeln": "Teigwaren", "spaghetti": "Teigwaren", "kaffee": "Kaffee (Getränk)",
            "bier": "Pilsner", "öl": "Olivenöl", "walnüsse": "Walnuss", "chips": "Kartoffelchips", "wasser": "Trinkwasser",
            "gummibärchen": "Fruchtgummi", "nutella": "Nuss-Nougat", "egg": "Hühnerei", "chicken": "Hähnchen",
            "tomaten": "Tomate roh", "gurke": "Gurke roh", "haferflocken": "Hafer Flocken", "reis": "Reis gekocht",
        ]
        for (query, name) in expected {
            let first = await catalog.search(query).first?.name ?? "nothing"
            XCTAssertTrue(first.hasPrefix(name), "\(query): \(first)")
        }
    }

    func testPluralsSynonymsAndTypingErrorsStillFind() async throws {
        let catalog = try await prepared()
        let cooked = await catalog.search("brokkoli gekocht").first?.name
        XCTAssertEqual(cooked, "Broccoli gekocht")
        let rice = await catalog.search("gekochter reis", limit: 5).map(\.name)
        XCTAssertTrue(rice.contains { $0.hasPrefix("Reis") && $0.contains("gekocht") }, "\(rice)")
        for (typed, name) in ["mozarella": "Mozzarella", "hänchenbrust": "Hähnchen", "brokoli": "Broccoli", "avokado": "Avocado"] {
            let found = await catalog.search(typed, limit: 5).map(\.name)
            XCTAssertTrue(found.contains { $0.hasPrefix(name) }, "\(typed): \(found)")
        }
        // A short word with an error is another word, and a strict search finds nothing.
        let short = await catalog.search("xqz")
        XCTAssertTrue(short.isEmpty)
        let strict = await catalog.search("mozarella", forgiving: false)
        XCTAssertTrue(strict.isEmpty)
    }

    func testDistanceCountsSwapsAndUnfinishedWords() {
        XCTAssertEqual(FoodSearchText.prefixDistance("mozarella", "mozzarella"), 1)
        XCTAssertEqual(FoodSearchText.prefixDistance("bananne", "banane"), 1)
        XCTAssertEqual(FoodSearchText.prefixDistance("tomaet", "tomate"), 1)
        XCTAssertEqual(FoodSearchText.prefixDistance("hafre", "haferflocken"), 1)
        XCTAssertEqual(FoodSearchText.prefixDistance("apfel", "apfelsaft"), 0)
    }

    func testWhatTheWearerEatsOftenComesFirst() async throws {
        let catalog = try await prepared()
        let gouda = "bls:M402600"
        let once = await catalog.search("käse", timesLogged: [gouda: 1]).first?.id
        XCTAssertEqual(once, gouda)
        // One odd entry does not push the everyday meaning aside, a habit does.
        let milk = "bls:S530000"
        let rare = await catalog.search("milch", timesLogged: [milk: 1]).first?.name
        XCTAssertEqual(rare?.hasPrefix("Vollmilch"), true)
        let habit = await catalog.search("milch", timesLogged: [milk: 200]).first?.id
        XCTAssertEqual(habit, milk)
    }

    func testAnOwnFoodWithTheWordInsideDoesNotHideTheFood() async throws {
        let catalog = try await prepared()
        let store = try await WhoopStore.inMemory()
        for index in 0..<45 {
            let food = FoodItem(id: "own:new", source: .own, name: "Reismix \(index)", per100g: NutrientAmounts([.energyKcal: 100]))
            _ = await FoodLibrary.saveOwn(store: store, food, origin: .own)
        }
        let egg = await FoodLibrary.search(store: store, catalog: catalog, query: "ei").first?.name
        XCTAssertEqual(egg?.hasPrefix("Hühnerei"), true)
        let rice = await FoodLibrary.search(store: store, catalog: catalog, query: "reis")
        XCTAssertEqual(rice.first?.source, .own)
        XCTAssertTrue(rice.contains { $0.source == .bls }, "own foods filled the whole list")
    }

    // MARK: Amounts

    func testEverydayFoodsOfferTheirHouseholdAmounts() async throws {
        let catalog = try await prepared()
        let foundEgg = await catalog.item(id: "bls:E111100")
        let egg = try XCTUnwrap(foundEgg)
        XCTAssertEqual(egg.servingG, 55)
        XCTAssertEqual(egg.servingLabel, "1 Ei")
        let options = FoodPortions.options(for: egg, lastAmount: 110)
        XCTAssertEqual(options.map(\.amount), [55, 110, 165, 50, 100, 250])
        XCTAssertEqual(options[1].kind, .household(label: "1 Ei", count: 2))
        XCTAssertEqual(FoodPortions.householdLabel(for: egg, amount: 55), "1 Ei (55 g)")
        XCTAssertNil(FoodPortions.householdLabel(for: egg, amount: 100))
        // Dried banana is no piece of banana.
        let dried = await catalog.item(id: "bls:F503400")
        XCTAssertNotNil(dried)
        XCTAssertNil(dried?.servingG)
    }

    // MARK: A typed meal

    func testALineIsSplitIntoFoodsAndAmounts() {
        typealias P = FoodPhrase.Part
        XCTAssertEqual(FoodPhrase.parse("2 Eier, 150g Reis und 1 Scheibe Toast mit Butter"),
                       [P(food: "eier", measure: .count(2)), P(food: "reis", measure: .mass(150)),
                        P(food: "toast", measure: .household(1, .slice)), P(food: "butter", measure: .none)])
        XCTAssertEqual(FoodPhrase.parse("0,5 l Milch"), [P(food: "milch", measure: .mass(500))])
        XCTAssertEqual(FoodPhrase.parse("Reis 200 g"), [P(food: "reis", measure: .mass(200))])
        XCTAssertEqual(FoodPhrase.parse("ein halbes Brötchen"), [P(food: "brötchen", measure: .count(0.5))])
        XCTAssertEqual(FoodPhrase.parse("1½ EL Öl"), [P(food: "öl", measure: .household(1.5, .tbsp))])
        XCTAssertEqual(FoodPhrase.parse("2x banane"), [P(food: "banane", measure: .count(2))])
        XCTAssertEqual(FoodPhrase.parse("two slices of bread and an apple"),
                       [P(food: "bread", measure: .household(2, .slice)), P(food: "apple", measure: .count(1))])
        XCTAssertEqual(FoodPhrase.parse("milch 3,5 % fett"), [P(food: "milch 3.5 % fett", measure: .none)])
        XCTAssertEqual(FoodPhrase.parse(" , 12 , "), [])
        XCTAssertFalse(FoodPhrase.isPhrase("haferflocken"))
        XCTAssertFalse(FoodPhrase.isPhrase("hafer flocken"))
        XCTAssertTrue(FoodPhrase.isPhrase("3 eier"))
    }

    func testATypedMealIsWeighedAndSaysWhatItAssumed() async throws {
        let catalog = try await prepared()
        let store = try await WhoopStore.inMemory()
        let reading = await FoodPhrase.read(store: store, catalog: catalog, "2 Eier, 150g Reis, 2 Scheiben Toast mit Butter und xqzvw")
        XCTAssertEqual(reading.lines.map(\.grams), [110, 150, 50, 5])
        XCTAssertEqual(reading.lines.map(\.assumed), [false, false, false, true])
        XCTAssertEqual(reading.lines[2].portionLabel, "2 × 1 Scheibe (50 g)")
        XCTAssertEqual(reading.unmatched, ["xqzvw"])
    }

    func testAMeasureTheFoodHasNoWeightForIsMarked() {
        let lasagne = FoodItem(id: "bls:X", source: .bls, name: "Lasagne", per100g: NutrientAmounts([.energyKcal: 150]))
        XCTAssertTrue(FoodPhrase.weigh(.count(2), of: lasagne, lastGrams: nil).assumed)
        XCTAssertEqual(FoodPhrase.weigh(.none, of: lasagne, lastGrams: 320).grams, 320)
        XCTAssertFalse(FoodPhrase.weigh(.mass(80), of: lasagne, lastGrams: nil).assumed)
    }
}
