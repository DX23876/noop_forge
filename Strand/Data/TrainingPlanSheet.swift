import Foundation
import StrandTraining

/// The printable training plan as finished words: the week, then every routine with its exercises. The iPhone and the
/// Mac draw it with SwiftUI, Android on a PDF canvas, so both print the same plan.
///
/// Completed workouts, dates changed for one week and tracker identifiers are left out on purpose.
/// Analysis migration required: no.
struct TrainingPlanSheet: Encodable {
    struct Day: Encodable { let name: String, routines: String }

    struct Exercise: Encodable {
        let name: String, sets: String, rest: String
        let progression: String?, note: String?
    }

    struct Routine: Encodable {
        let id: UUID
        let title: String, count: String
        let notes: String?
        let exercises: [Exercise]
    }

    let title: String, generated: String, weekTitle: String
    let days: [Day]
    let routines: [Routine]
    /// Said in place of the routines when there are none.
    let empty: String?
    let footer: String

    init(plan: TrainingPlan, exercises: [TrainingExercise], generatedOn: String,
         weightUnit: TrainingWeightUnit = TrainingPreferences.weightUnit) {
        title = String(localized: "Training plan")
        generated = String(format: String(localized: "Generated %@"), generatedOn)
        weekTitle = String(localized: "WEEKLY SCHEDULE")
        let titles = Dictionary(plan.routines.map { ($0.id, $0.title) }, uniquingKeysWith: { first, _ in first })
        days = Self.weekdays(startingOn: plan.weekStartsOn).map { day in
            let names = (plan.schedule[day] ?? []).compactMap { titles[$0] }
            return Day(name: Self.name(of: day),
                       // Not "Rest": that key is the sleep score's name.
                       routines: names.isEmpty ? String(localized: "Rest day") : names.joined(separator: " + "))
        }
        let known = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        routines = plan.routines.map { routine in
            Routine(id: routine.id, title: routine.title, count: String(localized: "\(routine.exercises.count) exercises"),
                    notes: Self.text(routine.notes),
                    exercises: routine.exercises.map { Self.exercise($0, of: routine, known: known, unit: weightUnit) })
        }
        empty = plan.routines.isEmpty ? String(localized: "No routines in this plan yet.") : nil
        footer = String(localized: "Created locally by Forge. This plan contains no completed workouts or tracker identifiers.")
    }

    private static func exercise(_ planned: RoutineExercise, of routine: TrainingRoutine,
                                 known: [String: TrainingExercise], unit: TrainingWeightUnit) -> Exercise {
        let policy = (planned.progression ?? routine.defaultProgression).policy
        let progresses = policy != .off && !routine.excludeFromProgression
        return Exercise(name: known[planned.exerciseId].map { ExerciseNameText.title($0) } ?? planned.exerciseId,
                        sets: sets(planned, unit: unit),
                        rest: String(format: String(localized: "Rest %lld s"), Int64(planned.restSeconds)),
                        progression: progresses ? String(format: String(localized: "Progression: %@"), name(of: policy)) : nil,
                        note: text(planned.note))
    }

    private static func sets(_ planned: RoutineExercise, unit: TrainingWeightUnit) -> String {
        let work = planned.sets.filter { $0.phase == .work }
        let warmups = planned.sets.count - work.count
        var parts = [String(format: String(localized: "%lld work sets"), Int64(work.count))]
        if warmups > 0 { parts.append(String(format: String(localized: "%lld warm-up sets"), Int64(warmups))) }
        if let first = work.first, let low = first.repsMin {
            let high = first.repsMax ?? low
            let range = low == high ? "\(low)" : "\(low)–\(high)"
            parts.append(String(localized: "\(range) reps"))
        }
        if let weight = work.compactMap(\.targetWeightKg).first(where: { $0 > 0 }) {
            parts.append(TrainingPreferences.formattedWeight(weight, unit: unit))
        }
        if planned.supersetId != nil { parts.append(String(localized: "Superset")) }
        return parts.joined(separator: " · ")
    }

    private static func text(_ written: String?) -> String? {
        written.flatMap { $0.isEmpty ? nil : $0 }
    }

    private static func weekdays(startingOn start: TrainingWeekStart) -> [TrainingWeekday] {
        let mondayFirst = TrainingWeekday.allCases.sorted { $0.rawValue < $1.rawValue }
        guard start == .sunday, let sunday = mondayFirst.last else { return mondayFirst }
        return [sunday] + mondayFirst.dropLast()
    }

    private static func name(of day: TrainingWeekday) -> String {
        switch day {
        case .monday: return String(localized: "Monday")
        case .tuesday: return String(localized: "Tuesday")
        case .wednesday: return String(localized: "Wednesday")
        case .thursday: return String(localized: "Thursday")
        case .friday: return String(localized: "Friday")
        case .saturday: return String(localized: "Saturday")
        case .sunday: return String(localized: "Sunday")
        }
    }

    private static func name(of policy: ProgressionPolicy) -> String {
        switch policy {
        case .off: return String(localized: "Off")
        case .linear: return String(localized: "Linear")
        case .doubleProgression: return String(localized: "Double progression")
        case .tripleProgression: return String(localized: "Triple progression")
        case .trainingMax: return String(localized: "Training max")
        case .greyskullLP: return "Greyskull LP"
        case .time: return String(localized: "Time")
        }
    }
}
