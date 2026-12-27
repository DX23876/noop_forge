import Foundation
import XCTest
@testable import StrandCore
import WhoopStore

/// Typed meals in every app language, swapping a food and remembering it, and recipes that lose no ingredient (2026-12-27).
final class FoodChoiceTests: XCTestCase {
    private static let directory = FileManager.default.temporaryDirectory.appendingPathComponent("food-choice-\(UUID().uuidString)")
    private static let catalog = FoodCatalog(directory: directory)
    override class func tearDown() { try? FileManager.default.removeItem(at: directory); super.tearDown() }

    private func prepared() async throws -> (FoodCatalog, WhoopStore) {
        try await Self.catalog.prepareBundled()
        return (Self.catalog, try await WhoopStore.inMemory())
    }

    private func own(_ id: String, _ name: String, _ kcal: Double = 700, store: WhoopStore) async -> FoodItem {
        let item = FoodItem(id: "own:" + id, source: .own, name: name, per100g: NutrientAmounts([.energyKcal: kcal]))
        _ = await FoodLibrary.saveOwn(store: store, item, origin: .own)
        return item
    }

    // MARK: Swapping and remembering

    func testASwappedFoodIsWeighedForItselfAndLeadsTheNextTime() async throws {
        let (catalog, store) = try await prepared()
        let spread = await own("spread", "Butterersatz Bio", store: store)
        let first = await FoodPhrase.read(store: store, catalog: catalog, "20 g Butter und 2 Eier")
        let line = try XCTUnwrap(first.lines.first)
        XCTAssertEqual(line.word, "butter")
        XCTAssertEqual(line.item.id, "bls:Q611000")
        XCTAssertTrue(line.alternatives.contains { $0.item.id == spread.id }, "\(line.alternatives.map(\.item.name))")
        let swapped = line.swapped(to: spread.id)
        XCTAssertEqual(swapped.item.id, spread.id)
        XCTAssertEqual(swapped.grams, 20)
        XCTAssertEqual(swapped.alternatives.first?.item.id, "bls:Q611000")
        XCTAssertEqual(swapped.alternatives.count, line.alternatives.count)
        XCTAssertEqual(line.swapped(to: "nothing"), line)

        let kept = await FoodShelf.remember(store: store, word: line.word, foodId: spread.id, place: .meal)
        XCTAssertTrue(kept)
        let again = await FoodPhrase.read(store: store, catalog: catalog, "Brot mit  BUTTER ")
        XCTAssertEqual(again.lines.last?.item.id, spread.id)
        let list = await FoodLibrary.search(store: store, catalog: catalog, query: "Butter")
        XCTAssertEqual(list.first?.id, spread.id)
        XCTAssertEqual(list.filter { $0.id == spread.id }.count, 1)
        // Another word is another question.
        let other = await FoodPhrase.read(store: store, catalog: catalog, "10 g Butterschmalz")
        XCTAssertEqual(other.lines.first?.item.id, "bls:Q683000")

        // Swapping back is a choice too, and the latest one stands.
        await FoodShelf.remember(store: store, word: "butter", foodId: "bls:Q611000", place: .meal)
        let back = await FoodPhrase.read(store: store, catalog: catalog, "20 g Butter und 2 Eier")
        XCTAssertEqual(back.lines.first?.item.id, "bls:Q611000")
    }

    func testAProductChosenOnAPlateIsMeantInARecipeButCookedRiceIsNot() async throws {
        let (catalog, store) = try await prepared()
        let brand = await own("brand", "Hausmarke", store: store)
        await FoodShelf.remember(store: store, word: "butter", foodId: brand.id, place: .meal)
        await FoodShelf.remember(store: store, word: "reis", foodId: "bls:X820162", place: .meal)
        let recipe = await FoodRecipeText.read(store: store, catalog: catalog, "100 g Butter\n200 g Reis")
        XCTAssertEqual(recipe.lines.map(\.item.id), [brand.id, "bls:C352000"])
        XCTAssertEqual(recipe.lines.map(\.word), ["butter", "reis"])
        // A choice made in the recipe itself is taken as it is, cooked or not.
        await FoodShelf.remember(store: store, word: "reis", foodId: "bls:X820162", place: .recipe)
        let chosen = await FoodRecipeText.read(store: store, catalog: catalog, "200 g Reis")
        XCTAssertEqual(chosen.lines.first?.item.id, "bls:X820162")
    }

