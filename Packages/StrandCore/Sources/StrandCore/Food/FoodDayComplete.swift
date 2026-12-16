import Foundation
import WhoopStore

/// Whether a day's food log is complete (plan "Topf aus Zutaten", N6, 2026-12-16). The switch "day complete" is
/// gone from both platforms: a day counts once it is over and its logged energy reaches `share` of the usual intake
/// (`FoodQuality.usualKcal`, the middle of the last logged days), or of the calorie goal while there is no usual
/// intake yet; without either it does not count. A day the wearer marked by hand before keeps counting.
///
/// The one resolver for every reader: the energy page's digestion and scale figures, the diet tracker, the scale
/// correction, the training food signals, the studio and the journal's day answers. A day that does not count never
/// gives a healthy answer anywhere; it only leaves things out.
///
/// Analysis migration required: yes, on AI-41 (every derived value that read the marks is rebuilt).
public enum FoodDayComplete {
    /// The share of the usual intake a finished day must reach. Owner to confirm (plan N6).
    public static let share = 0.8

    /// The complete days from `from` to `to`, both included. `entries` must reach back far enough for the usual
    /// intake (`FoodQuality.usualDays` logged days before `from`); `marked` are the days marked by hand.
    public static func days(entries: [FoodLogEntry], from: String, to: String, today: String, marked: Set<String>,
                            goalKcal: Double?) -> Set<String> {
        var out = Set(marked.filter { $0 >= from && $0 <= to })
        let byDay = Dictionary(grouping: entries, by: \.day)
        for (day, list) in byDay where day >= from && day <= to && day < today && !out.contains(day) {
            let kcal = list.reduce(0) { $0 + ($1.totals[FoodNutrient.energyKcal.rawValue] ?? 0) }
            guard kcal > 0, let usual = FoodQuality.usualKcal(entries: entries, before: day) ?? goalKcal.flatMap({ $0 > 0 ? $0 : nil })
            else { continue }
            if kcal >= share * usual - 1e-9 { out.insert(day) }
        }
        return out
    }

    /// How far back the entries are read for the usual intake: enough calendar days to find its logged days.
    static let lookBackDays = 60

    /// The complete days from `from` to `to`, read from the store.
    public static func days(store: WhoopStore, from: String, to: String, today: String = StoreReader.localDayKey(Date()),
                            goalKcal: Double? = nil) async -> Set<String> {
        let start = FoodQuality.shifted(from, by: -lookBackDays, calendar: .current) ?? from
        let entries = (try? await store.foodLogEntries(from: start, to: to)) ?? []
        let marked = (try? await store.foodCompleteDays(from: from, to: to)) ?? []
        return days(entries: entries, from: from, to: to, today: today, marked: marked, goalKcal: goalKcal)
    }

    /// Whether one day is complete.
    public static func isComplete(store: WhoopStore, day: String, today: String = StoreReader.localDayKey(Date()),
                                  goalKcal: Double? = nil) async -> Bool {
        await days(store: store, from: day, to: day, today: today, goalKcal: goalKcal).contains(day)
    }
}
