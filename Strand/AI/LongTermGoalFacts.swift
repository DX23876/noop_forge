import Foundation
import StrandAnalytics
import StrandCore

/// What the setup of a long-term goal says under its value and its weekly goal, and the one control the weekly
/// goal has. Both phones show it from here, so neither can lose a line the other has.
extension LongTermGoalDraft {
    /// The stepper of the weekly goal: its name, how far a tap moves it, its limits and how the value reads.
    struct WeeklyControl {
        let title: String, step: Double, range: ClosedRange<Double>, text: String
    }

    /// Under the value: what it is measured from, what there is so far and what it would take.
    var valueFacts: [String] {
        guard let metric else { return [] }
        switch shape {
        case .sum?:
            let needed = max(0, target - collectedSoFar) / weeksToEnd
            var facts = [String(localized: "So far: \(LongTermFormat.value(collectedSoFar, metric))"),
                         String(localized: "Your average: \(LongTermFormat.value(recentPerWeek, metric))/week"),
                         String(localized: "Needed: \(LongTermFormat.value(needed, metric))/week")]
            if metric == .distanceTotal {
                facts.append(String(localized: "Only workouts with a distance count: from your phone, a watch or a file. A workout only the strap recorded has none."))
            }
            return facts
        case .best?:
            return [String(localized: "Your longest in the last 12 weeks: \(bestLast12Weeks.map { LongTermFormat.value($0, .longestDistance) } ?? "–")")]
        case .target?:
            var facts: [String] = []
            if metric == .vo2max {
                facts.append(currentLevel == nil ? String(localized: "In ml/kg/min. No reading yet: set the start yourself.")
                                                 : String(localized: "In ml/kg/min, from your recent readings."))
            } else if metric == .restingHr {
                facts.append(String(localized: "Measured as the average of your last 28 nights. The goal counts as reached once that average holds at the target."))
            } else if metric != .weight {
                facts.append(currentLevel == nil ? String(localized: "No reading yet: set the start yourself.")
                                                 : String(localized: "Start from your recent readings."))
            }
            return facts
        case .maintain?:
            return [String(localized: "On track when four in five weigh-ins of the last four weeks are inside the band.")]
        case .average?:
            let last = metric == .paceAverage ? String(localized: "Your pace over the last 8 weeks")
                                              : String(localized: "Your last 28 days")
            var facts = ["\(last): \(currentLevel.map { LongTermFormat.value($0, metric) } ?? "–")"]
            if metric == .paceAverage {
                facts.append(String(localized: "Counts runs of 3 km or more: total time over total distance."))
            }
            return facts
        case .consistency?, nil:
            return []
        }
    }

    /// The longest distance asked for is one the wearer already ran or rode in the last twelve weeks.
    var managedLately: Bool { shape == .best && (bestLast12Weeks ?? -1) >= target }

    /// Under a goal reached by a date: how it goes without one.
    var noDateFact: String {
        String(localized: "Without a date the page shows your pace and when you reach the next mark.")
    }

    /// Under a weekly rhythm: what the wearer does lately, and how a goal without an end is judged.
    var rhythmFacts: [String] {
        guard let weeklyMetric else { return [] }
        var facts: [String] = []
        if weeklyMetric == .workouts {
            facts.append(String(localized: "Your average lately: \(LongTermFormat.number(recentSessionsPerWeek)) a week"))
        }
        if openEnded {
            facts.append(String(localized: "Judged over a rolling 12 weeks from the first week on: on track from 80 % of weeks kept."))
        }
        return facts
    }

    /// A goal measured by its weekly goal, or by none at all, says so instead of offering one.
    var weeklyInsteadOfControl: String? {
        guard let template else { return nil }
        if let weekly = template.id.weeklyMetric {
            return String(localized: "This goal is measured by its weekly goal: \(LongTermFormat.perWeek(target, weekly)). Each week you keep counts.")
        }
        if template.id == .sleepConsistency {
            return String(localized: "Regularity is judged night by night against the four nights before, so this goal needs no weekly goal.")
        }
        return nil
    }

