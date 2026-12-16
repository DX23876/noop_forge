import XCTest
@testable import StrandCore
import WhoopStore

/// "Day complete" is no longer a switch (plan "Topf aus Zutaten", N6): a day counts as completely logged once it is
/// over and its logged energy reaches 80 % of the usual intake (the calorie goal while there is no usual intake yet).
/// Days the wearer marked by hand before keep counting. One resolver; every reader asks it.
final class FoodDayCompleteTests: XCTestCase {
    private func entry(_ day: String, kcal: Double) -> FoodLogEntry {
        let totals: FoodNutrientValues = ["energy_kcal": kcal]
        return FoodLogEntry(id: UUID().uuidString, loggedAt: Int(WeightSeries.date(forDay: day)!.timeIntervalSince1970) + 12 * 3600,
                            day: day, meal: nil, foodId: "bls:X", name: "x", grams: 100, per100g: totals, totals: totals,
                            origin: .search, createdAt: 0, updatedAt: 0)
    }

    /// Five days of 2000 kcal before, so the usual intake is 2000.
    private var history: [FoodLogEntry] { (1...5).map { entry("2026-12-0\($0)", kcal: 2_000) } }

    func testADayOverWithEightyPercentOfTheUsualIntakeIsComplete() {
        let entries = history + [entry("2026-12-07", kcal: 1_600), entry("2026-12-08", kcal: 1_599)]
        let days = FoodDayComplete.days(entries: entries, from: "2026-12-07", to: "2026-12-08", today: "2026-12-10",
                                        marked: [], goalKcal: nil)
        XCTAssertEqual(days, ["2026-12-07"], "1600 of 2000 is 80 %, 1599 is not")
    }

    func testTodayIsNeverCompleteYet() {
        let entries = history + [entry("2026-12-10", kcal: 3_000)]
        XCTAssertTrue(FoodDayComplete.days(entries: entries, from: "2026-12-10", to: "2026-12-10", today: "2026-12-10",
                                           marked: [], goalKcal: nil).isEmpty)
    }

    func testWithoutAUsualIntakeTheGoalDecidesAndWithoutAGoalNothingIs() {
        let entries = [entry("2026-12-07", kcal: 1_700)]
        XCTAssertEqual(FoodDayComplete.days(entries: entries, from: "2026-12-07", to: "2026-12-07", today: "2026-12-10",
                                            marked: [], goalKcal: 2_000), ["2026-12-07"])
        XCTAssertTrue(FoodDayComplete.days(entries: entries, from: "2026-12-07", to: "2026-12-07", today: "2026-12-10",
                                           marked: [], goalKcal: nil).isEmpty)
    }

    func testAnOldMarkStillCountsEvenOnAThinDay() {
        let entries = history + [entry("2026-12-07", kcal: 500)]
        XCTAssertEqual(FoodDayComplete.days(entries: entries, from: "2026-12-07", to: "2026-12-07", today: "2026-12-10",
                                            marked: ["2026-12-07"], goalKcal: nil), ["2026-12-07"])
    }

    func testADayWithNothingLoggedIsNeverComplete() {
        XCTAssertTrue(FoodDayComplete.days(entries: history, from: "2026-12-07", to: "2026-12-07", today: "2026-12-10",
                                           marked: [], goalKcal: 2_000).isEmpty)
    }

    func testTheStoreReadsMarksAndEntries() async throws {
        let store = try await WhoopStore.inMemory()
        _ = try await store.saveFoodLogEntries(history + [entry("2026-12-07", kcal: 1_900), entry("2026-12-08", kcal: 100)])
        try await store.setFoodDayComplete("2026-12-08", true)
        let days = await FoodDayComplete.days(store: store, from: "2026-12-06", to: "2026-12-09", today: "2026-12-10")
        XCTAssertEqual(days, ["2026-12-07", "2026-12-08"])
        let one = await FoodDayComplete.isComplete(store: store, day: "2026-12-07", today: "2026-12-10")
        XCTAssertTrue(one)
    }
}
