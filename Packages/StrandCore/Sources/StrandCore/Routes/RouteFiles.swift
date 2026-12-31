// i18n: data (catalogue phrases)
import Foundation
import StrandImport
import StrandTraining
import WhoopStore

// RouteFiles.swift: what a file of a workout holds of its way.
//
// A picture hides the start and the end of every way (`SharedGround`). A file is asked for by the wearer, often for their own account elsewhere, and there
// the start matters. So a file leaves out what the wearer marked themselves and nothing else, and they can switch that off.
// The distance and the times of the session stay as they were measured.
//
// Analysis migration required: no.

public enum RouteFiles {
    private static let id = "files"
    private struct Choice: Codable { var hides: Bool }

    /// Whether the private places are left out. Yes until the wearer says no.
    public static func hides(store: WhoopStore) async throws -> Bool {
        guard let row = try await store.raceRecord(.filePrivacy, id: id), let c: Choice = RaceLibrary.read(row) else { return true }
        return c.hides
    }
    public static func setHides(_ on: Bool, store: WhoopStore, now: Int) async throws {
        try await RaceLibrary.write(.filePrivacy, id: id, Choice(hides: on), store: store, now: now)
    }

    public struct Way: Equatable, Sendable {
        public var route: [RoutePoint]
        public var times: [Int]?
        public var heights: [Double?]?
        /// Where a new part of the way begins.
        public var starts: [Int]
        /// Something was left out.
        public var isCut = false
        public init(route: [RoutePoint], times: [Int]? = nil, heights: [Double?]? = nil, starts: [Int] = []) {
            self.route = route; self.times = times; self.heights = heights; self.starts = starts
        }
    }

    /// The way as the file may hold it. `from` and `to` are the session's seconds: points without a time get theirs before anything is cut, so that
    /// what is left keeps its place in time.
    /// - Throws: `WayBook.PlaceRefusal.unreadable`. Without the places no way leaves the phone.
    public static func cut(_ way: Way, from: Int, to: Int, store: WhoopStore) async throws -> Way {
        guard !way.route.isEmpty, try await hides(store: store) else { return way }
        let places = try await WayBook.places(store: store)
        return cut(way, from: from, to: to, places: places)
    }

    static func cut(_ way: Way, from: Int, to: Int, places: [PrivacyPlace]) -> Way {
        guard !places.isEmpty else { return way }
        let kept = RoutePrivacy.kept(way.route.map { RouteFix(lat: $0.lat, lon: $0.lon) }, starts: way.starts, places: places)
        let n = way.route.count
        guard kept.points.count < n || kept.starts.count > Set(way.starts.filter { $0 > 0 && $0 < n }).count else { return way }
        let span = Double(max(0, to - from)), last = Double(max(1, n - 1))
        let times: [Int] = way.times.flatMap { $0.count == n ? $0 : nil } ?? (0..<n).map { from + Int((span * Double($0) / last).rounded()) }
        var out = Way(route: kept.points.map { way.route[$0] }, times: kept.points.map { times[$0] }, starts: kept.starts)
        if let h = way.heights, h.count == n { out.heights = kept.points.map { h[$0] } }
        out.isCut = true
        return out
    }

    /// One sentence beside the choice of a file, before it is sent.
    public static func note(store: WhoopStore) async -> CatalogPhrase {
        guard let places = try? await WayBook.places(store: store) else { return WayText.refusal(.unreadable) }
        guard !places.isEmpty else { return CatalogPhrase("routeFiles.note.noPlace", "The file holds the whole route, with its start and end. Mark your home as a private place to leave it out.") }
        let on = (try? await hides(store: store)) ?? true
        return on ? CatalogPhrase("routeFiles.note.hides", "The file leaves out the part around your private places.")
            : CatalogPhrase("routeFiles.note.whole", "The file holds the whole route, also around your private places.")
    }

    public static let title = CatalogPhrase("routeFiles.title", "Leave private places out of files")
    public static let detail = CatalogPhrase("routeFiles.detail", "For workouts you export and for uploads to intervals.icu. The distance and the times stay as measured.")
    /// All of the way lies around private places.
    public static let nothing = CatalogPhrase("routeFiles.nothing", "All of this route lies around your private places. There is nothing to put into the file.")
}