    var weeklyControl: WeeklyControl? {
        guard let template else { return nil }
        func per(_ title: String, _ metric: PeriodMetric, step: Double = 1, _ range: ClosedRange<Double>) -> WeeklyControl {
            WeeklyControl(title: title, step: step, range: range, text: LongTermFormat.perWeek(weeklyTarget, metric))
        }
        switch template.id {
        case .distanceTotal: return per(String(localized: "This week"), .distance, 1...5_000)
        case .timeTotal: return per(String(localized: "This week"), .trainingMinutes, step: 10, 1...5_000)
        case .workoutsTotal: return per(String(localized: "This week"), .workouts, 1...5_000)
        case .stepsTotal: return per(String(localized: "Days of 8,000 steps"), .stepDays, 1...7)
        case .stepsAverage:
            return WeeklyControl(title: String(localized: "Step days"), step: 1, range: 1...7,
                                 text: String(localized: "\(LongTermFormat.number(weeklyTarget)) days from \(LongTermFormat.value(target, .stepsAverage)) steps"))
        case .longest, .event:
            return WeeklyControl(title: String(localized: "Per week"), step: 1, range: 1...300,
                                 text: LongTermFormat.value(weeklyTarget, .distanceTotal))
        case .weightLose, .weightMaintain:
            return WeeklyControl(title: weeklyChoice == .workouts ? String(localized: "Workouts") : String(localized: "Days of 8,000 steps"),
                                 step: 1, range: 1...7, text: LongTermFormat.number(weeklyTarget))
        case .weightGain, .leanMass:
            return hasLiftingLog ? per(String(localized: "Working sets"), .workingSets, step: 5, 5...300)
                                 : per(String(localized: "Workouts"), .workouts, 1...14)
        case .bodyFat, .waist: return per(String(localized: "Workouts"), .workouts, 1...14)
        case .vo2max, .restingHr, .sleepHeartRate:
            return per(String(localized: "Zone 2+ minutes"), .zoneMinutes, step: 10, 30...1_200)
        case .sleepAverage:
            return WeeklyControl(title: String(localized: "Nights"), step: 1, range: 1...7,
                                 text: String(localized: "\(LongTermFormat.number(weeklyTarget)) nights from \(LongTermFormat.hoursAndMinutes(max(5, target - 0.5)))"))
        case .hrvAverage, .recoveryAverage:
            return WeeklyControl(title: String(localized: "Nights"), step: 1, range: 1...7,
                                 text: String(localized: "\(LongTermFormat.number(weeklyTarget)) nights from \(LongTermFormat.hoursAndMinutes(7))"))
        case .paceAverage: return per(String(localized: "Runs"), .workouts, 1...14)
        default: return nil
        }
    }

    /// Under the weekly goal: why the week counts what it counts.
    var weeklyFact: String? {
        switch template?.id {
        case .distanceTotal?, .timeTotal?, .workoutsTotal?:
            return String(localized: "It follows the long-term goal: each new week gets what is still needed, never more than 10 % above your recent running weeks (20 % for other sports).")
        case .weightLose?, .weightMaintain?:
            return String(localized: "Weight swings a kilo or two within a week, so the week counts what you do, not the scale.")
        case .vo2max?, .restingHr?, .sleepHeartRate?:
            return String(localized: "Time in zone 2 and above is what moves aerobic fitness. The WHO suggests 150 minutes a week.")
        case .hrvAverage?, .recoveryAverage?:
            return String(localized: "Nothing moves HRV and recovery as reliably as enough sleep, so the week counts nights of 7 hours or more.")
        default: return nil
        }
    }

    /// The goal in one figure, as the last step shows it before saving.
    var previewValue: String {
        guard let template, let metric else { return "" }
        switch template.shape {
        case .best: return LongTermFormat.value(target, .longestDistance)
        case .consistency: return template.id.weeklyMetric.map { LongTermFormat.perWeek(target, $0) } ?? ""
        case .maintain: return String(localized: "\(LongTermFormat.value(target, metric)) ± \(LongTermFormat.value(band, metric))")
        case .sum, .target, .average: return LongTermFormat.value(target, metric)
        }
    }

    var previewCaption: String? {
        guard let template else { return nil }
        switch template.shape {
        case .sum: return String(localized: "by \(LongTermFormat.shortDate(endDate))")
        case .best, .target:
            if hasDate { return String(localized: "by \(LongTermFormat.shortDate(targetDate))") }
            return metric == .vo2max ? "ml/kg/min" : nil
        case .consistency: return LongTermFormat.dayBar(template.id.weeklyMetric ?? .workouts, threshold: threshold)
        case .average: return String(localized: "target, as a 28-day average")
        case .maintain: return nil
        }
    }
}
