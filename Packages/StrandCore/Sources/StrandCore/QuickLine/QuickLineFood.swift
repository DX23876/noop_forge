import Foundation
import WhoopStore

/// The foods a line may mean, read by the one reader of typed meals (`FoodPhrase`), so a word means the same food here
/// and in the add sheet: a food the wearer chose for the word before comes first, then their own foods and recipes, then
/// the catalogues on the phone. Nothing is asked online; an amount nobody gave is marked as assumed.
public enum QuickLineFood {
    public struct Result: Sendable {
        public var answer: QuickLine.Answer
        /// Foods to choose from, by the entry's place in `answer.entries`. An entry of kind food without any is one nobody
        /// here knows: the page offers the search or a quick entry.
        public var foods: [Int: [FoodItem]]
        /// The same foods weighed for what was said, ready for the cart, by the entry's place. None for an entry with
        /// stated calories, which are logged as said.
        public var lines: [Int: FoodPhrase.Line] = [:]
    }

    /// Looks up every food entry, and turns a leftover that is the name of a food ("skyr") into a proposal marked likely.
    public static func resolve(_ answer: QuickLine.Answer, store: WhoopStore, catalog: FoodCatalog = .shared, now: Date, calendar: Calendar, limit: Int = 6) async -> Result {
        var out = Result(answer: answer, foods: [:])
        guard !answer.leftover.isEmpty || answer.entries.contains(where: { $0.kind == .food }) else { return out }
        let shelf = await FoodShelf.load(store: store)
        for (index, entry) in answer.entries.enumerated() where entry.kind == .food {
            guard let part = FoodPhrase.part(of: entry), let line = await FoodPhrase.line(part, shelf: shelf, catalog: catalog) else { continue }
            out.foods[index] = Array(([line.item] + line.alternatives.map(\.item)).prefix(limit))
            if entry.kcal == nil { out.lines[index] = line }
        }
        out.answer.leftover = []
        for text in answer.leftover {
            guard let when = QuickLineClock(now: now, calendar: calendar).when(.init())?.when, let found = await named(text, store: store, catalog: catalog, limit: limit) else {
                out.answer.leftover.append(text); continue
            }
            out.foods[out.answer.entries.count] = found
            if let line = await FoodPhrase.line(.init(food: text, measure: .none), shelf: shelf, catalog: catalog), found.contains(where: { $0.id == line.item.id }) {
                out.lines[out.answer.entries.count] = line
            }
            out.answer.entries.append(.init(kind: .food, name: text, when: when, certainty: .likely, missing: [.amount], text: text))
        }
        return out
    }

    /// The foods a leftover names, or nil. Every word has to be a whole word of the food's name, so that a sentence or half a
    /// word never becomes something to eat, and numbers are left to the wearer.
    private static func named(_ text: String, store: WhoopStore, catalog: FoodCatalog, limit: Int) async -> [FoodItem]? {
        let words = FoodSearchText.tokens(text)
        guard (1...4).contains(words.count), words.contains(where: { $0.count >= 3 }), !text.contains(where: \.isNumber) else { return nil }
        let found = await FoodLibrary.search(store: store, catalog: catalog, query: text, limit: 40).filter { item in
            let name = Set(FoodSearchText.tokens(item.name + " " + (item.nameEn ?? "")))
            return words.allSatisfy(name.contains)
        }
        return found.isEmpty ? nil : Array(found.prefix(limit))
    }
}
