import WhoopStore
import XCTest
@testable import StrandCore

/// The recipes against the food table, the search over many days, and the plan over a real store.
final class MealPlanTests: XCTestCase {
    // MARK: Recipes

    /// The shipped table read line by line, apart from the catalogue the app uses.
    private static let table: [String: [String: Double]] = {
        guard let url = FoodCatalog.bundledURL("food-bls", "tsv"), let text = try? String(contentsOf: url, encoding: .utf8) else { return [:] }
        let lines = text.split(separator: "\n"), head = lines[0].split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        var out: [String: [String: Double]] = [:]
        for line in lines.dropFirst() {
            let cells = line.split(separator: "\t", omittingEmptySubsequences: false)
            out[String(cells[0])] = Dictionary(uniqueKeysWithValues: zip(head, cells).compactMap { h, c in Double(c).map { (h, $0) } })
        }
        return out
    }()

    func testEveryRecipeAddsUpFromTheFoodTable() {
        XCTAssertGreaterThan(Self.table.count, 7_000)
        XCTAssertTrue((38...46).contains(MealRecipes.all.count), "\(MealRecipes.all.count)")
        XCTAssertEqual(Set(MealRecipes.all.map(\.id)).count, MealRecipes.all.count)
        for r in MealRecipes.all {
            func sum(_ key: String) -> Double { r.ingredients.reduce(0) { $0 + (Self.table[$1.food.foodId]?[key] ?? .nan) * $1.grams / 100 } }
            XCTAssertEqual(sum("energy_kcal"), Double(r.kcal), accuracy: 0.51, r.id)
            XCTAssertEqual(sum("protein_g"), Double(r.proteinG), accuracy: 0.51, r.id)
            // The table's energy and its nutrients say the same, so no row is misread (acids explain the rest, and some rows have no fibre).
            var fibre = 0.0
            for i in r.ingredients { fibre += (Self.table[i.food.foodId]?["fiber_g"] ?? 0) * i.grams / 100 }
            var atwater: Double = 4 * sum("protein_g")
            atwater += 4 * sum("carbs_g")
            atwater += 9 * sum("fat_g")
            atwater += 2 * fibre
            XCTAssertEqual(atwater / sum("energy_kcal"), 1, accuracy: 0.1, r.id)
            XCTAssertGreaterThan(r.ingredients.count, 1, r.id)
            XCTAssertFalse(r.steps.isEmpty)
            XCTAssertLessThanOrEqual(r.minutes, 45)
            for text in [r.name] + r.steps { XCTAssertNil(text.key.rangeOfCharacter(from: CharacterSet(charactersIn: "–—")), text.key) }
        }
        XCTAssertTrue(MealRecipes.foods.allSatisfy { f in MealRecipes.all.contains { $0.ingredients.contains { $0.food.key == f.key } } }, "no food without a recipe")
    }

    func testAmountsWorkInBothSystems() {
        for r in MealRecipes.all {
            for i in r.ingredients {
                for imperial in [false, true] {
                    let shown = MealAmount.rounded(i.grams, unit: i.food.unit, imperial: imperial)
                    XCTAssertEqual(shown.grams / i.grams, 1, accuracy: 0.065, "\(r.id) \(i.food.key) \(i.grams): \(shown.phrase.english)")
                }
            }
        }
        func text(_ g: Double, _ u: MealRecipes.Unit, _ imperial: Bool, shopping: Bool = false) -> String { MealAmount.phrase(g, unit: u, imperial: imperial, shopping: shopping).english }
        XCTAssertEqual(text(240, .millilitres, true), "1 cup")
        XCTAssertEqual(text(240, .millilitres, false), "240 ml")
        XCTAssertEqual(text(60, .cup(90), true), "⅔ cup")
        XCTAssertEqual(text(60, .cup(90), false), "60 g")
        XCTAssertEqual(text(9, .tsp(4.5), true), "2 tsp")
        XCTAssertEqual(text(13.5, .tsp(4.5), false), "1 tbsp")
        XCTAssertEqual(text(165, .piece(55), false), "3 (165 g)")
        XCTAssertEqual(text(200, .piece(55), false, shopping: true), "4 (220 g)")
        XCTAssertEqual(text(170, .grams, true), "6 oz")
        XCTAssertEqual(text(1_250, .grams, false), "1.3 kg")
        XCTAssertEqual(text(1_250, .grams, true), "2 lb 12 oz")
        for g in stride(from: 400.0, through: 3_000, by: 1) { XCTAssertFalse(text(g, .grams, true, shopping: true).contains(" 16 oz"), "\(g)") }
    }

    func testEveryExclusionLeavesEnoughAndNothingForbidden() {
        for diet in MealExclusions.Diet.allCases {
            let left = MealRecipes.all.filter { $0.contains.isDisjoint(with: diet.contents) }
            for slot in FoodLog.MealKind.allCases { XCTAssertGreaterThanOrEqual(left.filter { $0.slots.contains(slot) }.count, 4, "\(diet) \(slot)") }
        }
        let strict = MealRecipes.all.filter { $0.contains.isDisjoint(with: [.meat, .pork, .fish, .milk, .egg, .honey, .gluten, .nuts]) }
        for slot in FoodLog.MealKind.allCases { XCTAssertGreaterThanOrEqual(strict.filter { $0.slots.contains(slot) }.count, 3, "\(slot)") }
        // The names say the same as the marks.
        let words: [MealContent: [String]] = [.meat: ["chicken", "turkey", "beef", "pork"], .pork: ["pork"], .fish: ["salmon", "cod", "tuna", "prawns"],
                                              .milk: ["low fat milk", "quark", "skyr", "cheese", "feta", "butter", "gouda", "parmesan", "low fat yoghurt"], .egg: ["eggs"],
                                              .gluten: ["oats", "bread", "pasta", "couscous", "tortillas", "soy sauce"], .nuts: ["walnuts", "almonds", "peanut"], .honey: ["honey"],
                                              .shellfish: ["prawns"], .soy: ["soy", "tofu", "edamame"], .sesame: ["sesame", "hummus"]]
        for f in MealRecipes.foods {
            for c in MealContent.allCases {
                let named = words[c]!.contains { f.name.key.contains($0) } && !(c == .milk && f.key == "peanutButter")
                XCTAssertEqual(f.contains.contains(c), named, "\(f.key) \(c)")
            }
        }
    }

