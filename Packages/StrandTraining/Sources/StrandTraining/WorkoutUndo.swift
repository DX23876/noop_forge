import Foundation

/// An exercise as it stood before it was removed or cut short, so one tap brings it back with its sets.
public struct WorkoutUndo: Codable, Equatable, Sendable {
    public let entry: NativeWorkoutExercise
    public let position: Int
    /// The partners of its superset: removing one of two members dissolves the group of the other.
    public let partners: [UUID]
}

public extension NativeWorkoutEngine {
    /// What `restore` needs; ask before the exercise is removed or its open sets are skipped.
    static func undoPoint(for exerciseId: UUID, in draft: WorkoutDraft) -> WorkoutUndo? {
        guard let index = draft.exercises.firstIndex(where: { $0.id == exerciseId }) else { return nil }
        let entry = draft.exercises[index]
        let partners = entry.supersetId.map { group in
            draft.exercises.filter { $0.supersetId == group && $0.id != exerciseId }.map(\.id)
        } ?? []
        return WorkoutUndo(entry: entry, position: index, partners: partners)
    }

    /// Puts the exercise back. Sets that are still there keep what was changed in them since.
    static func restore(_ undo: WorkoutUndo, in draft: inout WorkoutDraft) {
        var entry = undo.entry
        if let index = draft.exercises.firstIndex(where: { $0.id == entry.id }) {
            let present = draft.exercises[index]
            let known = Set(entry.sets.map(\.id))
            var sets = entry.sets.map { old in present.sets.first { $0.id == old.id } ?? old }
            sets += present.sets.filter { !known.contains($0.id) }
            for i in sets.indices {
                // Skipping can have cut a segment from its set: the link comes back with it.
                if let old = entry.sets.first(where: { $0.id == sets[i].id }) {
                    sets[i].parentSetId = old.parentSetId
                    sets[i].segmentIndex = old.segmentIndex
                }
                sets[i].index = i
            }
            draft.exercises[index].sets = sets
        } else {
            let partners = draft.exercises.indices.filter { undo.partners.contains(draft.exercises[$0].id) }
            if let group = entry.supersetId {
                // A partner that joined another group meanwhile stays there.
                let free = partners.filter { [nil, group].contains(draft.exercises[$0].supersetId) }
                for i in free { draft.exercises[i].supersetId = group }
                if free.isEmpty { entry.supersetId = nil }
            }
            draft.exercises.insert(entry, at: min(undo.position, draft.exercises.count))
        }
        draft.cursor = ActiveExerciseCursor(exerciseId: entry.id, setId: entry.sets.first { !$0.isCompleted }?.id, isAhead: true)
    }
}
