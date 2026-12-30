import Foundation

extension GoalAction.Requirement {
    /// `label` in the reader's language. The English `label` stays for anything that is not UI; a
    /// composed English string cannot be looked up in the catalog afterwards, so each part is
    /// localized here with its own key.
    var displayLabel: String {
        switch self {
        case .steps(let minimum): return String(localized: "\(minimum.formatted()) steps")
        case .workout(let sports, let minutes):
            let activity = sports.isEmpty ? String(localized: "Any workout") : sports.joined(separator: ", ")
            return minutes.map { String(localized: "\(activity) · \($0) min") } ?? activity
        case .sleep(let hours):
            return String(localized: "\(hours.formatted(.number.precision(.fractionLength(0...1)))) h sleep")
        case .activeCalories(let minimum):
            return String(localized: "\(minimum.formatted()) kcal active (estimate)")
        // Nothing to say: ticking a box by hand is what a goal without a measure is.
        case .manual: return ""
        case .journal(let question, let wantsYes):
            let habit = JournalLabel.display(question)
            return wantsYes ? String(localized: "Ticks when you log yes: \(habit)")
                            : String(localized: "Ticks when you log no: \(habit)")
        }
    }
}

extension GoalActionOccurrence {
    /// The line under a daily goal: how far it has come today, or that it is done.
    var detailLine: String {
        if isCompleted {
            if case .manual = action.requirement { return String(localized: "Done") }
            return isAutomatic ? String(localized: "Done · \(action.requirement.displayLabel)")
                               : String(localized: "Ticked off · \(action.requirement.displayLabel)")
        }
        guard let measured, let target = measuredTarget else { return action.requirement.displayLabel }
        switch action.requirement {
        case .steps:
            return String(localized: "\(Int(measured.rounded()).formatted()) of \(Int(target.rounded()).formatted()) steps")
        case .sleep:
            let style = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...1))
            return String(localized: "\(measured.formatted(style)) of \(target.formatted(style)) h, last night")
        case .activeCalories:
            return String(localized: "≈ \(Int(measured.rounded()).formatted()) of \(Int(target.rounded()).formatted()) kcal active")
        case .workout:
            return String(localized: "\(Int(measured.rounded())) of \(Int(target.rounded())) min of training")
        case .manual, .journal:
            return action.requirement.displayLabel
        }
    }
}

extension GoalAction {
    /// How long a daily goal runs, and on which days: "Until 31 Dec · Mon, Wed · 5 days in a row". A goal that runs on
    /// every day says nothing; that is the normal case.
    func runsLine(today: String, streak: Int?) -> String {
        var parts: [String] = []
        if let endsOn {
            if endsOn == today {
                parts.append(String(localized: "Today only"))
            } else if let date = PeriodGoalTracker.date(endsOn, calendar: .autoupdatingCurrent) {
                parts.append(String(localized: "Until \(date.formatted(.dateTime.day().month(.abbreviated)))"))
            }
        }
        if endsOn != today, case .weekdays(let days) = schedule {
            let symbols = Calendar.autoupdatingCurrent.shortStandaloneWeekdaySymbols
            let names: [String] = days.compactMap { symbols.indices.contains($0 - 1) ? symbols[$0 - 1] : nil }
            parts.append(names.joined(separator: ", "))
        }
        if let streak, streak >= 2 { parts.append(String(localized: "\(streak) days in a row")) }
        return parts.joined(separator: " · ")
    }

    /// Where a daily goal stands today, then how long it runs. The target stands beside it and is not repeated; a goal
    /// not due today says so instead of a reading.
    func dailySubtitle(_ occurrence: GoalActionOccurrence?, today: String, streak: Int?) -> String {
        let state: String
        if let occurrence {
            if occurrence.isCompleted { state = String(localized: "Done today") }
            else if occurrence.measured != nil { state = occurrence.detailLine }
            else { state = String(localized: "Not done yet") }
        } else {
            state = String(localized: "Not due today")
        }
        let runs = runsLine(today: today, streak: streak)
        return runs.isEmpty ? state : "\(state) · \(runs)"
    }

    /// The short value beside a daily goal; the subtitle carries the detail.
    var rowValue: String {
        switch requirement {
        case .journal: return String(localized: "Journal")
        case .manual: return ""
        default: return requirement.displayLabel
        }
    }
}