    func testNoPreparedFoodIsCalledFreeOfWhatItCanHold() {
        func free(_ c: MealContent, _ id: String, _ name: String) -> Bool { MealContents.holds(c, foodId: "bls:" + id, name: name) == false }
        for (c, id, name) in [(MealContent.gluten, "K270000", "Gnocchi"), (.egg, "K270000", "Gnocchi"), (.nuts, "H810000", "Studentenfutter"),
                              (.meat, "K392200", "Kartoffel-Speck-Rösti"), (.pork, "K392200", "Kartoffel-Speck-Rösti"), (.gluten, "T890100", "Surimi"),
                              (.egg, "T890100", "Surimi"), (.gluten, "T930700", "Alaska pollock in frying batter"), (.milk, "T930700", "Alaska pollock in frying batter"),
                              (.gluten, "U941100", "Königsberger Klopse, Konserve"), (.fish, "U941100", "Königsberger Klopse, Konserve"),
                              (.gluten, "U980400", "Gulaschsuppe Konserve")] { XCTAssertFalse(free(c, id, name), "\(name) \(c)") }
    }

    /// Every food of the shipped table in both languages: a word that says "mixed", "coated" or "holds it" must never end
    /// in "free". Written against the table and not against the rule, so a new version of the table is tried as well.
    func testNoFoodOfTheTableIsCalledFreeAgainstItsName() async throws {
        let b = try await bench()
        try await b.catalog.prepareBundled()
        let table = await b.catalog.tableNames()
        XCTAssertGreaterThan(table.count, 7_000)
        let mixed = ["gnocchi", "speck", "bacon", "batter", "backteig", "paniert", "breaded", "surimi", "klops", "suppe", " soup", "gulaschsuppe", "vegetarisches gulasch", "mousse", "smoothie", "döner", "teigtasche", "wurst", "sausage", "alternative", "ersatz", "substitute",
                     "gefüllt", "filled", "pudding", "burger", "kroketten", "croquette", "rösti", "knödel", "dumpling", "remoulade", "mayonn", "salat mit", "salad with", "sauce", "soße"]
        let saying: [MealContent: [String]] = [
            .nuts: ["studentenfutter", "haselnuss", "hazelnut", "walnuss", "walnut", "mandel", "almond", "cashew", "pistaz", "nougat", "marzipan", "erdnuss", "peanut"], .soy: ["soja", "soya", "tofu"], .sesame: ["sesam", "tahin"],
            .milk: ["käse", "cheese", "joghurt", "yogurt", "quark", "sahne"], .gluten: ["weizen", "wheat", "roggen", "gerste", "barley", "dinkel", "spelt", "nudel", "brot", "bread"], .egg: ["eierteigwaren", "hühnerei", "mayonn"],
            .fish: ["fisch", "lachs", "hering", "surimi"], .shellfish: ["garnele", "shrimp", "krabbe", "hummer", "muschel", "mussel"], .honey: ["honig"], .meat: ["schinken", "speck", "bacon", "fleisch"], .pork: ["schwein", "pork", "speck", "bacon", "wildschwein"],
        ]
        // What a plant or an animal is called after, or what the name takes away.
        let harmless = ["buchweizen", "buckwheat", "reisnudel", "glasnudel", "brotfrucht", "breadfruit", "käsefrei", "honigmelone", "eifrei", "speckbirne", "sweetbread", "lachsbraten", "fruchtfleisch", "fleischtomate", "limburger"]
        var free: [MealContent: Int] = [:], wrong: [String] = []
        for (id, names) in table where MealRecipes.food(id: id) == nil {
            // Only the harmless word goes: "Limburger cheese" still says cheese.
            let line = harmless.reduce(names.joined(separator: " | ").lowercased()) { $0.replacingOccurrences(of: $1, with: "") }
            for c in MealContent.allCases where MealContents.holds(c, foodId: id, names: names) == false {
                free[c, default: 0] += 1
                // The name itself says it was taken out.
                if c == .gluten, line.contains("glutenfrei") || line.contains("gluten-free") { continue }
                if (mixed + saying[c]!).contains(where: line.contains) { wrong.append("\(c) \(id) \(names)") }
            }
        }
        XCTAssertEqual(wrong.sorted(), [])
        for c in MealContent.allCases { XCTAssertGreaterThan(free[c] ?? 0, 1_500, "\(c): plain foods must not be left out for nothing") }
        if let out = ProcessInfo.processInfo.environment["MEAL_CONTENTS_OUT"] {
            var lines: [String] = []
            for (id, names) in table.sorted(by: { $0.key < $1.key }) {
                var flags: [String] = []
                for c in MealContent.allCases {
                    let held: Bool? = MealContents.holds(c, foodId: id, names: names)
                    let mark: String = held == nil ? "?" : held == true ? "1" : "0"
                    flags.append("\(c)=\(mark)")
                }
                lines.append([id, flags.joined(separator: " "), names.joined(separator: " | ")].joined(separator: "\t"))
            }
            try lines.joined(separator: "\n").write(toFile: out, atomically: true, encoding: String.Encoding.utf8)
        }
    }

