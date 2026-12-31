import Foundation
import StrandCore

/// A daily goal as its editor holds it, and the way back into a `GoalAction`. Shared by `GoalActionEditorView` and the
/// Android core, so both phones store the same goal for the same choices.
struct GoalActionForm: Codable, Equatable {
    /// `steps`, `workout`, `sleep`, `calories` or `manual`.
    var kind = "steps"
    var title = ""
    var steps = 10_000
    var sleepHours: Double = 7.5
    var activeKcal = 500
    /// A sport from the wearer's workouts, "" for any.
    var workout = ""
    var hasMinimum = true
    var minimumMinutes = 20
    var daily = true
    var weekdays: [Int] = Array(1...7)
    var goalIds: [String] = []
    /// `DailyGoalSlot.Runs`; `endsOn` is the last day while it runs until a date.
    var runs = "ongoing"
    var endsOn: String?
    var showsAsRing = true
    var fromJournal = false
    var journalQuestion = ""
    var journalWantsYes = true

    init() {}

    init(_ action: GoalAction, today: String) {
        title = action.title
        goalIds = action.goalIds.map(\.uuidString)
        switch action.requirement {
        case .steps(let minimum): kind = "steps"; steps = minimum
        case .sleep(let hours): kind = "sleep"; sleepHours = hours
        case .activeCalories(let minimum): kind = "calories"; activeKcal = minimum
        case .manual: kind = "manual"
        case .journal(let question, let wantsYes):
            kind = "manual"; fromJournal = true
            journalQuestion = JournalAnswers.stableKey(question); journalWantsYes = wantsYes
        case .workout(let sports, let minutes):
            kind = "workout"; workout = sports.joined(separator: ", ")
            hasMinimum = minutes != nil; minimumMinutes = minutes ?? 20
        }
        if case .weekdays(let values) = action.schedule { daily = false; weekdays = values }
        showsAsRing = action.showsAsRing != false
        if let last = action.endsOn {
            runs = last == today ? "todayOnly" : "untilDate"
            endsOn = last
        }
    }

    var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (daily || !weekdays.isEmpty)
            && !(kind == "manual" && fromJournal && journalQuestion.isEmpty)
    }

    /// What `GoalAttributionSuggester` reads to propose the goals this one serves.
    var suggestionText: String { kind == "workout" ? workout : (kind == "steps" ? "steps walking" : title) }

    var requirement: GoalAction.Requirement {
        switch kind {
        case "sleep": return .sleep(minimumHours: sleepHours)
        case "calories": return .activeCalories(minimum: activeKcal)
        case "workout":
            let sports: [String] = workout.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            return .workout(sports: sports, minimumMinutes: hasMinimum ? minimumMinutes : nil)
        case "manual":
            return fromJournal && !journalQuestion.isEmpty
                ? .journal(question: journalQuestion, wantsYes: journalWantsYes) : .manual
        default: return .steps(minimum: steps)
        }
    }

    /// The goal to store: `existing` keeps its id, its first day and whether it is on.
    func action(existing: GoalAction?, activeGoals: [CoachGoal], today: String, now: Date = Date()) -> GoalAction {
        let last: String?
        switch runs {
        case "untilDate": last = endsOn
        case "todayOnly": last = today
        default: last = nil
        }
        let chosen = Set(goalIds)
        let ring: Bool? = showsAsRing ? existing?.showsAsRing.flatMap { $0 ? true : nil } : false
        return GoalAction(id: existing?.id ?? UUID(), title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                          requirement: requirement, schedule: daily ? .daily : .weekdays(weekdays.sorted()),
                          goalIds: activeGoals.map(\.id).filter { chosen.contains($0.uuidString) },
                          isActive: existing?.isActive ?? true, createdAt: existing?.createdAt ?? now,
                          endsOn: last, showsAsRing: ring)
    }

    /// The sports in the wearer's recorded workouts, most frequent first, with the one already set in front.
    static func sportChoices(_ sports: [String], chosen: String) -> [String] {
        var counts: [String: Int] = [:]
        for sport in sports where !sport.isEmpty { counts[sport, default: 0] += 1 }
        var names: [String] = counts.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.map(\.key)
        if !chosen.isEmpty && !names.contains(chosen) { names.insert(chosen, at: 0) }
        return Array(names.prefix(15))
    }
}
