import Foundation
import WhoopStore

// MealPlanner.swift: which dishes close the rest of a day.
//
// A search, not a guess: for the meals still open it tries every dish that suits each of them in quarter portions and
// keeps, of all plans that end within five percent of the day's calories with the protein reached, the cheapest by
// these preferences, in this order of weight: the wearer's own kept meals, then pots, then favourites, then the app's
// recipes; whole portions; an ordinary size for that meal; not what was eaten today or planned for another day. The same
// input gives the same plan: nothing is random, the recipes only change places from day to day by a fixed rule.
//
// It never plans over the goal by more than five percent. When no set of dishes reaches the goal it returns the closest
// one with what is still missing, so a page can say so. The calories come from the diet plan (`DietTargets`), which holds
// the limits; a goal without a diet plan is lifted to the same lowest amount.
//
// NO SOURCE: the shares of the meals, their largest size and the weights of the preferences are choices of this app.
//
// Analysis migration required: no.

public enum MealPlanner {
    /// In the order they are preferred.
    public enum Source: String, CaseIterable, Codable, Sendable { case meal, pot, favourite, recipe }

    /// One dish, one portion.
    public struct Dish: Equatable, Sendable, Identifiable {
        public var source: Source
        public var sourceId: String
        public var name: String
        public var items: [FoodRecipe.Item]
        public var slots: Set<FoodLog.MealKind>
        /// Portions there are (a pot); nil without a limit.
        public var available: Double?
        public var kcal: Double, proteinG: Double, carbsG: Double, fatG: Double
        public var id: String { "\(source.rawValue):\(sourceId)" }

        public init(source: Source, sourceId: String, name: String, items: [FoodRecipe.Item], slots: Set<FoodLog.MealKind>, available: Double? = nil) {
            self.source = source; self.sourceId = sourceId; self.name = name; self.items = items; self.slots = slots; self.available = available
            func total(_ key: String) -> Double { items.reduce(0) { $0 + ($1.per100g[key] ?? 0) * $1.grams / 100 } }
            kcal = total("energy_kcal"); proteinG = total("protein_g"); carbsG = total("carbs_g"); fatG = total("fat_g")
        }
    }

    public struct Goal: Equatable, Sendable {
        public var kcal: Double
        public var proteinG: Double
        /// A form of eating with a limit on carbohydrate has one.
        public var carbCapG: Double?
        public init(kcal: Double, proteinG: Double, carbCapG: Double? = nil) {
            self.kcal = kcal; self.proteinG = proteinG; self.carbCapG = carbCapG
        }
        /// The day's goal as the plan of the wearer has it; without a diet plan never below `DietTargets.weeklyFloorKcal`.
        public static func day(kcal: Double, proteinG: Double, plan: DietPlan?) -> Goal {
            Goal(kcal: plan == nil ? max(kcal, DietTargets.weeklyFloorKcal) : kcal, proteinG: proteinG, carbCapG: plan?.form.carbCapG)
        }
    }

    public struct Totals: Equatable, Codable, Sendable {
        public var kcal: Double, proteinG: Double, carbsG: Double, fatG: Double
        public init(kcal: Double = 0, proteinG: Double = 0, carbsG: Double = 0, fatG: Double = 0) {
            self.kcal = kcal; self.proteinG = proteinG; self.carbsG = carbsG; self.fatG = fatG
        }
        static func + (a: Totals, b: Totals) -> Totals {
            Totals(kcal: a.kcal + b.kcal, proteinG: a.proteinG + b.proteinG, carbsG: a.carbsG + b.carbsG, fatG: a.fatG + b.fatG)
        }
        public static func of(_ d: Dish, _ servings: Double) -> Totals {
            Totals(kcal: d.kcal * servings, proteinG: d.proteinG * servings, carbsG: d.carbsG * servings, fatG: d.fatG * servings)
        }
    }

    public struct Meal: Equatable, Sendable {
        public var slot: FoodLog.MealKind
        public var dish: Dish
        public var servings: Double
    }

    public struct Plan: Equatable, Sendable {
        public var meals: [Meal]
        /// What the day comes to with everything eaten and planned.
        public var totals: Totals
        /// What is still open below the allowed range; zero when the day fits.
        public var missingKcal: Double
        public var missingProteinG: Double
        public var fits: Bool { missingKcal <= 0 && missingProteinG <= 0 }
    }

    public struct Request: Sendable {
        public var day: String
        public var goal: Goal
        /// Eaten, or already planned and kept.
        public var fixed: Totals
        public var open: [FoodLog.MealKind]
        public var dishes: [Dish]
        /// Dishes eaten today, or planned or eaten on the days around it (`Dish.id`).
        public var recent: Set<String>
        public init(day: String, goal: Goal, fixed: Totals = Totals(), open: [FoodLog.MealKind], dishes: [Dish], recent: Set<String> = []) {
            self.day = day; self.goal = goal; self.fixed = fixed; self.open = open; self.dishes = dishes; self.recent = recent
        }
    }

