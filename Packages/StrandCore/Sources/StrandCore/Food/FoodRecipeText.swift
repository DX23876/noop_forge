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
        /// Stood after a comma without an amount ("500 g Mehl, Salz"): a food or a remark on the one before, which only
        /// the food search can tell.
        public var unsure = false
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
        /// The food as written, under which a swap is remembered (`FoodShelf.remember`).
        public var word: String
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

    private static let ingredientHeads = ["zutaten", "ingredients", "ingrédients", "ingredientes", "ingredienti", "składniki", "ингредиенты", "состав",
                                          "材料", "食材", "原料"]
    private static let methodHeads = ["zubereitung", "anleitung", "arbeitsschritte", "so geht", "nährwerte", "preparation",
                                      "method", "instructions", "directions", "steps", "nutrition", "préparation",
                                      "preparación", "preparazione", "przygotowanie", "preparação", "modo de preparo", "приготовление", "做法", "步骤"]
    /// Abbreviations and measures recipes use and a typed meal does not, as grams or as a household measure's word.
    private static let measures: [String: String] = [
        "zehe/n": "zehen", "zehe(n)": "zehen", "stück/e": "stück", "scheibe/n": "scheiben", "dose/n": "dose", "esslöffel": "el",
        "teelöffel": "tl", "tassen": "tasse", "becher/n": "becher", "pck": "packung", "pkg": "packung", "päckchen": "packung",
        "st": "stück", "stk": "stück", "msp": "prise", "tbs": "tbsp", "tbsps": "tbsp", "tsps": "tsp", "lb": "pound", "lbs": "pound",
    ]
    /// Imperial weights in grams.
    private static let imperial: [String: Double] = ["oz": 28.35, "ounce": 28.35, "ounces": 28.35, "pound": 453.6, "pounds": 453.6]

    public static func parse(_ text: String, language: String = FoodCatalog.nameLanguage) -> Sheet {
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
            if head(raw, ingredientHeads) {
                inside = true
                // "Zutaten: 500 g Mehl, 2 Eier" holds the list itself.
                if let colon = raw.firstIndex(of: ":"), startsWithAmount(String(raw[raw.index(after: colon)...])),
                   !isOnlyServings(String(raw[raw.index(after: colon)...]).trimmingCharacters(in: .whitespaces)) {
                    out.ingredients += ingredients(String(raw[raw.index(after: colon)...]).trimmingCharacters(in: .whitespaces), language: language)
                }
                continue
            }
            if inside, !out.ingredients.isEmpty, head(raw, methodHeads) { break }
            if index == 0, !startsWithAmount(raw), lines.count > 1, !raw.hasPrefix("-"), !raw.hasPrefix("•") {
                out.name = String(raw.prefix(80)); continue
            }
            // "Für den Teig:" heads a part of the list.
            guard inside, !raw.hasSuffix(":") else { continue }
            out.ingredients += ingredients(raw, language: language)
        }
        out.ingredients = Array(out.ingredients.prefix(maxLines))
        return out
    }

    /// Words that say how an ingredient is prepared or how much is a matter of taste, not another ingredient.
    private static let remarks: Set<String> = [
        "gehackt", "gehackte", "gewürfelt", "geschnitten", "gerieben", "gepresst", "geschält", "gehobelt", "gemahlen", "geschmolzen",
        "zerlassen", "abgetropft", "gewaschen", "entkernt", "halbiert", "geviertelt", "weich", "kalt", "warm", "zimmerwarm", "nach", "zum",
        "zur", "für", "optional", "evtl", "braun", "chopped", "diced", "sliced", "grated", "minced", "crushed", "peeled", "melted",
        "softened", "drained", "beaten", "divided", "to", "for", "cut",
    ]

    /// One pasted line as its ingredients. After a comma usually stands how a food is cut ("2 Zwiebeln, fein
    /// gewürfelt"); an amount there starts the next food ("500 g Mehl, 2 Eier"), and in a line without any amount
    /// every part is a food ("Salz, Pfeffer"). A part without an amount in a line that has one may be either, and is
    /// marked so.
    static func ingredients(_ raw: String, language: String = FoodCatalog.nameLanguage) -> [Ingredient] {
        let lexicon = FoodPhraseWords.of(language)
        var pieces = [""], depth = 0
        for sign in FoodPhrase.decimals(raw) {
            if sign == "(" { depth += 1 } else if sign == ")" { depth = max(0, depth - 1) }
            if depth == 0, ",;，；、".contains(sign) { pieces.append("") } else { pieces[pieces.count - 1].append(sign) }
        }
        pieces = pieces.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard let first = pieces.first else { return [] }
        /// The word after the amount a part begins with; "1 cm dick" and "2 mal" are remarks.
        func startsFood(_ piece: String) -> Bool {
            guard let range = piece.lowercased().range(of: #"^\d+(?:\.\d+)?(?:\s*(?:-|–|bis|to)\s*\d+(?:\.\d+)?)?\s*\p{L}+"#, options: .regularExpression)
            else { return false }
            let word = String(piece.lowercased()[range].reversed().prefix { $0.isLetter }.reversed())
            return !["cm", "mm", "min", "minuten", "minutes", "std", "stunden", "stunde", "hours", "mal", "x", "inch", "teile", "grad"].contains(word)
                && !isWeight(piece)
        }
        func isWeight(_ piece: String) -> Bool {
            piece.lowercased().range(of: #"^(?:à|je|ca\.?|etwa|about)?\s*\d+(?:\.\d+)?\s*(?:kg|g|ml|cl|l)$"#, options: .regularExpression) != nil
        }
        func isRemark(_ piece: String) -> Bool {
            piece.lowercased().split(whereSeparator: { !$0.isLetter }).contains { remarks.contains(String($0)) }
        }
        let isList = pieces.dropFirst().contains(where: startsFood)
            || !first.lowercased().split(whereSeparator: \.isWhitespace).contains { FoodPhrase.number(String($0), lexicon) != nil || $0.first?.isNumber == true }
        var foods: [(text: String, unsure: Bool)] = [(first, false)]
        for piece in pieces.dropFirst() {
            if startsFood(piece) { foods.append((piece, false)) }
            // "1 Dose Tomaten, 400 g" gives the weight as brackets do.
            else if isWeight(piece) { foods[foods.count - 1].text += " (\(piece))" }
            else if !isRemark(piece) { foods.append((piece, !isList)) }
        }
        // A line that may hold only one food keeps its whole text.
        let sure = foods.filter { !$0.unsure }.count
        return foods.flatMap { food in
            ingredient(food.text, language: language).map {
                Ingredient(text: sure == 1 && !food.unsure ? raw : food.text, part: $0, unsure: food.unsure)
            }
        }
    }

    private static func head(_ line: String, _ words: [String]) -> Bool {
        let lower = line.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "#*-:. "))
        return lower.count <= 60 && words.contains { lower.hasPrefix($0) }
    }

    private static let servingsPattern =
        #"(\d+(?:[.,]\d+)?)\s*(?:-\s*\d+\s*)?(?:portion(?:en|s)?|personen?|servings?|people|pers\.?|raciones|porzioni|porcje|porcji|porções|порци[ийяю]|人份)\b"#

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
        guard let range = line.lowercased().range(of: #"[\s(,\-–]*(?:für|for|pour|para|per|dla)?\s*\d+(?:[.,]\d+)?\s*(?:-\s*\d+\s*)?(?:portion|person|serving|people|pers|racion|porz|porc|porç|порци|人份)"#,
                                                   options: .regularExpression) else { return nil }
        let distance = line.lowercased().distance(from: line.lowercased().startIndex, to: range.lowerBound)
        let name = line.prefix(distance).trimmingCharacters(in: CharacterSet(charactersIn: " (,-–:"))
        return name.contains(where: \.isLetter) ? String(name.prefix(80)) : nil
    }

    private static func startsWithAmount(_ line: String) -> Bool {
        guard let first = line.trimmingCharacters(in: CharacterSet(charactersIn: "-•*·– ")).first else { return false }
        return first.isNumber || FoodPhrase.vulgar[first] != nil
    }

    /// One ingredient as its foods: usually one, two for "Salz und Pfeffer".
    static func ingredient(_ raw: String, language: String = FoodCatalog.nameLanguage) -> [FoodPhrase.Part] {
        let lexicon = FoodPhraseWords.of(language)
        var line = FoodPhrase.prepared(raw, language: language).trimmingCharacters(in: CharacterSet(charactersIn: "-•*·–▢☐□ \t"))
        func replace(_ pattern: String, _ with: String) { line = line.replacingOccurrences(of: pattern, with: with, options: .regularExpression) }
        // "200 gr Butter" is grams; "2 gr. Zwiebeln" are large ones, and without a number "gr." always is.
        replace(#"^([1-9])\s*gr\.(?=\s)"#, "$1"); replace(#"(?<!\d)(?<!\d\s)\bgr\b\.?"#, " ")
        // "2-3 Zehen": the middle of a range.
        if let range = line.range(of: #"^\d+(?:\.\d+)?\s*(?:-|–|bis|to)\s*\d+(?:\.\d+)?"#, options: .regularExpression) {
            let ends = line[range].split(whereSeparator: { !$0.isNumber && $0 != "." }).compactMap { Double($0) }
            if ends.count == 2 { line.replaceSubrange(range, with: "\((ends[0] + ends[1]) / 2)") }
        }
        // A weight in brackets is the exact one: "1 Dose Tomaten (400 g)". Every other bracket is a remark.
        var weight: String?
        if let range = line.range(of: #"\([^()]*?(?<![\d.])\d+(?:\.\d+)?\s*(kg|g|ml|cl|l)\b[^()]*\)"#, options: .regularExpression) {
            weight = line[range].range(of: #"\d+(?:\.\d+)?\s*(kg|g|ml|cl|l)\b"#, options: .regularExpression).map { String(line[$0]) }
        }
        let each = line.range(of: #"\((?:à|je)\s"#, options: .regularExpression) != nil
        replace(#"\((?:n|e|s|en|er)\)"#, "")
        replace(#"\([^)]*\)"#, " ")
        var words = line.split(whereSeparator: \.isWhitespace).map { String($0) }
        words = words.compactMap { word in
            let bare = word.trimmingCharacters(in: CharacterSet(charactersIn: ".:;!"))
            if lexicon.fillers.contains(bare) { return nil }
            return measures[bare] ?? word
        }
        // "8 oz Butter" in grams.
        if words.count > 2, let amount = Double(words[0]), let factor = imperial[words[1]] {
            words.replaceSubrange(0...1, with: ["\((amount * factor).rounded())", "g"])
        }
        // "1 Prise Salz" weighs nothing that counts.
        if words.contains(where: lexicon.pinches.contains) {
            var food = words.filter { !lexicon.pinches.contains($0) && FoodPhrase.number($0, lexicon) == nil }
            while let first = food.first, lexicon.leading.contains(first) { food.removeFirst() }
            return food.isEmpty ? [] : [FoodPhrase.Part(food: food.joined(separator: " "), measure: .none)]
        }
        let text = words.joined(separator: " ")
        // Two foods in one line only where neither has an amount; "1 Dose Mais und Bohnen" stays one.
        let hasAmount = words.contains { FoodPhrase.number($0, lexicon) != nil }
        let foods = hasAmount ? [text] : lexicon.and.reduce([text]) { all, and in all.flatMap { $0.components(separatedBy: " \(and) ") } }
        var parts = foods.compactMap { FoodPhrase.part($0, lexicon) }
        if let weight, parts.count == 1, case .mass(let grams)? = FoodPhrase.part(weight + " x", FoodPhraseWords.of("en"))?.measure {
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

    /// The state an ingredient list means: raw or dry, unless the line says cooked or names a tin.
    static func asBought(_ foods: [FoodItem], text: String, catalog: FoodCatalog) async -> [FoodItem] {
        guard let first = foods.first, first.source == .bls else { return foods }
        let cookedWords = FoodBlockMatch.cookedWords + ["gegart", "vorgekocht", "gedampft", "cooked", "precooked", "steamed"]
        func words(_ text: String) -> [String] { FoodSearchText.normalised(text).split(separator: " ").map(String.init) }
        func isCooked(_ words: [String]) -> Bool { words.contains { word in cookedWords.contains { word.hasPrefix($0) } } }
        let line = words(text), name = words(first.name)
        guard isCooked(name) || FoodEveryday.rawOf[first.id] != nil, !isCooked(line) else { return foods }
        if line.contains(where: { ["dose", "dosen", "can", "cans", "tin", "tins", "canned", "konserve", "abgetropft", "drained"].contains($0) }) { return foods }
        if FoodEveryday.pulses.contains(first.id), line.contains(where: { ["glas", "glaser", "jar", "jars"].contains($0) }) { return foods }
        var raw: FoodItem?
        if let id = FoodEveryday.rawOf[first.id] { raw = await catalog.item(id: id) }
        raw = raw ?? foods.first { $0.source == .bls && !isCooked(words($0.name)) && words($0.name).first == name.first }
        guard let raw else { return foods }
        return [raw] + foods.filter { $0.id != raw.id }
    }

    /// Whether a part without an amount names a food rather than how the one before is cut: an everyday word for one,
    /// or the first word of the food found ("Salz", "Kümmel", not "stückig").
    static func namesAFood(_ word: String, _ found: [FoodItem], language: String) -> Bool {
        let words = FoodSearchText.tokens(word)
        if FoodEveryday.hits(words, language: language).values.contains(where: { $0 >= 0.4 }) { return true }
        guard words.count <= 2, let first = words.first else { return false }
        let forms = [first] + FoodSearchText.variants(first)
        return found.contains { FoodSearchText.tokens($0.name).first.map(forms.contains) ?? false }
    }

    public static func read(store: WhoopStore, catalog: FoodCatalog = .shared, _ text: String,
                            language: String = FoodCatalog.nameLanguage) async -> Reading {
        let sheet = parse(text, language: language)
        let shelf = await FoodShelf.load(store: store)
        var out = Reading(name: sheet.name, servings: sheet.servings, lines: [], unmatched: [], withoutAmount: [])
        for ingredient in sheet.ingredients {
            let word = ingredient.part.food
            if ingredient.part.measure == .none, !ingredient.unsure { out.withoutAmount.append(word); continue }
            let found = await FoodLibrary.meant(shelf: shelf, catalog: catalog, query: word, limit: 24, place: .recipe)
            if ingredient.part.measure == .none {
                if namesAFood(word, found, language: language) { out.withoutAmount.append(word) }
                continue
            }
            // A recipe is made of foods, never of another recipe.
            var foods = found.filter { $0.source != .recipe }
            // What the wearer chose for the word before is meant as it is.
            if let chosen = await shelf.chosen(word, place: .recipe, catalog: catalog), chosen.id == foods.first?.id {
                foods = [chosen] + (await asBought(Array(foods.dropFirst()), text: ingredient.text, catalog: catalog)).filter { $0.id != chosen.id }
            } else { foods = await asBought(foods, text: ingredient.text, catalog: catalog) }
            foods = FoodPhrase.offered(foods)
            guard let item = foods.first else { out.unmatched.append(ingredient.text); continue }
            let weighed = FoodPhrase.weigh(ingredient.part.measure, of: item, lastGrams: nil)
            guard weighed.grams > 0, weighed.grams <= 50_000 else { out.unmatched.append(ingredient.text); continue }
            out.lines.append(Line(text: ingredient.text, item: item, grams: weighed.grams, portionLabel: weighed.label,
                                  assumed: weighed.assumed, word: word, alternatives: Array(foods.dropFirst())))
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
