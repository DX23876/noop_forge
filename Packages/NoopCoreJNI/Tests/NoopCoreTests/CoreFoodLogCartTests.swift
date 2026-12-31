import Foundation
import XCTest
import StrandCore
import WhoopStore
@testable import NoopCore

/// Android logs a cart through `food.logCart`, iOS through
/// `FoodCartLog.log` directly. Both must store the same entry for the same cart: before 2026-12-08 Android stored a
/// recipe cart as `search` and dropped the meal photo (code-health 2026-12-08, item 7).
@MainActor
final class CoreFoodLogCartTests: XCTestCase {
    private let at = Date(timeIntervalSince1970: 1_762_600_000)
    private let oats = FoodItem(id: "bls:C133000", source: .bls, name: "Haferflocken",
                                per100g: NutrientAmounts([.energyKcal: 370, .proteinG: 13]))
    private let porridge = FoodItem(id: "recipe:abc", source: .recipe, name: "Porridge",
                                    per100g: NutrientAmounts([.energyKcal: 120]))
    private let found = FoodItem(id: "off:4000000000001", source: .online, name: "EIWEISS BROT",
                                 per100g: NutrientAmounts([.energyKcal: 260, .proteinG: 24]), barcode: "4000000000001")

    /// A cart line as Kotlin's `CoreFood.logCart` sends it.
    private func wire(_ item: FoodItem, grams: Double, portionLabel: String? = nil, photoId: String? = nil) throws -> [String: Any] {
        let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: JSONEncoder().encode(item)) as? [String: Any])
        var line: [String: Any] = ["item": json, "grams": grams]
        if let portionLabel { line["portionLabel"] = portionLabel }
        if let photoId { line["photoId"] = photoId }
        return line
    }

    private func entries(_ answer: String) throws -> [[String: Any]] {
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(answer.utf8)) as? [String: Any], answer)
        return try XCTUnwrap(object["entries"] as? [[String: Any]], answer)
    }

    func testARecipeCartThroughTheOpIsStoredAsRecipe() async throws {
        let store = try await WhoopStore.inMemory()
        // Kotlin sent `origin: search` for every cart; the rule is the core's now, whatever the caller says.
        let answer = await CoreFood.run("food.logCart", args: [
            "items": [try wire(oats, grams: 50), try wire(porridge, grams: 300)],
            "at": at.timeIntervalSince1970, "origin": "search", "meal": "breakfast"], store: store)
        XCTAssertEqual(try entries(answer).map { $0["origin"] as? String }, ["recipe", "recipe"])
        let stored = try await store.foodLogEntries(from: "0000-00-00", to: "9999-99-99")
        XCTAssertEqual(Set(stored.map(\.origin)), [.recipe])
    }

    func testThePhotoIdOfALineReachesTheStore() async throws {
        let store = try await WhoopStore.inMemory()
        let answer = await CoreFood.run("food.logCart", args: [
            "items": [try wire(oats, grams: 50, photoId: "p1")], "at": at.timeIntervalSince1970], store: store)
        XCTAssertEqual(try entries(answer).first?["photoId"] as? String, "p1")
        let stored = try await store.foodLogEntries(from: "0000-00-00", to: "9999-99-99")
        XCTAssertEqual(stored.map(\.photoId), ["p1"])
    }

    /// "As usual" on Android copies by id: the copy shows the group's picture, a copy the wearer asks for keeps its photo.
    func testACopyLeavesThePhotoOutOnlyWhenAskedTo() async throws {
        let store = try await WhoopStore.inMemory()
        let logged = await CoreFood.run("food.logCart", args: [
            "items": [try wire(oats, grams: 50, photoId: "p1")], "at": at.timeIntervalSince1970], store: store)
        let id = try XCTUnwrap(try entries(logged).first?["id"] as? String)
        let plain = await CoreFood.run("food.copy", args: ["ids": [id], "days": ["2026-11-09"]], store: store)
        XCTAssertEqual(try entries(plain).first?["photoId"] as? String, "p1")
        let usual = await CoreFood.run("food.copy", args: ["ids": [id], "days": ["2026-11-10"], "withoutPhotos": true], store: store)
        XCTAssertNil(try entries(usual).first?["photoId"] as? String)
    }

    /// The evening sentence names the food group the plan keeps rare once it brought a quarter of the day, and
    /// says nothing about a plan that is not there.
    func testTheEveningSentenceNamesWhatThePlanKeepsRare() async throws {
        let store = try await WhoopStore.inMemory()
        let logged = await CoreFood.run("food.logCart", args: [
            "items": [try wire(oats, grams: 300)], "at": at.timeIntervalSince1970], store: store)
        let day = try XCTUnwrap(try entries(logged).first?["day"] as? String)
        // As Kotlin's `CoreDietPlan.Plan.json` writes it.
        let plan = """
        {"goal":"lose","mode":"simple","pacePercent":0.5,"form":"keto","strength":false,"steering":"coached","keep":[],
         "startDay":"2025-11-01","startWeightKg":90,"adjustmentKcal":0,"hideNumbers":false,"pregnantOrNursing":false}
        """
        let args: [String: Any] = ["day": day, "sex": "male", "age": 40]
        let with = await CoreFood.run("food.sentence", args: args.merging(["plan": plan]) { $1 }, store: store)
        let read = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(with.utf8)) as? [String: Any], with)
        XCTAssertEqual(read["offPlan"] as? String, "grains")
        let without = await CoreFood.run("food.sentence", args: args, store: store)
        XCTAssertFalse(without.contains("offPlan"), without)
    }

    func testAnOnlineResultThroughTheOpIsKeptOnceAsTheWearersOwn() async throws {
        let store = try await WhoopStore.inMemory()
        for grams in [60.0, 30.0] {
            _ = await CoreFood.run("food.logCart", args: [
                "items": [try wire(found, grams: grams)], "at": at.timeIntervalSince1970], store: store)
        }
        let own = try await store.customFoods()
        XCTAssertEqual(own.map(\.sourceId), [found.id])
        let stored = try await store.foodLogEntries(from: "0000-00-00", to: "9999-99-99")
        XCTAssertEqual(Set(stored.compactMap(\.foodId)), Set(own.map(\.id)))
    }

    func testALineThatDoesNotReadRefusesTheWholeCart() async throws {
        let store = try await WhoopStore.inMemory()
        let answer = await CoreFood.run("food.logCart", args: [
            "items": [try wire(oats, grams: 50), ["item": ["id": "x"], "grams": 10]], "at": at.timeIntervalSince1970],
                                        store: store)
        XCTAssertEqual(answer, #"{"error":"invalid"}"#)
        let stored = try await store.foodLogEntries(from: "0000-00-00", to: "9999-99-99")
        XCTAssertTrue(stored.isEmpty)
    }

    /// The same cart through each platform's door stores the same rows, apart from the fresh ids and stamps.
    func testBothPlatformEntryPointsStoreTheSameEntries() async throws {
        func comparable(_ entries: [FoodLogEntry]) -> [String] {
            entries.sorted { $0.name < $1.name }.map { e in
                let food = e.foodId.map { $0.hasPrefix("own:") ? "own" : $0 } ?? "-"
                return [e.name, food, e.day, "\(e.loggedAt)", e.meal ?? "-", "\(e.grams ?? -1)", e.portionLabel ?? "-",
                        e.origin.rawValue, e.recipeId ?? "-", e.photoId ?? "-",
                        e.totals.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: ",")]
                    .joined(separator: "|")
            }
        }
        let iosStore = try await WhoopStore.inMemory()
        let lines: [FoodCartLog.Line] = [.init(item: oats, grams: 50, portionLabel: "1 bowl", photoId: "p1"),
                                         .init(item: porridge, grams: 300, photoId: "p1"),
                                         .init(item: found, grams: 60, photoId: "p1")]
        _ = await FoodCartLog.log(lines, at: at, meal: .breakfast, store: iosStore)

        let androidStore = try await WhoopStore.inMemory()
        _ = await CoreFood.run("food.logCart", args: [
            "items": try lines.map { try wire($0.item, grams: $0.grams, portionLabel: $0.portionLabel, photoId: $0.photoId) },
            "at": at.timeIntervalSince1970, "meal": "breakfast"], store: androidStore)

        let ios = try await iosStore.foodLogEntries(from: "0000-00-00", to: "9999-99-99")
        let android = try await androidStore.foodLogEntries(from: "0000-00-00", to: "9999-99-99")
        XCTAssertEqual(ios.count, 3)
        XCTAssertEqual(comparable(android), comparable(ios))
    }

    /// The coach's part follows the save, by the name the save answered, and once.
    func testTheCoachsPartIsAskedForByTheCartsName() async throws {
        CoreCoach.resetForTesting()
        defer { CoreCoach.resetForTesting() }
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let answer = await CoreFood.run("food.logCart", args: [
            "items": [try wire(porridge, grams: 300)], "at": at.timeIntervalSince1970, "meal": "dinner"], store: store)
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(answer.utf8)) as? [String: Any])
        let cart = try XCTUnwrap(object["cart"] as? String)
        let before = try await store.foodLogEntries(from: "0000-00-00", to: "9999-99-99")
        let done = await CoreCoach.run("coach.foodCartComplete", args: ["cart": cart, "fillGaps": true], reader: reader)
        let wired = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(done.utf8)) as? [String: Any], done)
        XCTAssertEqual((wired["restated"] as? [Any])?.count, 0, "a recipe has no gaps to fill")
        XCTAssertEqual(wired["classified"] as? Int, 0)
        let after = try await store.foodLogEntries(from: "0000-00-00", to: "9999-99-99")
        XCTAssertEqual(after, before)
        let again = await CoreCoach.run("coach.foodCartComplete", args: ["cart": cart], reader: reader)
        XCTAssertEqual(again, #"{"error":"notFound"}"#)
    }
}
