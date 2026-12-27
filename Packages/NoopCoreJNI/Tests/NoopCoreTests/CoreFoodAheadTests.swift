import Foundation
import XCTest
import StrandCore
import WhoopStore
@testable import NoopCore

/// The wire of supplements, food planned ahead and the usual foods of a meal (2026-12-27).
@MainActor
final class CoreFoodAheadTests: XCTestCase {
    private func object(_ answer: String?) throws -> [String: Any] {
        try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(try XCTUnwrap(answer).utf8)) as? [String: Any], answer ?? "")
    }

    private func bread() throws -> Any {
        let food = FoodItem(id: "own:ahead-bread", source: .own, name: "Brot", per100g: NutrientAmounts([.energyKcal: 250]))
        return try JSONSerialization.jsonObject(with: JSONEncoder().encode(food))
    }

    func testAProductTypedInUnitsReachesTheDaysNutrients() async throws {
        let store = try await WhoopStore.inMemory()
        let day = LogicalDay.key(Date())
        let form = try object(await CoreFood.run("food.supplementForm", args: [:], store: store))
        let first = try XCTUnwrap((form["fields"] as? [[String: Any]])?.first)
        XCTAssertEqual(first["nutrient"] as? String, "vitamin_d_ug")
        XCTAssertEqual((first["units"] as? [[String: Any]])?.compactMap { $0["name"] as? String }, ["IU", "µg"])

        let saved = try object(await CoreFood.run("food.supplementSave", args: [
            "name": "D3", "doseLabel": "1 drop", "amounts": [["nutrient": "vitamin_d_ug", "text": "1000", "unit": 0]]], store: store))
        let id = try XCTUnwrap(saved["id"] as? String)
        let refused = try object(await CoreFood.run("food.supplementSave", args: [
            "name": "D3", "amounts": [["nutrient": "vitamin_d_ug", "text": "a lot", "unit": 0]]], store: store))
        XCTAssertNotNil(refused["error"])

        _ = await CoreFood.run("food.supplementTake", args: ["id": id, "day": day], store: store)
        let read4 = await CoreFood.run("food.supplements", args: ["day": day], store: store)
        var rows = try XCTUnwrap(try object(read4)["rows"] as? [[String: Any]])
        XCTAssertEqual(rows.first?["doses"] as? Double, 1)

        // A day with nothing but a drop is no logged day; with food on it the drop counts.
        let label: [String: Any] = ["day": day, "span": "day", "sex": "male", "age": 40]
        let empty = try object(await CoreFood.run("food.nutrients", args: label, store: store))
        let unlogged = (empty["rows"] as? [[String: Any]])?.first { $0["nutrient"] as? String == "vitamin_d_ug" }
        XCTAssertEqual(unlogged?["supplementAverage"] as? Double ?? 0, 0)
        let line: [String: Any] = ["item": try bread(), "grams": 50.0]
        _ = await CoreFood.run("food.aheadAdd", args: ["day": day, "meal": "breakfast", "items": [line]], store: store)
        let plan = try object(await CoreFood.run("food.ahead", args: ["day": day], store: store))
        let planned = (plan["meals"] as? [[String: Any]])?.flatMap { $0["items"] as? [[String: Any]] ?? [] }.compactMap { $0["id"] as? String }
        _ = await CoreFood.run("food.aheadEat", args: ["ids": try XCTUnwrap(planned)], store: store)
        let report = try object(await CoreFood.run("food.nutrients", args: label, store: store))
        let vitamin = try XCTUnwrap((report["rows"] as? [[String: Any]])?.first { $0["nutrient"] as? String == "vitamin_d_ug" })
        XCTAssertEqual(vitamin["supplementAverage"] as? Double ?? 0, 25, accuracy: 1e-9)

        _ = await CoreFood.run("food.supplementUntake", args: ["id": id, "day": day], store: store)
        let read3 = await CoreFood.run("food.supplements", args: ["day": day], store: store)
        rows = try XCTUnwrap(try object(read3)["rows"] as? [[String: Any]])
        XCTAssertEqual(rows.first?["doses"] as? Double, 0)
        _ = await CoreFood.run("food.supplementDelete", args: ["id": id], store: store)
        let read2 = await CoreFood.run("food.supplements", args: ["day": day], store: store)
        XCTAssertEqual((try object(read2)["rows"] as? [Any])?.count, 0)
    }

    func testAPlannedMealIsEatenOnce() async throws {
        let store = try await WhoopStore.inMemory()
        let day = LogicalDay.key(Date())
        let planned = try object(await CoreFood.run("food.aheadAdd", args: ["day": day, "meal": "dinner", "items": [["item": bread(), "grams": 100.0]]],
                                                    store: store))
        XCTAssertNil(planned["error"])
        var plan = try object(await CoreFood.run("food.ahead", args: ["day": day], store: store))
        XCTAssertEqual(plan["kcal"] as? Double, 250)
        XCTAssertEqual(plan["canEat"] as? Bool, true)
        let meal = try XCTUnwrap((plan["meals"] as? [[String: Any]])?.first)
        XCTAssertEqual(meal["kind"] as? String, "dinner")
        let id = try XCTUnwrap((meal["items"] as? [[String: Any]])?.first?["id"] as? String)
        _ = await CoreFood.run("food.aheadChange", args: ["id": id, "day": day, "grams": 80.0], store: store)

        let eaten = try object(await CoreFood.run("food.aheadEat", args: ["ids": [id]], store: store))
        let entry = try XCTUnwrap((eaten["entries"] as? [[String: Any]])?.first)
        XCTAssertEqual(entry["grams"] as? Double, 80)
        let again = try object(await CoreFood.run("food.aheadEat", args: ["ids": [id]], store: store))
        XCTAssertNotNil(again["error"])
        plan = try object(await CoreFood.run("food.ahead", args: ["day": day], store: store))
        XCTAssertEqual((plan["meals"] as? [Any])?.count, 0)

        // The logged food planned again, then taken back.
        let more = try object(await CoreFood.run("food.aheadAdd", args: ["day": day, "meal": "lunch", "ids": [entry["id"] ?? ""]], store: store))
        XCTAssertNil(more["error"])
        plan = try object(await CoreFood.run("food.ahead", args: ["day": day], store: store))
        let second = try XCTUnwrap(((plan["meals"] as? [[String: Any]])?.first?["items"] as? [[String: Any]])?.first?["id"] as? String)
        let read1 = await CoreFood.run("food.aheadRemove", args: ["ids": [second]], store: store)
        XCTAssertEqual(try object(read1)["ok"] as? Bool, true)
        let nothing = try object(await CoreFood.run("food.aheadAdd", args: ["day": day, "meal": "lunch"], store: store))
        XCTAssertNotNil(nothing["error"])
    }

    func testTheUsualFoodsNameTheirMeal() async throws {
        let store = try await WhoopStore.inMemory()
        let answer = try object(await CoreFood.run("food.usual", args: ["day": "2026-12-01", "meal": "breakfast"], store: store))
        XCTAssertEqual(answer["kind"] as? String, "breakfast")
        XCTAssertEqual((answer["items"] as? [Any])?.count, 0)
    }

    func testTakingAnswersWhatHealthConnectNeeds() async throws {
        let store = try await WhoopStore.inMemory()
        let day = LogicalDay.key(Date())
        for (name, nutrient) in [("D3", "vitamin_d_ug"), ("Zink", "zinc_mg")] {
            _ = await CoreFood.run("food.supplementSave", args: ["name": name, "amounts": [["nutrient": nutrient, "text": "10", "unit": 0]]], store: store)
        }
        let before = try object(await CoreFood.run("food.supplements", args: ["day": day], store: store))
        XCTAssertEqual(before["offersAll"] as? Bool, true)
        let all = try object(await CoreFood.run("food.supplementTakeAll", args: ["day": day], store: store))
        let intakes = try XCTUnwrap(all["intakes"] as? [[String: Any]])
        XCTAssertEqual(intakes.count, 2)
        let zinc = try XCTUnwrap(intakes.first { $0["name"] as? String == "Zink" })
        XCTAssertEqual((zinc["totals"] as? [String: Double])?["zinc_mg"], 10)
        XCTAssertNotNil(zinc["takenAt"] as? Int)
        let id = try XCTUnwrap(zinc["supplementId"] as? String)
        let twice = try object(await CoreFood.run("food.supplementTake", args: ["id": id, "day": day, "onlyFirst": true], store: store))
        XCTAssertEqual((twice["intakes"] as? [Any])?.count, 0)
        let back = try object(await CoreFood.run("food.supplementUntake", args: ["id": id, "day": day], store: store))
        XCTAssertEqual(back["ids"] as? [String], [zinc["id"] as? String].compactMap { $0 })
    }
}
