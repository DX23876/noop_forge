import StrandCore
import WhoopStore

extension Repository {
    /// The laps counted on a running track during this workout, in order. They stand under the workout as it was recorded, or under
    /// its new start once it was corrected.
    func trackLaps(of recordings: [CompletedWorkoutRecording], row: WorkoutRow) async -> [StoredWorkoutLap] {
        guard !recordings.isEmpty, let store = await storeHandle() else { return [] }
        var all: [StoredWorkoutLap] = [], seen = Set<WorkoutKey>()
        let keys = recordings.flatMap { r in [r.row, row].map { WorkoutKey(deviceId: r.deviceId, startTs: $0.startTs, sport: $0.sport) } }
        for key in keys where seen.insert(key).inserted {
            all += ((try? await store.workoutLaps(key: key)) ?? []).filter { $0.kind == IntervalLibrary.trackLap }
        }
        return all
    }
}
