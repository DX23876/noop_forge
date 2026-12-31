import Foundation
import StrandTraining
import WhoopStore

/// How far the wearer is on each skill ladder, from the last two years of logged sets.
///
/// Analysis migration required: no. Read only.
public enum SkillLadderBook {
    static let days = 730

    public static func progress(_ store: WhoopStore, now: Int, timeZone: TimeZone) async -> [SkillLadders.Progress] {
        read(await LoggedReps.read(store, from: now - days * 86_400, to: now + 86_400), timeZone: timeZone)
    }

    static func read(_ sets: [LoggedReps], timeZone: TimeZone) -> [SkillLadders.Progress] {
        SkillLadder.allCases.map { ladder in
            let steps = ladder.steps
            let own = sets.compactMap { s -> SkillLadders.LoggedSet? in
                guard let id = s.id(where: { id in steps.contains { $0.holds(id) } }) else { return nil }
                return .init(exerciseId: id, day: WallClock.reading(s.startTs, timeZone: timeZone).day, reps: s.reps)
            }
            return SkillLadders.progress(ladder, sets: own)
        }
    }
}
