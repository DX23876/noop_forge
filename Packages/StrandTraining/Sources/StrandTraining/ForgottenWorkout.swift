import Foundation

/// A strength workout nobody finished: when it counts as forgotten and when it then ended. The iPhone, the watch and
/// Android ask with this one rule.
///
/// Analysis migration required: no.
public enum ForgottenWorkout {
    /// Time since the last change after which an unfinished workout is asked about instead of silently reopened.
    public static let afterSeconds = 4 * 3_600

    /// The last thing done in it. `updatedAt` is a revision kept at or above the wall clock on every edit, so it is
    /// the time of the latest change.
    public static func lastActivity(of draft: WorkoutDraft, now: Int) -> Int {
        max(draft.startedAt, min(draft.updatedAt, now))
    }

    /// A workout entered after the fact is never forgotten: it has its end already.
    public static func isForgotten(_ draft: WorkoutDraft, now: Int) -> Bool {
        draft.plannedEndTs == nil && now - lastActivity(of: draft, now: now) > afterSeconds
    }

    /// Whether saving could keep anything: the predicate `NativeWorkoutEngine.complete` itself decides on, so no
    /// question ever offers a Save that cannot work.
    public static func holdsWork(_ draft: WorkoutDraft) -> Bool {
        NativeWorkoutEngine.completionValidation(for: draft).canComplete
    }

    /// When saving it now ends it: a forgotten one at its last change, a running one now.
    public static func endTs(of draft: WorkoutDraft, now: Int) -> Int {
        isForgotten(draft, now: now) ? lastActivity(of: draft, now: now) : now
    }
}
