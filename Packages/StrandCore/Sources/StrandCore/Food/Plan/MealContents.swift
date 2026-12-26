import Foundation
import WhoopStore

// MealContents.swift: what the wearer does not eat, and whether a dish holds it.
//
// The recipes of the app name their contents food by food. A dish of the wearer's own is judged by its foods: the table
// the app ships says a lot by its groups and names, a product from a shop or a food typed by hand says nothing. Under an
// exclusion a dish stays in only when every food in it is known to be free of it, and the plan says how many were left
// out for that. This is no allergy check: traces, recipes of ready products and changed products are unknown.
//
// Analysis migration required: no.

public enum MealContent: String, CaseIterable, Codable, Sendable {
    case meat, pork, fish, milk, egg, gluten, nuts, honey
}

/// What the wearer leaves out.
public struct MealExclusions: Equatable, Sendable {
    public enum Diet: String, CaseIterable, Codable, Sendable {
        case vegetarian, vegan, gluten, milk, nuts, pork, fish

        public var contents: Set<MealContent> {
            switch self {
            case .vegetarian: return [.meat, .pork, .fish]
            case .vegan: return [.meat, .pork, .fish, .milk, .egg, .honey]
            case .gluten: return [.gluten]
            case .milk: return [.milk]
            case .nuts: return [.nuts]
            case .pork: return [.pork]
            case .fish: return [.fish]
            }
        }
    }

    public var diets: Set<Diet>
    /// Single foods: an id of a food, or a word in English or German ("mushrooms").
    public var foods: [String]

