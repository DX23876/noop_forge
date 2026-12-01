import Foundation
import StrandAnalytics
import WhoopStore

/// The food log's carbohydrate as "What works for you" reads it (`WhatWorksFeed.CarbIntake`): each entry's grams at
/// the time it was logged. One place for both apps, so iOS and Android pair the same food with the same session.
///
/// Analysis migration required: no. Read when shown, nothing stored.
public enum FoodCarbIntake {
    public static func intakes(_ entries: [FoodLogEntry]) -> [WhatWorksFeed.CarbIntake] {
        entries.compactMap { e in
            let grams = NutrientAmounts(stored: e.totals)[.carbsG] ?? 0
            return grams > 0 ? .init(loggedAt: e.loggedAt, day: e.day, grams: grams) : nil
        }
    }
}
