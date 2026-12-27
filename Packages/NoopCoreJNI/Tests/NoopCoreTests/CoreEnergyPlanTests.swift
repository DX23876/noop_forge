import XCTest
import StrandAnalytics
import StrandCore
import WhoopStore
@testable import NoopCore

/// The Energy Plan on Android (parity plan 2.3): logged intake and the profile reach the shared formulas, and a
/// typed intake lands in the manual lane the balance reads.
@MainActor
final class CoreEnergyPlanTests: XCTestCase {
    func testPlanPricesTheFormulasAndRecordsTodaysIntake() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let settings = CoreGoalEnergy.settings(["sex": "male", "energyProfile":
            ["weightKg": 90.0, "heightCm": 180.0, "age": 40.0, "maxHR": 185.0]])
        let empty = await CoreEnergyPlan.plan(reader: reader, settings: CoreGoalEnergy.settings([:]),
                                              activity: .light, targetKgPerWeek: 0)
        XCTAssertFalse(empty.available)

        let recorded = await CoreEnergyPlan.recordIntake(store: store, kcal: 2_400)
        XCTAssertTrue(recorded)
        let plan = await CoreEnergyPlan.plan(reader: reader, settings: settings, activity: .moderate, targetKgPerWeek: -0.5)
        XCTAssertTrue(plan.available)
        XCTAssertEqual(plan.todayIntakeKcal, 2_400)
        XCTAssertEqual(plan.formulas.count, BasalFormula.allCases.count)
        XCTAssertEqual(plan.formulas.first { $0.formula == "katchMcArdle" }?.available, false)
        let basal = try XCTUnwrap(plan.formulas.first { $0.formula == plan.currentFormula }?.basalKcal)
        XCTAssertEqual(try XCTUnwrap(plan.formulaTdeeKcal), basal * ActivityLevel.moderate.factor, accuracy: 1)
        XCTAssertNotNil(plan.targetDailyKcal)
        let zero = await CoreEnergyPlan.recordIntake(store: store, kcal: 0)
        XCTAssertTrue(zero)
    }

    /// The plan page's sentences and the day entered by hand come from the shared words the iPhone shows.
    func testThePageGetsItsWordsAndADayEnteredByHand() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let settings = CoreGoalEnergy.settings(["sex": "male", "energyProfile":
            ["weightKg": 90.0, "heightCm": 180.0, "age": 40.0, "maxHR": 185.0]])
        let today = StoreReader.localDayKey(Date())
        let typed = await CoreEnergyPlan.recordDay(store: store, day: today, kcal: 2_400, proteinG: 180, carbsG: 200, fatG: 40)
        XCTAssertTrue(typed)
        let plan = await CoreEnergyPlan.plan(reader: reader, settings: settings, activity: .light, targetKgPerWeek: -0.5)
        XCTAssertTrue(plan.hasBody)
        XCTAssertEqual(plan.todayProteinG, 180)
        let words = try XCTUnwrap(plan.words)
        XCTAssertTrue(words.typedToday)
        XCTAssertEqual(words.nutritionSource, "Source: Manual")
        // The number's grouping follows the machine's region ("1.880", "1,880"), so it is left out of the comparison.
        XCTAssertEqual(words.macroMismatch?.replacingOccurrences(of: "1[^0-9]880", with: "1880", options: .regularExpression),
                       "Macros add up to about 1880 kcal; the logged calorie total remains authoritative.")
        XCTAssertEqual(words.levels.map(\.level), ActivityLevel.allCases.map(\.rawValue))
        XCTAssertEqual(Set(words.topics.keys), Set(EnergyPlanWords.Topic.allCases.map(\.rawValue)))
        XCTAssertTrue(try XCTUnwrap(words.target).hasPrefix("\u{2212}"))
        XCTAssertNil(plan.goalSentence, "no weight goal, nothing to offer")

        let future = await CoreEnergyPlan.recordDay(store: store, day: "2999-01-01", kcal: 100, proteinG: nil, carbsG: nil, fatG: nil)
        XCTAssertFalse(future)
        let nothing = await CoreEnergyPlan.recordDay(store: store, day: today, kcal: 0, proteinG: 5, carbsG: nil, fatG: nil)
        XCTAssertTrue(nothing, "a confirmed day without food keeps no macros")
        let removed = await NutritionReads.deleteIntake(store: store, on: today)
        XCTAssertTrue(removed)
        let after = await CoreEnergyPlan.plan(reader: reader, settings: settings, activity: .light, targetKgPerWeek: 0)
        XCTAssertNil(after.todayIntakeKcal)
        XCTAssertEqual(after.words?.typedToday, false)
        XCTAssertNil(after.words?.target)
    }

    /// Texts whose last paragraph describes how the app once worked are shown without it.
    func testTheTopicsSayWhatHoldsToday() {
        let formula = EnergyPlanWords.topic(.formula).text
        XCTAssertFalse(formula.contains("never backwards"))
        XCTAssertTrue(formula.contains("applies to your whole history"))
        XCTAssertFalse(EnergyPlanWords.topic(.balance).text.contains("never used to correct"))
        XCTAssertFalse(EnergyPlanWords.aimText().contains("7 700"))
    }

    func testAKatchMcArdleOfferNamesWhatItRestsOn() {
        let scan = BodyReading(day: "2026-01-01", takenAt: 0, value: 20, source: "dexa")
        XCTAssertEqual(EnergyPlanWords.offer(.katchMcArdle, current: .mifflinStJeor, bodyFat: scan)?.recommended, true)
        let tape = BodyReading(day: "2026-01-01", takenAt: 0, value: 20, source: "navy")
        XCTAssertEqual(EnergyPlanWords.offer(.katchMcArdle, current: .mifflinStJeor, bodyFat: tape)?.recommended, false)
        XCTAssertNil(EnergyPlanWords.offer(.katchMcArdle, current: .katchMcArdle, bodyFat: scan))
        XCTAssertNil(EnergyPlanWords.offer(.mifflinStJeor, current: .katchMcArdle, bodyFat: scan))
    }

    func testTheWeightGoalNamesTheRateItNeeds() {
        let now = Date()
        func goal(_ target: Double, weeks: Double) -> CoachGoal {
            CoachGoal(kind: .weight, title: "Weight", target: target, targetDate: now.addingTimeInterval(weeks * 7 * 86_400))
        }
        XCTAssertEqual(WeightGoalRate.implied(goal: goal(85, weeks: 10), current: 90, now: now) ?? 0, -0.5, accuracy: 0.001)
        XCTAssertEqual(WeightGoalRate.implied(goal: goal(60, weeks: 10), current: 90, now: now) ?? 0, -1, accuracy: 0.001)
        XCTAssertNil(WeightGoalRate.implied(goal: goal(85, weeks: 0.5), current: 90, now: now))
        XCTAssertFalse(WeightGoalRate.differs(-0.5, from: -0.48))
        XCTAssertTrue(WeightGoalRate.differs(-0.5, from: -0.45))
    }
}
