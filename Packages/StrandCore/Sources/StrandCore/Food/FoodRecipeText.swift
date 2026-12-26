import Foundation
import WhoopStore

/// A recipe pasted as text, read on the phone without the coach and without the internet (2026-12-26): one ingredient
/// per line, as every recipe page lists them. The words and amounts are read by `FoodPhrase`, the foods come from the
/// usual search; the wearer checks every line before the pot is saved.
public enum FoodRecipeText {
    /// The most ingredients read from one text.
    public static let maxLines = 60

    public struct Ingredient: Equatable, Sendable {
        public var text: String
        public var part: FoodPhrase.Part
    }

    public struct Sheet: Equatable, Sendable {
        public var name: String?
        public var servings: Double?
        public var ingredients: [Ingredient]
    }

    public struct Line: Equatable, Sendable, Codable {
        /// The line as pasted.
        public var text: String
        public var item: FoodItem
        public var grams: Double
        public var portionLabel: String?
        /// The amount is a usual one, not the text's.
        public var assumed: Bool
        /// Other foods the words could mean.
        public var alternatives: [FoodItem]
    }

    public struct Reading: Equatable, Sendable, Codable {
        public var name: String?
        public var servings: Double?
        public var lines: [Line]
        /// Ingredients no food was found for, as pasted.
        public var unmatched: [String]
        /// Ingredients without an amount ("Salz und Pfeffer"): left out, since any amount would be invented.
        public var withoutAmount: [String]
    }

    // MARK: Reading the words

    private static let ingredientHeads = ["zutaten", "ingredients", "ingrédients", "ingredientes", "ingredienti", "składniki"]
    private static let methodHeads = ["zubereitung", "anleitung", "arbeitsschritte", "so geht", "nährwerte", "preparation",
                                      "method", "instructions", "directions", "steps", "nutrition", "préparation",
                                      "preparación", "preparazione", "przygotowanie", "preparação"]
    private static let vulgar: [Character: String] = ["½": ".5", "¼": ".25", "¾": ".75", "⅓": ".333", "⅔": ".667", "⅛": ".125"]
    /// Said about an amount or a food, meaning nothing for the search.
    private static let fillers: Set<String> = [
        "ca", "circa", "etwa", "ungefähr", "gestr", "gestrichener", "gestrichene", "gehäufter", "gehäufte", "geh", "große", "großer",
        "großes", "gr", "kleine", "kleiner", "kleines", "kl", "mittelgroße", "mittelgroßer", "mittlere", "frische", "frischer", "frisches",
        "frisch", "about", "approx", "large", "small", "medium", "fresh", "level", "heaped",
    ]
    /// Abbreviations and measures recipes use and a typed meal does not, as grams or as a household measure's word.
    private static let measures: [String: String] = [
        "zehe/n": "zehen", "zehe(n)": "zehen", "stück/e": "stück", "scheibe/n": "scheiben", "dose/n": "dose", "esslöffel": "el",
        "teelöffel": "tl", "tassen": "tasse", "becher/n": "becher", "pck": "packung", "pkg": "packung", "päckchen": "packung",
        "st": "stück", "stk": "stück", "msp": "prise", "tbs": "tbsp", "tbsps": "tbsp", "tsps": "tsp", "lb": "pound", "lbs": "pound",
    ]
    /// Imperial weights in grams.
    private static let imperial: [String: Double] = ["oz": 28.35, "ounce": 28.35, "ounces": 28.35, "pound": 453.6, "pounds": 453.6]

    public static func parse(_ text: String) -> Sheet {
        var out = Sheet(name: nil, servings: nil, ingredients: [])
        let lines = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let headed = lines.contains { head($0, ingredientHeads) }
        var inside = !headed
        for (index, raw) in lines.enumerated() {
            if out.servings == nil, let servings = servings(raw) {
                out.servings = servings
                if !head(raw, ingredientHeads), !startsWithAmount(raw) || isOnlyServings(raw) {
                    if index == 0, let name = nameBeforeServings(raw) { out.name = name }
                    continue
                }
            }
            if head(raw, ingredientHeads) { inside = true; continue }
            if inside, !out.ingredients.isEmpty, head(raw, methodHeads) { break }
            if index == 0, !startsWithAmount(raw), lines.count > 1, !raw.hasPrefix("-"), !raw.hasPrefix("•") {
                out.name = String(raw.prefix(80)); continue
            }
            // "Für den Teig:" heads a part of the list.
            guard inside, !raw.hasSuffix(":"), out.ingredients.count < maxLines else { continue }
            for part in ingredient(raw) { out.ingredients.append(Ingredient(text: raw, part: part)) }
        }
        return out
    }