    func testAChoiceForAFoodThatIsGoneIsIgnored() async throws {
        let (catalog, store) = try await prepared()
        await FoodShelf.remember(store: store, word: "butter", foodId: "own:deleted", place: .meal)
        let read = await FoodPhrase.read(store: store, catalog: catalog, "20 g Butter und 2 Eier")
        XCTAssertEqual(read.lines.first?.item.id, "bls:Q611000")
        let empty = await FoodShelf.remember(store: store, word: "  ", foodId: "bls:Q611000", place: .meal)
        XCTAssertFalse(empty)
    }

    // MARK: Recipes

    func testAnIngredientAfterACommaIsNotLost() async throws {
        let (catalog, store) = try await prepared()
        let read = await FoodRecipeText.read(store: store, catalog: catalog, """
        500 g Mehl, Salz
        2 Zwiebeln, fein gehackt
        1 Dose Tomaten, stückig
        200 g Möhren, geschält, Pfeffer
        3 Eier, getrennt
        """)
        XCTAssertEqual(read.withoutAmount.map { $0.lowercased() }, ["salz", "pfeffer"])
        XCTAssertEqual(read.lines.count, 5)
        XCTAssertEqual(read.lines.first?.text, "500 g Mehl, Salz")
        XCTAssertEqual(read.lines.first?.grams, 500)
    }

    // MARK: Languages

    /// What a wearer of each language types, with the food and the grams it must become.
    private let meals: [(language: String, text: String, foods: [(id: String, grams: Double?)])] = [
        ("es", "2 huevos, 150 g de arroz y una rebanada de pan", [("E111100", 110), ("X820162", 150), ("B311000", 30)]),
        ("es", "dos cucharadas soperas de aceite de oliva con un vaso de leche", [("Q120000", nil), ("M111300", 200)]),
        ("fr", "2 œufs et 150g de riz avec une tranche de pain", [("E111100", 110), ("X820162", 150), ("B311000", 30)]),
        ("fr", "1 c. à soupe d'huile d'olive, un verre de lait et une demi pomme", [("Q120000", nil), ("M111300", 200), ("F110100", 75)]),
        ("it", "2 uova e 150 g di riso con una fetta di pane", [("E111100", 110), ("X820162", 150), ("B311000", 30)]),
        ("it", "un cucchiaio d'olio d'oliva, un etto di prosciutto cotto", [("Q120000", nil), ("W424000", 100)]),
        ("pl", "2 jajka i 150 g ryżu oraz kromka chleba z masłem", [("E111100", 110), ("X820162", 150), ("B311000", 30), ("Q611000", nil)]),
        ("pl", "dwie łyżki oliwy z oliwek, szklanka mleka, 10 dag sera żółtego", [("Q120000", nil), ("M111300", 200), ("M400600", 100)]),
        ("pt", "2 ovos e 150 g de arroz com uma fatia de pão", [("E111100", 110), ("X820162", 150), ("B311000", 30)]),
        ("pt", "uma colher de sopa de azeite, um copo de leite e três maçãs", [("Q120000", nil), ("M111300", 200), ("F110100", 450)]),
        ("ru", "2 яйца и 150 г риса с ломтик хлеба", [("E111100", 110), ("X820162", 150), ("B311000", 30)]),
        ("ru", "2 ст. л. оливкового масла, стакан молока, 1 ч.л. мёда", [("Q120000", nil), ("M111300", 200), ("S120000", 8)]),
        ("zh", "2个鸡蛋和150克米饭,一片面包", [("E111100", 110), ("X820162", 150), ("B311000", 30)]),
        ("zh", "一杯牛奶、半个苹果，三文鱼100克", [("M111300", 150), ("F110100", 75), ("T410100", 100)]),
    ]

