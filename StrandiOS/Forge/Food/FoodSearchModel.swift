#if os(iOS)
import Foundation
import Observation
import StrandCore
import WhoopStore

/// The add sheet's search and lists: local results as you type, Open Food Facts after a pause in typing (it allows
/// about ten searches a minute), and the recent, favourite and own foods.
@MainActor
@Observable
final class FoodSearchModel {
    var query = ""
    private(set) var local: [FoodItem] = []
    private(set) var online: [FoodItem] = []
    private(set) var onlineFailed = false
    private(set) var searched = false
    /// The query read as a meal ("2 Eier und 150 g Reis"), nil while it is only a food name.
    private(set) var phrase: FoodPhrase.Reading?
    private(set) var recents: [FoodItem] = []
    private(set) var lastGrams: [String: Double] = [:]
    private(set) var favourites: [FoodItem] = []
    private(set) var mine: [FoodItem] = []
    /// The lists have been read once: before that an empty one is loading, not empty.
    private(set) var listsLoaded = false

    /// Run by `.task(id: query)`, so a new keystroke cancels the previous search.
    func run(repo: Repository, online allowOnline: Bool) async {
        let text = query
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else {
            local = []; online = []; searched = false; phrase = nil
            return
        }
        try? await Task.sleep(for: .milliseconds(250))
        guard !Task.isCancelled, let store = await repo.storeHandle() else { return }
        // A typed meal is read on the phone. The same words can also be one food's name ("Reis mit Huhn", "M&M's"),
        // so the search goes on beside it.
        var meal: FoodPhrase.Reading?
        if FoodPhrase.isPhrase(text) {
            let reading = await FoodPhrase.read(store: store, text)
            guard !Task.isCancelled else { return }
            if !reading.lines.isEmpty { meal = reading }
        }
        let found = await FoodLibrary.search(store: store, query: text)
        guard !Task.isCancelled else { return }
        phrase = meal
        local = found
        online = []
        onlineFailed = false
        searched = true
        guard allowOnline, text.count >= FoodOnline.minimumQueryLength else { return }
        try? await Task.sleep(for: .milliseconds(650))
        guard !Task.isCancelled else { return }
        do {
            let results = try await FoodOnline.search(text, countries: FoodProductDataPrefs.countries,
                                                      language: FoodProductDataPrefs.language)
            guard !Task.isCancelled else { return }
            // A product already kept (with its filled nutrients) shows as the kept one, and only once.
            let kept = await FoodLibrary.preferKept(store: store, results)
            let localIds = Set(found.map(\.id))
            online = kept.filter { !localIds.contains($0.id) }
        } catch {
            if !Task.isCancelled { onlineFailed = true }
        }
    }

    /// Puts another food in a line of the typed meal, and remembers it for the word, so it leads the next time.
    func swapPhrase(at index: Int, to food: FoodItem, repo: Repository) {
        guard let line = phrase?.lines.indices.contains(index) == true ? phrase?.lines[index] : nil else { return }
        phrase?.lines[index] = line.swapped(to: food.id)
        Task {
            guard let store = await repo.storeHandle() else { return }
            await FoodShelf.remember(store: store, word: line.word, foodId: food.id, place: .meal)
        }
    }

    func loadLists(repo: Repository) async {
        guard let store = await repo.storeHandle() else { return }
        let recent = await FoodLibrary.recents(store: store)
        recents = recent.map(\.item)
        lastGrams = Dictionary(recent.compactMap { pair in pair.lastGrams.map { (pair.item.id, $0) } }, uniquingKeysWith: { a, _ in a })
        favourites = await FoodLibrary.favourites(store: store)
        let own = ((try? await store.customFoods()) ?? []).map(FoodLibrary.item(for:))
        let recipes = ((try? await store.foodRecipes()) ?? []).compactMap(FoodLog.item(for:))
        mine = recipes + own
        listsLoaded = true
    }
}
#endif