    private static func head(_ line: String, _ words: [String]) -> Bool {
        let lower = line.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "#*-:. "))
        return lower.count <= 60 && words.contains { lower.hasPrefix($0) }
    }

    private static let servingsPattern =
        #"(\d+(?:[.,]\d+)?)\s*(?:-\s*\d+\s*)?(?:portion(?:en|s)?|personen?|servings?|people|pers\.?|raciones|porzioni|porcje|porcji|porções)\b"#

    static func servings(_ line: String) -> Double? {
        let lower = line.lowercased()
        var found: Double?
        if let range = lower.range(of: servingsPattern, options: .regularExpression) {
            found = leadingNumber(String(lower[range]))
        } else if let range = lower.range(of: #"^(?:portionen|servings|serves|personen|yield)\s*:?\s*(\d+)"#, options: .regularExpression) {
            found = lower[range].split(whereSeparator: { !$0.isNumber }).last.flatMap { Double($0) }
        }
        return found.flatMap { (0.5...40).contains($0) ? $0 : nil }
    }

    private static func leadingNumber(_ text: String) -> Double? {
        Double(text.prefix { $0.isNumber || $0 == "," || $0 == "." }.replacingOccurrences(of: ",", with: "."))
    }
    private static func isOnlyServings(_ line: String) -> Bool {
        line.lowercased().range(of: "^" + servingsPattern + #"\s*:?$"#, options: .regularExpression) != nil
    }
    /// "Linsensuppe für 4 Personen" names the dish and its portions.
    private static func nameBeforeServings(_ line: String) -> String? {
        guard let range = line.lowercased().range(of: #"[\s(,\-–]*(?:für|for|pour|para|per|dla)?\s*\d+(?:[.,]\d+)?\s*(?:-\s*\d+\s*)?(?:portion|person|serving|people|pers|racion|porz|porc|porç)"#,
                                                   options: .regularExpression) else { return nil }
        let distance = line.lowercased().distance(from: line.lowercased().startIndex, to: range.lowerBound)
        let name = line.prefix(distance).trimmingCharacters(in: CharacterSet(charactersIn: " (,-–:"))
        return name.contains(where: \.isLetter) ? String(name.prefix(80)) : nil
    }

    private static func startsWithAmount(_ line: String) -> Bool {
        guard let first = line.trimmingCharacters(in: CharacterSet(charactersIn: "-•*·– ")).first else { return false }
        return first.isNumber || vulgar[first] != nil
    }

    /// One line of the list as its foods: usually one, two for "Salz und Pfeffer".
    static func ingredient(_ raw: String) -> [FoodPhrase.Part] {
        var line = raw.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "-•*·–▢☐□ \t"))
        for (sign, decimal) in vulgar {
            line = line.replacingOccurrences(of: #"(\d)\s*"# + String(sign), with: "$1" + decimal, options: .regularExpression)
            line = line.replacingOccurrences(of: String(sign), with: "0" + decimal)
        }
        func replace(_ pattern: String, _ with: String) { line = line.replacingOccurrences(of: pattern, with: with, options: .regularExpression) }
        replace(#"\b(\d+)\s+1/2\b"#, "$1.5"); replace(#"\b1/2\b"#, "0.5"); replace(#"\b1/4\b"#, "0.25"); replace(#"\b3/4\b"#, "0.75")
        replace(#"\b1/3\b"#, "0.333"); replace(#"\b2/3\b"#, "0.667")
        replace(#"(?<=\d),(?=\d)"#, ".")
        // "2-3 Zehen": the middle of a range.
        if let range = line.range(of: #"^\d+(?:\.\d+)?\s*(?:-|–|bis|to)\s*\d+(?:\.\d+)?"#, options: .regularExpression) {
            let ends = line[range].split(whereSeparator: { !$0.isNumber && $0 != "." }).compactMap { Double($0) }
            if ends.count == 2 { line.replaceSubrange(range, with: "\((ends[0] + ends[1]) / 2)") }
        }
        // A weight in brackets is the exact one: "1 Dose Tomaten (400 g)". Every other bracket is a remark.
        var weight: String?
        if let range = line.range(of: #"\(?(?:à|je|ca\.?|etwa|about)?\s*(\d+(?:\.\d+)?)\s*(kg|g|ml|cl|l)\b[^)]*\)"#, options: .regularExpression),
           line[range].hasPrefix("(") {
            weight = line[range].range(of: #"\d+(?:\.\d+)?\s*(kg|g|ml|cl|l)\b"#, options: .regularExpression).map { String(line[$0]) }
        }
        let each = line.range(of: #"\((?:à|je)\s"#, options: .regularExpression) != nil
        replace(#"\((?:n|e|s|en|er)\)"#, "")
        replace(#"\([^)]*\)"#, " ")
        // What follows a comma is how it is cut: "2 Zwiebeln, fein gewürfelt".
        if let comma = line.firstIndex(of: ",") { line = String(line[..<comma]) }
        var words = line.split(whereSeparator: \.isWhitespace).map { String($0) }
        words = words.compactMap { word in
            let bare = word.trimmingCharacters(in: CharacterSet(charactersIn: ".:;!"))
            if fillers.contains(bare) { return nil }
            return measures[bare] ?? word
        }
        // "8 oz Butter" in grams.
        if words.count > 2, let amount = Double(words[0]), let factor = imperial[words[1]] {
            words.replaceSubrange(0...1, with: ["\((amount * factor).rounded())", "g"])
        }
        // "1 Prise Salz" weighs nothing that counts.
        if words.contains("prise") || words.contains("prisen") || words.contains("pinch") {
            return [FoodPhrase.Part(food: words.filter { !["prise", "prisen", "pinch", "of"].contains($0) && Double($0) == nil }.joined(separator: " "),
                                    measure: .none)].filter { !$0.food.isEmpty }
        }
        let text = words.joined(separator: " ")
        // Two foods in one line only where neither has an amount; "1 Dose Mais und Bohnen" stays one.
        let hasAmount = words.contains { FoodPhrase.number($0) != nil }
        var parts = (hasAmount ? [text] : text.components(separatedBy: " und ").flatMap { $0.components(separatedBy: " and ") })
            .compactMap(FoodPhrase.part)
        if let weight, parts.count == 1, case .mass(let grams)? = FoodPhrase.part(weight + " x")?.measure {
            var times = 1.0
            if each {
                switch parts[0].measure {
                case .count(let n), .household(let n, _): times = n
                default: break
                }
            }
            parts[0].measure = .mass(grams * times)
        }
        return parts
    }

    // MARK: Finding the foods

    public static func read(store: WhoopStore, catalog: FoodCatalog = .shared, _ text: String) async -> Reading {
        let sheet = parse(text)
        var out = Reading(name: sheet.name, servings: sheet.servings, lines: [], unmatched: [], withoutAmount: [])
        for ingredient in sheet.ingredients {
            guard ingredient.part.measure != .none else { out.withoutAmount.append(ingredient.part.food); continue }
            let found = await FoodLibrary.search(store: store, catalog: catalog, query: ingredient.part.food, limit: 6)
            // A recipe is made of foods, never of another recipe.
            let foods = found.filter { $0.source != .recipe }
            guard let item = foods.first else { out.unmatched.append(ingredient.text); continue }
            let weighed = FoodPhrase.weigh(ingredient.part.measure, of: item, lastGrams: nil)
            guard weighed.grams > 0, weighed.grams <= 50_000 else { out.unmatched.append(ingredient.text); continue }
            out.lines.append(Line(text: ingredient.text, item: item, grams: weighed.grams, portionLabel: weighed.label,
                                  assumed: weighed.assumed, alternatives: Array(foods.dropFirst())))
        }
        return out
    }

    /// The checked lines as the ingredients of a pot.
    public static func items(_ lines: [(item: FoodItem, grams: Double)]) -> [FoodRecipe.Item] {
        lines.filter { $0.grams.isFinite && $0.grams > 0 }.map {
            FoodRecipe.Item(foodId: $0.item.id, name: $0.item.name, grams: $0.grams, per100g: $0.item.per100g.stored)
        }
    }
}
