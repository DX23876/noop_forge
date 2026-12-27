import Foundation
import StrandTraining

// Analysis migration required: no. Presentation of stored millilitres.

/// Amounts of water for Android in the wearer's unit (`WaterUnits`, `WaterText`), the ones the iPhone shows. Pure and
/// asked while a page draws, so `CoreCall` answers it before its settings snapshot; the unit comes with the call.
enum CoreWater {
    private struct Figure: Encodable {
        let number: Double, decimals: Int, value: String, unit: String, text: String, spoken: String
        /// The share of the goal it stands beside.
        let percent: Int?
        init(_ f: WaterUnits.Figure, percent: Int? = nil) {
            self.percent = percent
            number = f.number; decimals = f.decimals
            value = WaterText.number(f); unit = WaterText.unit(f.measure)
            text = WaterText.text(f); spoken = WaterText.spoken(f)
        }
    }

    static func run(_ op: String, _ args: [String: Any]) -> String? {
        let units = WaterUnits(stored: args["units"] as? String)
        let ml = (args["ml"] as? NSNumber)?.doubleValue ?? 0
        switch op {
        case "water.drink": return CoreRead.json(Figure(units.drink(ml)))
        case "water.total":
            let goal = (args["goalMl"] as? NSNumber)?.doubleValue
            return CoreRead.json(Figure(units.total(ml, of: goal), percent: goal.flatMap { $0 > 0 ? WaterUnits.percent(ml, of: $0) : nil }))
        case "water.card":
            return CoreRead.json(["text": WaterText.total(ml, of: (args["goalMl"] as? NSNumber)?.doubleValue ?? 0, units: units)])
        case "water.quick":
            // The buttons with their amounts, the line under them and what the amount field takes.
            struct Amount: Encodable { let id: String, name: String, ml: Int }
            struct Wire: Encodable { let amounts: [Amount], line: String, cupMl: Int, bottleMl: Int, largest: String, unit: String }
            return CoreRead.json(Wire(amounts: units.quickAmounts.map { .init(id: $0.id, name: WaterText.name($0.vessel), ml: $0.ml) },
                                      line: WaterText.quickLine(units), cupMl: units.cupMl, bottleMl: units.bottleMl,
                                      largest: WaterText.drink(Double(units.millilitres(Double(units.largestDrink))), units: units), unit: WaterText.unit(units.drink(0).measure)))
        case "water.typed":
            // A typed whole number in the wearer's unit as the millilitres to store; no `ml` when it cannot be logged.
            return CoreRead.json(["ml": (args["amount"] as? NSNumber).flatMap { units.typed($0.intValue) }].compactMapValues { $0 })
        default: return nil
        }
    }
}
