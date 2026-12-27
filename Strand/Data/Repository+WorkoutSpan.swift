import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

/// A shorter workout and its way back (`SessionSpan`): the core cuts and restores, this moves the files that only the phone has (the drawn
/// route) and has the touched days scored again.
///
/// Analysis migration required: no.
extension Repository {
    /// Whether the times of this kind of workout can be changed at all. The core decides for the single one.
    nonisolated static func spanCanMove(_ row: WorkoutRow) -> Bool {
        switch WorkoutSource.classify(row.source) {
        case .manual, .confirmed, .apple, .activityFile: return true
        case .detected, .whoop, .lifting, .hevy, .oura: return false
        }
    }

    func spanState(_ row: WorkoutRow) async throws -> SessionSpan.State {
        guard let store = await storeHandle() else { throw SessionSpan.Refusal.unreadable }
        return try await SessionSpan.state(startTs: row.startTs, sport: row.sport, source: row.source, reader: storeReader(store), dismissed: dismissedDetectedWorkoutSpans)
    }

    func spanPreview(_ row: WorkoutRow, from: Int, to: Int) async throws -> SessionSpan.Values {
        guard let store = await storeHandle() else { throw SessionSpan.Refusal.unreadable }
        return try await SessionSpan.preview(startTs: row.startTs, sport: row.sport, source: row.source, from: from, to: to, profile: ProfileStore.persistedAnalyticsProfile,
                                             reader: storeReader(store), dismissed: dismissedDetectedWorkoutSpans)
    }

    /// Shortens the workout and returns the row in force.
    func shortenWorkout(_ row: WorkoutRow, from: Int, to: Int, intelligence: IntelligenceEngine) async throws -> WorkoutRow {
        guard let store = await storeHandle() else { throw SessionSpan.Refusal.unreadable }
        let change = try await SessionSpan.set(startTs: row.startTs, sport: row.sport, source: row.source, from: from, to: to, profile: ProfileStore.persistedAnalyticsProfile,
                                               reader: storeReader(store), dismissed: dismissedDetectedWorkoutSpans, now: Int(Date().timeIntervalSince1970))
        return await take(change, intelligence: intelligence) ?? row
    }

    func restoreWorkout(_ row: WorkoutRow, intelligence: IntelligenceEngine) async throws -> WorkoutRow {
        guard let store = await storeHandle() else { throw SessionSpan.Refusal.unreadable }
        let change = try await SessionSpan.restore(startTs: row.startTs, sport: row.sport, source: row.source, reader: storeReader(store),
                                                   dismissed: dismissedDetectedWorkoutSpans, now: Int(Date().timeIntervalSince1970))
        return await take(change, intelligence: intelligence) ?? row
    }

    func forgottenStop(_ row: WorkoutRow, lastActionTs: Int? = nil) async throws -> ForgottenStop.Suggestion? {
        guard let store = await storeHandle() else { throw SessionSpan.Refusal.unreadable }
        return try await StopCheck.read(startTs: row.startTs, sport: row.sport, source: row.source, lastActionTs: lastActionTs, reader: storeReader(store), dismissed: dismissedDetectedWorkoutSpans)
    }

    func keepWorkoutEnd(_ row: WorkoutRow) async throws {
        guard let store = await storeHandle() else { throw SessionSpan.Refusal.unreadable }
        try await StopCheck.keep(startTs: row.startTs, sport: row.sport, source: row.source, reader: storeReader(store), dismissed: dismissedDetectedWorkoutSpans,
                                 now: Int(Date().timeIntervalSince1970))
    }

    /// The edit form's save. New times go through the core, so that the full workout is never written over; everything else is saved as ever.
    /// Returns the row in force. Nothing is written when the original could not be read or kept: the workout then stands as it was.
    @discardableResult
    func saveEditedWorkout(_ row: WorkoutRow, replacing old: WorkoutRow?) async -> WorkoutRow {
        guard let old, let store = await storeHandle() else { await saveManualWorkout(row, replacing: old); return row }
        let edit: SessionSpan.Edit?
        do {
            edit = try await SessionSpan.edit(row, of: old, profile: ProfileStore.persistedAnalyticsProfile, reader: storeReader(store), dismissed: dismissedDetectedWorkoutSpans,
                                              now: Int(Date().timeIntervalSince1970))
        } catch { return old }
        guard let edit else { await saveManualWorkout(row, replacing: old); return row }
        moveFiles(edit.change)
        if let save = edit.save { await saveManualWorkout(save, replacing: edit.overIsImport ? nil : edit.over) }
        return edit.save ?? edit.over ?? old
    }

