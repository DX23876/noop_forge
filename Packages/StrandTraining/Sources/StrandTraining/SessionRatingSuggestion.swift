import Foundation

/// The session's rating as its sets already tell it, so nobody who rated the sets is asked the same thing again.
///
/// The rating of a set drives the next weight, the rating of the session drives strain and Training Load: two uses, one
/// feeling. When at least half of the finished working sets carry a rating, the finish page opens with their mean, whole
/// steps, for the wearer to confirm or change. Fewer say too little about the whole, and nothing is suggested. It is never
/// stored unseen.
///
/// Analysis migration required: no.
public enum SessionRatingSuggestion {
    public static func rpe(for draft: WorkoutDraft) -> Double? {
        let sets = draft.exercises.flatMap(\.sets).filter { $0.phase == .work && $0.isCompleted }
        let rated = sets.compactMap { $0.effort?.converted(to: .rpe)?.value }
        guard !rated.isEmpty, rated.count * 2 >= sets.count else { return nil }
        return min(10, max(1, (rated.reduce(0, +) / Double(rated.count)).rounded()))
    }
}