    /// The day's calories may end this share above or below the goal.
    public static let tolerance = 0.05
    /// Under this much left there is nothing to plan.
    public static let leastKcal = 100.0
    static let steps: [Double] = [0.5, 0.75, 1, 1.25, 1.5, 1.75, 2]
    /// What a meal usually takes of a day, and the most a plan gives it, as shares of the day's calories.
    static func share(_ k: FoodLog.MealKind) -> (usual: Double, most: Double) {
        switch k {
        case .breakfast: return (0.25, 0.4)
        case .lunch: return (0.32, 0.5)
        case .dinner: return (0.33, 0.5)
        case .snack: return (0.1, 0.2)
        }
    }

    // MARK: Check

    static func fits(_ t: Totals, _ g: Goal) -> Bool { missing(t, g) == (0, 0) && t.kcal <= g.kcal * (1 + tolerance) + 0.5 }

    /// Below the allowed range by so much. Half a gram of protein is rounding.
    static func missing(_ t: Totals, _ g: Goal) -> (kcal: Double, protein: Double) {
        let kcal = g.kcal * (1 - tolerance) - t.kcal, protein = g.proteinG - t.proteinG
        return (kcal > 0.5 ? kcal : 0, protein > 0.5 ? protein : 0)
    }

    // MARK: Search

    /// A dish in one meal costs this much of the wearer's patience.
    static func cost(_ d: Dish, _ servings: Double, slot: FoodLog.MealKind, target: Double, _ r: Request) -> Int {
        var c = [Source.meal: 0, .pot: 5, .favourite: 10, .recipe: 60][d.source] ?? 60
        c += Int(abs(servings - 1) * 40)
        c += target > 0 ? Int(min(60, abs(d.kcal * servings - target) / target * 50)) : 0
        if r.recent.contains(d.id) { c += 70 }
        // The recipes change places from day to day.
        if d.source == .recipe { c += Int(hash(r.day + d.sourceId) % 30) }
        return c
    }

    /// FNV-1a over UTF-8, the same on every phone.
    static func hash(_ text: String) -> UInt32 { text.utf8.reduce(2_166_136_261) { ($0 ^ UInt32($1)) &* 16_777_619 } }

    private struct State { var cost: Int; var picks: [Int]; var totals: Totals }
    private struct Pick { var dish: Int; var servings: Double; var totals: Totals; var cost: Int }

    public static func plan(_ r: Request) -> Plan {
        let most = r.goal.kcal * (1 + tolerance) + 0.5, left = r.goal.kcal - r.fixed.kcal
        let usual = r.open.reduce(0) { $0 + share($1).usual }
        let dishes = r.dishes.sorted { $0.id < $1.id }
        // Every pick of every open meal, over all of them in one list so that a state only keeps numbers.
        var picks: [Pick] = [], states = [State(cost: 0, picks: [], totals: r.fixed)]
        for slot in r.open where left >= leastKcal {
            let target = left * share(slot).usual / max(usual, 0.01), limit = r.goal.kcal * share(slot).most
            let first = picks.count
            for (n, d) in dishes.enumerated() where d.slots.contains(slot) && d.kcal > 0 {
                // A single food is eaten as it was last time or doubled, not in quarters.
                for s in d.source == .favourite ? [1, 2] : steps where s <= (d.available ?? .infinity) + 1e-9 {
                    let t = Totals.of(d, s)
                    guard t.kcal <= limit + 0.5 || s == steps[0], r.fixed.kcal + t.kcal <= most else { continue }
                    picks.append(Pick(dish: n, servings: s, totals: t, cost: cost(d, s, slot: slot, target: target, r)))
                }
            }
            var next: [Int: State] = [:]
            func keep(_ s: State) {
                let t = s.totals
                let protein = Int(min(t.proteinG, r.goal.proteinG + 5) / 5), carbs = r.goal.carbCapG == nil ? 0 : Int(t.carbsG / 10)
                let key = (Int(t.kcal / 25) * 1_000 + protein) * 1_000 + min(999, carbs)
                if let old = next[key], (old.cost, old.picks.lexicographicallyPrecedes(s.picks) ? 0 : 1) <= (s.cost, 0) { return }
                next[key] = s
            }
            for s in states {
                // Leaving a meal out is allowed, but only a plan that needs it does so.
                keep(State(cost: s.cost + 150, picks: s.picks + [-1], totals: s.totals))
                for p in first..<picks.count {
                    let pick = picks[p]
                    guard !s.picks.contains(where: { $0 >= 0 && picks[$0].dish == pick.dish }) else { continue }
                    let t = s.totals + pick.totals
                    guard t.kcal <= most, t.carbsG <= max(r.goal.carbCapG ?? .infinity, s.totals.carbsG) else { continue }
                    keep(State(cost: s.cost + pick.cost, picks: s.picks + [p], totals: t))
                }
            }
            states = next.values.sorted { a, b in a.cost != b.cost ? a.cost < b.cost : a.picks.lexicographicallyPrecedes(b.picks) }
        }
        func gap(_ s: State) -> Double {
            let m = missing(s.totals, r.goal)
            return m.kcal / max(1, r.goal.kcal) + m.protein / max(1, r.goal.proteinG)
        }
        // Sorted by cost, so the first that fits is the cheapest; otherwise the one that comes closest.
        let best = states.first { gap($0) == 0 } ?? states.enumerated().min { a, b in
            let (ga, gb) = (gap(a.element), gap(b.element))
            return abs(ga - gb) > 1e-9 ? ga < gb : a.offset < b.offset
        }?.element ?? State(cost: 0, picks: [], totals: r.fixed)
        let m = missing(best.totals, r.goal)
        let meals = zip(r.open, best.picks).compactMap { slot, p in p < 0 ? nil : Meal(slot: slot, dish: dishes[picks[p].dish], servings: picks[p].servings) }
        return Plan(meals: meals, totals: best.totals, missingKcal: m.kcal, missingProteinG: m.protein)
    }