    private func take(_ change: SessionSpan.Change, intelligence: IntelligenceEngine) async -> WorkoutRow? {
        moveFiles(change)
        await refresh()
        // Both spans: the day loses the long workout and gains the short one.
        let touched = change.analyse.compactMap { span -> Range<Int>? in
            let ends = span.split(separator: ":").compactMap { Int($0) }
            return ends.count == 2 ? ends[0]..<max(ends[1], ends[0] + 1) : nil
        }
        scheduleEnergyRefresh(coveringStart: touched.map(\.lowerBound).min() ?? change.startTs)
        Task { await intelligence.analyzeRecent(editedSpans: touched); await self.refresh() }
        return await workoutRow(startTs: change.startTs, sport: change.sport)
    }

    /// The row the lists show for a workout.
    func workoutRow(startTs: Int, sport: String) async -> WorkoutRow? {
        let age = max(1, Int(Date().timeIntervalSince1970) - startTs) / 86_400 + 2
        return (await workoutRows(days: age, reconcileHrCap: 0)).first { $0.startTs == startTs && $0.sport == sport }
    }

    /// The drawn route is filed under the workout's start. It stays whole, so that the full workout has it again; the pages show the part
    /// that lies within the row (`WorkoutRouteWindow`).
    private func moveFiles(_ change: SessionSpan.Change) {
        guard change.filesFromStartTs != change.startTs, let route = RouteStore.loadWithPoints(startTs: change.filesFromStartTs, sport: change.sport) else { return }
        RouteStore.store(route, startTs: change.startTs, sport: change.sport)
        RouteStore.remove(startTs: change.filesFromStartTs, sport: change.sport)
    }
}

/// The part of a recorded way that lies within a workout's times. The recording keeps the whole way of a shortened workout.
enum WorkoutRouteWindow {
    struct Way {
        /// Empty without a way.
        var segments: [[RouteMath.LatLng]]
        /// As many as places in `segments`, or none.
        var points: [WorkoutRoutePoint]
        var track: [RouteMath.LatLng] { segments.flatMap { $0 } }
    }

    static func way(of row: WorkoutRow, recordings: [CompletedWorkoutRecording]) -> Way {
        let recorded = recordings.compactMap(\.route).filter { !$0.segments.isEmpty }, stored = recorded.isEmpty ? RouteStore.loadWithPoints(startTs: row.startTs, sport: row.sport).map { [$0] } ?? [] : recorded
        let ways = stored.map { cut($0, from: row.startTs, to: row.endTs) }
        let segments = ways.flatMap(\.segments).filter { !$0.isEmpty }, points = ways.flatMap(\.points)
        guard segments.reduce(0, { $0 + $1.count }) >= 2 else { return Way(segments: [], points: []) }
        return Way(segments: segments, points: points.count == segments.reduce(0) { $0 + $1.count } ? points : [])
    }

    /// The same for a whole stored route, as it is handed to Apple Health. One that lies within the workout comes back untouched.
    static func route(_ route: WorkoutRoute, from: Int, to: Int) -> WorkoutRoute {
        let way = cut(route, from: from, to: to)
        guard let all = route.points, !way.points.isEmpty, way.points.count < all.count else { return route }
        var starts: [Int] = [], next = 0
        for s in way.segments { starts.append(next); next += s.count }
        return WorkoutRoute(polyline: RouteMath.encode(way.track), distanceM: RouteMath.recordedMeters(way.points), points: way.points, segmentStarts: starts)
    }

    /// Without times on its points a way cannot be cut and stays whole; the shortening said so (`span.unknown.route`).
    static func cut(_ route: WorkoutRoute, from: Int, to: Int) -> Way {
        let whole = route.segments
        guard let points = route.points, points.count == whole.reduce(0, { $0 + $1.count }) else { return Way(segments: whole, points: []) }
        // A few seconds around the ends belong to the workout: the first fix comes before the clock starts, the last after it stops.
        let window = Int64(from - 30) * 1_000...Int64(max(to, from) + 30) * 1_000
        var out = Way(segments: [], points: []), next = 0
        for segment in whole {
            var part: [RouteMath.LatLng] = []
            for place in segment {
                if window.contains(points[next].tMs) { part.append(place); out.points.append(points[next]) }
                next += 1
            }
            if !part.isEmpty { out.segments.append(part) }
        }
        return out
    }
}
