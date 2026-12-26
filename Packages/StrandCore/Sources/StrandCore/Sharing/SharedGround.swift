import Foundation
import StrandTraining
import WhoopStore

// SharedGround.swift: what every line that leaves the app has to leave out, read from the store.
//
// The picture of a workout (`ShareBook.picture`), the map of all ways (`WayBook.page` for sharing) and any other line (`WayBook.shared`) ask
// here and nowhere else. The rule itself is `HiddenGround`.
//
// Analysis migration required: no. The middles in use are kept as before (`raceRecord`, formerPrivacyMiddle).

enum SharedGround {
    /// Two pictures made at the same moment must not both draw a circle around one door.
    private actor Turn {
        private var last: Task<Void, Never>?
        func take<T: Sendable>(_ work: @escaping @Sendable () async throws -> T) async throws -> T {
            let before = last, mine = Task { await before?.value; return try await work() }
            last = Task { _ = try? await mine.value }
            return try await mine.value
        }
    }
    private static let turn = Turn()

    /// - Parameters:
    ///   - usual: the wearer's usual spots (`usualSpots`), hidden wherever a line passes one.
    ///   - showsEnds: the start and the end may be seen this once. Marked places, stays and usual spots on the way stay hidden.
    /// - Throws: `WayBook.PlaceRefusal.unreadable`. Without the places nothing may leave.
    static func hiding(_ tracks: [RouteTrack], usual: [UsualSpot.Spot], showsEnds: Bool = false, store: WhoopStore, now: Int) async throws -> [PrivacyPlace] {
        try await turn.take {
            let marked = try await WayBook.places(store: store)
            let known: [HiddenMiddle] = try await store.raceRecords(.formerPrivacyMiddle).compactMap(RaceLibrary.read)
            let ends = tracks.flatMap(\.ends), shown = showsEnds ? ends : []
            var spots = tracks.flatMap(\.stays) + usual.filter { s in tracks.contains { UsualSpot.passes($0.fixes, s) } }.map(\.fix)
            // Waiting at the start of a race is part of the start.
            spots.removeAll { s in shown.contains { RouteTrack.near(s, $0) } }
            var random = SystemRandomNumberGenerator()
            let plan = HiddenGround.plan(around: (showsEnds ? [] : ends) + spots, marked: marked, known: known, showing: shown, using: &random)
            for m in plan.drawn { try await WayBook.remember(m, store: store, now: now) }
            return plan.circles
        }
    }

    /// The spots many sessions of the last half year begin or end at, without the ones the wearer said are no private place.
    static func habits(before: Int, store: WhoopStore, timeZone: TimeZone) async throws -> [UsualSpot.Spot] {
        let all = try await RouteDigests.sessions(store: store, tracks: true, from: before - UsualSpot.window * 86_400, timeZone: timeZone)
        let declined: [ShareBook.NoPlace] = try await store.raceRecords(.noPrivatePlace).compactMap(RaceLibrary.read)
        return UsualSpot.all(all.compactMap { s in
            guard let e = s.track?.ends, e.count == 2 else { return nil }
            return UsualSpot.Session(id: s.id, day: s.day, start: e[0], end: e[1])
        }, declined: declined.map { RouteFix(lat: $0.lat, lon: $0.lon) })
    }
}
