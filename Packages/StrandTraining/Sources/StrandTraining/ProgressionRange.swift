import Foundation

/// The repetitions a progression works with are those the exercise is planned with.
///
/// A routine has one default range (6 to 10) while its exercises are planned one by one: a lateral raise of 12 to 15 that had reached
/// 15 was sent back to 6 repetitions, and a bench press planned for 4 to 6 counted as missed three times and went into a deload.
public extension ProgressionConfiguration {
    /// This configuration with the range of `sets`. A range somebody chose for this exercise alone (different from the
    /// routine's) stays, and so does the default where the sets name no repetitions.
    func forSets(_ sets: [RoutineSetPlan], routineDefault: ProgressionConfiguration) -> ProgressionConfiguration {
        guard policy != .trainingMax, repsMin == routineDefault.repsMin, repsMax == routineDefault.repsMax,
              let range = Self.range(of: sets) else { return self }
        var out = self
        out.repsMin = range.lowerBound
        out.repsMax = range.upperBound
        return out
    }

    /// The range of the working sets. With different ones it is that of the fewest repetitions, which the engine reasons about.
    static func range(of sets: [RoutineSetPlan]) -> ClosedRange<Int>? {
        sets.filter { $0.phase == .work }.compactMap { set -> ClosedRange<Int>? in
            guard let low = set.repsMin ?? set.repsMax, low > 0 else { return nil }
            return low...max(low, set.repsMax ?? low)
        }.min { ($0.lowerBound, $0.upperBound) < ($1.lowerBound, $1.upperBound) }
    }

    /// What each set of a session had to reach: its own planned minimum, else this configuration's.
    func targets(for sets: [RoutineSetPlan], count: Int) -> [Int] {
        let planned = sets.filter { $0.phase == .work }.map { $0.repsMin ?? $0.repsMax }
        return (0..<max(0, count)).map { i in
            planned.indices.contains(i) ? (Self.range(of: sets) == repsMin...repsMax ? planned[i] ?? repsMin : repsMin) : repsMin
        }
    }
}

public extension TrainingRoutine {
    /// Whether the routine's own range moves anything: some exercise has neither a range in its sets nor one of its own.
    var usesDefaultRepRange: Bool {
        exercises.isEmpty || exercises.contains { ProgressionConfiguration.range(of: $0.sets) == nil && $0.progression == nil }
    }
}
