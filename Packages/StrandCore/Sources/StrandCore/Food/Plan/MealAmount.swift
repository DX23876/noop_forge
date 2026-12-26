// i18n: data (catalogue phrases; English and German stand in docs/fork/handoff/core-everyday-strings.md until the catalogue has them)
import Foundation

/// An amount as a cook reads it: grams and millilitres, or ounces and cups, with pieces and spoons in both. Rounded for
/// the scale in the kitchen; the plan and the food log keep the exact grams.
public enum MealAmount {
    /// Quarters, thirds and an eighth, as a measuring cup or spoon has them.
    static let fractions: [(Double, String)] = [(0, ""), (0.125, "⅛"), (0.25, "¼"), (1.0 / 3, "⅓"), (0.5, "½"), (2.0 / 3, "⅔"), (0.75, "¾")]

    /// The nearest amount with one of `allowed` as its fraction, and how it is written.
    static func fraction(_ v: Double, _ allowed: [Double]) -> (value: Double, text: String) {
        var best = (value: 0.0, text: "0"), gap = Double.infinity
        let base = Int(v.rounded(.down))
        for whole in [base, base + 1] {
            for (f, glyph) in fractions where allowed.contains(where: { abs($0 - f) < 1e-9 }) && (whole > 0 || f > 0) && abs(Double(whole) + f - v) < gap {
                gap = abs(Double(whole) + f - v)
                best = (Double(whole) + f, whole == 0 ? glyph : glyph.isEmpty ? "\(whole)" : "\(whole) \(glyph)")
            }
        }
        return best
    }
    private static let quarters = [0, 0.25, 0.5, 0.75], cups = [0, 0.25, 1.0 / 3, 0.5, 2.0 / 3, 0.75], spoons = [0, 0.125, 0.25, 0.5, 0.75]

    /// A weight on its own: whole grams, from a hundred in fives; ounces in halves, from a pound in pounds and ounces.
    static func weight(_ grams: Double, imperial: Bool) -> (grams: Double, phrase: CatalogPhrase) {
        guard imperial else {
            let g = grams >= 100 ? (grams / 5).rounded() * 5 : max(1, grams.rounded())
            return g >= 1_000 ? (g, CatalogPhrase("amount.kg", "%@ kg", [.text(FoodLog.amountText(g / 1_000))])) : (g, CatalogPhrase("amount.g", "%@ g", [.text(String(Int(g)))]))
        }
        let ounces = grams / 28.349523125, o = fraction(max(0.25, ounces), ounces < 2 ? quarters : [0, 0.5])
        if o.value >= 16 {
            // Whole ounces first, so that 31.5 is 2 pounds and not 1 lb 16 oz.
            let whole = Int(o.value.rounded()), pounds = whole / 16, rest = whole % 16
            let g = (Double(pounds) * 16 + Double(rest)) * 28.349523125
            return rest == 0 ? (g, CatalogPhrase("amount.lb", "%lld lb", [.int(pounds)])) : (g, CatalogPhrase("amount.lbOz", "%lld lb %lld oz", [.int(pounds), .int(rest)]))
        }
        return (o.value * 28.349523125, CatalogPhrase("amount.oz", "%@ oz", [.text(o.text)]))
    }

    /// The amount in a recipe. `shopping` leaves spoons and cups of dry food out: nobody buys rice by the cup.
    public static func phrase(_ grams: Double, unit: MealRecipes.Unit, imperial: Bool, shopping: Bool = false) -> CatalogPhrase {
        rounded(grams, unit: unit, imperial: imperial, shopping: shopping).phrase
    }

    /// With the grams the rounded text stands for, so a test can hold the two together.
    static func rounded(_ grams: Double, unit: MealRecipes.Unit, imperial: Bool, shopping: Bool = false) -> (grams: Double, phrase: CatalogPhrase) {
        func cup(_ per: Double) -> (grams: Double, phrase: CatalogPhrase)? {
            let c = fraction(grams / per, cups)
            guard abs(c.value * per - grams) <= grams * 0.06 else { return nil }
            return (c.value * per, c.value <= 1 ? CatalogPhrase("amount.cup", "%@ cup", [.text(c.text)]) : CatalogPhrase("amount.cups", "%@ cups", [.text(c.text)]))
        }
        switch unit {
        case .piece(let per):
            let n = shopping ? (value: (grams / per).rounded(.up), text: String(Int((grams / per).rounded(.up)))) : fraction(grams / per, quarters)
            return (n.value * per, CatalogPhrase("amount.pieces", "%@ (%@)", [.text(n.text), .text(weight(n.value * per, imperial: imperial).phrase.english)]))
        case .tbsp(let per) where !shopping:
            let n = fraction(grams / per, spoons)
            return (n.value * per, CatalogPhrase("amount.tbsp", "%@ tbsp", [.text(n.text)]))
        case .tsp(let per) where !shopping:
            // Three teaspoons are a tablespoon.
            let n = grams / per >= 3 ? fraction(grams / per / 3, spoons) : fraction(grams / per, spoons)
            return grams / per >= 3 ? (n.value * per * 3, CatalogPhrase("amount.tbsp", "%@ tbsp", [.text(n.text)])) : (n.value * per, CatalogPhrase("amount.tsp", "%@ tsp", [.text(n.text)]))
        case .cup(let per) where !shopping && imperial:
            return cup(per) ?? weight(grams, imperial: true)
        case .millilitres:
            if imperial, let c = cup(240) { return c }
            if imperial {
                let o = fraction(grams / 29.5735, quarters)
                return (o.value * 29.5735, CatalogPhrase("amount.flOz", "%@ fl oz", [.text(o.text)]))
            }
            let ml = grams >= 100 ? (grams / 5).rounded() * 5 : grams.rounded()
            return (ml, CatalogPhrase("amount.ml", "%@ ml", [.text(String(Int(ml)))]))
        default:
            return weight(grams, imperial: imperial)
        }
    }
}
