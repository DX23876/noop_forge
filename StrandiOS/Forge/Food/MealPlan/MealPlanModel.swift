#if os(iOS)
import Foundation
import Observation
import StrandAnalytics
import StrandCore
import WhoopStore

/// The meal plan's page: today and tomorrow from the shared `MealPlanBook`, with the goal the Nutrition page shows for each
/// of them (`ForgeFoodModel.dayGoal`). Nothing is planned, swapped or logged without a tap.
///
/// Analysis migration required: no.
@MainActor
@Observable
final class MealPlanModel {
    enum When: Hashable { case today, tomorrow }
    enum Phase { case loading, failed, ready }
    /// A change that was not made, said beside the meal it was about; at the day itself without an `item`.
    struct Refusal: Equatable {
        var item: String?
        var text: String
    }

    var when = When.today { didSet { if when != oldValue { refusal = nil; stillTheSame = false } } }
    private(set) var phase = Phase.loading
    private(set) var days: [String: MealPlanBook.Day] = [:]
    private(set) var exclusions = MealExclusions()
    /// Typed words no food goes by.
    private(set) var unmatched: [String] = []
    private(set) var busy = false
    private(set) var refusal: Refusal?
    /// Planned again with the same dishes as before.
    private(set) var stillTheSame = false
    /// Counts what the wearer ate from here, for the touch that confirms it.
    private(set) var eatenHere = 0

    /// The Nutrition tab's own model, so that the plan and that page never name two goals.
    let food = ForgeFoodModel.tabModel
    @ObservationIgnored private var store: WhoopStore?
    @ObservationIgnored private var wantedServings: Double?
    @ObservationIgnored private var leaving: Task<Bool, Never>?
    @ObservationIgnored private var leavingCount = 0

    private static let words: (CatalogPhrase) -> String = { $0.words }
    private var now: Int { Int(Date().timeIntervalSince1970) }
    private var today: String { MealPlanner.day(now, .current) }
    private var tomorrow: String {
        MealPlanner.day(Int((Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now).timeIntervalSince1970), .current)
    }
    var dayKey: String { when == .today ? today : tomorrow }
    var day: MealPlanBook.Day? { days[dayKey] }
    var isToday: Bool { when == .today }
    /// The day has changed since the plan was read: what is held is of yesterday.
    var isOfAnotherDay: Bool { phase == .ready && days[today] == nil }

    /// The meal to eat next: the first one still open that can be logged as it stands.
    var nextId: String? { isToday ? day?.items.first { !$0.eaten && $0.dish != nil && $0.conflict != .holds }?.id : nil }
    /// Something is planned on one of the two days, so there is something to buy.
    var hasShopping: Bool { days.values.contains { $0.items.contains { !$0.eaten && $0.dish != nil } } }

    private func goal(_ day: String) -> MealPlanBook.DayGoal {
        let goal = food.dayGoal(for: day)
        return .init(day: day, kcal: goal?.calories.kcal, proteinG: goal?.macros?.proteinG)
    }
    private var goals: [MealPlanBook.DayGoal] { [goal(today), goal(tomorrow)] }

    #if DEBUG
    /// The state a photo round asks for (`--demo-mealplan short`).
    static let demo: MealPlanDemo.Kind? = {
        let args = CommandLine.arguments
        return args.firstIndex(of: "--demo-mealplan").flatMap { args.indices.contains($0 + 1) ? MealPlanDemo.Kind(rawValue: args[$0 + 1]) : nil }
    }()
    #endif

    // MARK: Reading

    /// What is there at once with the goals the Nutrition page already has, then again when they have moved.
    func open(repo: Repository, profile: UserProfile) async {
        store = await repo.storeHandle()
        guard store != nil else { phase = .failed; return }
        if food.loaded { await read() }
        let before = goals
        await food.load(repo: repo, profile: profile)
        if phase != .ready || goals != before { await read() }
    }

    func read() async {
        guard let store else { phase = .failed; return }
        do {
            #if DEBUG
            if let demo = Self.demo {
                if demo == .failed { phase = .failed; return }
                await MealPlanDemo.prepare(demo, store: store, now: now, calendar: .current, name: Self.words)
            }
            #endif
            var read = try await MealPlanBook.read(goals, plan: food.plan, store: store, now: now, calendar: .current, name: Self.words)
            #if DEBUG
            if let demo = Self.demo { read = MealPlanDemo.days(read, as: demo, now: now) }
            #endif
            let left = try await MealPlanBook.exclusions(store: store)
            days = Dictionary(uniqueKeysWithValues: read.map { ($0.day, $0) })
            await show(left)
            phase = .ready
        } catch {
            phase = .failed
        }
    }

