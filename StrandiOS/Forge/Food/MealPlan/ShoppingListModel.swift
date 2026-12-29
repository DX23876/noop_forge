#if os(iOS)
import Foundation
import Observation
import StrandCore
import WhoopStore

/// The shopping list from the shared `MealPlanBook`, for the meals planned today and tomorrow.
///
/// Analysis migration required: no.
@MainActor
@Observable
final class ShoppingListModel {
    struct Group: Identifiable {
        var motif: FoodGroupMotif?
        var needs: [MealPlanBook.Need]
        var id: String { motif?.rawValue ?? "other" }
    }

    private(set) var phase = MealPlanModel.Phase.loading
    private(set) var needs: [MealPlanBook.Need] = []
    /// A tick that was not written: the line shows what the store holds, and the page says so.
    private(set) var notKept = false
    private(set) var ticks = 0
    @ObservationIgnored private var store: WhoopStore?

    /// In the order the core lists them.
    var groups: [Group] {
        needs.reduce(into: []) { out, need in
            if let i = out.firstIndex(where: { $0.motif == need.motif }) { out[i].needs.append(need) } else { out.append(Group(motif: need.motif, needs: [need])) }
        }
    }

    private var now: Int { Int(Date().timeIntervalSince1970) }
    private var span: (from: String, through: String) {
        let next = Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now
        return (MealPlanner.day(now, .current), MealPlanner.day(Int(next.timeIntervalSince1970), .current))
    }

    func open(repo: Repository) async {
        store = await repo.storeHandle()
        await read()
    }

    func read() async {
        guard let store else { phase = .failed; return }
        #if DEBUG
        if let demo = MealPlanModel.demo {
            if demo == .failed { phase = .failed; return }
            await MealPlanDemo.prepare(demo, store: store, now: now, calendar: .current) { $0.words }
        }
        #endif
        do {
            let days = span
            needs = try await MealPlanBook.shopping(from: days.from, through: days.through, plan: ForgeFoodModel.tabModel.plan, store: store, now: now,
                                                    calendar: .current) { $0.words }
            phase = .ready
        } catch {
            phase = .failed
        }
    }

    func tick(_ need: MealPlanBook.Need) async {
        guard let store else { return }
        do {
            try await MealPlanBook.tick(need, on: !need.ticked, through: span.through, store: store, now: now)
            notKept = false
            ticks += 1
            await read()
        } catch {
            notKept = true
        }
    }
}
#endif
