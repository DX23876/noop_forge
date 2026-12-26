import Foundation
import WhoopStore

/// A meal typed as one line, read on the phone without the coach: "2 Eier, 150 g Reis und 1 Scheibe Toast mit
/// Butter". It only splits the words and the amounts; the foods come from the same search as always, and the
/// result goes into the cart the wearer checks. An amount the text does not give is marked as assumed.
public enum FoodPhrase {
    public enum Measure: Equatable, Sendable {
        /// Grams or millilitres, already multiplied out ("0,5 l" is 500).
        case mass(Double)
        /// So many of a household measure ("2 Scheiben").
        case household(Double, FoodEveryday.Unit)
        /// A bare count ("2 Eier").
        case count(Double)
        case none
    }

    public struct Part: Equatable, Sendable {
        public var food: String
        public var measure: Measure
    }

    public struct Line: Equatable, Sendable, Codable {
        public var item: FoodItem
        public var grams: Double
        public var portionLabel: String?
        /// The text gave no amount this food has a weight for, so a usual one was taken.
        public var assumed: Bool
    }

    public struct Reading: Equatable, Sendable, Codable {
        public var lines: [Line]
        /// Parts no food was found for, as typed.
        public var unmatched: [String]

        public init(lines: [Line], unmatched: [String]) {
            self.lines = lines
            self.unmatched = unmatched
        }
    }

    /// The most foods one line is read for; anything longer is not a meal.
    public static let maxParts = 12

    /// Whether the text may be more than a food's name: an amount, or several foods. "Reis mit Huhn" is both, so the
    /// screens show the search's results below the meal.
    public static func isPhrase(_ text: String) -> Bool {
        let parts = parse(text)
        return parts.count > 1 || parts.contains { $0.measure != .none }
    }

    // MARK: Reading the words

