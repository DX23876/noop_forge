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

    /// One food the words can mean, with what the typed amount weighs of it.
    public struct Choice: Equatable, Sendable, Codable {
        public var item: FoodItem
        public var grams: Double
        public var portionLabel: String?
        /// The text gave no amount this food has a weight for, so a usual one was taken.
        public var assumed: Bool
    }

    public struct Line: Equatable, Sendable, Codable {
        public var item: FoodItem
        public var grams: Double
        public var portionLabel: String?
        public var assumed: Bool
        /// The food as typed, under which a swap is remembered (`FoodShelf.remember`).
        public var word: String
        /// Other foods the word could mean, best first.
        public var alternatives: [Choice]

        /// A food chosen for a word that named none for certain. Its amount is still to be said.
        public init(asking item: FoodItem, word: String) {
            self.init(item: item, grams: 0, portionLabel: nil, assumed: true, word: word, alternatives: [])
        }

        init(item: FoodItem, grams: Double, portionLabel: String?, assumed: Bool, word: String, alternatives: [Choice]) {
            self.item = item; self.grams = grams; self.portionLabel = portionLabel
            self.assumed = assumed; self.word = word; self.alternatives = alternatives
        }

        /// The line with one of its other foods instead, weighed for that food; the old one stays on offer.
        public func swapped(to id: String) -> Line {
            guard let next = alternatives.first(where: { $0.item.id == id }) else { return self }
            let old = Choice(item: item, grams: grams, portionLabel: portionLabel, assumed: assumed)
            return Line(item: next.item, grams: next.grams, portionLabel: next.portionLabel, assumed: next.assumed, word: word,
                        alternatives: [old] + alternatives.filter { $0.item.id != id })
        }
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
    /// The most other foods offered for one word.
    static let maxAlternatives = 6

    /// Whether the text may be more than a food's name: an amount, or several foods. "Reis mit Huhn" is both, so the
    /// screens show the search's results below the meal.
    public static func isPhrase(_ text: String, language: String = FoodCatalog.nameLanguage) -> Bool {
        let parts = parse(text, language: language)
        return parts.count > 1 || parts.contains { $0.measure != .none }
    }

    // MARK: Reading the words

    public static func parse(_ text: String, language: String = FoodCatalog.nameLanguage) -> [Part] {
        let words = FoodPhraseWords.of(language)
        // A comma between digits is a decimal comma, every other one separates.
        let separated = prepared(text, language: language).replacingOccurrences(of: #"[,;\n+&、，；＋]"#, with: "|", options: .regularExpression)
        return separated.split(separator: "|").flatMap { piece in
            split(String(piece), at: words.and, words, language).flatMap { split($0, at: words.with, words, language) }
        }.compactMap { part($0, words) }.prefix(maxParts).map { $0 }
    }

    /// The foods joined by one of `joining`. An everyday name that holds the word itself ("café con leche", "oliwa z
    /// oliwek") is one food.
    private static func split(_ text: String, at joining: [String], _ words: FoodPhraseWords, _ language: String) -> [String] {
        let pattern = #"\s(?:"# + joining.map { NSRegularExpression.escapedPattern(for: $0) }.joined(separator: "|") + #")(?=\s)"#
        let pieces = text.replacingOccurrences(of: pattern, with: " |", options: .regularExpression).split(separator: "|").map(String.init)
        guard pieces.count > 1, let whole = part(text, words), FoodEveryday.isTerm(whole.food, language: language) else { return pieces }
        return [text]
    }

    /// Lower case, amounts as decimal numbers, and a language's measures of several words written as one.
    static func prepared(_ text: String, language: String) -> String {
        var out = decimals(text.lowercased())
        for (pattern, word) in FoodPhraseWords.of(language).spelled {
            out = out.replacingOccurrences(of: pattern, with: word, options: .regularExpression)
        }
        return language == "zh" ? FoodPhraseWords.spaced(out) : out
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

    static func part(_ text: String, _ lexicon: FoodPhraseWords) -> Part? {
        // "150g" and "2x" are a number and a word; "d'huile" is "huile".
        var words = text.replacingOccurrences(of: #"(\d)(\p{L})"#, with: "$1 $2", options: .regularExpression)
            .replacingOccurrences(of: #"(?<!\p{L})(l|d|un|dell|dall|all)['’](?=\p{L})"#, with: "$1 ", options: .regularExpression)
            .split(whereSeparator: \.isWhitespace).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ".:!?()")) }
            .filter { !$0.isEmpty }
        guard !words.isEmpty else { return nil }
        // "1.5 % milch", "milch 3.5 % fett": a number before a per cent sign belongs to the name.
        func isAmount(at index: Int) -> Bool {
            number(words[index], lexicon) != nil && !(index + 1 < words.count && words[index + 1].hasPrefix("%"))
        }
        func unit(_ word: String) -> ((Double) -> Measure)? {
            if let factor = lexicon.masses[word] { return { .mass($0 * factor) } }
            if let unit = lexicon.units[word] { return { .household($0, unit) } }
            return nil
        }
        var amount: Double?, measure = Measure.none
        /// The amount beginning at `index`, removed from the words.
        func take(at index: Int) {
            amount = number(words.remove(at: index), lexicon)
            // "ein halbes": the second number word says how much of one.
            if index < words.count - 1, let half = lexicon.numbers[words[index]], half < 1 { amount = half; words.remove(at: index) }
            if index < words.count, ["x", "mal"].contains(words[index]), index + 1 < words.count { words.remove(at: index) }
            if index < words.count, let found = unit(words[index]) {
                words.remove(at: index)
                measure = found(amount ?? 1)
            } else { measure = .count(amount ?? 1) }
        }
        if words.count > 1, isAmount(at: 0) { take(at: 0) }
        else if words.count > 1, let found = unit(words[0]), lexicon.units[words[1]] != .portion {
            // "Scheibe Brot" is one of it.
            words.removeFirst()
            measure = found(1)
        } else if words.count > 2, unit(words[words.count - 1]) != nil, isAmount(at: words.count - 2) { take(at: words.count - 2) }
        else if words.count > 1, isAmount(at: words.count - 1) { take(at: words.count - 1) }
        while let first = words.first, words.count > 1, lexicon.leading.contains(first) { words.removeFirst() }
        let food = words.joined(separator: " ")
        guard food.contains(where: \.isLetter) else { return nil }
        return Part(food: food, measure: measure)
    }

    static func number(_ word: String, _ lexicon: FoodPhraseWords) -> Double? {
        if let value = Double(word), value.isFinite { return value > 0 && value <= 10_000 ? value : nil }
        return lexicon.numbers[word]
    }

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

    /// The food taken and the ones offered instead: the wearer's own first, since those are what a swap is mostly for,
    /// then the catalogue's.
    static func offered(_ foods: [FoodItem]) -> [FoodItem] {
        guard let first = foods.first else { return [] }
        let rest = foods.dropFirst(), isOwn: (FoodItem) -> Bool = { $0.source == .own || $0.source == .recipe }
        let own = rest.filter(isOwn).prefix(maxAlternatives / 2)
        return [first] + own + rest.filter { !isOwn($0) }.prefix(maxAlternatives - own.count)
    }

    /// The typed line as foods with amounts: each part's best match in the wearer's own foods and the catalogues, with
    /// the next ones to swap it for. The wearer's foods are read from the store once for the whole line.
    public static func read(store: WhoopStore, catalog: FoodCatalog = .shared, _ text: String,
                            language: String = FoodCatalog.nameLanguage) async -> Reading {
        let shelf = await FoodShelf.load(store: store)
        var out = Reading(lines: [], unmatched: [])
        for part in parse(text, language: language) {
            if let line = await line(part, shelf: shelf, catalog: catalog) { out.lines.append(line) } else { out.unmatched.append(part.food) }
        }
        return out
    }

    /// One part as a food with its amount and the others it could be; nil when nothing here is called that.
    static func line(_ part: Part, shelf: FoodShelf, catalog: FoodCatalog) async -> Line? {
        let found = await FoodLibrary.meant(shelf: shelf, catalog: catalog, query: part.food, limit: 24, place: .meal)
        let choices = offered(found).compactMap { item -> Choice? in
            let weighed = weigh(part.measure, of: item, lastGrams: shelf.lastGrams[item.id])
            guard weighed.grams > 0, weighed.grams <= 10_000 else { return nil }
            return Choice(item: item, grams: weighed.grams, portionLabel: weighed.label, assumed: weighed.assumed)
        }
        guard let best = choices.first else { return nil }
        return Line(item: best.item, grams: best.grams, portionLabel: best.portionLabel, assumed: best.assumed, word: part.food,
                    alternatives: Array(choices.dropFirst()))
    }

    /// The food of a line that reads more than food (`QuickLine`): the reader there says which words are a food and how
    /// much was said, and everything after that is the one reader of typed meals.
    static func part(of entry: QuickLine.Entry, language: String = FoodCatalog.nameLanguage) -> Part? {
        guard let name = entry.name, !name.isEmpty else { return nil }
        if let amount = entry.amount, entry.unit == "g" || entry.unit == "ml" { return Part(food: name, measure: .mass(amount)) }
        // The count may belong to a measure in the name ("2 slices of toast"), so both are read together.
        let typed = parse((entry.count.map { "\($0) " } ?? "") + name, language: language)
        return typed.count == 1 ? typed[0] : Part(food: name, measure: entry.count.map(Measure.count) ?? .none)
    }
}
