import Foundation
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopStore

/// What stands along the line of the day page (`DayTrail`), put together the same way for both phones: every entry with
/// its time, its length and its words. A daily figure without a time has no place on a line and stays out. What is only
/// planned is `ahead` and drawn as an outline.
///
/// Pure: the hosts hand in what their other pages already read.
///
/// Analysis migration required: no. Presentation of stored values.
enum DayPage {
    enum Kind: String, Codable {
        case night, nap, workout, meal, drinks, caffeine, weight, ecg, fast, moment, bedtime, planned
        /// Something the wearer planned themselves (`DayPlan`), to tick off.
        case plan
        /// Small things that stand as one line, so a glass of water does not weigh as much as a run.
        var quiet: Bool { self == .drinks || self == .caffeine || self == .weight }
    }

    struct Entry: Codable, Equatable, Identifiable {
        var id: String
        var kind: Kind
        var start: Int
        /// Nil for a moment.
        var end: Int?
        var title: String
        var detail: String?
        var value: String?
        /// The stored rows behind it: a session's id, a meal's or the drinks' entries, a weigh-in.
        var refs: [String] = []
        /// Planned, not happened.
        var ahead = false
        /// The sport of a session, for its symbol.
        var sport: String?
        /// Ticked off, or still open; nil for what cannot be ticked off.
        var done: Bool?
    }

    struct Drink: Equatable { var id: String, at: Int, ml: Double }
    struct Sleep: Equatable { var start: Int, end: Int, minutes: Double }
    struct Workout: Equatable { var id: String, start: Int, end: Int, sport: String, name: String, detail: String?, effort: String? }
    struct Caffeine: Equatable { var id: String, at: Int, mg: Double?; var imported = false }
    struct Weight: Equatable { var id: String, at: Int, text: String }
    struct Ecg: Equatable { var id: String, at: Int, pulse: Int? }
    struct Fast: Equatable { var id: String, end: Int, text: String }
    struct Moment: Equatable { var ts: Int, note: String?, pulse: Int? }
    struct Planned: Equatable { var id: String, at: Int, sport: String, minutes: Int? }

    struct Input {
        var nights: [Sleep] = [], naps: [Sleep] = []
        var workouts: [Workout] = []
        /// The food log's entries, grouped into meals here.
        var foods: [FoodLogEntry] = []
        var drinks: [Drink] = []
        var caffeine: [Caffeine] = []
        var weights: [Weight] = []
        var ecgs: [Ecg] = []
        var fasts: [Fast] = []
        var moments: [Moment] = []
        var planned: [Planned] = []
        /// The wearer's own plans around this day.
        var plans: [DayPlan.Occurrence] = []
        var bedtime: Int?
    }

    /// Drinks this close to the one before stand in one row.
    static let drinksTogether = 45 * 60

