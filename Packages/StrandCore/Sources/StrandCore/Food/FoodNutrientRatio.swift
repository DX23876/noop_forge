import Foundation
import WhoopStore

/// How much of one nutrient came with how much of another (2026-12-26). Shown as a number and nothing more: no agreed
/// reference value exists for these, so none is judged.
public enum FoodNutrientRatio {
    public enum Kind: String, CaseIterable, Sendable, Codable {
        /// The other polyunsaturated fats, nearly all omega-6, to omega-3. No source states omega-6 by itself.
        case omega6ToOmega3
        case potassiumToSodium
        case calciumToMagnesium
        case zincToCopper
    }

    public struct Row: Equatable, Sendable, Codable, Identifiable {
        public var kind: Kind
        /// How much of the first for one of the second.
        public var value: Double
        /// Share of the logged energy from entries that state both sides (0 to 1).
        public var coverage: Double
        /// Whether enough of the food states both for the number to stand for what was eaten.
        public var enough: Bool
        public var id: String { kind.rawValue }
    }

    static func sides(_ kind: Kind, _ totals: FoodNutrientValues) -> (Double, Double)? {
        func pair(_ a: FoodNutrient, _ b: FoodNutrient) -> (Double, Double)? {
            guard let first = totals[a.rawValue], let second = totals[b.rawValue] else { return nil }
            return (first, second)
        }
        switch kind {
        case .omega6ToOmega3: return pair(.polyFatG, .omega3G).map { (max(0, $0.0 - $0.1), $0.1) }
        case .potassiumToSodium: return pair(.potassiumMg, .sodiumMg)
        case .calciumToMagnesium: return pair(.calciumMg, .magnesiumMg)
        case .zincToCopper: return pair(.zincMg, .copperMg)
        }
    }

    /// Only entries that state both sides count: a food that names its potassium but not its sodium would push the
    /// ratio without having had a say on the other half.
    public static func rows(entries: [FoodLogEntry]) -> [Row] {
        let energy = entries.reduce(0) { $0 + ($1.totals["energy_kcal"] ?? 0) }
        return Kind.allCases.compactMap { kind in
            var first = 0.0, second = 0.0, known = 0.0
            for entry in entries {
                guard let both = sides(kind, entry.totals) else { continue }
                first += both.0; second += both.1
                known += entry.totals["energy_kcal"] ?? 0
            }
            guard second > 0, first > 0 else { return nil }
            let coverage = energy > 0 ? min(1, known / energy) : 1
            return Row(kind: kind, value: first / second, coverage: coverage, enough: coverage >= FoodNutrientReport.minimumCoverage)
        }
    }
}

/// Carbohydrate with and without fibre (2026-12-26). European labels and the German Nutrient Database state
/// carbohydrate WITHOUT fibre, so what the log calls carbohydrate already is the net amount and nothing may be
/// subtracted; adding the fibre gives the figure an American label prints. A product logged from an American label
/// has fibre in its carbohydrate, which the log cannot see; the page says so.
public struct FoodNetCarbs: Equatable, Sendable, Codable {
    /// Per logged day, in grams.
    public var net: Double
    public var fiber: Double
    public var withFiber: Double { net + fiber }
    /// Whether enough of the food states its fibre for the second figure to mean anything.
    public var fiberKnown: Bool

    private enum CodingKeys: String, CodingKey { case net, fiber, withFiber, fiberKnown }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(net, forKey: .net); try c.encode(fiber, forKey: .fiber)
        try c.encode(withFiber, forKey: .withFiber); try c.encode(fiberKnown, forKey: .fiberKnown)
    }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(net: try c.decode(Double.self, forKey: .net), fiber: try c.decode(Double.self, forKey: .fiber),
                  fiberKnown: try c.decode(Bool.self, forKey: .fiberKnown))
    }
    public init(net: Double, fiber: Double, fiberKnown: Bool) { self.net = net; self.fiber = fiber; self.fiberKnown = fiberKnown }

    /// Nil when nothing logged states its carbohydrate.
    public init?(entries: [FoodLogEntry]) {
        let carbs = entries.compactMap { $0.totals["carbs_g"] }
        guard !carbs.isEmpty else { return nil }
        let days = Double(max(1, Set(entries.map(\.day)).count))
        let energy = entries.reduce(0) { $0 + ($1.totals["energy_kcal"] ?? 0) }
        let stating = entries.filter { $0.totals["fiber_g"] != nil }
        let known = stating.reduce(0) { $0 + ($1.totals["energy_kcal"] ?? 0) }
        self.init(net: carbs.reduce(0, +) / days, fiber: stating.reduce(0) { $0 + ($1.totals["fiber_g"] ?? 0) } / days,
                  fiberKnown: energy > 0 ? known / energy >= FoodNutrientReport.minimumCoverage : !stating.isEmpty)
    }
}
