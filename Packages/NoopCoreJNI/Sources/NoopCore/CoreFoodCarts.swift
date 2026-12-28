import Foundation
import StrandCore

/// Carts saved for Android and waiting for the coach's part (`coach.foodCartComplete`), by a name Kotlin hands back. A
/// cart nobody asks about (the coach is off) goes with the next few.
actor CoreFoodCarts {
    static let shared = CoreFoodCarts()
    static let limit = 8

    private var waiting: [(id: String, cart: FoodCartLog.Logged)] = []

    func add(_ cart: FoodCartLog.Logged) -> String {
        let id = UUID().uuidString
        waiting.append((id, cart))
        if waiting.count > Self.limit { waiting.removeFirst(waiting.count - Self.limit) }
        return id
    }

    func take(_ id: String) -> FoodCartLog.Logged? {
        waiting.firstIndex { $0.id == id }.map { waiting.remove(at: $0).cart }
    }

    struct LoggedWire: Encodable { var entries: [CoreFood.EntryWire]; var cart: String }

    /// What a saved cart answers Kotlin: its entries for Health Connect, and its name.
    static func answer(_ logged: FoodCartLog.Logged) async -> String {
        CoreRead.json(LoggedWire(entries: logged.entries.map(CoreFood.EntryWire.init), cart: await shared.add(logged)))
    }

    struct PairWire: Encodable { var entry: CoreFood.EntryWire; var previous: CoreFood.EntryWire }
    struct CompletedWire: Encodable {
        var restated: [PairWire], classified: Int

        init(_ done: FoodCartLog.Completed) {
            restated = done.restated.map { PairWire(entry: .init($0.new), previous: .init($0.old)) }
            classified = done.classified
        }
    }
}