    public static func parse(_ text: String) -> [Part] {
        // A comma between digits is a decimal comma, every other one separates.
        var separated = decimals(text.lowercased())
        for (pattern, with) in [(#"[,;\n+&]"#, "|"), (#"\s(und|mit|and|with|plus)\s"#, "|")] {
            separated = separated.replacingOccurrences(of: pattern, with: with, options: .regularExpression)
        }
        return separated.split(separator: "|").compactMap { part(String($0)) }.prefix(maxParts).map { $0 }
    }

    static let vulgar: [Character: String] = ["½": "1/2", "¼": "1/4", "¾": "3/4", "⅓": "1/3", "⅔": "2/3", "⅛": "1/8"]

    /// Every amount written as one decimal number with a point: "0,5", "½", "1¼" and "1 1/2" alike. A whole number
    /// belongs to the fraction after it, so both are read together.
    static func decimals(_ text: String) -> String {
        var out = text.replacingOccurrences(of: #"(?<=\d),(?=\d)"#, with: ".", options: .regularExpression)
            .replacingOccurrences(of: "\u{2044}", with: "/")
        for (sign, fraction) in vulgar {
            out = out.replacingOccurrences(of: #"(?<=\d)\s*"# + String(sign), with: " " + fraction, options: .regularExpression)
                .replacingOccurrences(of: String(sign), with: fraction)
        }
        var from = out.startIndex
        while let range = out.range(of: #"(?<![\d./])(?:\d+\s+)?[1-7]/[2-8](?![\d/])"#, options: .regularExpression, range: from..<out.endIndex) {
            let numbers = out[range].split(whereSeparator: { !$0.isNumber }).compactMap { Double($0) }
            let whole = numbers.count == 3 ? numbers[0] : 0, over = numbers[numbers.count - 2], under = numbers[numbers.count - 1]
            guard over < under else { from = range.upperBound; continue }
            let value = String(((whole + over / under) * 1_000).rounded() / 1_000)
            let start = out.distance(from: out.startIndex, to: range.lowerBound)
            out.replaceSubrange(range, with: value)
            from = out.index(out.startIndex, offsetBy: start + value.count)
        }
        return out
    }

    static func part(_ text: String) -> Part? {
        // "150g" and "2x" are a number and a word.
        var words = text.replacingOccurrences(of: #"(\d)([a-zäöü])"#, with: "$1 $2", options: .regularExpression)
            .split(whereSeparator: \.isWhitespace).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ".:!?()")) }
            .filter { !$0.isEmpty }
        guard !words.isEmpty else { return nil }
        // "1.5 % milch", "milch 3.5 % fett": a number before a per cent sign belongs to the name.
        func isAmount(at index: Int) -> Bool {
            number(words[index]) != nil && !(index + 1 < words.count && words[index + 1].hasPrefix("%"))
        }
        var amount: Double?, measure = Measure.none
        /// The amount beginning at `index`, removed from the words.
        func take(at index: Int) {
            amount = number(words.remove(at: index))
            // "ein halbes": the second number word says how much of one.
            if index < words.count - 1, let half = numberWords[words[index]], half < 1 { amount = half; words.remove(at: index) }
            if index < words.count, ["x", "mal"].contains(words[index]), index + 1 < words.count { words.remove(at: index) }
            if index < words.count, let found = unit(words[index]) {
                words.remove(at: index)
                measure = found(amount ?? 1)
            } else { measure = .count(amount ?? 1) }
        }
        if words.count > 1, isAmount(at: 0) { take(at: 0) }
        else if words.count > 1, let found = unit(words[0]), !["portion"].contains(words[1]) {
            // "Scheibe Brot" is one of it.
            words.removeFirst()
            measure = found(1)
        } else if words.count > 2, unit(words[words.count - 1]) != nil, isAmount(at: words.count - 2) { take(at: words.count - 2) }
        else if words.count > 1, isAmount(at: words.count - 1) { take(at: words.count - 1) }
        while let first = words.first, words.count > 1, ["of", "von", "a", "an", "the", "etwas", "some"].contains(first) { words.removeFirst() }
        let food = words.joined(separator: " ")
        guard food.contains(where: \.isLetter) else { return nil }
        return Part(food: food, measure: measure)
    }

    static func number(_ word: String) -> Double? {
        if let value = Double(word), value.isFinite { return value > 0 && value <= 10_000 ? value : nil }
        return numberWords[word]
    }

    private static let numberWords: [String: Double] = [
        "ein": 1, "eine": 1, "einen": 1, "einem": 1, "einer": 1, "zwei": 2, "drei": 3, "vier": 4, "fünf": 5, "sechs": 6,
        "halbe": 0.5, "halber": 0.5, "halbes": 0.5, "halben": 0.5, "anderthalb": 1.5,
        "a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "half": 0.5,
    ]

    private static func unit(_ word: String) -> ((Double) -> Measure)? {
        if let factor = masses[word] { return { .mass($0 * factor) } }
        if let unit = units[word] { return { .household($0, unit) } }
        return nil
    }

    private static let masses: [String: Double] = [
        "g": 1, "gr": 1, "gramm": 1, "gram": 1, "grams": 1, "kg": 1_000, "kilo": 1_000, "ml": 1, "cl": 10, "dl": 100,
        "l": 1_000, "liter": 1_000, "litre": 1_000,
    ]

    private static let units: [String: FoodEveryday.Unit] = {
        let words: [(FoodEveryday.Unit, String)] = [
            (.piece, "stück stücke stk piece pieces filet filets"), (.slice, "scheibe scheiben slice slices"),
            (.glass, "glas gläser glass glasses"), (.cup, "tasse tassen cup cups becher"), (.mug, "mug mugs"),
            (.bowl, "schale schalen schüssel bowl bowls"), (.tbsp, "el esslöffel tbsp tablespoon tablespoons"),
            (.tsp, "tl teelöffel tsp teaspoon teaspoons"), (.handful, "handvoll handful handfuls"),
            (.bottle, "flasche flaschen bottle bottles"), (.can, "dose dosen can cans"),
            (.portion, "portion portionen serving servings"), (.pack, "packung packungen pack packs tüte tüten"),
            (.ball, "kugel kugeln ball balls"), (.clove, "zehe zehen clove cloves"), (.bar, "tafel tafeln riegel bar bars"),
            (.scoop, "scoop scoops messlöffel"),
        ]
        return words.reduce(into: [:]) { out, pair in for word in pair.1.split(separator: " ") { out[String(word)] = pair.0 } }
    }()

    // MARK: Weighing

    /// Weights of a measure for a food that has none of its own. Only the measures whose volume or habit says
    /// something about any food; "1 Stück" of an unknown food has no weight.
    static let usual: [FoodEveryday.Unit: Double] = [.glass: 200, .cup: 150, .mug: 250, .bowl: 250, .tbsp: 15, .tsp: 5,
                                                      .handful: 30, .slice: 30, .bottle: 500, .can: 330, .scoop: 30]
    /// Other names for one measure: a tub of yoghurt is a cup, a mug or a pack.
    private static let related: [FoodEveryday.Unit: [FoodEveryday.Unit]] = [.cup: [.mug, .pack, .glass], .mug: [.cup], .bar: [.piece]]

    /// The grams `measure` of `item` weighs. `lastGrams` is what the wearer had last time, taken when the text says
    /// no amount.
    public static func weigh(_ measure: Measure, of item: FoodItem, lastGrams: Double?) -> (grams: Double, label: String?, assumed: Bool) {
        let portions = FoodEveryday.portions(foodId: item.id)
        func times(_ count: Double, _ portion: FoodEveryday.Portion) -> (Double, String?, Bool) {
            (count * portion.grams, FoodPortions.householdLabel(portion.label(language: FoodCatalog.nameLanguage), count: count,
                                                               grams: count * portion.grams), false)
        }
        switch measure {
        case .mass(let grams):
            return (grams, nil, false)
        case .household(let count, let unit):
            for wanted in [unit] + (related[unit] ?? []) {
                if let portion = portions.first(where: { $0.unit == wanted }) { return times(count, portion) }
            }
            // The serving of a BLS food is only its first household amount, which may be a teaspoon.
            if unit == .portion || unit == .piece, let serving = item.servingG { return (count * serving, nil, item.source == .bls) }
            if let grams = usual[unit] { return (count * grams, nil, true) }
            return (count * (item.servingG ?? 100), nil, true)
        case .count(let count):
            // "2" of a food means pieces where it has them, else cups or slices; spoons and handfuls are a guess.
            if let one = portions.first(where: { $0.unit == .piece }) ?? portions.first {
                let counted = times(count, one)
                return (counted.0, counted.1, [.tsp, .tbsp, .portion, .handful, .bowl].contains(one.unit))
            }
            if let serving = item.servingG { return (count * serving, nil, false) }
            // "2 Lasagne" has no weight; two of the last amount would be a guess on a guess.
            return (lastGrams ?? 100, nil, true)
        case .none:
            if let lastGrams { return (lastGrams, nil, true) }
            if let first = portions.first {
                let one = times(1, first)
                return (one.0, one.1, true)
            }
            return (item.servingG ?? 100, nil, true)
        }
    }

    /// The typed line as foods with amounts: each part's best match in the wearer's own foods and the catalogues.
    public static func read(store: WhoopStore, catalog: FoodCatalog = .shared, _ text: String) async -> Reading {
        let last = Dictionary(await FoodLibrary.recents(store: store, catalog: catalog, limit: 200)
            .compactMap { recent in recent.lastGrams.map { (recent.item.id, $0) } }, uniquingKeysWith: { first, _ in first })
        var out = Reading(lines: [], unmatched: [])
        for part in parse(text) {
            guard let item = await FoodLibrary.meant(store: store, catalog: catalog, query: part.food, limit: 12).first else {
                out.unmatched.append(part.food)
                continue
            }
            let weighed = weigh(part.measure, of: item, lastGrams: last[item.id])
            guard weighed.grams > 0, weighed.grams <= 10_000 else { out.unmatched.append(part.food); continue }
            out.lines.append(Line(item: item, grams: weighed.grams, portionLabel: weighed.label, assumed: weighed.assumed))
        }
        return out
    }
}
