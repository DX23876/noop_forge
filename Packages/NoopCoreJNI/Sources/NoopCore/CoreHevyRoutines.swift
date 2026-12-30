import Foundation
import StrandCore
import StrandTraining
import WhoopStore

/// Routines from Hevy or an OpenGym plan file. Keeps the reviewed plan stable between preview and the wearer's
/// explicit selection.
actor CoreHevyRoutines {
    static let shared = CoreHevyRoutines()
    /// `imported`: an earlier import made it, so importing again updates it. `weekdays`: the source's days, Monday is 1.
    struct Choice: Encodable { let id: String, title: String; let exercises: [String]; let imported: Bool; let weekdays: [Int] }
    struct Preview: Encodable { let token: String; let routines: [Choice]; let newExercises: [String]; let skippedExercises: Int }
    private var token: String = ""
    private var prepared: TrainingRoutineImport?
    private var generation = 0
    private var owner: ObjectIdentifier?

    /// `file`: an OpenGym plan file; without one, the stored Hevy routines.
    func preview(store: WhoopStore, restSeconds: Int = 120, file: Data? = nil) async throws -> Preview {
        let version = generation
        _ = try await CoreTrainingLibrary.catalog(store: store)
        let exercises = try await store.trainingExercises()
        let rest = min(600, max(0, restSeconds)), imported: TrainingRoutineImport
        if let file {
            imported = try OpenGymPlanImporter.parse(file, existingExercises: exercises, defaultRestSeconds: rest)
        } else {
            imported = try await HevyRoutinePreparation.read(store: store, exercises: exercises, defaultRestSeconds: rest)
        }
        let known = Set(try await store.trainingRoutines().map(\.id))
        let titles = Dictionary((exercises + imported.newExercises).map { ($0.id, $0.title) }, uniquingKeysWith: { first, _ in first })
        guard version == generation else { throw HevyImportError.busy }
        token = UUID().uuidString; prepared = imported; owner = ObjectIdentifier(store)
        return Preview(token: token, routines: imported.routines.map {
            Choice(id: $0.id.uuidString, title: $0.title, exercises: $0.exercises.compactMap { titles[$0.exerciseId] },
                   imported: known.contains($0.id), weekdays: Self.weekdays(of: $0.id, in: imported.schedule))
        }, newExercises: imported.newExercises.map(\.title), skippedExercises: imported.skippedExercises)
    }

    private static func weekdays(of id: UUID, in schedule: [TrainingWeekday: [UUID]]) -> [Int] {
        schedule.filter { $0.value.contains(id) }.map(\.key.rawValue).sorted()
    }

    func invalidate() { generation += 1; prepared = nil; token = ""; owner = nil }

    func accept(store: WhoopStore, token requested: String, ids: [String], schedule: Bool = false) async throws -> Bool {
        guard requested == token, owner == ObjectIdentifier(store), let imported = prepared else { return false }
        let selected = Set(ids.compactMap(UUID.init(uuidString:)))
        guard !selected.isEmpty, selected.count == Set(ids).count,
              selected.isSubset(of: Set(imported.routines.map(\.id))) else { return false }
        let archive = imported.keeping(selected).archive(includingSchedule: schedule, weekStartsOn: .monday)
        prepared = nil; token = ""; owner = nil
        try await store.mergeTrainingPlan(archive, nowTs: Int(Date().timeIntervalSince1970))
        return true
    }
}
