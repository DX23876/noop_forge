import Foundation
import StrandCore
import WhoopStore

/// The additions of 2026-12-26 for Android: foods by nutrient, companions, a pasted recipe, a pot weighed after
/// cooking, own charts and the printable report. Every rule is StrandCore's; this file only carries it over.
enum CoreFoodMore {
    /// The reference intakes for the person in `args`, with their own targets (`targets`, the stored string) in place.
    static func references(_ args: [String: Any]) -> [FoodNutrient: FoodReference.Value] {
        func double(_ k: String) -> Double? { (args[k] as? NSNumber)?.doubleValue }
        let values = FoodReference.values(profileSex: args["sex"] as? String ?? "", age: (args["age"] as? NSNumber)?.intValue ?? 40,
                                          weightKg: double("weightKg"), heightCm: double("heightCm"), energyKcal: double("energyKcal"))
        return FoodNutrientTargets(stored: args["targets"] as? String).over(values)
    }

    static func run(_ op: String, args: [String: Any], store: WhoopStore) async -> String? {
        func string(_ k: String) -> String { args[k] as? String ?? "" }
        func double(_ k: String) -> Double? { (args[k] as? NSNumber)?.doubleValue }
        switch op {
        case "food.richest":
            guard let nutrient = FoodNutrient(rawValue: string("nutrient")), let basis = FoodRichestBasis(rawValue: string("per"))
            else { return #"{"error":"invalid"}"# }
            return CoreRead.json(["rows": await FoodCatalog.shared.richest(in: nutrient, per: basis, matching: string("text"))])
        case "food.companions":
            return CoreRead.json(["items": await FoodCompanions.suggest(store: store, cart: args["cart"] as? [String] ?? [], day: string("day"),
                                                                        meal: FoodLog.MealKind(rawValue: string("meal")))])
        case "food.target":
            // One target typed by the wearer, or taken back when `text` is empty; the answer is the new stored string.
            var targets = FoodNutrientTargets(stored: args["targets"] as? String)
            guard let nutrient = FoodNutrient(rawValue: string("nutrient")), FoodNutrientTargets.settable.contains(nutrient)
            else { return #"{"error":"invalid"}"# }
            if string("text").isEmpty { targets.set(nutrient, to: nil) } else {
                guard let amount = FoodNutrientTargets.amount(typed: string("text"), nutrient) else { return #"{"error":"invalid"}"# }
                targets.set(nutrient, to: .init(amount: amount, kind: string("kind") == "atMost" ? .atMost : .atLeast))
            }
            return CoreRead.json(["targets": targets.stored])
        case "food.recipeText":
            return CoreRead.json(await FoodRecipeText.read(store: store, string("text")))
        case "food.choose":
            // Which food the wearer means by a typed word, from a swap in a meal or a recipe (`FoodShelf`).
            guard let place = FoodShelf.Place(rawValue: string("place")) else { return #"{"error":"invalid"}"# }
            return CoreRead.json(["ok": await FoodShelf.remember(store: store, word: string("word"), foodId: string("foodId"), place: place)])
        case "food.recipeTextSave":
            let lines = ((args["items"] as? [[String: Any]]) ?? []).compactMap { line -> (item: FoodItem, grams: Double)? in
                guard let item = CoreFoodBlock.decode(FoodItem.self, line["item"]), let grams = (line["grams"] as? NSNumber)?.doubleValue
                else { return nil }
                return (item, grams)
            }
            guard let pot = await FoodPot.save(store: store, name: string("name"), servings: double("servings") ?? 1,
                                               items: FoodRecipeText.items(lines), cookedGrams: double("cookedGrams"))
            else { return #"{"error":"invalid"}"# }
            return CoreRead.json(["pot": CoreFoodBlock.PotWire(pot)])
        case "food.charts":
            // The saved list read, or changed by one chart (`add`, `remove`: its id) and given back as stored.
            var charts = FoodChart.saved(args["stored"] as? String)
            if let added = FoodChart.saved(args["add"] as? String).first {
                charts.removeAll { $0 == added }
                charts.insert(added, at: 0)
            }
            if let removed = args["remove"] as? String { charts.removeAll { $0.id == removed } }
            struct Wire: Encodable {
                struct Chart: Encodable { var id: String, nutrient: String, beside: String?, days: Int }
                var charts: [Chart], stored: String, nutrients: [String], measures: [String], spans: [Int]
            }
            return CoreRead.json(Wire(charts: charts.map { .init(id: $0.id, nutrient: $0.nutrient.rawValue, beside: $0.beside, days: $0.days) },
                                      stored: FoodChart.stored(charts), nutrients: FoodChart.nutrients.map(\.rawValue),
                                      measures: FoodChart.Measure.allCases.map(\.rawValue), spans: FoodChart.spans))
        case "food.usual":
            // What the wearer usually eats at a meal (`FoodUsual`); the meal of the hour when the caller names none.
            let kind = FoodLog.MealKind(rawValue: string("meal")) ?? .around(double("at").map(Date.init(timeIntervalSince1970:)) ?? Date())
            return CoreRead.json(UsualWire(kind: kind.rawValue, items: await FoodUsual.foods(store: store, day: string("day"), kind: kind)))
        default:
            if let handled = await supplements(op, args: args, store: store) { return handled }
            return await ahead(op, args: args, store: store)
        }
    }

    struct UsualWire: Encodable { var kind: String, items: [FoodUsual.Food] }

    // MARK: Supplements (2026-12-27)

    struct SupplementForm: Encodable {
        struct Field: Encodable { var nutrient: String, units: [FoodSupplements.Unit] }
        var fields = FoodSupplements.nutrients.map { Field(nutrient: $0.rawValue, units: FoodSupplements.units($0)) }
        var presets = FoodSupplements.presets
    }

    private static func supplements(_ op: String, args: [String: Any], store: WhoopStore) async -> String? {
        func string(_ k: String) -> String { args[k] as? String ?? "" }
        switch op {
        case "food.supplements":
            let rows = await FoodSupplements.day(store: store, string("day"))
            return CoreRead.json(SupplementDayWire(rows: rows, offersAll: FoodSupplements.offersAll(rows)))
        case "food.supplementForm":
            return CoreRead.json(SupplementForm())
        case "food.supplementSave":
            // `amounts`: nutrient, the typed text and the index of its unit. One that is no number refuses the save.
            var perDose: FoodNutrientValues = [:]
            for typed in (args["amounts"] as? [[String: Any]]) ?? [] {
                guard let nutrient = (typed["nutrient"] as? String).flatMap(FoodNutrient.init(rawValue:)),
                      let amount = FoodSupplements.amount(typed: typed["text"] as? String ?? "", nutrient,
                                                          unit: (typed["unit"] as? NSNumber)?.intValue ?? 0)
                else { return #"{"error":"invalid"}"# }
                perDose[nutrient.rawValue] = amount
            }
            guard let saved = await FoodSupplements.save(store: store, id: args["id"] as? String, name: string("name"),
                                                         doseLabel: args["doseLabel"] as? String, perDose: perDose)
            else { return #"{"error":"invalid"}"# }
            return CoreRead.json(["id": saved.id])
        case "food.supplementDelete":
            return CoreRead.json(["ok": (try? await store.deleteSupplement(id: string("id"))) != nil])
        case "food.supplementTake":
            // The intakes come back for Health Connect (`FoodHealthConnect.tookSupplements`).
            let taken = await FoodSupplements.take(store: store, id: string("id"), day: string("day"),
                                                   doses: (args["doses"] as? NSNumber)?.doubleValue ?? 1, onlyFirst: args["onlyFirst"] as? Bool ?? false)
            return CoreRead.json(["intakes": taken.map { [$0] } ?? []])
        case "food.supplementTakeAll":
            return CoreRead.json(["intakes": await FoodSupplements.takeAll(store: store, day: string("day"))])
        case "food.supplementUntake":
            return CoreRead.json(["ids": (try? await store.deleteSupplementIntakes(supplementId: string("id"), day: string("day"))) ?? []])
        default:
            return nil
        }
    }

    struct SupplementDayWire: Encodable { var rows: [FoodSupplements.Row], offersAll: Bool }

    // MARK: Food planned ahead (2026-12-27). `food.plan…` is the diet plan, hence `food.ahead…`.

    struct AheadItemWire: Encodable {
        var id: String, foodId: String?, name: String, brand: String?, grams: Double, portionLabel: String?, kcal: Double?
        init(_ item: FoodPlanItem) {
            id = item.id; foodId = item.foodId; name = item.name; brand = item.brand; grams = item.grams; portionLabel = item.portionLabel
            kcal = FoodPlan.totals(item)[.energyKcal]
        }
    }
    struct AheadMealWire: Encodable { var kind: String, items: [AheadItemWire], kcal: Double? }
    struct AheadDayWire: Encodable { var meals: [AheadMealWire], ahead: [FoodPlan.Ahead], kcal: Double, canEat: Bool, daysAhead: Int }

    private static func ahead(_ op: String, args: [String: Any], store: WhoopStore) async -> String? {
        func string(_ k: String) -> String { args[k] as? String ?? "" }
        let ids = args["ids"] as? [String] ?? []
        switch op {
        case "food.ahead":
            let day = await FoodPlan.day(store: store, string("day"))
            return CoreRead.json(AheadDayWire(
                meals: day.meals.map { AheadMealWire(kind: $0.kind.rawValue, items: $0.items.map(AheadItemWire.init), kcal: $0.totals[.energyKcal]) },
                ahead: day.ahead, kcal: day.kcal, canEat: FoodPlan.canEat(string("day")), daysAhead: FoodPlan.daysAhead))
        case "food.aheadAdd":
            // A cart (`items`), logged foods again (`ids`) or a kept meal (`savedId`).
            guard WeightSeries.date(forDay: string("day")) != nil, let meal = FoodLog.MealKind(rawValue: string("meal"))
            else { return #"{"error":"invalid"}"# }
            var ok = false
            if let lines = CoreFood.cartLines(args) {
                ok = await FoodPlan.plan(store: store, lines, day: string("day"), meal: meal)
            } else if !ids.isEmpty {
                ok = await FoodPlan.plan(store: store, entries: (try? await store.foodLogEntries(ids: ids)) ?? [], day: string("day"), meal: meal)
            } else if let saved = ((try? await store.foodMeals()) ?? []).first(where: { $0.id == string("savedId") }) {
                ok = await FoodPlan.plan(store: store, saved: saved, day: string("day"), meal: meal)
            }
            return ok ? #"{"ok":true}"# : #"{"error":"invalid"}"#
        case "food.aheadChange":
            guard let grams = (args["grams"] as? NSNumber)?.doubleValue,
                  await FoodPlan.change(store: store, id: string("id"), day: string("day"), grams: grams) else { return #"{"error":"invalid"}"# }
            return #"{"ok":true}"#
        case "food.aheadRemove":
            return CoreRead.json(["ok": ((try? await store.takeFoodPlan(ids: ids)) ?? []).isEmpty == false])
        case "food.aheadEat":
            return await eatAhead(ids, coach: nil, store: store)
        default:
            return nil
        }
    }

    /// Planned foods logged as eaten; with the coach on through `coach.foodAheadEat`, as a cart is.
    static func eatAhead(_ ids: [String], coach: FoodCartLog.Coach?, store: WhoopStore) async -> String {
        guard let logged = await FoodPlan.eat(store: store, ids: ids, coach: coach) else { return #"{"error":"invalid"}"# }
        return CoreRead.json(["entries": logged.entries.map(CoreFood.EntryWire.init)])
    }

    /// The two that read beyond the food log: weight, sleep and heart rate through the shared reader.
    static func read(_ op: String, args: [String: Any], reader: StoreReader) async -> String? {
        func string(_ k: String) -> String { args[k] as? String ?? "" }
        switch op {
        case "food.chart":
            guard let chart = FoodChart.saved(string("chart")).first else { return #"{"error":"invalid"}"# }
            let end = WeightSeries.date(forDay: string("today")) ?? Date()
            let from = StoreReader.localDayKey(end.addingTimeInterval(-Double(chart.days + 1) * 86_400))
            let rows = await CoreRead.dailyRows(from: from, to: string("today"), reader: reader)
            return CoreRead.json(await FoodChart.content(chart, reader: reader, dailyRows: rows, today: string("today")))
        case "food.report":
            return CoreRead.json(await FoodReport.read(reader: reader, days: (args["days"] as? NSNumber)?.intValue ?? 30, today: string("today"),
                                                       references: references(args)))
        default:
            return nil
        }
    }
}
