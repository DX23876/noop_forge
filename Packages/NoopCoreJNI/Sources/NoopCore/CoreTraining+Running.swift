import Foundation
import StrandCore
import StrandTraining
import WhoopStore

/// One strength workout at a time (Apple: `ActiveSessionController`). Every Android start goes through `start`, which
/// answers with the running workout instead of replacing it, and the workout nobody finished is settled here.
///
/// Analysis migration required: no.
extension CoreTraining {
    /// The workout in the way of a start, or the one found unfinished.
    public struct RunningWorkout: Encodable, Equatable, Sendable {
        public let id: String
        public let title: String
        public let startedAt: Int
        public let doneSets: Int
        /// Saving can keep something. False for a workout without a completed set: only going on or dropping it is left.
        public let holdsWork: Bool
        /// Untouched for longer than `ForgottenWorkout.afterSeconds`; saving ends it at its last change.
        public let forgotten: Bool
        /// Why the chosen way out of it did not work (`FinishOutcome`), nil when nothing was tried.
        public var problem: String?

        init(_ draft: WorkoutDraft, now: Int, problem: String? = nil) {
            id = draft.id.uuidString
            title = draft.title
            startedAt = draft.startedAt
            doneSets = NativeWorkoutEngine.completionValidation(for: draft).completedSetCount
            holdsWork = ForgottenWorkout.holdsWork(draft)
            forgotten = ForgottenWorkout.isForgotten(draft, now: now)
            self.problem = problem
        }
    }

    public enum StartResult: Sendable {
        case started(WorkoutDraft)
        case running(RunningWorkout)
        case notStored
    }

    /// What the wearer chose for the workout in the way, and which one they were asked about.
    public struct RunningAnswer: Sendable {
        public enum Choice: String, Sendable { case save, discard }
        public let choice: Choice
        public let id: String

        public init(choice: Choice, id: String) {
            self.choice = choice
            self.id = id
        }
    }

    /// Starts a strength session from the routines with `routineIds` (none: a freestyle session). While a workout is
    /// unfinished it starts nothing and names that one, unless `answer` says what becomes of exactly that workout.
    public static func start(reader: StoreReader, routineIds: [String], dismissedWorkoutSpans: [String],
                             answer: RunningAnswer? = nil, now: Date = Date()) async -> StartResult {
        let store = reader.store
        let nowTs = Int(now.timeIntervalSince1970)
        // One forgotten without a completed set holds nothing and goes first.
        _ = await forgotten(store: store, now: now)
        let running: WorkoutDraft?
        // A read that fails says nothing about a running workout, so nothing is started over it.
        do { running = try await store.workoutDraft() } catch { return .notStored }
        if let running {
            guard let answer, answer.id == running.id.uuidString else {
                return .running(RunningWorkout(running, now: nowTs))
            }
            switch answer.choice {
            case .save:
                let saved = await finishDraft(store: store, sessionRPE: nil, now: now,
                                              endTs: ForgottenWorkout.endTs(of: running, now: nowTs))
                guard saved.outcome == .saved else {
                    return .running(RunningWorkout(running, now: nowTs, problem: saved.outcome.rawValue))
                }
            case .discard:
                guard await discardDraft(store: store, id: answer.id) else {
                    return .running(RunningWorkout(running, now: nowTs, problem: FinishOutcome.notStored.rawValue))
                }
            }
        }
        await prepare(store: store)
        let (routines, context) = await startContext(reader: reader, routineIds: routineIds,
                                                     dismissedWorkoutSpans: dismissedWorkoutSpans)
        let draft = StrengthDraftBuilder.draft(routines: routines, tracker: nil, context: context, date: now)
        do {
            try await store.saveWorkoutDraft(draft)
            return .started(draft)
        } catch {
            // Another start may have been faster while the routine was read: name it.
            if let other = (try? await store.workoutDraft()) ?? nil { return .running(RunningWorkout(other, now: nowTs)) }
            return .notStored
        }
    }

    // MARK: The workout nobody finished

    /// The unfinished workout to ask about when the app comes to the front, nil when there is none. One without a
    /// completed set holds nothing to keep and is dropped without a question, as on the iPhone.
    public static func forgotten(store: WhoopStore, now: Date = Date()) async -> RunningWorkout? {
        let nowTs = Int(now.timeIntervalSince1970)
        guard let draft = (try? await store.workoutDraft()) ?? nil,
              ForgottenWorkout.isForgotten(draft, now: nowTs) else { return nil }
        guard ForgottenWorkout.holdsWork(draft) else {
            _ = await discardDraft(store: store, id: draft.id.uuidString)
            return nil
        }
        return RunningWorkout(draft, now: nowTs)
    }

    public enum ForgottenChoice: String, Sendable { case save, resume, discard }

    /// Settles the forgotten workout with `id`: saved with its last change as the end, opened again, or dropped.
    public static func settleForgotten(store: WhoopStore, id: String, choice: ForgottenChoice,
                                       now: Date = Date()) async -> FinishResult {
        guard var draft = (try? await store.workoutDraft()) ?? nil, draft.id.uuidString == id else {
            return FinishResult(workout: nil, outcome: .noDraft)
        }
        let nowTs = Int(now.timeIntervalSince1970)
        switch choice {
        case .save:
            return await finishDraft(store: store, sessionRPE: nil, now: now,
                                     endTs: ForgottenWorkout.lastActivity(of: draft, now: nowTs))
        case .resume:
            // Going on is a change: without it the same question came back at the next return to the app.
            draft.updatedAt = max(draft.updatedAt + 1, nowTs)
            let kept = (try? await store.saveWorkoutDraft(draft)) != nil
            return FinishResult(workout: nil, outcome: kept ? .saved : .notStored)
        case .discard:
            let gone = await discardDraft(store: store, id: id)
            return FinishResult(workout: nil, outcome: gone ? .saved : .notStored)
        }
    }
}