    /// Other dishes for one meal with the rest of the day as it is (`fixed` holds everything else), best first, each in
    /// the portion that suits best. Only dishes the day still fits with, unless the day did not fit before.
    public static func alternatives(_ r: Request, slot: FoodLog.MealKind, without: Set<String>, target: Double, limit: Int = 8) -> [Meal] {
        let ceiling = r.goal.kcal * (1 + tolerance) + 0.5
        var out: [(meal: Meal, gap: Double, cost: Int)] = []
        for d in r.dishes where d.slots.contains(slot) && d.kcal > 0 && !without.contains(d.id) {
            var best: (meal: Meal, gap: Double, cost: Int)?
            for s in d.source == .favourite ? [1, 2] : steps where s <= (d.available ?? .infinity) + 1e-9 {
                let t = r.fixed + .of(d, s)
                guard t.kcal <= ceiling, t.carbsG <= max(r.goal.carbCapG ?? .infinity, r.fixed.carbsG) else { continue }
                let m = missing(t, r.goal), gap = m.kcal / max(1, r.goal.kcal) + m.protein / max(1, r.goal.proteinG)
                let c = cost(d, s, slot: slot, target: target, r)
                if best == nil || (gap, c) < (best!.gap, best!.cost) { best = (Meal(slot: slot, dish: d, servings: s), gap, c) }
            }
            if let best { out.append(best) }
        }
        let sorted = out.sorted { a, b in a.gap != b.gap ? a.gap < b.gap : a.cost != b.cost ? a.cost < b.cost : a.meal.dish.id < b.meal.dish.id }
        let fitting = sorted.filter { $0.gap == 0 }
        return (fitting.isEmpty ? sorted : fitting).prefix(limit).map(\.meal)
    }

    // MARK: Meals of the day

    /// When a meal is planned, minutes after midnight, and until when it can still be planned (`FoodLog.MealKind.around`).
    static func time(_ k: FoodLog.MealKind) -> (at: Int, until: Int) {
        switch k {
        case .breakfast: return (8 * 60, 10 * 60 + 30)
        case .lunch: return (12 * 60 + 30, 15 * 60)
        case .snack: return (16 * 60, 18 * 60)
        case .dinner: return (19 * 60, 22 * 60)
        }
    }

    /// The logical day of a moment (`LogicalDay`, from four in the morning) by the calendar passed in.
    public static func day(_ ts: Int, _ calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: LogicalDay.date(Date(timeIntervalSince1970: TimeInterval(ts)), calendar: calendar))
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    public struct Slot: Equatable, Sendable { public var kind: FoodLog.MealKind; public var ts: Int }

    /// The meals still open on `day`: not over by the clock, not eaten, not inside a running fast. `chosen` are the meals
    /// the wearer wants whatever the clock says (a night shift). A running fast without an end leaves none today.
    public static func openSlots(day: String, now: Int, calendar: Calendar, eaten: Set<FoodLog.MealKind>, chosen: [FoodLog.MealKind]? = nil,
                                 fast: (start: Int, end: Int?)? = nil) -> [Slot] {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, let start = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) else { return [] }
        let isToday = Self.day(now, calendar) == day
        func clock(_ minute: Int) -> Int {
            Int((calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: start) ?? start).timeIntervalSince1970)
        }
        var out: [Slot] = []
        for k in [FoodLog.MealKind.breakfast, .lunch, .snack, .dinner] where !eaten.contains(k) && chosen?.contains(k) != false {
            var ts = clock(time(k).at)
            if isToday {
                if chosen == nil, now >= clock(time(k).until) { continue }
                ts = max(ts, now)
            }
            // A fast without an end says nothing about the days after today.
            if let fast, ts >= fast.start, isToday || fast.end != nil {
                guard let end = fast.end else { continue }
                // A meal the fast covers moves to its end while its own time is not over by then, otherwise it is left out.
                if ts < end {
                    guard chosen != nil || end < clock(time(k).until) else { continue }
                    ts = end
                }
            }
            out.append(Slot(kind: k, ts: ts))
        }
        return out
    }
}
