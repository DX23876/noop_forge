import Foundation
import StrandTraining
import WhoopStore

// OwnRouteBook.swift: every way the wearer can follow without map data: the ones they recorded, and the course of a race in
// their plans, the ones they planned.
//
// Reads what the map reads (`RouteDigests`). A line that leaves the app goes through `WayBook.shared`, as every other one.
//
// Analysis migration required: no. Computed when shown.

public enum OwnRouteBook {
    /// The course of a race in one of the wearer's plans, from the file they loaded.
    public struct Course: Codable, Equatable, Sendable, Identifiable {
        /// As `studio.running.follow.open` takes it (`courseId`).
        public var id: String
        public var name: String
        public var distanceM: Double
        /// nil when the file has no usable height.
        public var climbM: Double?
        public var line: [RouteFix]
    }

    public struct Page: Codable, Equatable, Sendable {
        /// The often used first.
        public var routes: [OwnRoutes.Own]
        public var courses: [Course]
        /// Set on the map or brought from a file, the newest first.
        public var planned: [PlannedRouteBook.Entry]
        /// The sports there are routes for.
        public var families: [PlannedDay.Family]
        /// The ways the wearer marked, named as `RouteShelf.Item.id`.
        public var favourites: [String] = []
    }

    public static func page(store: WhoopStore, now: Int, timeZone: TimeZone) async throws -> Page {
        let known = Set(try await RouteDigests.sessions(store: store, tracks: false, timeZone: timeZone).map(\.family))
        var routes: [OwnRoutes.Own] = []
        for family in PlannedDay.Family.allCases where known.contains(family) {
            routes += OwnRoutes.own(try await RouteSuggestions.past(family, store: store, now: now, timeZone: timeZone).ways, family: family)
        }
        let planned = try await PlannedRouteBook.entries(store: store)
        let used = Set(routes.map(\.family) + planned.map(\.family))
        var page = Page(routes: routes.sorted { ($0.times, $0.lastDay, $0.sessionId) > ($1.times, $1.lastDay, $1.sessionId) },
                        courses: try await courses(store: store), planned: planned, families: PlannedDay.Family.allCases.filter(used.contains))
        page.favourites = RouteShelf.marked(page, by: try await RouteShelf.favourites(store: store))
        return page
    }

    static func courses(store: WhoopStore) async throws -> [Course] {
        let stored: [StoredCourse] = try await store.raceRecords(.course).compactMap(RaceLibrary.read)
        return stored.sorted { ($0.addedAt, $0.id) > ($1.addedAt, $1.id) }.compactMap { c in
            guard let r = c.route else { return nil }
            return Course(id: c.id, name: c.name, distanceM: r.lengthM, climbM: r.elevation == .missing ? nil : r.ascentM,
                          line: RouteMatch.simplified(r.samples.map { RouteFix(lat: $0.lat, lon: $0.lon) }, toleranceM: 8))
        }
    }
}
