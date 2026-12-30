import Foundation
import StrandAnalytics
import StrandTraining
import WhoopStore

/// What "Ask coach" hands over from Strength, Cardio and the training plan: the figures the page already shows and
/// three questions about them. Shared with Android, so both phones ask the same.
enum TrainingCoachCards {
    /// One muscle group's sets this week and its usual range, nil without enough weeks.
    struct MuscleSets {
        let name: String
        let sets: Int
        let usual: String?
    }

    /// The selected movement's line, `unit` symbols included by `formatted`.
    struct Movement {
        let title: String
        let perWeek: Double
        let unit: String
        let unclear: Bool
    }

    static func strength(sessions: Int, workingSets: Int, volume: String?, muscles: [MuscleSets], loadPercent: Double?,
                         movement: Movement?, bodyweightVolume: String?, lastMeanRpe: Double?) -> CoachCardContext {
        var parts: [String] = ["This week: \(sessions) sessions, \(workingSets) working sets"]
        if let volume { parts.append("volume \(volume)") }
        let groups: [String] = muscles.prefix(4).map { row in
            guard let usual = row.usual else { return "\(row.name) \(row.sets)" }
            return "\(row.name) \(row.sets) (\(usual))"
        }
        if !groups.isEmpty { parts.append("working sets: " + groups.joined(separator: ", ")) }
        // The same framing the tile shows: effort-weighted sets against this person's own recent level, as a
        // percentage. A bare ratio invited the coach to quote 0.8 to 1.3 bands that were never validated on set counts.
        if let loadPercent {
            parts.append(String(format: "strength load %+.0f%% vs own 28-day level (effort-weighted working sets)", loadPercent))
        }
        if let movement {
            let clause = movement.unclear ? " (direction unclear)" : ""
            parts.append(String(format: "%@ trend %+.1f %@/week%@", movement.title, movement.perWeek, movement.unit, clause))
        }
        if let bodyweightVolume { parts.append("bodyweight volume \(bodyweightVolume)") }
        if let lastMeanRpe { parts.append(String(format: "last session mean RPE %.1f", lastMeanRpe)) }
        return CoachCardContext(title: String(localized: "Strength"), summary: parts.joined(separator: " · "),
                                suggestions: [String(localized: "Is my volume where it should be?"),
                                              String(localized: "Which muscle group am I neglecting?"),
                                              String(localized: "How is my strength progressing?")],
                                requiredPurposes: [.workouts])
    }

    /// The same figures with one wish: a routine for the weak spots.
    static func routine(from context: CoachCardContext) -> CoachCardContext {
        CoachCardContext(title: context.title, summary: context.summary,
                         suggestions: [String(localized: "Draft me a routine that fixes my weak spots")],
                         requiredPurposes: context.requiredPurposes)
    }

    /// `paceTrend` in seconds per kilometre and week.
    static func cardio(sessions: Int, minutes: Double, distanceM: Double, loadPercent: Double?, sport: String?,
                       paceTrend: StrengthTrendLine?) -> CoachCardContext {
        var parts: [String] = ["This week: \(sessions) cardio sessions, \(Int(minutes.rounded())) minutes"]
        if distanceM > 0 {
            parts.append(UnitFormatter.localizedMark(String(format: "%.1f", distanceM / 1000)) + " km")
        }
        if let loadPercent { parts.append(String(format: "cardio load %+.0f%% vs own 28-day level", loadPercent)) }
        if let sport, let line = paceTrend {
            let clause = line.directionIsUnclear ? " (direction unclear)" : ""
            parts.append(String(format: "%@ pace trend %+.0f s/km per week%@", sport, line.slopePerWeek, clause))
        }
        return CoachCardContext(title: String(localized: "Cardio"), summary: parts.joined(separator: " · "),
                                suggestions: [String(localized: "Is my endurance volume sensible right now?"),
                                              String(localized: "Am I getting faster, or just training more?"),
                                              String(localized: "How should I split easy and hard sessions?")],
                                requiredPurposes: [.workouts])
    }

    /// Nil without a routine: there is no plan to talk about. `completed`: sessions of the past 28 days.
    static func plan(_ plan: TrainingPlan, completed: Int) -> CoachCardContext? {
        guard !plan.routines.isEmpty else { return nil }
        let scheduled: [String] = TrainingWeekday.allCases.compactMap { weekday in
            // A session that takes turns (A/B, L7) names every routine of its turn, not just the first.
            let names: [String] = (plan.schedule[weekday] ?? []).compactMap { id in
                if let rotation = plan.rotations?.first(where: { $0.routineIds.contains(id) }) {
                    let titles: [String] = rotation.routineIds.compactMap { r in plan.routines.first { $0.id == r }?.title }
                    return titles.isEmpty ? nil : titles.joined(separator: " / ")
                }
                return plan.routines.first { $0.id == id }?.title
            }
            guard !names.isEmpty else { return nil }
            return "\(TrainingPlanSheet.name(of: weekday)): \(names.joined(separator: " + "))"
        }
        let methods = Set(plan.routines.map { method($0.defaultProgression.policy) }).sorted().joined(separator: ", ")
        let days = scheduled.joined(separator: "; ")
        let summary = String(localized: "Routines: \(plan.routines.count). Schedule: \(days). Progression: \(methods). Completed in the past 28 days: \(completed).")
        return CoachCardContext(title: String(localized: "Training plan"), summary: summary,
                                suggestions: [String(localized: "Review the balance of my training plan."),
                                              String(localized: "How should I adjust this plan to my recent recovery?"),
                                              String(localized: "Which muscle groups may be missing from this plan?")],
                                requiredPurposes: [.planning, .workouts])
    }

    private static func method(_ policy: ProgressionPolicy) -> String {
        policy == .off ? String(localized: "Manual") : StrengthRoundText.method(policy)
    }
}
