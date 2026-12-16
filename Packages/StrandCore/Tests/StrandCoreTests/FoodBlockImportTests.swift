import XCTest
@testable import StrandCore
import WhoopStore

/// Logging a settled block (plan "Topf aus Zutaten", review finding 6): a single plate is logged without a pot, and
/// a block that is a pot already kept is cooked again in that pot, never saved twice.
final class FoodBlockImportTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_797_073_200)

    private func food(_ id: String, _ name: String, kcal: Double) -> FoodItem {
        FoodItem(id: id, source: .bls, name: name, per100g: NutrientAmounts([.energyKcal: kcal]))
    }

    private func block(name: String, servings: Double, stated: Bool = true) -> FoodBlockPreview.Block {
        let lines = [
            FoodBlockMatch.Result(line: .init(original: "Hack", amount: 500, unit: .g), item: food("bls:U010100", "Rind Hackfleisch, roh", kcal: 224),
                                  status: .sure, reasons: [.nameMatched]),
            FoodBlockMatch.Result(line: .init(original: "Nudeln", amount: 400, unit: .g), item: food("bls:E510000", "Teigwaren, roh", kcal: 356),
                                  status: .sure, reasons: [.nameMatched]),
        ]
        return FoodBlockPreview.Block(block: FoodBlock(name: name, servings: servings, servingsStated: stated,
                                                       lines: lines.map(\.line)),
                                      lines: lines, eatenAt: nil)
    }

    func testASinglePlateIsLoggedWithoutAPot() async throws {
        let store = try await WhoopStore.inMemory()
        let logged = await FoodBlockImport.log(block(name: "Teller", servings: 1, stated: false), store: store, now: now)
        XCTAssertNil(logged?.pot, "a plate eaten whole is no pot")
        XCTAssertEqual(logged?.entries.count, 2)
        XCTAssertEqual(logged?.entries.map(\.grams), [500, 400])
        let pots = try await store.foodRecipes()
        XCTAssertTrue(pots.isEmpty)
    }

    func testTheSamePotPastedAgainIsCookedAgainInItsPot() async throws {
        let store = try await WhoopStore.inMemory()
        let first = await FoodBlockImport.log(block(name: "Bolognese", servings: 4), store: store, now: now)
        XCTAssertNotNil(first?.pot)
        let second = await FoodBlockImport.log(block(name: " bolognese ", servings: 4), store: store,
                                               now: now.addingTimeInterval(7 * 86_400))
        let pots = try await store.foodRecipes()
        XCTAssertEqual(pots.count, 1, "the same pot is not saved twice")
        XCTAssertEqual(second?.pot?.id, first?.pot?.id)
        XCTAssertEqual(pots.first?.servingsLeft, 3, "cooked again: full, less the portion eaten now")

        _ = await FoodBlockImport.log(block(name: "Bolognese", servings: 6), store: store, now: now)
        let afterOther = try await store.foodRecipes()
        XCTAssertEqual(afterOther.count, 2, "other portions make another pot")
    }
}