    func testOwnDishesOfPlainFoodsStayInAndUnclearOnesDoNot() async throws {
        let b = try await bench()
        try await b.catalog.prepareBundled()
        func verdict(_ words: [String], _ contents: Set<MealContent>, foods: [String], _ e: [String] = []) async -> MealContents.Verdict {
            var items: [FoodRecipe.Item] = []
            for w in foods {
                let hit = await b.catalog.tableNames().filter { $0.value.first == w }.min { $0.key < $1.key }
                XCTAssertNotNil(hit, w)
                items.append(.init(foodId: hit?.key, name: w, grams: 100, per100g: [:]))
            }
            items += e.map { .init(foodId: nil, name: $0, grams: 100, per100g: [:]) }
            return MealContents.verdict(items, contents: contents, exclusions: .init(foods: words), table: await b.catalog.tableNames(Set(items.compactMap(\.foodId))))
        }
        let plain = ["Kartoffel geschält, gekocht", "Tomate roh", "Olivenöl", "Speisesalz/Siedesalz/Tafelsalz", "Trinkwasser"]
        for contents in [Set<MealContent>([.gluten]), [.nuts, .soy, .sesame, .shellfish], MealExclusions.Diet.vegan.contents] {
            let v = await verdict(["celery"], contents, foods: plain); XCTAssertEqual(v, .free, "\(contents)")
        }
        var v = await verdict(["Tomaten"], [], foods: plain); XCTAssertEqual(v, .holds)
        v = await verdict(["celery"], [], foods: [], ["Grandma's stew"]); XCTAssertEqual(v, .unknown, "nobody knows what is in it")
        v = await verdict([], [], foods: [], ["Grandma's stew"]); XCTAssertEqual(v, .free, "nothing is left out")
        // What the app cannot find it says.
        let e = MealExclusions(foods: ["soy", "Sellerie", "celery", "Krebstiere", "xyzzy", "bls:F503100"])
        let unmatched = await MealPlanBook.unmatchedWords(e, catalog: b.catalog) { $0.english }
        XCTAssertEqual(unmatched, ["xyzzy"])
    }

    func testCommonWordsForAnAllergyLeaveTheRecipesOut() {
        for (word, key) in [("soy", "tofu"), ("Soja", "tofu"), ("soy", "edamame"), ("shellfish", "prawns"), ("Krebstiere", "prawns")] {
            let f = MealRecipes.foods.first { $0.key == key }!
            let item = FoodRecipe.Item(foodId: f.foodId, name: "Soya bean immature", grams: 100, per100g: [:])
            XCTAssertEqual(MealContents.verdict([item], contents: [], exclusions: .init(foods: [word])), .holds, "\(word) \(key)")
        }
    }

    func testWhatAFoodHolds() {
        func holds(_ c: MealContent, _ id: String?, _ name: String) -> Bool? { MealContents.holds(c, foodId: id, name: name) }
        XCTAssertEqual(holds(.meat, "bls:U010100", "Rind Hackfleisch, roh"), true)
        XCTAssertEqual(holds(.pork, "bls:U010100", "Rind Hackfleisch, roh"), false)
        XCTAssertEqual(holds(.pork, "bls:U040100", "Schwein/Rind, Hackfleisch gemischt, roh"), true)
        XCTAssertNil(holds(.pork, "bls:W211300", "Käsewiener"))
        XCTAssertEqual(holds(.gluten, "bls:B271000", "Rye-wheat bread"), true)
        XCTAssertEqual(holds(.gluten, "bls:B8A8000", "Toastbrot glutenfrei"), false)
        XCTAssertEqual(holds(.nuts, "bls:H130400", "Haselnuss gemahlen"), true)
        XCTAssertEqual(holds(.milk, "bls:H154000", "Kokosmilch/Kokosnussmilch"), false)
        XCTAssertEqual(holds(.nuts, "bls:H154000", "Kokosmilch/Kokosnussmilch"), false)
        XCTAssertNil(holds(.gluten, "bls:X230512", "Sauerkrautsalat"), "a ready dish says nothing")
        XCTAssertNil(holds(.milk, "off:123", "Protein bar"))
        XCTAssertNil(holds(.meat, nil, "Grandma's stew"))
        let e = MealExclusions(foods: ["mushrooms", "Lachs", "bls:F503100", "Ei"])
        XCTAssertTrue(e.names(nil, ["Mushroom raw"])); XCTAssertTrue(e.names(nil, ["Räucherlachs"])); XCTAssertTrue(e.names("bls:F503100", ["Banane roh"]))
        XCTAssertTrue(e.names(nil, ["Eier"])); XCTAssertFalse(e.names(nil, ["Reis", "Eisbergsalat", "Fleisch"]))
    }

    // MARK: Search

    private static let recipes: [MealPlanner.Dish] = MealRecipes.all.map { r in
        MealPlanner.Dish(source: .recipe, sourceId: r.id, name: r.name.key, items: r.ingredients.map { .init(foodId: $0.food.foodId, name: $0.food.name.key, grams: $0.grams, per100g: table[$0.food.foodId] ?? [:]) }, slots: r.slots)
    }
    private let allDay: [FoodLog.MealKind] = [.breakfast, .lunch, .snack, .dinner]

    private func check(_ p: MealPlanner.Plan, _ r: MealPlanner.Request, _ label: String, file: StaticString = #filePath, line: UInt = #line) {
        let sum = p.meals.reduce(r.fixed) { $0 + .of($1.dish, $1.servings) }
        XCTAssertEqual(sum.kcal, p.totals.kcal, accuracy: 1e-6, label, file: file, line: line)
        XCTAssertLessThanOrEqual(p.totals.kcal, max(r.fixed.kcal, r.goal.kcal * 1.05 + 1), label, file: file, line: line)
        XCTAssertEqual(Set(p.meals.map(\.dish.id)).count, p.meals.count, "no dish twice \(label)", file: file, line: line)
        XCTAssertTrue(p.meals.allSatisfy { $0.dish.slots.contains($0.slot) }, label, file: file, line: line)
        if p.fits {
            XCTAssertEqual(p.totals.kcal / r.goal.kcal, 1, accuracy: 0.0505, label, file: file, line: line)
            XCTAssertGreaterThanOrEqual(p.totals.proteinG, r.goal.proteinG - 0.5, label, file: file, line: line)
        }
    }

    func testWholeDaysFitAcrossGoalsAndExclusions() {
        for kcal in stride(from: 1_300.0, through: 3_400, by: 300) {
            for share in [0.12, 0.2, 0.28] {
                for diet: MealExclusions.Diet? in [nil, .vegetarian, .vegan, .gluten] {
                    let dishes = Self.recipes.filter { d in diet.map { MealRecipes.recipe(d.sourceId)!.contains.isDisjoint(with: $0.contents) } ?? true }
                    let r = MealPlanner.Request(day: "2026-06-17", goal: .init(kcal: kcal, proteinG: kcal * share / 4), open: allDay, dishes: dishes)
                    let p = MealPlanner.plan(r), label = "\(kcal) kcal, \(Int(kcal * share / 4)) g, \(diet?.rawValue ?? "all")"
                    check(p, r, label)
                    // Lots of protein from plants alone is the one case that may come up short.
                    if !(diet == .vegan && share > 0.2) { XCTAssertTrue(p.fits, "\(label): \(p.missingKcal) \(p.missingProteinG)") }
                }
            }
        }
    }

