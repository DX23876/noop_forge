import Foundation
import WhoopStore

// MARK: - What the wearer said about their own training, as the coach reads it
//
// Two answers NOOP asks for and stores, which the coach could not read before: how hard a whole session felt
// (session RPE, 1 to 10, `trainingSessionRating`) and how a muscle feels now (0 fresh to 3 still wrecked,
// `muscleRecoveryFeedback`). Both are the wearer's own words, not a derived value, so the coach quotes them as
// such and never re-scores them. Pure: the app reads the rows and passes them in.

public enum CoachSelfReports {

    /// One whole-session rating, as stored: the workout start it belongs to, the rating and when it was given.
    public struct SessionRating: Equatable, Sendable {
        public let startTs: Int
        public let rpe: Double
        public let ratedAtTs: Int?

        public init(startTs: Int, rpe: Double, ratedAtTs: Int?) {
            self.startTs = startTs
            self.rpe = rpe
            self.ratedAtTs = ratedAtTs
        }
    }

    /// How far a rating's start may sit from a workout's start and still belong to it. A rating is stored against
    /// the start the rating card saw; a later merge of two sources can move the listed start by a minute or two.
    public static let ratingMatchToleranceS = 180

    /// The wearer's rating of the workout that started at `workoutStartTs`, or nil. An exact start wins; otherwise
    /// the nearest rating within `ratingMatchToleranceS`; between equals, the one given last.
    public static func rating(forWorkoutStart workoutStartTs: Int, in ratings: [SessionRating]) -> SessionRating? {
        let near = ratings.filter {
            $0.rpe.isFinite && abs($0.startTs - workoutStartTs) <= ratingMatchToleranceS
        }
        return near.min { left, right in
            let l = abs(left.startTs - workoutStartTs), r = abs(right.startTs - workoutStartTs)
            if l != r { return l < r }
            return (left.ratedAtTs ?? left.startTs) > (right.ratedAtTs ?? right.startTs)
        }
    }

    /// The rating as the workout line quotes it.
    public static func ratingPhrase(_ rating: SessionRating) -> String {
        let value = rating.rpe.rounded() == rating.rpe ? String(Int(rating.rpe)) : String(format: "%.1f", rating.rpe)
        return "the user rated it \(value)/10"
    }

    /// The feeling scale's words, in the order the app stores them.
    public static func feelingWord(_ feeling: Int) -> String? {
        switch feeling {
        case 0: return "fresh"
        case 1: return "slightly tired"
        case 2: return "clearly tired"
        case 3: return "still wrecked"
        default: return nil
        }
    }

    /// A muscle group's name in plain English ("upper back" for `upper_back`).
    public static func muscleName(_ group: HevyMuscleGroup) -> String {
        group.rawValue.replacingOccurrences(of: "_", with: " ")
    }

    /// The latest answer per muscle within `windowDays` before `now`, freshest first, as one line each:
    /// "chest: clearly tired (2 days ago)". Answers with an unknown feeling, or for `other`, are skipped; ties on
    /// time keep the later row, the order the store returns answers in.
    public static func muscleFeelLines(_ answers: [MuscleRecoveryFeedback], now: Int, windowDays: Int = 14) -> [String] {
        let from = now - max(1, windowDays) * 86_400
        var latest: [HevyMuscleGroup: MuscleRecoveryFeedback] = [:]
        for answer in answers where answer.ts >= from && answer.ts <= now && answer.muscleGroup != .other {
            guard feelingWord(answer.feeling) != nil else { continue }
            if let held = latest[answer.muscleGroup], held.ts > answer.ts { continue }
            latest[answer.muscleGroup] = answer
        }
        return latest.values
            .sorted { left, right in
                left.ts == right.ts ? muscleName(left.muscleGroup) < muscleName(right.muscleGroup) : left.ts > right.ts
            }
            .compactMap { answer in
                guard let word = feelingWord(answer.feeling) else { return nil }
                let days = max(0, (now - answer.ts) / 86_400)
                let ago = days == 0 ? "today" : (days == 1 ? "1 day ago" : "\(days) days ago")
                return "\(muscleName(answer.muscleGroup)): \(word) (\(ago))"
            }
    }

    /// The block the strength history carries, or nil when the wearer gave no answer in the window.
    public static func muscleFeelBlock(_ answers: [MuscleRecoveryFeedback], now: Int, windowDays: Int = 14) -> String? {
        let lines = muscleFeelLines(answers, now: now, windowDays: windowDays)
        guard !lines.isEmpty else { return nil }
        return (["HOW THE USER SAID THEIR MUSCLES FEEL (their own answers, latest per muscle, last \(windowDays) days; "
                 + "0 fresh to 3 still wrecked; quote them as the user's words, never re-score them):"]
                + lines.map { "  • " + $0 })
            .joined(separator: "\n")
    }
}
