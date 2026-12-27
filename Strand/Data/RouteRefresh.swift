import Foundation
import StrandCore
import StrandTraining
import WhoopStore

/// Brings the ways of the workouts up to date (`RouteDigests`): once after the app has started and after a workout is
/// saved, never when a page opens. Best times, ways on a map and heat read what this leaves behind.
///
/// Off the main thread and one run at a time; a run asked for meanwhile follows the running one. When nothing is new it is
/// two short reads.
///
/// Analysis migration required: no. It fills what the core's recipe step rebuilds too.
actor RouteRefresh {
    static let shared = RouteRefresh()
    private var running = false
    private var again = false

    /// Returns at once.
    nonisolated static func start(store: WhoopStore) {
        Task.detached(priority: .utility) { await shared.run(store) }
    }

    private func run(_ store: WhoopStore) async {
        guard !running else { again = true; return }
        running = true
        repeat {
            again = false
            await Self.once(store)
            await RouteReading.shared.report(open: 0)
        } while again
        running = false
    }

    private static func once(_ store: WhoopStore) async {
        do {
            // The iPhone keeps its lines in a file of its own, Android in the store.
            let lines = RouteStore.loadMap().mapValues(\.polyline)
            while case let left = try await RouteDigests.refresh(store: store, files: lines, now: now), left > 0 {
                await RouteReading.shared.report(open: left)
                await Task.yield()
            }
            // Every workout handed over is off the list, so the list ends; one that will not leave it ends the run.
            var handed: Set<WorkoutKey> = []
            while true {
                let due = try await RouteDigests.due(store: store, limit: .max).filter { !handed.contains($0) }
                guard !due.isEmpty else { return }
                for (i, key) in due.enumerated() {
                    handed.insert(key)
                    await RouteReading.shared.report(open: due.count - i)
                    try await RouteDigests.put(points(of: key), for: key, store: store, now: now)
                }
            }
        } catch {
            // Tried again at the next start or the next workout.
        }
    }

    private static var now: Int { Int(Date().timeIntervalSince1970) }

    private static func points(of key: WorkoutKey) -> [TimedFix] {
        (RoutePointStore.load(for: RouteStore.key(startTs: key.startTs, sport: key.sport)) ?? []).map {
            TimedFix(lat: $0.lat, lon: $0.lon, ts: Double($0.tMs) / 1000, accuracyM: $0.accuracyM, segment: $0.segment)
        }
    }
}