    func testAMealIsReadInEveryAppLanguage() async throws {
        let (catalog, store) = try await prepared()
        let before = FoodCatalog.nameLanguage
        defer { FoodCatalog.nameLanguage = before }
        for meal in meals {
            FoodCatalog.nameLanguage = meal.language
            XCTAssertTrue(FoodPhrase.isPhrase(meal.text), meal.text)
            let read = await FoodPhrase.read(store: store, catalog: catalog, meal.text)
            let got = read.lines.map { "\($0.item.id.dropFirst(4)) \($0.grams)" }.joined(separator: ", ") + " missing \(read.unmatched)"
            XCTAssertEqual(read.lines.map(\.item.id), meal.foods.map { "bls:" + $0.id }, "\(meal.language) \(meal.text): \(got)")
            for (line, food) in zip(read.lines, meal.foods) {
                if let grams = food.grams { XCTAssertEqual(line.grams, grams, accuracy: 0.5, "\(meal.language) \(line.word): \(got)") }
                else { XCTAssertGreaterThan(line.grams, 0) }
            }
        }
    }

    func testARecipeIsReadInEveryAppLanguage() async throws {
        let (catalog, store) = try await prepared()
        let before = FoodCatalog.nameLanguage
        defer { FoodCatalog.nameLanguage = before }
        let recipes: [(String, String, [String], [String])] = [
            ("es", "500 g de harina, sal\n2 huevos\n1 cucharadita de levadura química\nuna pizca de pimienta", ["C214100", "E111100", "R421100"], ["sal", "pimienta"]),
            ("fr", "500 g de farine, sel\n2 gros œufs\n1 c. à café de levure chimique\nune pincée de poivre", ["C214100", "E111100", "R421100"], ["sel", "poivre"]),
            ("it", "500 g di farina, sale\n2 uova\n1 cucchiaino di lievito per dolci\nun pizzico di pepe", ["C214100", "E111100", "R421100"], ["sale", "pepe"]),
            ("pl", "500 g mąki, sól\n2 jajka\n1 łyżeczka proszku do pieczenia\nszczypta pieprzu", ["C214100", "E111100", "R421100"], ["sól", "pieprzu"]),
            ("pt", "500 g de farinha, sal\n2 ovos\n1 colher de chá de fermento em pó\numa pitada de pimenta", ["C214100", "E111100", "R421100"], ["sal", "pimenta"]),
            ("ru", "500 г муки, соль\n2 яйца\n1 ч. л. разрыхлителя\nщепотка черный перец", ["C214100", "E111100", "R421100"], ["соль", "черный перец"]),
            ("zh", "500克面粉，盐\n2个鸡蛋\n1茶匙泡打粉", ["C214100", "E111100", "R421100"], ["盐"]),
        ]
        for (language, text, foods, without) in recipes {
            FoodCatalog.nameLanguage = language
            let read = await FoodRecipeText.read(store: store, catalog: catalog, text)
            XCTAssertEqual(read.lines.map(\.item.id), foods.map { "bls:" + $0 }, "\(language): \(read.lines.map { ($0.word, $0.item.name) }) \(read.unmatched)")
            XCTAssertEqual(read.withoutAmount, without, language)
        }
    }

    func testAPortionIsNamedInTheAppLanguage() throws {
        let bread = try XCTUnwrap(FoodEveryday.portions(foodId: "bls:B311000").first)
        XCTAssertEqual(bread.label(language: "de"), "1 Scheibe")
        XCTAssertEqual(bread.label(language: "en"), "1 slice")
        XCTAssertEqual(bread.label(language: "es"), "1 rebanada")
        XCTAssertEqual(bread.label(language: "ru"), "1 ломтик")
        for unit in FoodEveryday.Unit.allCases {
            for language in FoodPhraseWords.languages where !["de", "en"].contains(language) {
                XCTAssertNotNil(FoodEverydayWords.label(unit, language: language), "\(unit) \(language)")
            }
        }
    }

    /// The words of another language never answer a German or English wearer, and each stands at a listed food.
    func testForeignWordsBelongToListedFoodsAndStayInTheirLanguage() {
        let listed = Set(FoodEveryday.foods.map(\.id))
        for language in ["es", "fr", "it", "pl", "pt", "ru", "zh"] {
            let terms = FoodEverydayWords.terms(language)
            XCTAssertGreaterThan(terms.count, 150, language)
            XCTAssertTrue(Set(terms.keys).isSubset(of: listed), language)
            XCTAssertFalse(terms.values.contains { $0.contains("") }, language)
        }
        XCTAssertTrue(FoodEverydayWords.terms("de").isEmpty)
        XCTAssertNil(FoodEveryday.hits(["huevo"], language: "de")["bls:E111100"])
        XCTAssertEqual(FoodEveryday.hits(["huevo"], language: "es")["bls:E111100"], 1)
    }
}