    func testTheRestOfADayFollowsWhatWasEaten() {
        var last: Double?
        for eaten in [0.0, 400, 900, 1_300] {
            let r = MealPlanner.Request(day: "2026-06-17", goal: .init(kcal: 2_200, proteinG: 120), fixed: .init(kcal: eaten, proteinG: eaten * 0.05), open: [.lunch, .snack, .dinner], dishes: Self.recipes)
            let p = MealPlanner.plan(r); check(p, r, "\(eaten)")
            XCTAssertTrue(p.fits, "\(eaten)")
            let planned = p.totals.kcal - eaten
            if let last { XCTAssertLessThan(planned, last) }
            last = planned
        }
        // One dinner cannot carry a whole day: the closest plan and what is missing.
        let late = MealPlanner.plan(.init(day: "2026-06-17", goal: .init(kcal: 2_400, proteinG: 150), open: [.dinner], dishes: Self.recipes))
        XCTAssertEqual(late.meals.count, 1)
        XCTAssertGreaterThan(late.missingKcal, 800); XCTAssertGreaterThan(late.missingProteinG, 30)
        XCTAssertLessThanOrEqual(late.totals.kcal, 1_201)
        let noRoom = MealPlanner.plan(.init(day: "2026-06-17", goal: .init(kcal: 2_000, proteinG: 150), fixed: .init(kcal: 1_700, proteinG: 40), open: [.dinner], dishes: Self.recipes))
        XCTAssertLessThanOrEqual(noRoom.totals.kcal, 2_100); XCTAssertGreaterThan(noRoom.missingProteinG, 30)
        XCTAssertEqual(MealPlanner.plan(.init(day: "d", goal: .init(kcal: 2_000, proteinG: 100), fixed: .init(kcal: 1_950, proteinG: 100), open: [.dinner], dishes: Self.recipes)).meals, [])
        XCTAssertEqual(MealPlanner.plan(.init(day: "d", goal: .init(kcal: 2_000, proteinG: 100), open: allDay, dishes: [])).missingKcal, 1_900)
    }

    func testSameInputSamePlanAndDaysDiffer() {
        func plan(_ day: String, shuffled: Bool = false) -> [String] {
            MealPlanner.plan(.init(day: day, goal: .init(kcal: 2_100, proteinG: 110), open: allDay, dishes: shuffled ? Self.recipes.shuffled() : Self.recipes)).meals.map { "\($0.dish.id) \($0.servings)" }
        }
        let one = plan("2026-06-17")
        for _ in 0..<4 { XCTAssertEqual(plan("2026-06-17", shuffled: true), one) }
        XCTAssertGreaterThan(Set((10...19).map { plan("2026-06-\($0)").joined() }).count, 6)
    }

    func testTheOrderOfTheSources() {
        func own(_ s: MealPlanner.Source, _ id: String, _ kcal: Double, _ protein: Double, _ slots: Set<FoodLog.MealKind>, available: Double? = nil) -> MealPlanner.Dish {
            .init(source: s, sourceId: id, name: id, items: [.init(foodId: nil, name: id, grams: 100, per100g: ["energy_kcal": kcal, "protein_g": protein])], slots: slots, available: available)
        }
        let kept = own(.meal, "kept", 650, 40, [.lunch, .dinner]), pot = own(.pot, "pot", 650, 40, [.lunch, .dinner], available: 1), fruit = own(.favourite, "fruit", 180, 5, [.snack])
        func picks(_ dishes: [MealPlanner.Dish], _ open: [FoodLog.MealKind], goal: Double = 2_000, fixed: Double) -> [String] {
            MealPlanner.plan(.init(day: "2026-06-17", goal: .init(kcal: goal, proteinG: 60), fixed: .init(kcal: fixed, proteinG: 30), open: open, dishes: dishes)).meals.map(\.dish.sourceId)
        }
        XCTAssertEqual(picks(Self.recipes + [kept, pot], [.dinner], fixed: 1_350), ["kept"])
        XCTAssertEqual(picks(Self.recipes + [pot], [.dinner], fixed: 1_350), ["pot"])
        XCTAssertEqual(picks(Self.recipes + [kept, pot, fruit], [.lunch, .snack, .dinner], fixed: 520), ["kept", "fruit", "pot"])
        var empty = pot; empty.available = 0.25
        XCTAssertNotEqual(picks(Self.recipes + [empty], [.dinner], fixed: 1_350), ["pot"], "a quarter is no meal")
        // The wearer's own come first, but not at the price of the day.
        XCTAssertFalse(picks(Self.recipes + [own(.meal, "cake", 500, 5, [.dinner])], [.dinner], fixed: 1_350).contains("cake"))
    }

    func testCarbohydrateLimitAndFastingDays() {
        for cap in [25.0, 120] {
            let r = MealPlanner.Request(day: "2026-06-17", goal: .init(kcal: 1_800, proteinG: 110, carbCapG: cap), open: allDay, dishes: Self.recipes)
            let p = MealPlanner.plan(r); check(p, r, "cap \(cap)")
            XCTAssertLessThanOrEqual(p.totals.carbsG, cap)
        }
        let low = MealPlanner.Request(day: "2026-06-17", goal: .init(kcal: 550, proteinG: 40), open: allDay, dishes: Self.recipes), p = MealPlanner.plan(low)
        check(p, low, "fasting day"); XCTAssertTrue(p.fits)
        XCTAssertEqual(MealPlanner.Goal.day(kcal: 900, proteinG: 80, plan: nil).kcal, 1_200, "the lowest amount holds without a diet plan")
    }

    // MARK: Meals of the day

