import Foundation

/// Typical caffeine for the foods of the bundled table that carry it. BLS states none, so a coffee logged from the
/// search used to count as no caffeine at all.
///
/// The values are USDA FoodData Central, SR Legacy (April 2018, public domain), named by their NDB number. Two kinds
/// of rows are worked out from them: a drink with milk, sugar or alcohol holds the share of coffee or tea its own
/// protein and carbohydrate imply, and a half-and-half mix holds half. How strong a cup is varies far more than
/// either, so every value is marked as typical and the screens say so. Left out for lack of a source: mate and Turkish
/// mocha, and mixed foods (cakes, filled chocolate, mixed ice cream), where the share is unknown.
public enum FoodCaffeine {
    /// In a food's estimated values. A prefix of its own: the plain names mean "taken from a similar food".
    public static let markPrefix = "typical:"
    public static let mark = markPrefix + FoodNutrient.caffeineMg.rawValue

    /// Below this one food is no journal caffeine: a square of chocolate or a decaf in the evening would otherwise
    /// make the day a "late caffeine" day.
    public static let journalMinimumMg = 15.0

    /// mg per 100 g by BLS code.
    static let typical: [String: Double] = [
        // Brewed coffee, 14209.
        "N410100": 40, "N410200": 39, "N410300": 38, "N410400": 39, "N410500": 38, "N410600": 39, "N410800": 38,
        "N4A0000": 39, "N4A1000": 39, "N4A2000": 39, "N491000": 20,
        // Espresso, 14210. Cappuccino and latte macchiato are a fifth espresso by their protein and lactose.
        "N411100": 212, "N411200": 191, "N414000": 42, "N4A3300": 41, "N418000": 42,
        // Instant, prepared 14215 and powder 14214; sweetened cappuccino powder as 14224, its drink a thirteenth of it.
        "N420100": 26, "N420900": 3_142, "N503900": 360, "N412900": 28,
        // Half the caffeine (14203 has half of 14214), and without: 14201, 14219, powder 14218.
        "N416000": 20, "N415000": 1, "N414100": 1, "N414200": 1, "N440100": 1, "N440900": 122,
        // Black tea 14355, without caffeine 14352, green tea 14278, iced tea 14199.
        "N630000": 20, "N630200": 19, "N630300": 19, "N630400": 19, "N630500": 19, "N630600": 20, "N630700": 20,
        "N630800": 19, "N670100": 1, "N610100": 12, "N019000": 9,
        // Cola 14148, with sweetener 14416, mixed half and half with orangeade or beer.
        "N330000": 9, "N331000": 12, "N390100": 4.5, "P1A1100": 4.5, "P1A3000": 4.5,
        // Milk chocolate 19120, dark 19902 and 19904, unsweetened 19078, cocoa 19166 (alkalised, the usual baking cocoa),
        // hazelnut spread 19125, chocolate ice cream 19270.
        "S530000": 20, "S539900": 20, "S550000": 20, "S560000": 43, "S570000": 80, "S790000": 80,
        "S711000": 78, "S713000": 78, "S145000": 7, "S141000": 7, "S242000": 3,
    ]

    public static func per100g(foodId: String) -> Double? {
        foodId.hasPrefix("bls:") ? typical[String(foodId.dropFirst(4))] : nil
    }

    /// A catalogue food with its typical caffeine, marked. A value it already states stays; the mark goes on only
    /// where the value is the typical one.
    static func filled(_ item: FoodItem) -> FoodItem {
        guard let mg = per100g(foodId: item.id) else { return item }
        var next = item
        if next.per100g[.caffeineMg] == nil { next.per100g[.caffeineMg] = mg }
        if next.per100g[.caffeineMg] == mg, next.estimatedKeys?.contains(mark) != true {
            next.estimatedKeys = ((next.estimatedKeys ?? []) + [mark]).sorted()
        }
        return next
    }

    /// Whether a food's or an entry's caffeine is a typical value.
    public static func isTypical(_ estimatedKeys: [String]?) -> Bool { estimatedKeys?.contains(mark) == true }
}
