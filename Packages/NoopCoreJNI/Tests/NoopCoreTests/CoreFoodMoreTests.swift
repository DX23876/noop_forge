import Foundation
import XCTest
import StrandCore
import WhoopStore
@testable import NoopCore

/// The wire of the additions of 2026-12-26, as Kotlin sends and reads it.
@MainActor
final class CoreFoodMoreTests: XCTestCase {
    private func object(_ answer: String?) throws -> [String: Any] {
        try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(try XCTUnwrap(answer).utf8)) as? [String: Any], answer ?? "")
    }

    func testAnOwnTargetReachesTheNutrientRows() async throws {
        let store = try await WhoopStore.inMemory()
        let set = try object(await CoreFood.run("food.target", args: ["targets": "", "nutrient": "salt_g", "kind": "atMost", "text": "3,5"], store: store))
        let targets = try XCTUnwrap(set["targets"] as? String)
        let report = try object(await CoreFood.run("food.nutrients", args: ["day": "2026-12-01", "sex": "male", "age": 40, "targets": targets], store: store))
        let row = try XCTUnwrap((report["rows"] as? [[String: Any]])?.first { $0["nutrient"] as? String == "salt_g" })
        let reference = try XCTUnwrap(row["reference"] as? [String: Any])
        XCTAssertEqual(reference["amount"] as? Double, 3.5)
        XCTAssertEqual(reference["source"] as? String, FoodNutrientTargets.ownSource)
        let cleared = try object(await CoreFood.run("food.target", args: ["targets": targets, "nutrient": "salt_g", "text": ""], store: store))
        XCTAssertEqual(cleared["targets"] as? String, "")
        let refused = try object(await CoreFood.run("food.target", args: ["targets": targets, "nutrient": "salt_g", "text": "x"], store: store))
        XCTAssertNotNil(refused["error"])
    }

    func testACheckedRecipeBecomesAPotWithItsCookedWeight() async throws {
        let store = try await WhoopStore.inMemory()
        let oats = FoodItem(id: "bls:C133000", source: .bls, name: "Hafer", per100g: NutrientAmounts([.energyKcal: 370]))
        let item = try JSONSerialization.jsonObject(with: JSONEncoder().encode(oats))
        let saved = try object(await CoreFood.run("food.recipeTextSave", args: ["name": "Porridge", "servings": 2.0, "cookedGrams": 600.0,
                                                                              "items": [["item": item, "grams": 100.0]]], store: store))
        let pot = try XCTUnwrap(saved["pot"] as? [String: Any])
        XCTAssertEqual(pot["cookedGrams"] as? Double, 600)
        XCTAssertEqual(pot["weight"] as? Double, 600)
        // Changing the pot over the wire keeps the weight.
        let changed = try object(await CoreFood.run("food.potChange", args: ["pot": pot, "restate": false], store: store))
        XCTAssertNil(changed["error"])
        let stored = try await store.foodRecipes()
        XCTAssertEqual(stored.first?.cookedGrams, 600)
        // A plate of 300 g is one of its two portions.
        let plate = try object(await CoreFood.run("food.potLog", args: ["id": pot["id"] ?? "", "grams": 300.0], store: store))
        let logged = try XCTUnwrap(plate["entries"] as? [[String: Any]])
        XCTAssertEqual(logged.first?["grams"] as? Double ?? 0, 50, accuracy: 1e-9)
        let nothing = try object(await CoreFood.run("food.potLog", args: ["id": pot["id"] ?? "", "grams": 0.0], store: store))
        XCTAssertNotNil(nothing["error"])
        let empty = try object(await CoreFood.run("food.recipeTextSave", args: ["name": "Nothing", "items": []], store: store))
        XCTAssertNotNil(empty["error"])
    }

    /// The search field asks on every pause; a plain food name answers without lines.
    func testAPlainNameIsNoPhrase() async throws {
        let store = try await WhoopStore.inMemory()
        let answer = try object(await CoreFood.run("food.phrase", args: ["text": "Apfel"], store: store))
        XCTAssertEqual((answer["lines"] as? [Any])?.count, 0)
    }

    func testChartsAreAddedOnceAndRemoved() async throws {
        let store = try await WhoopStore.inMemory()
        var answer = try object(await CoreFood.run("food.charts", args: ["stored": "salt_g|weight|90", "add": "iron_mg||30"], store: store))
        XCTAssertEqual(answer["stored"] as? String, "iron_mg||30,salt_g|weight|90")
        answer = try object(await CoreFood.run("food.charts", args: ["stored": "iron_mg||30,salt_g|weight|90", "add": "salt_g|weight|90"], store: store))
        XCTAssertEqual(answer["stored"] as? String, "salt_g|weight|90,iron_mg||30")
        answer = try object(await CoreFood.run("food.charts", args: ["stored": "iron_mg||30", "remove": "iron_mg||30"], store: store))
        XCTAssertEqual(answer["stored"] as? String, "")
        XCTAssertEqual((answer["spans"] as? [Int]), FoodChart.spans)
    }

    func testChartAndReportReadThroughTheReader() async throws {
        let store = try await WhoopStore.inMemory()
        let entry = FoodLog.quickEntry(name: "Lunch", kcal: 700, proteinG: 30, carbsG: 80, fatG: 20,
                                       at: WeightSeries.date(forDay: "2026-12-01")!.addingTimeInterval(3_600 * 12), meal: .lunch)
        let saved = await FoodLog.save(store: store, [entry])
        XCTAssertTrue(saved)
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let chart = try object(await CoreFoodMore.read("food.chart", args: ["chart": "energy_kcal|weight|30", "today": "2026-12-05"], reader: reader))
        XCTAssertEqual((chart["first"] as? [[String: Any]])?.first?["value"] as? Double, 700)
        let report = try object(await CoreFoodMore.read("food.report", args: ["days": 7, "today": "2026-12-05", "sex": "female", "age": 30], reader: reader))
        XCTAssertEqual(report["loggedDays"] as? Int, 1)
        XCTAssertEqual((report["energy"] as? [String: Any])?["kcal"] as? Double, 700)
        XCTAssertEqual(((report["nutrients"] as? [String: Any])?["netCarbs"] as? [String: Any])?["net"] as? Double, 80)
    }

    /// A swap in the meal card is remembered for its word, and a wrong place is refused.
    func testAChosenFoodIsRememberedOverTheWire() async throws {
        let store = try await WhoopStore.inMemory()
        let done = try object(await CoreFood.run("food.choose", args: ["word": "milch", "foodId": "bls:C660000", "place": "meal"], store: store))
        XCTAssertEqual(done["ok"] as? Bool, true)
        let kept = try await store.foodChoices()
        XCTAssertEqual(kept.map(\.foodId), ["bls:C660000"])
        let refused = try object(await CoreFood.run("food.choose", args: ["word": "milch", "foodId": "bls:C660000", "place": "shop"], store: store))
        XCTAssertNotNil(refused["error"])
    }
}
