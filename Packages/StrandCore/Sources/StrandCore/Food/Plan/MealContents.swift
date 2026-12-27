import Foundation
import WhoopStore

// MealContents.swift: what the wearer does not eat, and whether a dish holds it.
//
// The recipes of the app name their contents food by food. A dish of the wearer's own is judged by its foods, and the rule
// is that nothing is called free of something unless that is certain. A food of the table the app ships can hold something
// by its name ("Haselnuss gemahlen", "Speck"); free of the rest it is only when it is one plain food (`isPlain`): a fruit,
// a cut of meat, a grain. Whatever is mixed, coated, canned with something or ready made says nothing, and neither does a
// product from a shop or a food typed by hand. Under an exclusion a dish stays in only when every food in it is known to
// be free of it, and the plan says how many were left out for that. Both names of the table count, so the answer is the
// same in every language of the app. This is no allergy check: traces and changed products are unknown.
//
// Analysis migration required: no.

public enum MealContent: String, CaseIterable, Codable, Sendable {
    case meat, pork, fish, shellfish, milk, egg, gluten, nuts, honey, soy, sesame

    /// The words a wearer types for a whole group of foods, in the spelling of `FoodSearchText.normalised`. Without them
    /// "Soja" would leave tofu in: no food is called that.
    static func named(_ word: String) -> MealContent? { words[FoodSearchText.normalised(word).trimmingCharacters(in: .whitespaces)] }
    private static let words: [String: MealContent] = {
        let lists: [MealContent: [String]] = [
            .meat: ["meat", "fleisch"], .pork: ["pork", "schwein", "schweinefleisch"], .fish: ["fish", "fisch"],
            .shellfish: ["shellfish", "seafood", "crustacean", "crustaceans", "mollusc", "molluscs", "mollusk", "mollusks", "schalentiere", "krebstiere", "krustentiere", "meeresfruchte", "weichtiere", "muscheln", "mussels", "crab", "krabben", "shrimp", "shrimps", "prawn", "prawns", "garnele", "garnelen"],
            .milk: ["milk", "dairy", "milch", "milchprodukte", "laktose", "lactose", "milcheiweiss", "kuhmilch"], .egg: ["egg", "eggs", "ei", "eier", "huhnerei", "huhnereier"],
            .gluten: ["gluten", "wheat", "weizen", "zoliakie", "coeliac", "celiac"], .nuts: ["nut", "nuts", "tree nuts", "nuss", "nusse", "schalenfruchte"],
            .honey: ["honey", "honig"], .soy: ["soy", "soya", "soja", "sojabohne", "sojabohnen", "soybean", "soybeans", "soya bean", "soya beans"],
            .sesame: ["sesame", "sesam", "tahin", "tahini"],
        ]
        return Dictionary(uniqueKeysWithValues: lists.flatMap { c, words in words.map { ($0, c) } })
    }()
}

/// What the wearer leaves out.
public struct MealExclusions: Equatable, Sendable {
    public enum Diet: String, CaseIterable, Codable, Sendable {
        case vegetarian, vegan, gluten, milk, nuts, pork, fish

