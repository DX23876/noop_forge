import Foundation
import WhoopStore

/// Logging a cart (the add sheet's, a favourite's, the coach's described meal): the one sequence both apps run,
/// so the same cart stores the same entries on either phone (code-health 2026-12-08, item 7). iOS calls it from
/// `ForgeFoodModel.log`, Android through `food.logCart`. The platform keeps only what is its own: writing the entries
/// to Apple Health or Health Connect, and redrawing its page.
///
/// The order matters and is the reason this is one place:
/// 1. A result found online is kept as the wearer's own food, so it is there offline next time. A product kept
///    before is logged under that copy, so logging it again does not keep a second one.
/// 2. The origin, from the foods as logged: a cart with a recipe in it is a recipe, everything else a search.
/// 3. One save of every line, each with its own amount, portion name and meal photo. The wearer waits for nothing else.
/// 4. The coach's part, `complete`, after the save: missing vitamins and minerals when the wearer chose that, then what
///    each product is made of. The gaps were filled before the save until 2026-12-28; the model is asked up to twice
///    per product, so a plate of several foods stood there for minutes.
public enum FoodCartLog {
    /// One line of a cart: a food, how much of it, the portion's name and the meal photo it was found from.
    /// `amountEstimated` is set when the coach read the amount off a photo; the entry then keeps
    /// `FoodEstimate.amountMark`, so its row still says "estimated" after it is saved.
    public struct Line: Equatable, Sendable {
        public var item: FoodItem
        public var grams: Double
        public var portionLabel: String?
        public var photoId: String?
        public var amountEstimated: Bool

        public init(item: FoodItem, grams: Double, portionLabel: String? = nil, photoId: String? = nil,
                    amountEstimated: Bool = false) {
            self.item = item; self.grams = grams; self.portionLabel = portionLabel; self.photoId = photoId
            self.amountEstimated = amountEstimated
        }
    }

    /// The coach's two parts in a log, handed in by the platform since the coach is app code. `fillGaps` is nil
    /// unless the wearer asked for missing nutrients to be estimated; `classify` gets the products as stored and
    /// as found (whose ingredient lists the stored copies do not keep) and answers how many it classified.
    public struct Coach: Sendable {
        public var fillGaps: (@Sendable ([FoodItem]) async -> [FoodItem])?
        public var classify: @Sendable (_ kept: [FoodItem], _ originals: [FoodItem]) async -> Int

        public init(fillGaps: (@Sendable ([FoodItem]) async -> [FoodItem])?,
                    classify: @escaping @Sendable (_ kept: [FoodItem], _ originals: [FoodItem]) async -> Int) {
            self.fillGaps = fillGaps; self.classify = classify
        }
    }

    /// What a log stored: the entries (for the health write), and the products as kept and as found, for `complete`.
    public struct Logged: Sendable {
        public let entries: [FoodLogEntry]
        public let kept: [FoodItem]
        public let originals: [FoodItem]
    }

    /// What the coach changed after the save: entries restated with filled nutrients, each beside the one it replaced so
    /// its health record can be swapped, and how many products it classified.
    public struct Completed: Sendable {
        public let restated: [(new: FoodLogEntry, old: FoodLogEntry)]
        public let classified: Int
        public var changedAnything: Bool { !restated.isEmpty || classified > 0 }
    }

    /// The origin every entry of a cart is stored with.
    public static func origin(of items: [FoodItem]) -> FoodLogEntry.Origin {
        items.contains { $0.source == .recipe } ? .recipe : .search
    }

    /// Logs `lines` eaten at `at` in one save. Nil when the cart is empty or the store refused the save.
    public static func log(_ lines: [Line], at: Date, meal: FoodLog.MealKind?, store: WhoopStore,
                           now: Date = Date()) async -> Logged? {
        guard !lines.isEmpty else { return nil }
        let originals = lines.map(\.item)
        var items = originals
        for index in items.indices where items[index].source == .online {
            if let kept = await FoodLibrary.keptVersion(store: store, of: items[index].id) {
                items[index] = kept
            } else if let saved = await FoodLibrary.saveOwn(store: store, items[index], origin: .online, now: now) {
                items[index] = saved
            }
        }
        let origin = origin(of: items)
        let entries = zip(lines, items).map { line, item in
            var entry = FoodLog.entry(for: item, grams: line.grams, at: at, origin: origin, portionLabel: line.portionLabel,
                                      meal: meal, photoId: line.photoId, now: now)
            if line.amountEstimated { entry.estimatedKeys = FoodEstimate.markingAmount(entry.estimatedKeys, estimated: true) }
            return entry
        }
        guard await FoodLog.save(store: store, entries) else { return nil }
        return Logged(entries: entries, kept: items, originals: originals)
    }

    /// The coach's part in a cart already saved. Only the nutrients of an entry are restated, from its row as it stands
    /// now: an amount, a time or a food changed meanwhile stays, and a deleted entry stays deleted.
    public static func complete(_ logged: Logged, store: WhoopStore, coach: Coach, now: Date = Date()) async -> Completed {
        var items = logged.kept
        var restated: [(new: FoodLogEntry, old: FoodLogEntry)] = []
        if let fillGaps = coach.fillGaps {
            let filled = await fillGaps(items)
            if filled.count == items.count {
                var changes: [String: (from: FoodItem, to: FoodItem)] = [:]
                for (index, entry) in logged.entries.enumerated() where filled[index].per100g != items[index].per100g {
                    changes[entry.id] = (items[index], filled[index])
                }
                let stamp = now
                restated = (try? await store.restateFoodLogEntries(ids: Array(changes.keys)) { entry in
                    guard let change = changes[entry.id], entry.foodId == change.from.id,
                          entry.per100g == change.from.per100g.stored,
                          var next = FoodLog.restated(entry, from: change.to, now: stamp) else { return nil }
                    next.foodId = change.to.id
                    return next
                }) ?? []
                items = filled
            }
        }
        // After the filling, on its result: both keep the product, so the later one must know what the first wrote.
        return Completed(restated: restated, classified: await coach.classify(items, logged.originals))
    }
}
