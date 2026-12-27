import WhoopStore
import XCTest
@testable import StrandCore

/// The three additions of 2026-12-27: supplements with nutrients, the usual foods of a meal, planning ahead.
final class FoodPlanAndSupplementTests: XCTestCase {
    private func entry(_ day: String, _ hour: Int, _ food: String?, grams: Double? = 100, meal: String? = nil, _ totals: FoodNutrientValues = ["energy_kcal": 500],
                       portion: String? = nil) -> FoodLogEntry {
        let at = Int(Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: WeightSeries.date(forDay: day)!)!.timeIntervalSince1970)
        return FoodLogEntry(id: "\(day)-\(hour)-\(food ?? "quick")", loggedAt: at, day: day, meal: meal, foodId: food, name: food ?? "quick", grams: grams,
                            per100g: grams == nil ? nil : totals, totals: totals, origin: .search, createdAt: at, updatedAt: at, portionId: portion)
    }
    private func at(_ day: String, _ hour: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: WeightSeries.date(forDay: day)!)!
    }

    // MARK: Supplements

    func testTypedAmountsReadInternationalUnits() {
        XCTAssertEqual(FoodSupplements.amount(typed: "2000", .vitaminDUg)!, 50, accuracy: 1e-9)
        XCTAssertEqual(FoodSupplements.amount(typed: "50", .vitaminDUg, unit: 1)!, 50, accuracy: 1e-9)
        XCTAssertEqual(FoodSupplements.amount(typed: "1000", .vitaminAUg, unit: 1)!, 300, accuracy: 1e-6)
        XCTAssertEqual(FoodSupplements.amount(typed: "500", .epaG)!, 0.5, accuracy: 1e-9)
        XCTAssertEqual(FoodSupplements.amount(typed: "2,5", .zincMg)!, 2.5, accuracy: 1e-9)
        XCTAssertNil(FoodSupplements.amount(typed: "-3", .zincMg))
        XCTAssertNil(FoodSupplements.amount(typed: "3", .zincMg, unit: 1))
    }

    /// One tap a day, taken back whole, kept when the product goes.
    func testTakingAndTakingBack() async throws {
        let store = try await WhoopStore.inMemory()
        let now = at("2026-12-27", 9)
        let made = await FoodSupplements.save(store: store, id: nil, name: " D3 ", doseLabel: " ", perDose: ["vitamin_d_ug": 50, "energy_kcal": 9], now: now)
        let product = try XCTUnwrap(made)
        XCTAssertEqual(product.name, "D3")
        XCTAssertNil(product.doseLabel)
        XCTAssertEqual(product.perDose, ["vitamin_d_ug": 50], "a supplement has no energy")
        let none = await FoodSupplements.save(store: store, id: nil, name: "Empty", doseLabel: nil, perDose: [:])
        XCTAssertNil(none)

        await FoodSupplements.take(store: store, id: product.id, day: "2026-12-27", now: now)
        await FoodSupplements.take(store: store, id: product.id, day: "2026-12-27", now: now)
        let rows = await FoodSupplements.day(store: store, "2026-12-27")
        XCTAssertEqual(rows.map(\.doses), [2])
        let banked = try await store.foodLogEntries(from: "2026-12-01", to: "2026-12-31")
        XCTAssertTrue(banked.isEmpty)

        try await store.deleteSupplement(id: product.id)
        let after = await FoodSupplements.day(store: store, "2026-12-27")
        XCTAssertEqual(after.map(\.listed), [false])
        XCTAssertEqual(after.first?.perDose["vitamin_d_ug"], 50)
        try await store.deleteSupplementIntakes(supplementId: product.id, day: "2026-12-27")
        let empty = await FoodSupplements.day(store: store, "2026-12-27")
        XCTAssertTrue(empty.isEmpty)
    }

    private func intake(_ day: String, _ totals: FoodNutrientValues, id: String = "i") -> SupplementIntake {
        SupplementIntake(id: id + day, supplementId: "s", name: "Pill", day: day, takenAt: Int(at(day, 9).timeIntervalSince1970), doses: 1, totals: totals)
    }

    /// The report adds supplements on days with food and says how much of the average is theirs.
    func testTheReportCountsSupplementsApart() {
        let references: [FoodNutrient: FoodReference.Value] = [.vitaminDUg: .init(amount: 15, kind: .atLeast, source: "EFSA"),
                                                               .zincMg: .init(amount: 10, kind: .atLeast, source: "EFSA")]
        let food = [entry("2026-12-26", 12, "a", ["energy_kcal": 1_000, "vitamin_d_ug": 4]), entry("2026-12-27", 12, "b", ["energy_kcal": 3_000])]
        let taken = FoodSupplements.entries(intakes: [intake("2026-12-26", ["vitamin_d_ug": 50]), intake("2026-12-25", ["vitamin_d_ug": 50]),
                                                      intake("2026-12-27", ["zinc_mg": 8])], journal: [])
        let report = FoodNutrientReport.report(entries: food, supplements: taken, from: "2026-12-21", to: "2026-12-27", references: references)
        XCTAssertEqual(report.loggedDays, 2, "a day with only a capsule is no logged day")
        let d = report.rows.first { $0.nutrient == .vitaminDUg }!
        XCTAssertEqual(d.average, 27, accuracy: 1e-9)
        XCTAssertEqual(d.supplementAverage, 25, accuracy: 1e-9)
        XCTAssertEqual(d.status, .fine, "the capsule alone reaches it, though little of the food states it")
        XCTAssertEqual(d.topFoods.map(\.name), ["Pill", "a"])
        XCTAssertNil(d.over)
        let zinc = report.rows.first { $0.nutrient == .zincMg }!
        XCTAssertEqual(zinc.today, 8)
        XCTAssertEqual(zinc.status, .incomplete, "too little, and the food says nothing")
        let plain = FoodNutrientReport.report(entries: food, from: "2026-12-21", to: "2026-12-27", references: references)
        XCTAssertEqual(plain.rows.first { $0.nutrient == .vitaminDUg }!.supplementAverage, 0)
    }

    func testUpperLevels() {
        func over(_ n: FoodNutrient, _ all: Double, _ pills: Double) -> Double? { FoodSupplements.exceeded(n, average: all, fromSupplements: pills)?.amount }
        XCTAssertEqual(over(.zincMg, 26, 15), 25)
        XCTAssertNil(over(.zincMg, 26, 0), "food alone is not judged here")
        XCTAssertNil(over(.magnesiumMg, 600, 250), "only what supplements bring counts")
        XCTAssertEqual(over(.magnesiumMg, 600, 300), 250)
        XCTAssertNil(over(.vitaminCMg, 3_000, 3_000), "no upper level is set")
        let folic = FoodSupplements.entries(intakes: [intake("2026-12-27", ["folate_ug": 400, "epa_g": 0.5])], journal: [])[0]
        XCTAssertEqual(folic.totals["folate_ug"]!, 680, accuracy: 1e-9)
        XCTAssertEqual(folic.totals["omega3_g"], 0.5)
    }

    private func answer(_ id: String, _ amount: Double?, _ unit: JournalUnit?, day: String = "2026-12-27", source: String = JournalEvent.Source.manual) -> JournalEvent {
        JournalEvent(id: "\(id)\(amount ?? 0)\(source)", behaviourId: id, day: day, ts: nil, amount: amount, unit: unit?.rawValue, answer: true, source: source,
                     createdTs: 5, updatedTs: 5)
    }

    /// The journal's amounts count, once, and never beside an own product with the same nutrient.
    func testJournalAmountsCountOnce() {
        let journal = [answer("vitamin_d", 2_000, .iu), answer("magnesium", 300, .mg), answer("magnesium", 300, .mg, source: "apple-health"),
                       answer("zinc", nil, nil), answer("iron", 14, .mg, source: JournalEvent.Source.foodLog)]
        let alone = FoodSupplements.entries(intakes: [], journal: journal, language: "de")
        XCTAssertEqual(alone.map(\.totals), [["vitamin_d_ug": 50], ["magnesium_mg": 300]])
        XCTAssertEqual(alone.first?.name, JournalBehaviourNames.name("vitamin_d", languageTag: "de"))
        let both = FoodSupplements.entries(intakes: [intake("2026-12-27", ["vitamin_d_ug": 25])], journal: journal)
        XCTAssertEqual(both.map { $0.totals["vitamin_d_ug"] }, [25, nil])
    }

    func testAnIntakeAnswersTheJournal() {
        let events = JournalSources.supplementEvents([intake("2026-12-27", ["vitamin_d_ug": 50, "epa_g": 0.5]),
            intake("2026-12-27", ["vitamin_d_ug": 5, "zinc_mg": 5, "iron_mg": 5, "iodine_ug": 100, "biotin_ug": 40], id: "m")], onsets: [:], now: 1)
        XCTAssertEqual(events.map(\.behaviourId), ["vitamin_d", "fish_oil", "multivitamin"])
        XCTAssertEqual(events.map(\.amount), [2_000, nil, nil])
        XCTAssertEqual(events.map(\.day), Array(repeating: "2026-12-27", count: 3))
        XCTAssertEqual(Set(events.map(\.id)).count, 3)
    }

    func testAChartDayHoldsTheSupplement() {
        let food = [entry("2026-12-26", 12, "a", ["energy_kcal": 1_000, "zinc_mg": 4])]
        let pills = FoodSupplements.entries(intakes: [intake("2026-12-26", ["zinc_mg": 10]), intake("2026-12-25", ["zinc_mg": 10])], journal: [])
        XCTAssertEqual(FoodChart.perDay(.zincMg, entries: food, supplements: pills).days, [.init(day: "2026-12-26", value: 14)])
    }

    // MARK: Usual foods

    func testUsualFoodsAreTheMealsOwn() {
        var log: [FoodLogEntry] = []
        for day in ["2026-12-20", "2026-12-22", "2026-12-24", "2026-12-26"] {
            log.append(entry(day, 8, "oats", grams: day == "2026-12-26" ? 80 : 60))
            log.append(entry(day, 19, "soup"))
        }
        for day in ["2026-12-20", "2026-12-26"] { log.append(entry(day, 8, "egg")) }
        for day in ["2026-11-01", "2026-11-02", "2026-11-03", "2026-11-04"] { log.append(entry(day, 8, "toast")) }
        for day in ["2026-12-20", "2026-12-21", "2026-12-22"] { log.append(entry(day, 8, "onion", portion: "pot")) }
        log.append(entry("2026-12-27", 8, "egg"))
        let morning = FoodUsual.candidates(history: log, kind: .breakfast, day: "2026-12-27")
        XCTAssertEqual(morning, [.init(foodId: "oats", grams: 60, days: 4), .init(foodId: "toast", grams: 100, days: 4)],
                       "the newer habit first, twice is none, a pot's part is none")
        XCTAssertEqual(FoodUsual.candidates(history: log, kind: .dinner, day: "2026-12-27").map(\.foodId), ["soup"])
        XCTAssertEqual(FoodUsual.candidates(history: log, kind: .breakfast, day: "2026-12-27", present: ["oats"]).map(\.foodId), ["toast"])
    }

    // MARK: Planning

    private let oats = FoodItem(id: "own:oats", source: .own, name: "Oats", per100g: NutrientAmounts([.energyKcal: 400]))

    /// A plan is no meal until it is confirmed, then it is one, once.
    func testAPlanBecomesAMealOnce() async throws {
        let store = try await WhoopStore.inMemory()
        let evening = at("2026-12-27", 20)
        let planned = await FoodPlan.plan(store: store, [.init(item: oats, grams: 50, portionLabel: "1 bowl")], day: "2026-12-28", meal: .breakfast, now: evening)
        XCTAssertTrue(planned)
        let today = await FoodPlan.day(store: store, "2026-12-27")
        XCTAssertTrue(today.meals.isEmpty)
        XCTAssertEqual(today.ahead, [.init(day: "2026-12-28", foods: 1, kcal: 200)])
        let plan = await FoodPlan.day(store: store, "2026-12-28")
        XCTAssertEqual(plan.kcal, 200)
        let item = try XCTUnwrap(plan.meals.first?.items.first)

        let early = await FoodPlan.eat(store: store, ids: [item.id], now: evening)
        XCTAssertNil(early, "tomorrow has not been eaten")
        await FoodPlan.change(store: store, id: item.id, day: "2026-12-28", grams: 80)
        let morning = at("2026-12-28", 8)
        let eaten = await FoodPlan.eat(store: store, ids: [item.id], now: morning)
        let logged = try XCTUnwrap(eaten?.entries.first)
        XCTAssertEqual(logged.day, "2026-12-28")
        XCTAssertEqual(logged.meal, "breakfast")
        XCTAssertEqual(logged.grams, 80)
        XCTAssertNil(logged.portionLabel, "a bowl was the old amount")
        XCTAssertEqual(logged.totals["energy_kcal"], 320)
        XCTAssertEqual(logged.loggedAt, Int(morning.timeIntervalSince1970))
        let again = await FoodPlan.eat(store: store, ids: [item.id], now: morning)
        XCTAssertNil(again)
        let left = await FoodPlan.day(store: store, "2026-12-28")
        XCTAssertTrue(left.meals.isEmpty)
    }

    /// Confirmed beside a meal already logged, it joins that meal.
    func testAPlanJoinsTheMealThatIsThere() async throws {
        let store = try await WhoopStore.inMemory()
        let there = entry("2026-12-27", 13, "bls:X", meal: "lunch")
        _ = try await store.saveFoodLogEntries([there])
        var quick = entry("2026-12-26", 13, nil, grams: nil)
        quick.id = "q"
        XCTAssertFalse(FoodPlan.canPlan([quick]))
        var nameless = entry("2026-12-26", 13, nil, grams: 70)
        nameless.id = "n"
        let planned = await FoodPlan.plan(store: store, entries: [quick, nameless], day: "2026-12-27", meal: .lunch, now: at("2026-12-26", 20))
        XCTAssertTrue(planned)
        let items = await FoodPlan.day(store: store, "2026-12-27").meals.flatMap(\.items)
        XCTAssertEqual(items.count, 1)
        let eaten = await FoodPlan.eat(store: store, ids: items.map(\.id), now: at("2026-12-27", 18))
        XCTAssertEqual(eaten?.entries.map(\.loggedAt), [there.loggedAt])
        XCTAssertEqual(eaten?.entries.first?.foodId, nil)
        let day = await FoodLog.day(store: store, "2026-12-27")
        XCTAssertEqual(day.meals.count, 1)
    }

    func testOldPlansAreForgotten() async throws {
        let store = try await WhoopStore.inMemory()
        await FoodPlan.plan(store: store, [.init(item: oats, grams: 50)], day: "2026-12-01", meal: .snack, now: at("2026-12-01", 9))
        await FoodPlan.plan(store: store, [.init(item: oats, grams: 50)], day: "2026-12-14", meal: .snack, now: at("2026-12-14", 9))
        await FoodPlan.plan(store: store, [.init(item: oats, grams: 50)], day: "2026-12-27", meal: .snack, now: at("2026-12-27", 9))
        let kept = try await store.foodPlan(from: "2026-11-01", to: "2026-12-31")
        XCTAssertEqual(kept.map(\.day), ["2026-12-14", "2026-12-27"])
    }

    func testAllTakenAddsOneDoseOfWhatIsStillOpen() async throws {
        let store = try await WhoopStore.inMemory()
        let day = "2026-12-27", now = Date(timeIntervalSince1970: 1_798_369_200)
        let made = await FoodSupplements.save(store: store, id: nil, name: "D3", doseLabel: nil, perDose: ["vitamin_d_ug": 25])
        let first = try XCTUnwrap(made)
        await FoodSupplements.save(store: store, id: nil, name: "Zink", doseLabel: nil, perDose: ["zinc_mg": 10])
        await FoodSupplements.save(store: store, id: nil, name: "Magnesium", doseLabel: nil, perDose: ["magnesium_mg": 200])
        var rows = await FoodSupplements.day(store: store, day)
        XCTAssertTrue(FoodSupplements.offersAll(rows))
        let single = await FoodSupplements.take(store: store, id: first.id, day: day, onlyFirst: true, now: now)
        let again = await FoodSupplements.take(store: store, id: first.id, day: day, onlyFirst: true, now: now)
        XCTAssertNotNil(single)
        XCTAssertNil(again, "a second quick tap adds no dose")

        let added = await FoodSupplements.takeAll(store: store, day: day, now: now)
        XCTAssertEqual(added.map(\.name).sorted(), ["Magnesium", "Zink"])
        let nothing = await FoodSupplements.takeAll(store: store, day: day, now: now)
        XCTAssertTrue(nothing.isEmpty)
        rows = await FoodSupplements.day(store: store, day)
        XCTAssertEqual(rows.map(\.doses), [1, 1, 1])
        XCTAssertFalse(FoodSupplements.offersAll(rows))

        await FoodSupplements.take(store: store, id: first.id, day: day, now: now)
        let gone = try await store.deleteSupplementIntakes(supplementId: first.id, day: day)
        XCTAssertEqual(gone.count, 2)
        XCTAssertTrue(gone.contains(try XCTUnwrap(single).id))
    }
}
