#if os(iOS)
import Foundation
import StrandCore
import WhoopStore

/// Supplements, food planned ahead and what is usually eaten at a meal (2026-12-27) on the Food page's model. Every
/// rule is the core's (`FoodSupplements`, `FoodPlan`, `FoodUsual`).
extension ForgeFoodModel {
    /// A day after today: food added to it is planned, not logged.
    var isAhead: Bool { day > Repository.logicalDayKey(.now) }

    // MARK: Supplements

    func loadSupplements(store: WhoopStore) async {
        let shown = day
        let rows = await FoodSupplements.day(store: store, shown)
        if shown == day { supplements = rows }
    }

    /// One tap on a product: taken, or not after all.
    func toggle(_ row: FoodSupplements.Row, repo: Repository) async {
        guard let store = await repo.storeHandle() else { return }
        if row.doses > 0 {
            let removed = (try? await store.deleteSupplementIntakes(supplementId: row.id, day: day)) ?? []
            await supplementsChanged(store: store)
            await FoodHealthSync.tookBack(removed)
        } else {
            await took([await FoodSupplements.take(store: store, id: row.id, day: day, onlyFirst: true)].compactMap { $0 }, store: store)
        }
    }

    func takeAnother(_ row: FoodSupplements.Row, repo: Repository) async {
        guard let store = await repo.storeHandle() else { return }
        await took([await FoodSupplements.take(store: store, id: row.id, day: day)].compactMap { $0 }, store: store)
    }

    /// One dose of everything still open on the shown day.
    func takeAll(repo: Repository) async {
        guard let store = await repo.storeHandle() else { return }
        await took(await FoodSupplements.takeAll(store: store, day: day), store: store)
    }

    /// The page shows it at once; Health follows.
    private func took(_ intakes: [SupplementIntake], store: WhoopStore) async {
        await supplementsChanged(store: store)
        await FoodHealthSync.took(intakes, store: store)
    }

    func saveSupplement(id: String?, name: String, doseLabel: String, perDose: FoodNutrientValues, repo: Repository) async -> Bool {
        guard let store = await repo.storeHandle(),
              await FoodSupplements.save(store: store, id: id, name: name, doseLabel: doseLabel, perDose: perDose) != nil else { return false }
        await supplementsChanged(store: store)
        return true
    }

    func deleteSupplement(id: String, repo: Repository) async {
        guard let store = await repo.storeHandle() else { return }
        _ = try? await store.deleteSupplement(id: id)
        await supplementsChanged(store: store)
    }

    private func supplementsChanged(store: WhoopStore) async {
        await loadSupplements(store: store)
        await readNutrients(store: store)
    }

    // MARK: Planned food

    func loadPlanned(store: WhoopStore) async {
        let shown = day
        let read = await FoodPlan.day(store: store, shown)
        if shown == day { planned = read }
    }

    func planFood(_ lines: [FoodCartLine], day: String, meal: FoodLog.MealKind, repo: Repository) async -> Bool {
        guard let store = await repo.storeHandle(), await FoodPlan.plan(store: store, Self.cart(lines), day: day, meal: meal) else { return false }
        await loadPlanned(store: store)
        savedRevision += 1
        return true
    }

    func planFood(_ entries: [FoodLogEntry], day: String, meal: FoodLog.MealKind, repo: Repository) async -> Bool {
        guard let store = await repo.storeHandle(), await FoodPlan.plan(store: store, entries: entries, day: day, meal: meal) else { return false }
        await loadPlanned(store: store)
        savedRevision += 1
        return true
    }

    func planFood(_ saved: FoodSavedMeal, day: String, meal: FoodLog.MealKind, repo: Repository) async -> Bool {
        guard let store = await repo.storeHandle(), await FoodPlan.plan(store: store, saved: saved, day: day, meal: meal) else { return false }
        await loadPlanned(store: store)
        savedRevision += 1
        return true
    }

    /// Planned foods logged as eaten, with the coach's part as for a cart.
    func eat(_ items: [FoodPlanItem], repo: Repository, coach: AICoachEngine?) async {
        guard let store = await repo.storeHandle() else { return }
        guard let logged = await FoodPlan.eat(store: store, ids: items.map(\.id), coach: cartCoach(coach, store: store)) else {
            await loadPlanned(store: store)
            return
        }
        await finish(logged, store: store)
    }

    func change(_ item: FoodPlanItem, grams: Double, repo: Repository) async {
        guard let store = await repo.storeHandle() else { return }
        await FoodPlan.change(store: store, id: item.id, day: item.day, grams: grams)
        await loadPlanned(store: store)
    }

    func unplan(_ items: [FoodPlanItem], repo: Repository) async {
        guard let store = await repo.storeHandle() else { return }
        _ = try? await store.takeFoodPlan(ids: items.map(\.id))
        await loadPlanned(store: store)
    }

    static func cart(_ lines: [FoodCartLine]) -> [FoodCartLog.Line] {
        lines.map { FoodCartLog.Line(item: $0.item, grams: $0.grams, portionLabel: $0.portionLabel, photoId: $0.photoId,
                                     amountEstimated: $0.amountEstimated) }
    }
}
#endif
