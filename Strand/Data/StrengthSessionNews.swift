import Foundation
import StrandAnalytics
import StrandTraining
import WhoopStore

/// What a finished strength session brought against the log before it, worded: the records, how each exercise moved and
/// whether today's numbers could become the routine's next targets. Shared by the iPhone's summary and the Android core.
///
/// Analysis migration required: no.
struct StrengthSessionNews: Encodable, Sendable {
    struct Row: Encodable, Sendable { let title: String, text: String }

    let records: [Row]
    let changes: [Row]
    /// The question about the routine's targets; nil when nothing differs or the session is not the one to take them from.
    let targets: String?

    static func record(_ record: StrengthSessionHighlights.Record, unit: TrainingWeightUnit) -> String {
        let value = TrainingPreferences.formattedWeight(record.valueKg, unit: unit)
        let previous = TrainingPreferences.formattedWeight(record.previousKg, unit: unit)
        switch record.kind {
        case .estimatedOneRepMax: return String(localized: "New estimated 1RM: \(value), previously \(previous)")
        case .heaviestSet: return String(localized: "New heaviest set: \(value), previously \(previous)")
        }
    }

    static func change(_ change: StrengthSessionHighlights.Change, unit: TrainingWeightUnit) -> String {
        var parts: [String] = []
        if let delta = change.deltaKg { parts.append(TrainingPreferences.formattedWeight(delta, unit: unit, signed: true)) }
        if let reps = change.deltaReps {
            parts.append(String(localized: "\(reps.formatted(.number.sign(strategy: .always()))) reps"))
        }
        let date = Date(timeIntervalSince1970: TimeInterval(change.previousTs)).formatted(date: .abbreviated, time: .omitted)
        return String(localized: "\(parts.joined(separator: " · ")) versus \(date)")
    }

    static func targets(_ update: RoutineTargetUpdate, name: (String) -> String) -> String {
        let names = update.exerciseIds.map(name).formatted(.list(type: .and))
        return String(localized: "Today's weights or repetitions differ from your routine for \(names). Save them as the targets for your next session?")
    }
}

extension StrengthRound {
    /// The news of a stored session. Nil when it is not in the store.
    static func news(store: WhoopStore, workoutId: UUID, history: ResolvedStrengthHistory, now: Date = Date()) async -> StrengthSessionNews? {
        guard let (workout, all) = await session(store: store, id: workoutId) else { return nil }
        let exercises = (try? await store.trainingExercises()) ?? []
        let library = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let performance = TrainingPerformanceHistory(native: all, resolved: history, exercises: exercises)
        let found = StrengthSessionHighlights.make(workout: workout, exercises: library, history: performance)
        let update = await targetUpdate(store: store, workout: workout, all: all, now: now)
        let unit = TrainingPreferences.weightUnit
        return StrengthSessionNews(
            records: found.records.map { .init(title: $0.exerciseTitle, text: StrengthSessionNews.record($0, unit: unit)) },
            changes: found.changes.map { .init(title: $0.exerciseTitle, text: StrengthSessionNews.change($0, unit: unit)) },
            targets: update.isEmpty ? nil : StrengthSessionNews.targets(update) { StrengthRoundText.exercise($0, in: library) })
    }

    /// Takes the session's numbers into its routines. The record that takes them back, nil when nothing changed.
    static func applyTargets(store: WhoopStore, workoutId: UUID, now: Date = Date()) async -> UUID? {
        guard let (workout, all) = await session(store: store, id: workoutId) else { return nil }
        let update = await targetUpdate(store: store, workout: workout, all: all, now: now)
        guard !update.isEmpty else { return nil }
        let ids = Set(update.routines.map(\.id))
        let before = ((try? await store.trainingRoutines()) ?? []).filter { ids.contains($0.id) }
        let change = TrainingChange(at: Int(now.timeIntervalSince1970), source: .workout, routinesBefore: before,
                                    routinesAfter: update.routines)
        return (try? await store.applyTrainingChange(change)) == nil ? nil : change.id
    }

    /// Only the newest session of a routine and only within a day of it: an older page must not write old numbers over a
    /// routine that has moved on. The routines a Studio plan writes itself are left alone.
    private static func targetUpdate(store: WhoopStore, workout: NativeWorkout, all: [NativeWorkout], now: Date) async -> RoutineTargetUpdate {
        let none = RoutineTargetUpdate.make(workout: workout, routines: [], now: 0)
        let at = Int(now.timeIntervalSince1970)
        guard at - workout.startedAt < 86_400 else { return none }
        let later = Set(all.filter { $0.startedAt > workout.startedAt }.flatMap(\.routineIds))
        let own = await ownRoutines(store: store, workout: workout).routines
        return .make(workout: workout, routines: own.filter { !later.contains($0.id) }, now: at)
    }
}
