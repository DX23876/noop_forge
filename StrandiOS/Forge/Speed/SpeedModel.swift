#if os(iOS)
import Foundation
import Observation
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopStore

/// What the page "Speed and best times" shows. Everything is worked out in the core; this reads it once per visit.
///
/// Analysis migration required: no.
@MainActor
@Observable
final class SpeedModel {
    static let families: [PlannedDay.Family] = [.running, .cycling]

    private(set) var fitness: SpeedBook.Fitness?
    private(set) var outlook: RunOutlook.Reading?
    private(set) var anchor: RunAnchor.Anchor?
    private(set) var bests: [PlannedDay.Family: RouteBook.Bests] = [:]
    private(set) var stretches: [PlannedDay.Family: RouteBook.Stretches] = [:]
    private(set) var failed = false

    func load(_ repo: Repository, _ studio: StudioController) async {
        guard let store = await repo.storeHandle() else { failed = true; return }
        do {
            try await readBoards(store)
            await studio.load(repo: repo)
            anchor = await SpeedBook.anchor(store: store, measured: await repo.measuredVO2Series(days: 120).last, now: WaysClock.now, timeZone: .current)
            let limits = PlanSafety.limits(settingsJSON: UserDefaults.standard.string(forKey: TrainingSafety.settingsKey), age: studio.age)
            outlook = await studio.runOutlook(store: store, stopped: limits.stop, now: WaysClock.now, timeZone: .current)
            // Last, because it may wait for the weather of older runs.
            for _ in 0..<PastWeatherHours.passes {
                let read = try await SpeedBook.fitness(store: store, profile: studio.profile, onMedication: TrainingSafetyPrefs.load().pulseMedication == true,
                                                       now: WaysClock.now, timeZone: .current)
                guard !Task.isCancelled else { return }
                fitness = read
                guard await PastWeatherHours.fetch(read.needs, store: store) else { break }
            }
            failed = false
        } catch {
            if !Task.isCancelled { failed = true }
        }
    }

    /// Best times and stretches again, after a stretch was named or older workouts were read.
    func loadBoards(_ repo: Repository) async {
        guard let store = await repo.storeHandle() else { return }
        try? await readBoards(store)
    }

    private func readBoards(_ store: WhoopStore) async throws {
        for family in Self.families {
            bests[family] = try await RouteBook.bests(family, store: store, timeZone: .current)
            stretches[family] = try await RouteBook.stretches(family, store: store, timeZone: .current)
        }
    }
}
#endif