    public init(diets: Set<Diet> = [], foods: [String] = []) {
        self.diets = diets
        self.foods = foods.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    /// With what the diet plan already says about animal foods.
    public func adding(_ addon: DietAddon?) -> (exclusions: MealExclusions, contents: Set<MealContent>) {
        var out = self, more: Set<MealContent> = []
        switch addon {
        case .vegetarian: out.diets.insert(.vegetarian)
        case .vegan: out.diets.insert(.vegan)
        case .pescatarian: more = [.meat, .pork]
        case nil: break
        }
        return (out, out.diets.reduce(more) { $0.union($1.contents) })
    }

    public var isEmpty: Bool { diets.isEmpty && foods.isEmpty }

    /// Whether a food goes by one of the words the wearer typed. A word of four letters and more also counts inside a
    /// longer one ("salmon" in "smoked salmon", "Lachs" in "Räucherlachs"): too much left out is the safe side.
    public func names(_ foodId: String?, _ names: [String]) -> Bool {
        guard !foods.isEmpty else { return false }
        let tokens = names.flatMap(FoodSearchText.tokens)
        return foods.contains { entry in
            if let foodId, entry == foodId { return true }
            let words = FoodSearchText.tokens(entry)
            return !words.isEmpty && words.allSatisfy { word in
                let stem = word.count > 4 && word.hasSuffix("s") ? String(word.dropLast()) : word
                return tokens.contains { t in
                    t == word || t.contains(stem) && stem.count >= 4 || ["s", "es", "n", "en", "er", "e"].contains { t == word + $0 || t + $0 == word }
                }
            }
        }
    }
}

public enum MealContents {
    /// Whether a food holds `c`; nil when nothing says so.
    static func holds(_ c: MealContent, foodId: String?, name: String) -> Bool? {
        guard let foodId, foodId.hasPrefix("bls:"), let group = foodId.dropFirst(4).first else { return nil }
        if let known = MealRecipes.food(id: foodId) { return known.contains.contains(c) }
        let n = " " + FoodSearchText.normalised(name) + " "
        func has(_ words: [String]) -> Bool { words.contains { n.contains($0) } }
        // Plain foods: fruit, vegetables, potatoes and mushrooms, legumes with nuts and seeds, unless the name adds something.
        let prepared = has([" mit ", " with ", "gefull", "fillin", "filled", "panier", "breaded", "tasche", "pocket", "creme", "cream", "sauce", "sosse",
                            "salat mit", "auflauf", "gratin", "puffer", "kloss", "knodel", "dumpling", "krokette", "croquette", "puree", "teig", "dough", "vegan", "bratling", "burger", "wurst"])
        let plain = "FGKH".contains(group) && !prepared
        switch c {
        case .meat:
            if "UVW".contains(group) { return true }
            if group == "M" { return has([" mit ", " with ", "schinken", "ham ", "wurst", "sausage", "gelatin"]) ? nil : false }
            return plain || "TC".contains(group) && !prepared ? false : nil
        case .pork:
            if group == "U" || group == "W" {
                if has(["schwein", "pork", "speck", "bacon", "schinken", "ham "]) { return true }
                return group == "U" && has(["rind", "beef", "kalb", "veal", "lamm", "lamb"]) && !has(["gemischt", "mixed"]) ? false : nil
            }
            if group == "V" { return prepared ? nil : false }
            return holds(.meat, foodId: foodId, name: name)
        case .fish:
            if group == "T" { return true }
            if group == "M" { return has([" mit ", " with ", "lachs", "salmon"]) ? nil : false }
            return plain || "UVC".contains(group) && !prepared ? false : nil
        case .milk:
            if group == "M" { return true }
            if has(["milch", "milk", "joghurt", "yogurt", "kase", "cheese", "butter", "sahne", "rahm", "quark", "molke", "whey"]) && !has(["soja", "soya", "mandel", "almond", "kokos", "coconut", "hafer", "oat ", "erdnuss", "peanut"]) { return true }
            return plain || "UVT".contains(group) && !prepared ? false : nil
        case .egg:
            if group == "E", has(["huhnerei", "egg "]), !has(["eifrei", "egg free"]) { return true }
            return plain || "UVTM".contains(group) && !prepared ? false : nil
        case .gluten:
            if "BCDE".contains(group) {
                if has(["glutenfrei", "gluten free"]) { return false }
                if has(["weizen", "wheat", "roggen", "rye", "gerste", "barley", "dinkel", "spelt", "hafer", "oat", "grunkern", "teigwaren", "pasta", "bulgur", "couscous", "seitan", "brot", "bread"]) { return true }
                if group == "C", !prepared, has(["reis", "rice", "mais", "maize", "hirse", "millet", "buchweizen", "buckwheat", "quinoa", "amaran"]) { return false }
                return group == "E" && has(["huhnerei", "egg "]) && !prepared ? false : nil
            }
            return plain || "UVTM".contains(group) && !prepared ? false : nil
        case .nuts:
            if has(["nuss", " nut", "nut ", "nuts", "peanut", "mandel", "almond", "cashew", "pistazi", "pistach", "pekan", "pecan", "macadamia", "marzipan", "nougat"]) && !has(["kokosnuss", "coconut", "muskatnuss", "nutmeg"]) { return true }
            return plain || "UVTM".contains(group) && !prepared ? false : nil
        case .honey:
            if has(["honig", "honey"]), !has(["melon"]) { return true }
            return plain || "UVTM".contains(group) && !prepared ? false : nil
        }
    }

    public enum Verdict: Equatable, Sendable { case free, holds, unknown }

    /// A dish against everything left out.
    static func verdict(_ items: [FoodRecipe.Item], contents: Set<MealContent>, exclusions: MealExclusions) -> Verdict {
        var unknown = false
        for i in items {
            let recipeName = i.foodId.flatMap(MealRecipes.food(id:))?.name.key
            if exclusions.names(i.foodId, [i.name] + (recipeName.map { [$0] } ?? [])) { return .holds }
            for c in contents {
                switch holds(c, foodId: i.foodId, name: i.name) {
                case true?: return .holds
                case nil: unknown = true
                case false?: break
                }
            }
        }
        return unknown ? .unknown : .free
    }
}
