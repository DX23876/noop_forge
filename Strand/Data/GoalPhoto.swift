import Foundation
import StrandCore

// Shared with Android, whose core hands the name out with the goal (`CoreLongTermGoals`).
//
// Analysis migration required: no.

/// The fixed photo behind a long-term goal's card: one per catalog area, and for endurance one per sport, so
/// a cycling goal and a weight goal no longer share one picture (design round 2026-12-05; the day-cycle
/// scenes would have meant a set per area and hour).
enum GoalPhoto {
    static func name(for goal: CoachGoal) -> String {
        let sports = (goal.measure?.sportFilter ?? []).map { $0.lowercased() }
        func has(_ keys: [String]) -> Bool { sports.contains { sport in keys.contains { sport.contains($0) } } }
        if has(["cycl", "bik", "ride", "rad"]) { return "goalPhoto_ride" }
        if has(["swim", "schwimm"]) { return "goalPhoto_swim" }
        if has(["run", "lauf", "jog"]) { return WearerPicture.name("goalPhoto_run") }
        if let area = GoalCatalog.template(for: goal)?.area { return name(for: area) }
        switch goal.kind {
        case .run, .endurance: return WearerPicture.name("goalPhoto_run")
        case .consistency, .strength, .hardSets: return "goalPhoto_strength"
        case .sleep, .recovery, .stress: return "goalPhoto_sleep"
        case .weight, .body: return "goalPhoto_body"
        case .fitness: return "goalPhoto_fitness"
        case .activity: return "goalPhoto_daily"
        case .habit: return "goalPhoto_habits"
        case .custom: return "goalPhoto_other"
        }
    }

    static func name(for area: GoalCatalogArea) -> String {
        switch area {
        case .endurance: return WearerPicture.name("goalPhoto_run")
        case .training: return "goalPhoto_strength"
        case .fitness: return "goalPhoto_fitness"
        case .daily: return "goalPhoto_daily"
        case .body: return "goalPhoto_body"
        case .sleep: return "goalPhoto_sleep"
        case .habits: return "goalPhoto_habits"
        }
    }
}