        public var contents: Set<MealContent> {
            switch self {
            case .vegetarian: return [.meat, .pork, .fish, .shellfish]
            case .vegan: return [.meat, .pork, .fish, .shellfish, .milk, .egg, .honey]
            case .gluten: return [.gluten]
            case .milk: return [.milk]
            case .nuts: return [.nuts]
            case .pork: return [.pork]
            case .fish: return [.fish, .shellfish]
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

    /// The typed words that match no food of `names` and stand for no group: they leave nothing out, and the page says so.
    public func unmatched(in names: [[String]]) -> [String] {
        foods.filter { entry in
            guard !entry.contains(":"), MealContent.named(entry) == nil else { return false }
            let one = MealExclusions(foods: [entry])
            return !names.contains { one.names(nil, $0) }
        }
    }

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
    /// The names of a food of the table in one line for the word lists: small, without accents, a space around each.
    static func line(_ names: [String]) -> String {
        var n = " " + names.map(FoodSearchText.normalised).joined(separator: " | ") + " "
        while n.contains("  ") { n = n.replacingOccurrences(of: "  ", with: " ") }
        for harmless in harmless { n = n.replacingOccurrences(of: harmless, with: " ") }
        return n
    }

    /// Names that hold a word they do not mean.
    private static let harmless = [
        "butterpilz", "butternut", "butterhead", "kakaobutter", "cocoa butter", "sheabutter", "shea butter", "erdnussbutter", "peanut butter", "apple butter", "pear butter",
        "kokosmilch", "kokosnussmilch", "coconut milk", "mandelmilch", "almond milk", "milchsaure", "lactic acid", "milk cap", "eggplant", "eifrei", "egg free", "ohne ei ",
        "buchweizen", "buckwheat", "maisgriess", "mais griess", "reis griess", "hirse griess", "buchweizengriess", "reisnudel", "rice noodle", "glasnudel", "glass noodle", "cellophane noodle",
        "maltose", "brotfrucht", "breadfruit", "kokosnuss", "coconut", "muskatnuss", "nutmeg", "chestnut", "honigmelone", "honeydew melon", "fruchtfleisch", "fleischtomate", "sweetbread", "lachsbraten",
        "limburger", "drinking water", "bologneser fenchel",
    ]

    /// Words that say that a food is more than itself: coated, mixed, filled, sauced, cured with something, ready made.
    private static let mixed = [
        " mit ", " with ", "gefull", "fulling", "fillin", "filled", "panier", "breaded", "backteig", "ausbackteig", "batter", "teig", "dough", "pastry", "kruste", "crust", "tasche", "pocket",
        "creme", "cream", "krem", "sauce", "sosse", "suppe ", "suppen", "soup", "bruhe", "broth", "fond", "stock", "auflauf", "gratin", "puffer", "pancake", "kloss", "klops", "knodel", "dumpling", "meatball",
        "krokette", "croquette", "puree", "mashed", "gnocchi", "rosti", "hash brown", "chips", "crisps", "sticks", "pommes", "fries", "speck", "bacon", "instant", "trockenprodukt", "dry product",
        "vegan", "vegetar", "alternative", "ersatz", "substitute", "imitat", "surimi", "bratling", "burger", "wurst", "sausage", "aufschnitt", "schnitzel vegan", "frikadelle", "patty", "patties", "gulasch vege",
        "pastete", "paste", "pate ", "aufstrich", "spread", "dessert", "pudding", "drink", "getrank", "beverage", "riegel", "bar ", "schnitte", "slice", "mischung", "mix", "cocktail", "studentenfutter", "trail",
        "roulade", "gelee", "jelly", "aspic", "marini", "marinat", "pickle", "rollmops", "bismarck", "brathering", "bratmakrele", "schlemmer", "stabchen", "fish finger", "ringe ", "rings", "miso", "hefe", "yeast",
        "flakes", "musli", "muesli", "gepufft", "puffed", "popcorn", "rostzwiebel", "fried onion", "ajvar", "meerrettich", "horseradish", "salat mit", "gemuse meer", "aromatis", "flavour", "zubereitung", "preparation",
        "gewurz", "seasoned", "grutze gezuckert", "red fruit jelly", "gratini", "bordelaise", "kaviarersatz", " blut", "blood", "smoothie", "mousse", "bolognese", "doner", "kuchenfertig", "ready to cook", "pokelware", "cured",  "remoulade", "mayonn", "hummus", "gulasch, veg", "asiatisch", "asian", "mexikan", "mexican",
    ]

    /// First words of the German name that stand for one plain food, in groups where most rows are something else.
    private static let plainFirst: [Character: Set<String>] = [
        "C": ["weizen", "weichweizen", "hartweizen", "quinoa", "bulgur", "couscous", "roggen", "hafer", "gerste", "dinkel", "emmer", "einkorn", "grunkern", "buchweizen", "hirse", "braunhirse", "amaranth", "mais", "reis", "wildreis", "reismischung", "polenta"],
        "E": ["huhnerei", "wachtelei", "entenei", "ganseei", "putenei"],
        "Q": ["olivenol", "haselnussol", "leinol", "hanfol", "rapsol", "mandelol", "erdnussol", "sesamol", "kurbiskernol", "maiskeimol", "sojaol", "walnussol", "sonnenblumenol", "traubenkernol", "distelol", "mohnol", "kokosol", "palmfett", "palmkernfett",
              "sauerrahmbutter", "sussrahmbutter", "butterschmalz", "tahin"],
        "R": ["speisesalz", "steinsalz", "meersalz", "weinessig", "branntweinessig", "apfelessig", "basilikum", "pfeffer", "ingwer", "tomatenmark", "tomaten"],
        "N": ["trinkwasser", "naturliches", "quellwasser"],
        "S": ["zucker", "puderzucker", "traubenzucker", "honig", "blutenhonig", "honigtauhonig", "ahornsirup"],
    ]

    /// Whether the food is one thing by itself, so that what its name does not say it does not hold.
    static func isPlain(_ group: Character, _ names: [String]) -> Bool {
        let n = line(names)
        func has(_ w: String) -> Bool { n.contains(w) }
        // A can holds plain food when the name says what it lies in.
        let canned = has("konserve") || has("praserve") || has("canned") || has("preserved")
        let plainCan = has(" in ol") || has("in oil") || has("eigenen saft") || has("own juice") || has("abgetropft") || has("drained")
        switch group {
        case "F", "G", "K", "H":
            return !mixed.contains(where: has)
        case "T", "U", "V":
            return !mixed.contains(where: has) && (!canned || group == "T" && plainCan)
        case "M":
            // "Creme fraiche" and cream are milk and nothing else.
            return !mixed.contains { w in has(w) && !["creme", "cream", "krem"].contains(w) } && !has("schmelzkase") && !has("processed cheese")
        default:
            guard let known = plainFirst[group], let first = names.first.map({ FoodSearchText.normalised($0).split(separator: " ").first.map(String.init) ?? "" }) else { return false }
            return known.contains(first) && !mixed.contains(where: has)
        }
    }

    private static let telling: [MealContent: [String]] = [
        .meat: ["fleisch", "meat", "speck", "bacon", "schinken", " ham ", "wurst", "sausage", "salami", "schwein", "pork", "rinder", "rindfl", " beef", "kalb", "veal", "lamm", "lamb", "hahnchen", "huhnchen", "chicken", "truthahn", "turkey", "gelatin", " schmalz", "schweineschmalz", "ganseschmalz", "griebenschmalz", " lard"],
        .pork: ["schwein", "pork", "speck", "bacon", "schinken", " ham ", "schwarten", "boar"],
        .fish: ["fisch", " fish", "lachs", "salmon", "hering", "herring", "thun", "tuna", "sardelle", "sardine", "anchov", "kaviar", "caviar", "surimi", "matjes", "lebertran", "cod liver"],
        .shellfish: ["garnele", "krabbe", "granat ", "krebs", "hummer", "languste", "shrimp", "prawn", "lobster", " crab", "crayfish", "auster ", "oyster ", "muschel", "mussel", "clam", "scallop", "tintenfisch", "squid", "octopus", "meeresfr", "seafood", "schnecke", " snail"],
        .milk: ["milch", "milk", "joghurt", "yogurt", "yoghurt", "kase", "cheese", "butter", "sahne", "rahm", "quark", "molke", "whey", "kefir", "schmand", "mozzarella", "laktose", "lactose"],
        .egg: ["eierteig", "eierfr", "eierku", "huhnerei", "wachtelei", "entenei", "ganseei", "putenei", "eigelb", "eiklar", " egg ", " eggs ", "mayonn", "omelet", "ruhrei"],
        .gluten: ["weizen", "wheat", "roggen", " rye", "gerste", "barley", "dinkel", "spelt", "hafer", " oat", "grunkern", "emmer", "einkorn", "graupen", "griess", "semolina", "teigwaren", "pasta", "nudel", "noodle", "bulgur", "couscous", "seitan", "brot", "bread", "panier", "malz", " malt"],
        .nuts: ["nuss", " nut ", " nuts ", "hazelnut", "walnut", "peanut", "pine nut", "brazil nut", "mandel", "almond", "cashew", "pistazi", "pistach", "pekan", "pecan", "macadamia", "marzipan", "nougat", "studentenfutter"],
        .honey: ["honig", "honey"],
        .soy: ["soja", "soya", "soy ", "tofu", "edamame", "miso", "tempeh"],
        .sesame: ["sesam", "tahin", "hummus"],
    ]

    /// Whether a food holds `c`; nil when nothing says so. `names`: its names in the table, the German one first.
    static func holds(_ c: MealContent, foodId: String?, names: [String]) -> Bool? {
        guard let foodId, foodId.hasPrefix("bls:"), let group = foodId.dropFirst(4).first else { return nil }
        if let known = MealRecipes.food(id: foodId) { return known.contains.contains(c) }
        guard !names.isEmpty else { return nil }
        let n = line(names), plain = isPlain(group, names)
        func says(_ c: MealContent) -> Bool { telling[c]!.contains { n.contains($0) } }
        if c == .gluten, n.contains("glutenfrei") || n.contains("gluten free") { return false }
        // The groups that are the thing itself. A cut of meat or a fish is judged by its group, not by its words: a "Nuss"
        // of veal is no nut.
        switch group {
        case "U", "V", "W":
            if c == .meat { return true }
            if c == .pork {
                if says(.pork) { return true }
                let other = ["rind", "beef", "kalb", "veal", "lamm", "lamb", "schaf", "sheep", "mutton", "hammel"].contains { n.contains($0) } || group == "V"
                return plain && other && !n.contains("gemischt") && !n.contains("mixed") ? false : nil
            }
            // Snails are molluscs.
            if plain { return c == .shellfish && says(c) }
        case "T":
            if c == .fish { return true }
            if c == .shellfish { return says(c) ? true : plain ? false : nil }
            if plain { return false }
        case "M" where c == .milk:
            return true
        default: break
        }
        // Said to be without animals: a "Wurst" of soy is no meat.
        let free = ["vegan", "vegetar", "pflanzlich", "tofu", "soja"].contains { n.contains($0) }
        if [.meat, .pork, .fish, .shellfish, .milk, .egg].contains(c), free { return plain ? false : nil }
        if says(c) { return true }
        return plain ? false : nil
    }

    static func holds(_ c: MealContent, foodId: String?, name: String) -> Bool? { holds(c, foodId: foodId, names: [name]) }

    public enum Verdict: String, Codable, Equatable, Sendable { case free, holds, unknown }

    /// A dish against everything left out. `table`: the names of its foods in the table by id, from `FoodCatalog.tableNames`;
    /// a food of the table without them is unknown.
    static func verdict(_ items: [FoodRecipe.Item], contents: Set<MealContent>, exclusions: MealExclusions, table: [String: [String]] = [:]) -> Verdict {
        // A typed word for a group of foods is an exclusion of that group.
        let groups = exclusions.foods.compactMap(MealContent.named)
        let words = MealExclusions(foods: exclusions.foods.filter { MealContent.named($0) == nil }), contents = contents.union(groups)
        let typed = words.foods.contains { !$0.contains(":") }
        var unknown = false
        for i in items {
            let recipeFood = i.foodId.flatMap(MealRecipes.food(id:)), names = i.foodId.flatMap { table[$0] } ?? []
            if words.names(i.foodId, [i.name] + names + (recipeFood.map { [$0.name.key] } ?? [])) { return .holds }
            for c in contents {
                switch holds(c, foodId: i.foodId, names: names) {
                case true?: return .holds
                case nil: unknown = true
                case false?: break
                }
            }
            // "Celery" cannot be found in a food whose contents nobody knows.
            if typed, recipeFood == nil, !(i.foodId.map { $0.hasPrefix("bls:") && isPlain($0.dropFirst(4).first ?? " ", names) && !names.isEmpty } ?? false) { unknown = true }
        }
        return unknown ? .unknown : .free
    }
}
