import Foundation

/// How a plan runs through the weeks, told before its numbers are confirmed: the stops in order, from the same weeks the
/// forecast and the program use. Both phones draw it from here; each stop's words stay with the screen.
public enum DietJourney {
    public enum Stop: Equatable, Sendable {
        case start
        /// Weeks 1 and 2, when water moves the weight.
        case water
        /// The weekly check that the weight stays in its band.
        case band
        /// The weekly comparison of the trend with the plan.
        case trend
        case trainingDays
        /// A week at maintenance, once in this many weeks (the break counted in).
        case dietBreak(everyWeeks: Int)
        /// Recomposition: the tape and the lifts tell it, not the scale.
        case months
        case goal(weeks: ClosedRange<Int>)
    }

    public static func stops(plan: DietPlan, result: DietTargets.Result, forecast: DietForecast.Forecast) -> [Stop] {
        var stops: [Stop] = [.start]
        if result.goal != .maintain { stops.append(.water) }
        stops.append(result.goal == .maintain || result.goal == .recomp ? .band : .trend)
        if plan.effectiveDayShift > 0 { stops.append(.trainingDays) }
        if result.goal == .lose, let every = DietProgram.dietBreakEveryWeeks(plan) { stops.append(.dietBreak(everyWeeks: every + 1)) }
        if result.goal == .recomp {
            stops.append(.months)
        } else if result.goal == .lose || result.goal == .gain, result.goalWeightKg != nil, let weeks = forecast.goalWeeks {
            stops.append(.goal(weeks: weeks))
        }
        return stops
    }
}
