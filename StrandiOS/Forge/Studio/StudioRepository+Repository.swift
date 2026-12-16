#if os(iOS)
import Foundation
import StrandCore
import StrandAnalytics
import StrandTraining
import WhoopStore

// The iPhone's answers to the shared `StudioController` (`StudioRepository`): each is the Repository read or write the
// controller used before it moved into the shared code, so the iPhone behaves exactly as before. Android's core answers
// the same protocol (`CoreStudio.Host`).
//
// Analysis migration required: no.

extension Repository: StudioRepository {
    func studioStore() async -> WhoopStore? { await storeHandle() }
    func studioExercises() async -> [TrainingExercise] { await nativeTrainingExercises() }
    func studioCardioLaneDailyLoads() async -> [TrainingLoadEngine.DailyLoad] { await cardioLaneDailyLoads() }
    func studioLatestWeightKg() async -> Double? { await latestWeightKg() }
    func studioRefreshGuidance() async { await refreshTrainingGuidance() }
    func studioSaveManualWorkout(_ row: WorkoutRow) async { await saveManualWorkout(row) }
    func studioRecordSessionRPE(_ rpe: Double, startTs: Int, sport: String, ratedAtTs: Int) async {
        await recordSessionRPE(rpe, startTs: startTs, sport: sport, ratedAtTs: ratedAtTs)
    }
    func studioJournalEntries(days: Int) async -> [JournalEntry] { await journalEntries(days: days) }
    func studioStoreReader(_ store: WhoopStore) -> StoreReader { storeReader(store) }
    func studioWorkoutRows(days: Int) async -> [WorkoutRow] { await workoutRows(days: days) }
    func studioDailyMetrics(fromDay: String, toDay: String) async -> [DailyMetric] {
        await dailyMetrics(fromDay: fromDay, toDay: toDay)
    }
    func studioExploreSeries(key: String, source: String, days: Int) async -> [(day: String, value: Double)] {
        await exploreSeries(key: key, source: source, days: days)
    }
    func studioStrengthHistory(days: Int) async -> ResolvedStrengthHistory { await resolvedStrengthHistory(days: days) }
    var studioLowEnergy: Bool { trainingGuidance?.lowEnergy == true }
    var studioProfileAge: Int { ProfileStore.persistedAge }
    func studioAdoptWeightTarget(_ kg: Double) async {
        WeightTrackerPreparation.adoptStudioTarget(kg, currentKg: await latestWeightKg(), goals: CoachGoalStore.shared)
    }
    func studioRemindersChanged() async { await StudioReminderScheduler.replan(repo: self) }
}
#endif
