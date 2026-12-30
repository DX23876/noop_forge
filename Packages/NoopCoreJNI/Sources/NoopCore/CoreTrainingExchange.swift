import Foundation
import StrandCore
import StrandTraining
import WhoopStore

/// Sharing, printing and reading a training plan file, and the FitNotes or Strong history, for Android.
///
/// Analysis migration required: no.
actor CoreTrainingExchange {
    static let shared = CoreTrainingExchange()

    struct HistoryPreview: Encodable {
        let token: String
        let workouts: Int, exercises: Int, sets: Int, mapped: Int, skipped: Int
        /// The unit's symbol when the file names none, nil when it does.
        let assumedUnit: String?
    }

    private var token = ""
    private var prepared: TrainingHistoryImport?
    private var owner: ObjectIdentifier?

    static func planFile(store: WhoopStore, weekStartsOn: TrainingWeekStart) async throws -> String {
        let plan = try await store.trainingPlan(weekStartsOn: weekStartsOn)
        _ = try await CoreTrainingLibrary.catalog(store: store)
        let data = try TrainingPlanArchive(plan: plan, exercises: try await store.trainingExercises()).encoded()
        return String(decoding: data, as: UTF8.self)
    }

    static func planSheet(store: WhoopStore, weekStartsOn: TrainingWeekStart, generatedOn: String) async throws -> TrainingPlanSheet {
        _ = try await CoreTrainingLibrary.catalog(store: store)
        return TrainingPlanSheet(plan: try await store.trainingPlan(weekStartsOn: weekStartsOn),
                                 exercises: try await store.trainingExercises(), generatedOn: generatedOn)
    }

    /// "ok", "openGym" for a file the routine review takes, "notSaved" for a good plan the store refused, "invalid" for anything else.
    static func importPlan(store: WhoopStore, data: Data) async -> String {
        if (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["opengym_plan"] != nil { return "openGym" }
        guard let archive = try? TrainingPlanArchive.decode(data) else { return "invalid" }
        let merged: Void? = try? await store.mergeTrainingPlan(archive, nowTs: Int(Date().timeIntervalSince1970))
        return merged == nil ? "notSaved" : "ok"
    }

    func previewHistory(store: WhoopStore, data: Data) async throws -> HistoryPreview {
        _ = try await CoreTrainingLibrary.catalog(store: store)
        let known = try await store.trainingExercises()
        let unit = TrainingPreferences.weightUnit
        let result = try TrainingCSVImporter.parse(data, existingExercises: known, unlabelledPounds: unit == .pounds)
        let definitions = Dictionary((known + result.exercises).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let entries = result.workouts.flatMap(\.exercises)
        let used = Set(entries.map(\.exerciseId))
        let mapped = used.filter { id in definitions[id].map { TrainingMuscleProjection.anatomy(for: $0) != nil } ?? false }
        token = UUID().uuidString; prepared = result; owner = ObjectIdentifier(store)
        return HistoryPreview(token: token, workouts: result.workouts.count, exercises: used.count,
                              sets: entries.reduce(0) { $0 + $1.sets.count }, mapped: mapped.count,
                              skipped: result.skippedRows, assumedUnit: result.weightUnitAssumed ? unit.symbol : nil)
    }

    /// The first imported workout's start, from which the stored energy days are priced again; nil when nothing was stored.
    func importHistory(store: WhoopStore, token requested: String) async -> Int? {
        guard requested == token, owner == ObjectIdentifier(store), let result = prepared,
              let earliest = result.workouts.map(\.startedAt).min() else { return nil }
        do {
            try await store.upsertTrainingExercises(result.exercises, nowTs: Int(Date().timeIntervalSince1970))
            try await store.upsertNativeWorkouts(result.workouts)
        } catch { return nil }
        prepared = nil; token = ""; owner = nil
        return Int(earliest)
    }
}