    func testOpenMeals() {
        var berlin = Calendar(identifier: .gregorian); berlin.timeZone = TimeZone(identifier: "Europe/Berlin")!
        func ts(_ d: Int, _ h: Int, _ m: Int = 0, month: Int = 6) -> Int { Int(berlin.date(from: DateComponents(year: 2026, month: month, day: d, hour: h, minute: m))!.timeIntervalSince1970) }
        func open(_ day: String, _ now: Int, eaten: Set<FoodLog.MealKind> = [], chosen: [FoodLog.MealKind]? = nil, fast: (start: Int, end: Int?)? = nil) -> [String] {
            MealPlanner.openSlots(day: day, now: now, calendar: berlin, eaten: eaten, chosen: chosen, fast: fast).map { s in
                let c = berlin.dateComponents([.hour, .minute], from: Date(timeIntervalSince1970: TimeInterval(s.ts))); return "\(s.kind.rawValue) \(c.hour!):\(c.minute!)"
            }
        }
        XCTAssertEqual(open("2026-06-17", ts(17, 6)), ["breakfast 8:0", "lunch 12:30", "snack 16:0", "dinner 19:0"])
        XCTAssertEqual(open("2026-06-17", ts(17, 13), eaten: [.breakfast]), ["lunch 13:0", "snack 16:0", "dinner 19:0"])
        XCTAssertEqual(open("2026-06-17", ts(17, 23)), [])
        XCTAssertEqual(open("2026-06-17", ts(18, 1)), [], "after midnight it is still that evening")
        XCTAssertEqual(open("2026-06-17", ts(17, 23), chosen: [.dinner]), ["dinner 23:0"], "a night shift")
        XCTAssertEqual(open("2026-06-18", ts(17, 23)).count, 4)
        XCTAssertEqual(open("2026-06-17", ts(17, 9), fast: (ts(16, 20), nil)), [])
        XCTAssertEqual(open("2026-06-17", ts(17, 9), fast: (ts(16, 20), ts(17, 12))), ["lunch 12:30", "snack 16:0", "dinner 19:0"])
        XCTAssertEqual(open("2026-06-17", ts(17, 9), fast: (ts(16, 22), ts(17, 14))), ["lunch 14:0", "snack 16:0", "dinner 19:0"])
        // The clock changes in the night; the meals keep their clock times.
        XCTAssertEqual(open("2026-03-29", ts(29, 6, month: 3)), ["breakfast 8:0", "lunch 12:30", "snack 16:0", "dinner 19:0"])
    }

    // MARK: Store