    private func show(_ left: MealExclusions) async {
        exclusions = left
        unmatched = await MealPlanBook.unmatchedWords(left, name: Self.words)
    }

    // MARK: Changing

    /// Runs one change at a time. A refusal is said beside its meal and the plan is read again, since something else
    /// moved it.
    @discardableResult
    private func change(_ item: String?, _ work: (WhoopStore) async throws -> Void) async -> Bool {
        guard !busy, let store else { return false }
        busy = true
        refusal = nil
        stillTheSame = false
        defer { busy = false }
        do {
            try await work(store)
            return true
        } catch let refused as MealPlanBook.Refusal {
            await read()
            refusal = Refusal(item: item, text: MealPlanText.refusal(refused).words)
        } catch {
            refusal = Refusal(item: item, text: MealPlanText.refusal(.notSaved).words)
        }
        return false
    }

    /// Plans the open meals of the shown day; `slots` are meals picked after the usual hours.
    func make(slots: [FoodLog.MealKind]? = nil) async {
        let before = day
        await change(nil) { store in
            // What it answers is shown as it is: "nothing suits" is said once and is not in the store.
            guard let made = try await MealPlanBook.make([goal(dayKey)], plan: food.plan, store: store, now: now, calendar: .current,
                                                         slots: slots, name: Self.words).first else { return }
            days[made.day] = made
            stillTheSame = before.map { MealPlanShow.replans($0) && MealPlanShow.same($0, made) } ?? false
        }
    }

    /// Logged now, as every meal is, and handed to Apple Health like every other one.
    func eat(_ id: String) async {
        await change(id) { store in
            let entries = try await MealPlanBook.eat(id: id, at: now, store: store, now: now, calendar: .current, name: Self.words)
            eatenHere += 1
            await FoodHealthSync.wrote(entries, store: store)
            await read()
        }
    }

    /// Takes the tap back: the entries it made leave the food log and the meal is open again.
    func notEaten(_ item: MealPlanBook.Item) async {
        await change(item.id) { store in
            let removed = await FoodPot.delete(store: store, ids: item.row.entryIds)
            guard !removed.isEmpty else { throw MealPlanBook.Refusal.notSaved }
            await FoodHealthSync.removed(removed)
            await read()
        }
    }

    /// Quarter portions up or down. Quick taps add up: each counts from the last one asked for, not from the last one written.
    func stepServings(_ item: MealPlanBook.Item, by step: Double) async {
        let running = wantedServings != nil
        wantedServings = min(10, max(0.25, (wantedServings ?? item.row.servings) + step))
        guard !running else { return }
        var written = item.row.servings
        while let wanted = wantedServings, wanted != written {
            let kept = await change(item.id) { store in
                try await MealPlanBook.setServings(id: item.id, wanted, store: store, now: now)
                await read()
            }
            guard kept else { break }
            written = wanted
        }
        wantedServings = nil
    }

    func remove(_ id: String) async {
        await change(id) { store in
            try await MealPlanBook.remove(id: id, store: store)
            await read()
        }
    }

    /// Other dishes for one meal; nil when they could not be read.
    func alternatives(_ id: String) async -> [MealPlanner.Meal]? {
        guard let store else { return nil }
        return try? await MealPlanBook.alternatives(id: id, goal: goal(dayKey), plan: food.plan, store: store, now: now, calendar: .current,
                                                    name: Self.words)
    }

    func swap(_ id: String, to meal: MealPlanner.Meal) async {
        await change(id) { store in
            try await MealPlanBook.swap(id: id, to: meal, store: store, now: now)
            await read()
        }
    }

    /// Kept at once, as every other setting, one after the other in the order of the taps. False when it was not kept: then
    /// the old choice still counts and stands there again. The meals are read again when the sheet closes.
    @discardableResult
    func leaveOut(_ next: MealExclusions) -> Task<Bool, Never> {
        guard let store else { return Task { false } }
        let before = leaving
        refusal = nil
        exclusions = next
        leavingCount += 1
        let mine = leavingCount
        let task = Task {
            _ = await before?.value
            var kept = true
            do { try await MealPlanBook.setExclusions(next, store: store, now: now) } catch { kept = false }
            // Something tapped since then is still on its way: its own turn reads what is kept.
            guard mine == leavingCount || !kept else { return true }
            if !kept { refusal = Refusal(item: nil, text: MealPlanText.refusal(.notSaved).words) }
            if let left = try? await MealPlanBook.exclusions(store: store) { await show(left) }
            return kept
        }
        leaving = task
        return task
    }
}
#endif
