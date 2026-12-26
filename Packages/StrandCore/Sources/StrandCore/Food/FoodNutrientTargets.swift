import Foundation

/// The wearer's own targets for single nutrients (2026-12-26), laid over the reference intakes: somebody told to reach
/// 25 µg of vitamin D or to stay under 3 g of salt sees their own number everywhere the reference stood. Kept as one
/// string under `FoodTargets.Keys.nutrients`, "vitamin_d_ug:min:25,salt_g:max:3", the same on both platforms.
public struct FoodNutrientTargets: Equatable, Sendable {
    public struct Target: Equatable, Sendable, Codable {
        public var amount: Double
        public var kind: FoodReference.Kind
        public init(amount: Double, kind: FoodReference.Kind) { self.amount = amount; self.kind = kind }
    }

    /// `FoodReference.Value.source` of a target the wearer set; the page then says "your target".
    public static let ownSource = "own"
    /// The nutrients a target can be set for: every row of the nutrient page but protein, whose goal the Food page's
    /// own goal already sets. Two places for one goal would disagree.
    public static let settable: [FoodNutrient] = FoodNutrientReport.groups.flatMap(\.nutrients).filter { $0 != .proteinG }

    public private(set) var values: [FoodNutrient: Target]

    public init(stored: String?) {
        values = [:]
        for part in (stored ?? "").split(separator: ",") {
            let fields = part.split(separator: ":").map { $0.trimmingCharacters(in: .whitespaces) }
            guard fields.count == 3, let nutrient = FoodNutrient(rawValue: fields[0]), let amount = Double(fields[2]) else { continue }
            set(nutrient, to: Target(amount: amount, kind: fields[1] == "max" ? .atMost : .atLeast))
        }
    }

    public var stored: String {
        FoodNutrient.allCases.compactMap { nutrient in
            values[nutrient].map { "\(nutrient.rawValue):\($0.kind == .atMost ? "max" : "min"):\($0.amount)" }
        }.joined(separator: ",")
    }

    /// Sets or, with nil, removes a target. An amount that is no amount changes nothing.
    public mutating func set(_ nutrient: FoodNutrient, to target: Target?) {
        guard Self.settable.contains(nutrient) else { return }
        guard let target else { values[nutrient] = nil; return }
        guard target.amount.isFinite, target.amount > 0, target.amount <= 1_000_000 else { return }
        values[nutrient] = target
    }

    /// The references with the wearer's own targets in place.
    public func over(_ references: [FoodNutrient: FoodReference.Value]) -> [FoodNutrient: FoodReference.Value] {
        references.merging(values.mapValues { .init(amount: $0.amount, kind: $0.kind, source: Self.ownSource) }) { _, own in own }
    }

    // MARK: Typing one

    /// Omega-3 from fish is stored in grams and read in milligrams, so it is typed in milligrams too.
    public static func inputUnit(_ nutrient: FoodNutrient) -> (name: String, perStored: Double) {
        if nutrient == .epaG || nutrient == .dhaG { return ("mg", 1_000) }
        switch nutrient.unit {
        case .kcal: return ("kcal", 1)
        case .g: return ("g", 1)
        case .mg: return ("mg", 1)
        case .ug: return ("µg", 1)
        }
    }

    /// The typed text as a stored amount; nil when it is no positive number. A comma is a decimal comma.
    public static func amount(typed text: String, _ nutrient: FoodNutrient) -> Double? {
        guard let value = Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")),
              value.isFinite, value > 0 else { return nil }
        return value / inputUnit(nutrient).perStored
    }
}