    /// Everything between `from` and `to`, in order.
    static func entries(_ input: Input, from: Int, to: Int, now: Int, units: WaterUnits) -> [Entry] {
        var out: [Entry] = []
        for n in input.nights {
            out.append(Entry(id: "night-\(n.start)", kind: .night, start: n.start, end: n.end, title: String(localized: "Sleep"),
                             value: DurationText.words(n.minutes)))
        }
        for n in input.naps {
            out.append(Entry(id: "nap-\(n.start)", kind: .nap, start: n.start, end: n.end, title: String(localized: "Nap"),
                             value: DurationText.words(n.minutes)))
        }
        for w in input.workouts {
            out.append(Entry(id: "workout-\(w.id)", kind: .workout, start: w.start, end: w.end, title: w.name, detail: w.detail,
                             value: w.effort, refs: [w.id], sport: w.sport))
        }
        // Meals are grouped within a day's log, as Nutrition groups them.
        for day in Dictionary(grouping: input.foods, by: \.day).values {
            for meal in FoodLog.meals(day) {
                let kcal = Int((meal.totals[.energyKcal] ?? 0).rounded())
                out.append(Entry(id: "meal-\(meal.id)", kind: .meal, start: Int(meal.start.timeIntervalSince1970), title: mealName(meal.kind),
                                 detail: meal.entries.map { $0.name.components(separatedBy: ", ").first ?? $0.name }.joined(separator: ", "),
                                 value: String(localized: "\(kcal) kcal"), refs: meal.entries.map(\.id)))
            }
        }
        var group: [Drink] = []
        func closeDrinks() {
            guard let first = group.first else { return }
            out.append(Entry(id: "drinks-\(first.id)", kind: .drinks, start: first.at, title: String(localized: "Water"),
                             value: WaterText.drink(group.reduce(0) { $0 + $1.ml }, units: units), refs: group.map(\.id)))
            group = []
        }
        for drink in input.drinks.sorted(by: { ($0.at, $0.id) < ($1.at, $1.id) }) {
            if let last = group.last, drink.at - last.at > drinksTogether { closeDrinks() }
            group.append(drink)
        }
        closeDrinks()
        for c in input.caffeine {
            out.append(Entry(id: "caffeine-\(c.id)", kind: .caffeine, start: c.at, title: String(localized: "Caffeine"),
                             value: c.mg.map { "\(Int($0.rounded())) mg" }, refs: c.imported ? [] : [c.id]))
        }
        for w in input.weights {
            out.append(Entry(id: "weight-\(w.id)", kind: .weight, start: w.at, title: String(localized: "Weight"), value: w.text, refs: [w.id]))
        }
        for e in input.ecgs {
            out.append(Entry(id: "ecg-\(e.id)", kind: .ecg, start: e.at, title: String(localized: "ECG"), value: e.pulse.map { "\($0) bpm" },
                             refs: [e.id]))
        }
        for f in input.fasts {
            out.append(Entry(id: "fast-\(f.id)", kind: .fast, start: f.end, title: String(localized: "Fasting"), value: f.text, refs: [f.id]))
        }
        for m in input.moments {
            out.append(Entry(id: "moment-\(m.ts)", kind: .moment, start: m.ts, title: String(localized: "Marked moment"), detail: m.note,
                             value: m.pulse.map { "\($0) bpm" }, refs: [String(m.ts)]))
        }
        // What is still to come is only shown while it is.
        for p in input.planned where p.at > now {
            out.append(Entry(id: "planned-\(p.id)", kind: .planned, start: p.at, end: p.minutes.map { p.at + $0 * 60 },
                             title: WorkoutSource.localizedDisplaySport(p.sport), detail: String(localized: "Planned"),
                             value: p.minutes.map { DurationText.words($0) }, refs: [p.id], ahead: true, sport: p.sport))
        }
        // An open plan stays an outline until it is ticked off. On a day that is over only what was done is left: nothing
        // there says what was not.
        for p in input.plans where p.done || now < to {
            out.append(Entry(id: "plan-\(p.id)", kind: .plan, start: p.at, end: p.durationMin.map { p.at + $0 * 60 }, title: p.title,
                             detail: p.repeats ? String(localized: "Repeats") : nil, value: p.durationMin.map { DurationText.words(Double($0)) },
                             refs: [p.planId, p.day], ahead: !p.done || p.at > now, done: p.done))
        }
        if let bed = input.bedtime, bed > now {
            out.append(Entry(id: "bedtime", kind: .bedtime, start: bed, title: String(localized: "Bedtime"), detail: String(localized: "Planned"), ahead: true))
        }
        return out.filter { ($0.end ?? $0.start) >= from && $0.start < to && ($0.ahead || $0.start <= now) }
            .sorted { ($0.start, $0.id) < ($1.start, $1.id) }
    }

    private static func mealName(_ kind: FoodLog.MealKind) -> String {
        switch kind {
        case .breakfast: return String(localized: "Breakfast")
        case .lunch: return String(localized: "Lunch")
        case .dinner: return String(localized: "Dinner")
        case .snack: return String(localized: "Snack")
        }
    }

    /// The entries as the trail takes them.
    static func items(_ entries: [Entry]) -> [DayTrail.Item] { entries.map { .init(id: $0.id, start: $0.start, end: $0.end, quiet: $0.kind.quiet) } }
}