    private struct Bench { var store: WhoopStore; var catalog: FoodCatalog; var now: Int; var day: String; var calendar: Calendar }
    private func bench() async throws -> Bench {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("meal-plan-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let calendar = Calendar.current, now = Int(calendar.date(from: DateComponents(year: 2026, month: 6, day: 17, hour: 7))!.timeIntervalSince1970)
        return Bench(store: try await WhoopStore.inMemory(), catalog: FoodCatalog(directory: dir), now: now, day: "2026-06-17", calendar: calendar)
    }
    private func make(_ b: Bench, _ goals: [MealPlanBook.DayGoal], plan: DietPlan? = nil, now: Int? = nil) async throws -> [MealPlanBook.Day] {
        try await MealPlanBook.make(goals, plan: plan, store: b.store, catalog: b.catalog, now: now ?? b.now, calendar: b.calendar) { $0.english }
    }
    private func read(_ b: Bench, _ goal: MealPlanBook.DayGoal, now: Int? = nil) async throws -> MealPlanBook.Day {
        try await MealPlanBook.read([goal], plan: nil, store: b.store, catalog: b.catalog, now: now ?? b.now, calendar: b.calendar) { $0.english }[0]
    }

    func testADayFromPlanToPlate() async throws {
        let b = try await bench(), goal = MealPlanBook.DayGoal(day: b.day, kcal: 2_200, proteinG: 120)
        let before = try await read(b, goal)
        XCTAssertEqual(before.state, .empty)
        let day = try await make(b, [goal])[0]
        XCTAssertEqual(day.state, .fits); XCTAssertEqual(day.items.count, 4)
        let again = try await make(b, [goal])[0]
        XCTAssertEqual(again.items.map { [$0.row.sourceId, "\($0.row.servings)"] }, day.items.map { [$0.row.sourceId, "\($0.row.servings)"] })
        let logged0 = try await b.store.foodLogEntries(from: b.day, to: b.day)
        XCTAssertEqual(logged0, [], "planning logs nothing")

        // Eaten: the ingredients are in the food log under one dish, once.
        let breakfast = again.items[0]
        func eat(_ id: String, at: Int) async throws -> [FoodLogEntry] {
            try await MealPlanBook.eat(id: id, at: at, store: b.store, catalog: b.catalog, now: at, calendar: b.calendar) { $0.english }
        }
        let entries = try await eat(breakfast.id, at: b.now + 3_600)
        XCTAssertEqual(entries.count, breakfast.dish?.items.count)
        XCTAssertEqual(entries.reduce(0) { $0 + ($1.totals["energy_kcal"] ?? 0) }, breakfast.totals.kcal, accuracy: 1)
        XCTAssertEqual(FoodLog.dishes(entries).count, 1)
        do { _ = try await eat(breakfast.id, at: b.now + 3_700); XCTFail("twice") } catch { XCTAssertEqual(error as? MealPlanBook.Refusal, .eaten) }
        do { _ = try await eat(again.items[1].id, at: b.now + 86_400); XCTFail("tomorrow") } catch { XCTAssertEqual(error as? MealPlanBook.Refusal, .otherDay) }
        let after = try await read(b, goal)
        XCTAssertEqual(after.state, .fits); XCTAssertTrue(after.items[0].eaten)
        XCTAssertEqual(after.eaten.kcal + after.planned.kcal, day.planned.kcal, accuracy: 1)
        let names = await FoodPot.dishNames(store: b.store)
        XCTAssertEqual(names[entries[0].recipeId ?? ""], breakfast.dish?.name)

        // Deleted in the food log it is open again.
        _ = await FoodPot.delete(store: b.store, ids: [entries[0].id])
        let undone = try await read(b, goal)
        XCTAssertFalse(undone.items[0].eaten)

        // A bigger portion takes the day over the goal, a smaller one leaves it short.
        try await MealPlanBook.setServings(id: again.items[3].id, 3, store: b.store, now: b.now)
        let over = try await read(b, goal); XCTAssertEqual(over.state, .over)
        try await MealPlanBook.setServings(id: again.items[3].id, 0.25, store: b.store, now: b.now)
        let short = try await read(b, goal); XCTAssertEqual(short.state, .short); XCTAssertGreaterThan(short.missingKcal, 0)
        do { try await MealPlanBook.setServings(id: again.items[3].id, 0, store: b.store, now: b.now); XCTFail("nothing") } catch { XCTAssertEqual(error as? MealPlanBook.Refusal, .servings) }

        // Another dish for one meal: the day fits again, and the other meals stay.
        let others = try await MealPlanBook.alternatives(id: again.items[3].id, goal: goal, plan: nil, store: b.store, catalog: b.catalog, now: b.now, calendar: b.calendar) { $0.english }
        XCTAssertGreaterThan(others.count, 2)
        XCTAssertFalse(others.contains { o in again.items.contains { $0.row.sourceId == o.dish.sourceId } })
        try await MealPlanBook.swap(id: again.items[3].id, to: others[0], store: b.store, now: b.now)
        let swapped = try await read(b, goal)
        XCTAssertEqual(swapped.state, .fits); XCTAssertEqual(swapped.items.prefix(3).map(\.id), again.items.prefix(3).map(\.id))
    }

    /// Almonds are planned as a snack only because the wearer eats them as one; logging has to find them all the same.
    func testAPlannedFavouriteCanBeLogged() async throws {
        let b = try await bench(), id = "bls:H210100"
        try await b.catalog.prepareBundled()
        let found = await b.catalog.item(id: id), item = try XCTUnwrap(found)
        _ = await FoodLog.save(store: b.store, [FoodLog.entry(for: item, grams: 30, at: Date(timeIntervalSince1970: TimeInterval(b.now - 86_400 + 9 * 3_600)), origin: .search, meal: .snack, now: Date(timeIntervalSince1970: TimeInterval(b.now)))])
        try await b.store.setFoodFavourite(FoodFavourite(foodId: id, name: item.name, addedAt: 1), on: true)
        let d = try await MealPlanBook.desk(store: b.store, catalog: b.catalog, plan: nil, now: b.now, calendar: b.calendar, through: b.day) { $0.english }
        XCTAssertTrue(d.kitchen.dishes.contains { $0.source == .favourite && $0.sourceId == id })
        try await b.store.saveMealPlan([MealPlanRow(id: "f", day: b.day, slot: "snack", source: "favourite", sourceId: id, name: item.name, servings: 1, plannedTs: b.now, createdTs: b.now, updatedTs: b.now)])
        let entries = try await MealPlanBook.eat(id: "f", at: b.now + 3_600, store: b.store, catalog: b.catalog, now: b.now + 3_600, calendar: b.calendar) { $0.english }
        XCTAssertEqual(entries.map(\.foodId), [id]); XCTAssertEqual(entries.first?.grams, 30)
    }

    func testTheWearersOwnDishesComeFirstAndPotsRunOut() async throws {
        let b = try await bench(), goal = MealPlanBook.DayGoal(day: b.day, kcal: 2_000, proteinG: 90)
        let days = ["2026-06-17", "2026-06-18", "2026-06-19"].map { MealPlanBook.DayGoal(day: $0, kcal: 2_000, proteinG: 90) }
        _ = await FoodPot.save(store: b.store, name: "Stew", servings: 2, items: [.init(foodId: "bls:U284100", name: "Rind Hüfte, roh", grams: 340, per100g: ["energy_kcal": 110, "protein_g": 22.1, "carbs_g": 0, "fat_g": 2.35]),
                                                                                   .init(foodId: "bls:K110100", name: "Kartoffel geschält, roh", grams: 1_000, per100g: ["energy_kcal": 83, "protein_g": 1.94, "carbs_g": 17.9, "fat_g": 0.1])], id: "stew")
        let plan = try await make(b, days)
        let pots = plan.flatMap(\.items).filter { $0.row.source == "pot" }
        XCTAssertFalse(pots.isEmpty); XCTAssertLessThanOrEqual(pots.reduce(0) { $0 + $1.row.servings }, 2)
        XCTAssertEqual(plan[0].items.filter { $0.row.source == "pot" }.count, 1, "the pot stands first")
        // The shopping list leaves the cooked pot and the salt out and adds the days up.
        func list(_ to: String) async throws -> [MealPlanBook.Need] {
            try await MealPlanBook.shopping(from: b.day, through: to, plan: nil, store: b.store, catalog: b.catalog, now: b.now, calendar: b.calendar) { $0.english }
        }
        let one = try await list(b.day), three = try await list("2026-06-19")
        XCTAssertGreaterThan(three.count, one.count)
        XCTAssertFalse(three.contains { ["salt"].contains($0.name) })
        let expected = plan.flatMap(\.items).filter { $0.row.source == "recipe" }.reduce(0.0) { sum, i in
            sum + i.dish!.items.filter { $0.foodId != "bls:R111000" }.reduce(0) { $0 + $1.grams } * i.row.servings
        }
        XCTAssertEqual(three.reduce(0) { $0 + $1.grams }, expected, accuracy: 0.1)
        // A tick stays for the same amount and goes when more is needed.
        let need = try XCTUnwrap(one.first { n in three.contains { $0.id == n.id && $0.grams == n.grams } })
        try await MealPlanBook.tick(need, on: true, through: b.day, store: b.store, now: b.now)
        let ticked = try await list(b.day).first { $0.id == need.id }
        XCTAssertEqual(ticked?.ticked, true)
        var less = need; less.grams = need.grams / 2
        try await MealPlanBook.tick(less, on: true, through: b.day, store: b.store, now: b.now)
        let more = try await list(b.day).first { $0.id == need.id }
        XCTAssertEqual(more?.ticked, false)
        // The pot deleted: the meal says so instead of vanishing.
        _ = try await b.store.deleteFoodRecipe(id: "stew")
        let gone = try await read(b, goal)
        XCTAssertNil(gone.items.first { $0.row.source == "pot" }?.dish); XCTAssertEqual(gone.items.count, plan[0].items.count)
    }

    func testExclusionsFastsAndDaysThatNeedNoPlan() async throws {
        let b = try await bench(), goal = MealPlanBook.DayGoal(day: b.day, kcal: 2_000, proteinG: 80)
        try await b.store.saveFoodMeal(FoodSavedMeal(id: "bar", name: "Bar", items: [.init(foodId: "own:1", name: "Bar", grams: 100, per100g: ["energy_kcal": 600, "protein_g": 40])], createdAt: 1, updatedAt: 1))
        try await MealPlanBook.setExclusions(.init(diets: [.vegan], foods: ["tofu"]), store: b.store, now: 1)
        let kept = try await MealPlanBook.exclusions(store: b.store)
        XCTAssertEqual(kept, .init(diets: [.vegan], foods: ["tofu"]))
        let vegan = try await make(b, [goal])[0]
        XCTAssertEqual(vegan.unknownDishes, 1)
        XCTAssertFalse(vegan.items.isEmpty)
        for i in vegan.items {
            let r = try XCTUnwrap(MealRecipes.recipe(i.row.sourceId))
            XCTAssertTrue(r.contains.isDisjoint(with: MealExclusions.Diet.vegan.contents)); XCTAssertFalse(r.ingredients.contains { $0.food.key == "tofu" })
        }
        try await MealPlanBook.setExclusions(.init(), store: b.store, now: 1)

        _ = try await FastingTimer.start(store: b.store, now: b.now - 3_600, targetMinutes: nil)
        let fasting = try await make(b, [goal])[0]
        XCTAssertEqual(fasting.state, .fasting); XCTAssertEqual(fasting.items, [])
        _ = try await FastingTimer.setTarget(store: b.store, minutes: 360)
        let later = try await make(b, [goal])[0]
        XCTAssertFalse(later.items.isEmpty); XCTAssertTrue(later.items.allSatisfy { $0.row.plannedTs >= b.now + 5 * 3_600 })
        _ = try await FastingTimer.stop(store: b.store, at: b.now)

        let none = try await make(b, [.init(day: b.day, kcal: nil, proteinG: nil)])[0]
        XCTAssertEqual(none.state, .noGoal)
        let late = try await make(b, [goal], now: b.now + 16 * 3_600)[0]
        XCTAssertEqual(late.state, .dayOver)
        _ = await FoodLog.save(store: b.store, [FoodLog.quickEntry(name: "Feast", kcal: 1_980, proteinG: 100, at: Date(timeIntervalSince1970: TimeInterval(b.now)))])
        let done = try await make(b, [goal])[0]
        XCTAssertEqual(done.state, .done)
    }

    func testAnExclusionSwitchedOnLaterIsSaidAndItsFoodIsNotBought() async throws {
        let b = try await bench(), goal = MealPlanBook.DayGoal(day: b.day, kcal: 2_000, proteinG: 80)
        try await b.store.saveMealPlan([MealPlanRow(id: "w", day: b.day, slot: "breakfast", source: "recipe", sourceId: "applePorridge", name: "Porridge", servings: 1, plannedTs: b.now, createdTs: b.now, updatedTs: b.now)])
        func need() async throws -> [String] {
            try await MealPlanBook.shopping(from: b.day, through: b.day, plan: nil, store: b.store, catalog: b.catalog, now: b.now, calendar: b.calendar) { $0.english }.map(\.name)
        }
        let before = try await read(b, goal), bought = try await need()
        XCTAssertNil(before.items[0].conflict); XCTAssertFalse(bought.isEmpty)
        try await MealPlanBook.setExclusions(.init(foods: ["nuts"]), store: b.store, now: b.now)
        let after = try await read(b, goal), list = try await need()
        XCTAssertEqual(after.items.map(\.conflict), [.holds]); XCTAssertEqual(list, [])
        XCTAssertNotNil(MealPlanText.conflict(.holds)); XCTAssertNil(MealPlanText.conflict(.free))
        // Eating it stays the wearer's choice, and an eaten meal is not argued about.
        _ = try await MealPlanBook.eat(id: "w", at: b.now, store: b.store, catalog: b.catalog, now: b.now, calendar: b.calendar) { $0.english }
        let eaten = try await read(b, goal)
        XCTAssertNil(eaten.items[0].conflict)
    }

    func testWhatIsLeftOutAndCannotBeReadStopsThePlan() async throws {
        let b = try await bench(), goal = MealPlanBook.DayGoal(day: b.day, kcal: 2_000, proteinG: 80)
        try await MealPlanBook.setExclusions(.init(foods: ["nuts"]), store: b.store, now: 1)
        try await b.store.registryWriter.write { db in try db.execute(sql: "ALTER TABLE mealPlanExclusion RENAME TO broken") }
        do { _ = try await make(b, [goal]); XCTFail("planned with everything") } catch {}
        do { _ = try await read(b, goal); XCTFail("read") } catch {}
        do { _ = try await MealPlanBook.exclusions(store: b.store); XCTFail("an empty list") } catch {}
        let rows = try await b.store.mealPlan(from: b.day, to: b.day)
        XCTAssertEqual(rows, [])
    }

    func testADoubleTapLogsOnce() async throws {
        let b = try await bench()
        try await b.store.saveMealPlan([MealPlanRow(id: "w", day: b.day, slot: "breakfast", source: "recipe", sourceId: "applePorridge", name: "Porridge", servings: 1, plannedTs: b.now, createdTs: b.now, updatedTs: b.now)])
        func eat() async -> Int {
            ((try? await MealPlanBook.eat(id: "w", at: b.now, store: b.store, catalog: b.catalog, now: b.now, calendar: b.calendar) { $0.english }) ?? []).count
        }
        async let one = eat(), two = eat(), three = eat()
        let logged = await [one, two, three].filter { $0 > 0 }, entries = try await b.store.foodLogEntries(from: b.day, to: b.day)
        XCTAssertEqual(logged.count, 1); XCTAssertEqual(entries.count, logged.first)
    }

    func testAllMealsEatenIsSaidAndAPickedMealIsStillPlanned() async throws {
        let b = try await bench(), goal = MealPlanBook.DayGoal(day: b.day, kcal: 2_400, proteinG: 80)
        for meal in FoodLog.MealKind.allCases {
            var e = FoodLog.quickEntry(name: "Bite", kcal: 300, proteinG: 10, at: Date(timeIntervalSince1970: TimeInterval(b.now)))
            e.meal = meal.rawValue
            _ = await FoodLog.save(store: b.store, [e])
        }
        let day = try await make(b, [goal])[0]
        XCTAssertEqual(day.state, .mealsEaten); XCTAssertEqual(day.items, [])
        XCTAssertTrue(MealPlanText.state(day, until: nil).english.contains("1080"), MealPlanText.state(day, until: nil).english)
        let more = try await MealPlanBook.make([goal], plan: nil, store: b.store, catalog: b.catalog, now: b.now, calendar: b.calendar, slots: [.dinner]) { $0.english }[0]
        XCTAssertEqual(more.items.map(\.row.slot), ["dinner"])
        // The same late in the evening.
        let night = try await MealPlanBook.make([goal], plan: nil, store: b.store, catalog: b.catalog, now: b.now + 16 * 3_600, calendar: b.calendar, slots: [.snack]) { $0.english }[0]
        XCTAssertEqual(night.items.map(\.row.slot), ["snack"])
        // Planned again without a pick, the picked meal is planned again and not taken away.
        let kept = try await make(b, [goal], now: b.now + 16 * 3_600)[0]
        XCTAssertEqual(kept.items.map(\.row.slot), ["snack"])
    }

    // MARK: What the pages draw

    func testOnlyALateDayAsksForAPick() {
        for state in MealPlanBook.State.allCases {
            XCTAssertEqual(MealPlanShow.pickable(state).isEmpty, state != .dayOver && state != .mealsEaten, state.rawValue)
        }
    }

    func testPlanningAgainIsOfferedOnlyWhenItCanChangeSomething() async throws {
        let b = try await bench(), goal = MealPlanBook.DayGoal(day: b.day, kcal: 2_200, proteinG: 120)
        let empty = try await read(b, goal), day = try await make(b, [goal])[0]
        XCTAssertFalse(MealPlanShow.replans(empty)); XCTAssertFalse(MealPlanShow.replans(day))
        try await MealPlanBook.setServings(id: day.items[3].id, 0.25, store: b.store, now: b.now)
        let short = try await read(b, goal)
        XCTAssertTrue(MealPlanShow.replans(short)); XCTAssertFalse(MealPlanShow.same(short, day))
        let again = try await make(b, [goal])[0]
        XCTAssertTrue(MealPlanShow.same(again, day))
        try await MealPlanBook.setExclusions(.init(diets: [.vegan]), store: b.store, now: b.now)
        try await b.store.saveMealPlan([MealPlanRow(id: "milk", day: b.day, slot: "snack", source: "recipe", sourceId: "gone", name: "Gone", servings: 1, plannedTs: b.now, createdTs: b.now, updatedTs: b.now)])
        let changed = try await read(b, goal)
        XCTAssertTrue(MealPlanShow.replans(changed))
    }

    func testAGoalBelowTheLowestAmountIsLiftedAndSaid() async throws {
        let b = try await bench()
        let low = try await read(b, .init(day: b.day, kcal: 900, proteinG: 60)), usual = try await read(b, .init(day: b.day, kcal: 2_200, proteinG: 120))
        XCTAssertEqual(low.goal?.kcal, DietTargets.weeklyFloorKcal); XCTAssertTrue(low.lifted)
        XCTAssertTrue(MealPlanText.lifted(low)?.english.contains("1200") == true)
        XCTAssertFalse(usual.lifted); XCTAssertNil(MealPlanText.lifted(usual))
    }

    func testTheCardStandsWhileSomethingIsLeftOrPlanned() async throws {
        let b = try await bench(), goal = MealPlanBook.DayGoal(day: b.day, kcal: 2_200, proteinG: 120)
        func card(_ kcal: Double?, _ eaten: Double) async -> MealPlanShow.Card { await MealPlanShow.card(day: b.day, goalKcal: kcal, eatenKcal: eaten, store: b.store) }
        let open = await card(2_200, 500), full = await card(2_200, 2_150), none = await card(nil, 0)
        XCTAssertTrue(open.shown); XCTAssertFalse(full.shown); XCTAssertFalse(none.shown)
        let day = try await make(b, [goal])[0]
        let planned = await card(2_200, 2_150)
        XCTAssertTrue(planned.shown); XCTAssertFalse(planned.roomToPlan); XCTAssertEqual(planned.planned.map(\.id), day.items.map(\.id))
        _ = try await MealPlanBook.eat(id: day.items[0].id, at: b.now, store: b.store, catalog: b.catalog, now: b.now, calendar: b.calendar) { $0.english }
        let after = await card(2_200, 500)
        XCTAssertEqual(after.planned.map(\.id), day.items.dropFirst().map(\.id))
    }

    func testADishIsDrawnTheSameForBothPhones() async throws {
        let b = try await bench()
        let day = try await make(b, [.init(day: b.day, kcal: 2_200, proteinG: 120)])[0], item = day.items[0], dish = try XCTUnwrap(item.dish)
        XCTAssertNotNil(MealPlanShow.motif(dish))
        for imperial in [false, true] {
            let one = MealPlanShow.ingredients(dish, servings: 1, imperial: imperial) { $0.english }, two = MealPlanShow.ingredients(dish, servings: 2, imperial: imperial) { $0.english }
            XCTAssertEqual(one.count, dish.items.count); XCTAssertEqual(two[0].grams, one[0].grams * 2, accuracy: 0.001)
        }
        // Words like these would tell somebody to eat less; the plan never does.
        for state in MealPlanBook.State.allCases {
            let text = MealPlanText.state(.init(day: b.day, state: state, goal: nil, eaten: .init(), planned: .init(), items: []), until: nil).english.lowercased()
            for word in ["smaller", "eat less", "too much", "skip"] { XCTAssertFalse(text.contains(word), "\(state): \(text)") }
        }
    }
}
