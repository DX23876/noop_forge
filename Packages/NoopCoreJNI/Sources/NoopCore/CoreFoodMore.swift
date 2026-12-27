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
        default:
            return nil
        }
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
