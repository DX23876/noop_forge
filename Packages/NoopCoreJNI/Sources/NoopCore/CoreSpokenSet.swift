import Foundation
import StrandCore
import StrandTraining
import WhoopStore

extension CoreTraining {
    /// The row a spoken set went into; `error` when the workout is gone, or the store refused it.
    struct SpokenSaved: Encodable { var exercise: String?; var set: String?; var isNew = false; var error: String? }

    /// Puts a confirmed proposal into the open workout (`NativeWorkoutEngine.write`), as the iPhone's logger does
    /// (`NativeWorkoutSessionModel.logSpoken`). An exercise that is not in it is added the way the page adds one.
    ///
    /// Analysis migration required: no.
    static func saveSpoken(store: WhoopStore, args: [String: Any], reader: StoreReader?, dismissedWorkoutSpans: [String],
                           now: Int = Int(Date().timeIntervalSince1970)) async -> SpokenSaved {
        guard let proposal = CoreMath.decode(SpokenSet.Proposal.self, args["proposal"]), proposal.isComplete, let id = proposal.exercise?.id else { return .init(error: "args") }
        do {
            guard var draft = try await store.workoutDraft() else { return .init(error: "draft") }
            if proposal.kind == .newSet, !draft.exercises.contains(where: { $0.exerciseId == id }) {
                guard let added = await changeDraft(store: store, args: ["change": "addExercise", "exerciseId": id], reader: reader,
                                                    dismissedWorkoutSpans: dismissedWorkoutSpans) else { return .init(error: "store") }
                draft = added
            }
            let definition = try await store.trainingExercises().first { $0.id == id }
            guard let at = NativeWorkoutEngine.write(proposal, near: (args["entry"] as? String).flatMap(UUID.init(uuidString:)), definition: definition, in: &draft) else {
                return .init(error: "args")
            }
            let isNew = proposal.kind == .newSet, entry = draft.exercises[at.exercise]
            if isNew {
                draft.exercises[at.exercise].sets[at.set].isCompleted = true
                draft.cursor = .init(exerciseId: entry.id, setId: draft.exercises[at.exercise].sets.first { !$0.isCompleted }?.id)
            }
            draft.updatedAt = max(draft.updatedAt + 1, now)
            try await store.saveWorkoutDraft(draft)
            return .init(exercise: entry.id.uuidString, set: entry.sets[at.set].id.uuidString, isNew: isNew)
        } catch { return .init(error: "store") }
    }
}
