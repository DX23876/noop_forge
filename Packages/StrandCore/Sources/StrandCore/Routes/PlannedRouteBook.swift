// i18n: data (catalogue phrases)
import Foundation
import StrandImport
import StrandTraining
import WhoopStore

// PlannedRouteBook.swift: the ways the wearer set on the map or brought from a file.
//
// Finding the ways between the points: `RoutePaths` with the map data on the phone. Everything here works without network.
//
// Analysis migration required: no. The wearer's input (`raceRecord`, plannedRoute), part of a backup.

public struct PlannedRoute: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    /// Empty when the wearer gave none.
    public var name: String
    public var addedAt: Int
    public var plan: RoutePlan
}

public enum PlannedRouteBook {
    /// One of them as a list shows it.
    public struct Entry: Codable, Equatable, Sendable, Identifiable {
        public var id: String
        public var name: String
        public var family: PlannedDay.Family
        public var distanceM: Double
        /// Rounded; nil when the heights are not known.
        public var climbAboutM: Int?
        /// Ends where it begins.
        public var isLoop: Bool
        public var usesMapData: Bool
        /// Following it asks for a line of some length (`RouteToFollow`).
        public var canBeFollowed: Bool
        /// To be shown and followed.
        public var line: [RouteFix]
        /// To be kept and given on. The same line unless part of it came from Apple Maps.
        public var keptLine: [RouteFix]
        public var usesApple: Bool
        /// Part of `line` is only the points.
        public var isBare: Bool

        public init(_ r: PlannedRoute) {
            id = r.id; name = r.name; family = r.plan.family; distanceM = r.plan.meters
            climbAboutM = r.plan.climb.map(LoopRoutes.about); usesMapData = r.plan.usesMapData
            line = RouteMatch.simplified(r.plan.line, toleranceM: 3)
            keptLine = RouteMatch.simplified(r.plan.kept.line, toleranceM: 3)
            usesApple = r.plan.usesApple; isBare = r.plan.isBare
            let way = RouteToFollow(line)
            canBeFollowed = way != nil; isLoop = way?.isLoop ?? false
        }
    }

    public enum Refusal: String, Error, Codable, CaseIterable, Sendable {
        /// No file this reads, or none with a way in it.
        case file
        case tooShort, tooLong
        /// Fewer than two points.
        case notReady
        case notFound
    }

    /// The newest first. A row a newer app wrote and this one cannot read is left out and stays stored.
    public static func all(store: WhoopStore) async throws -> [PlannedRoute] {
        let read: [PlannedRoute] = try await store.raceRecords(.plannedRoute).compactMap(RaceLibrary.read)
        return read.sorted { ($0.addedAt, $0.id) > ($1.addedAt, $1.id) }
    }
    public static func entries(store: WhoopStore) async throws -> [Entry] { try await all(store: store).map(Entry.init) }

    public static func route(_ id: String, store: WhoopStore) async throws -> PlannedRoute? {
        try await store.raceRecord(.plannedRoute, id: id).flatMap { RaceLibrary.read($0) as PlannedRoute? }
    }

    /// Stores a plan, or changes the one with this id. What is still open becomes a straight line.
    @discardableResult
    public static func save(_ plan: RoutePlan, name: String, id: String? = nil, store: WhoopStore, now: Int) async throws -> PlannedRoute {
        guard plan.isReady else { throw Refusal.notReady }
        var plan = plan
        plan.fillStraight()
        var added = now
        if let id, let old = try await route(id, store: store) { added = old.addedAt }
        let r = PlannedRoute(id: id ?? UUID().uuidString, name: clean(name), addedAt: added, plan: plan)
        try await RaceLibrary.write(.plannedRoute, id: r.id, r, store: store, now: now)
        return r
    }

    public static func delete(_ id: String, store: WhoopStore) async throws {
        try await store.deleteRaceRecord(.plannedRoute, id: id)
        try await store.deleteRaceRecord(.favouriteRoute, id: "plan:\(id)")
    }

    /// Stores both parts of a way as new ones; the one it came from stays as it is. Their names count on from its own.
    @discardableResult
    public static func split(_ plan: RoutePlan, at i: Int, name: String, store: WhoopStore, now: Int) async throws -> [PlannedRoute] {
        guard let parts = plan.split(at: i) else { throw Refusal.notReady }
        let own = clean(name)
        // The newest stands first in the list, so the first part is stored last.
        let second = try await save(parts.second, name: own.isEmpty ? "" : "\(own) 2", store: store, now: now)
        let first = try await save(parts.first, name: own.isEmpty ? "" : "\(own) 1", store: store, now: now + 1)
        return [first, second]
    }

    static func clean(_ name: String) -> String { String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60)) }

    // MARK: Files

    /// A way out of a GPX, TCX or FIT file. The file is not kept. The same way brought twice for one sport is one: the answer is then the one that is there.
    public static func bring(_ data: Data, fileName: String, family: PlannedDay.Family, store: WhoopStore, now: Int) async throws -> PlannedRoute {
        let plan = try await Task.detached(priority: .userInitiated) { () throws -> RoutePlan in
            guard let file = CourseFile.readAny(data) else { throw Refusal.file }
            do {
                return try RoutePlan(file: file.points.map { CoursePoint(lat: $0.lat, lon: $0.lon, elevationM: $0.elevationM) }, family: family)
            } catch CourseRouteError.tooShort { throw Refusal.tooShort
            } catch CourseRouteError.tooLong { throw Refusal.tooLong
            } catch { throw Refusal.file }
        }.value
        let line = RouteMatch.encode(plan.line)
        if let known = try await all(store: store).first(where: { $0.plan.family == plan.family && RouteMatch.encode($0.plan.line) == line }) { return known }
        let name = fileName.replacingOccurrences(of: "\\.(gpx|tcx|fit)$", with: "", options: [.caseInsensitive, .regularExpression]).replacingOccurrences(of: "_", with: " ")
        return try await save(plan, name: name, store: store, now: now)
    }

    /// The way as a GPX file with a track and no times. `whole`: with its start, its end and what lies around private places; else what a shared
    /// picture would show. nil when nothing is left. A leg from Apple Maps is only its two points (`RoutePlan.kept`).
    public static func gpx(_ id: String, whole: Bool, title: String, store: WhoopStore, now: Int, timeZone: TimeZone) async throws -> Data? {
        guard let r = try await route(id, store: store) else { throw Refusal.notFound }
        let line = r.plan.kept.line
        let parts = whole ? [line] : try await WayBook.shared(line, store: store, now: now, timeZone: timeZone, toleranceM: 3)
        guard !parts.isEmpty else { return nil }
        let credit = r.plan.usesMapData ? RouteExporter.MapCredit(author: "OpenStreetMap contributors", license: "https://opendatacommons.org/licenses/odbl/1-0/") : nil
        let text = RouteExporter.plannedGpx(name: r.name.isEmpty ? title : r.name, type: r.plan.family.rawValue,
                                            parts: parts.map { $0.map { RoutePoint(lat: $0.lat, lon: $0.lon) } }, credit: credit)
        return Data(text.utf8)
    }

    /// `noop-way-<name>.gpx` in letters every system takes.
    public static func fileName(_ title: String) -> String {
        let plain = title.lowercased().map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : "-" }
        let short = String(plain).split(separator: "-").joined(separator: "-").prefix(40)
        return short.isEmpty ? "forge-route.gpx" : "forge-route-\(short).gpx"
    }
}

/// The ways between the points out of the map data on the phone.
public enum RoutePaths {
    /// Metres around the points in which a way is looked for. Assumption: a way that leads farther around is not the one meant.
    static let aroundM = 2_000.0, mostM = 25_000.0

    /// Whether a region on the phone holds this place.
    public static func covers(_ place: RouteFix, folder: URL) -> Bool { !RouteRegions.holding(place, folder: folder).files.isEmpty }

    /// Fills the open legs the map data knows a way for; the others stay open. Off the thread that asks.
    public static func fill(_ plan: RoutePlan, folder: URL) async -> RoutePlan {
        guard !plan.gaps.isEmpty else { return plan }
        let task = Task.detached(priority: .userInitiated) { found(plan, folder: folder) }
        return await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
    }

    static func found(_ plan: RoutePlan, folder: URL) -> RoutePlan {
        var out = plan
        let gaps = plan.gaps, sport: LoopWish.Sport = plan.family == .cycling ? .cycling : .running
        guard let first = gaps.first else { return plan }
        let files = RouteRegions.holding(first.from, folder: folder).files
        // Together where they lie close by, which is one piece of map to read; else one after the other.
        let all = area(gaps)
        let groups = all.reach <= mostM ? [gaps] : gaps.map { [$0] }
        for group in groups {
            let a = area(group)
            guard a.reach <= 3 * mostM else { continue }
            for file in groups.count == 1 ? files : RouteRegions.holding(group[0].from, folder: folder).files {
                if Task.isCancelled { return out }
                guard let region = try? file.region(around: a.middle, reach: a.reach), region.nodeCount > 0 else { continue }
                let finder = LoopFinder(region, sport: sport)
                let open = Set(out.gaps)
                for gap in group where open.contains(gap) {
                    if Task.isCancelled { return out }
                    guard let way = finder.way(from: WayPoint(gap.from.lat, gap.from.lon), to: WayPoint(gap.to.lat, gap.to.lon), avoidsSteep: plan.avoidsSteep) else { continue }
                    out.fill(gap, path: way.line, heights: way.evenHeights, source: .region)
                }
                if out.gaps.isEmpty { return out }
            }
        }
        return out
    }

    /// The ways around a place, to be drawn under a plan where there is no map. Empty without map data for it.
    public struct Ground: Equatable, Sendable { public var roads: [[RouteFix]] = [], ways: [[RouteFix]] = [] }
    public static func ground(around place: RouteFix, reach: Double, folder: URL) async -> Ground {
        let reach = min(12_000, max(500, reach))
        return await Task.detached(priority: .userInitiated) {
            for file in RouteRegions.holding(place, folder: folder).files {
                let p = WayPoint(place.lat, place.lon)
                guard let region = try? file.region(around: p, reach: reach), region.nodeCount > 0 else { continue }
                let d = region.drawing(around: p, reach: reach)
                return Ground(roads: d.roads, ways: d.ways)
            }
            return Ground()
        }.value
    }

    private static func area(_ gaps: [RoutePlan.Gap]) -> (middle: WayPoint, reach: Double) {
        let ends = gaps.flatMap { [$0.from, $0.to] }, lats = ends.map(\.lat), lons = ends.map(\.lon)
        let south = lats.min() ?? 0, north = lats.max() ?? 0, west = lons.min() ?? 0, east = lons.max() ?? 0
        let middle = WayPoint((south + north) / 2, (west + east) / 2)
        return (middle, middle.meters(to: WayPoint(north, east)) + aroundM)
    }
}

/// The words of the route planner, for both phones.
public enum RoutePlanText {
    /// `meters` as `RoutePlan.climb` gives them; nil when they are not known.
    public static func climb(_ meters: Double?) -> CatalogPhrase {
        guard let meters else { return climbUnknown }
        let aboutM = LoopRoutes.about(meters)
        return aboutM == 0 ? CatalogPhrase("loops.climb.none", "Hardly any climb") : CatalogPhrase("loops.climb.about", "About %lld m of climb", [.int(aboutM)])
    }
    /// Rounded as every climb out of map data, for a host that says it in the wearer's unit.
    public static func climbAboutM(_ meters: Double?) -> Int? { meters.map(LoopRoutes.about) }
    /// After several files at once. `failed` of them held no route.
    public static func brought(_ count: Int, failed: Int) -> [CatalogPhrase] {
        var out = [CatalogPhrase("routePlan.brought", "Routes in your list from these files: %lld", [.int(count)])]
        if failed > 0 { out.append(CatalogPhrase("routePlan.broughtFailed", "Files without a route that can be used: %lld", [.int(failed)])) }
        return out
    }
    public static let avoidSteep = CatalogPhrase("routePlan.avoidSteep", "Around steep climbs")
    public static let climbUnknown = CatalogPhrase("routePlan.climbUnknown", "Climb not known")
    public static let paceUnknown = CatalogPhrase("routePlan.paceUnknown", "The time appears once you have recorded a route in this sport.")
    public static let paceMethod = CatalogPhrase("routePlan.paceMethod", "The time comes from your usual pace.")

    /// Beside a route whose line from Apple Maps is not there.
    public static let bare = CatalogPhrase("routePlan.note.bare", "Part of this route followed Apple Maps. That line is not stored, so it shows straight between your points. The distance is still that of the way.")
    /// Before such a route is given on.
    public static let onlyPoints = CatalogPhrase("routePlan.onlyPoints", "Where the line comes from Apple Maps, files and pictures hold only the points you set.")

    public static func shape(_ s: RoutePlan.Shape) -> CatalogPhrase {
        switch s {
        case .oneWay: return CatalogPhrase("routePlan.shape.oneWay", "One way")
        case .outAndBack: return CatalogPhrase("routePlan.shape.outAndBack", "Out and back")
        case .loop: return CatalogPhrase("routePlan.shape.loop", "Loop")
        }
    }

    /// What the wearer should know about the line as it is, the weightiest first.
    public static func notes(_ p: RoutePlan) -> [CatalogPhrase] {
        guard p.isReady else { return [] }
        var out: [CatalogPhrase] = []
        if p.isBare { out.append(bare) }
        // A straight piece of a few metres beside a found way is no news.
        if p.straightMeters >= p.meters - 1 {
            out.append(CatalogPhrase("routePlan.note.allStraight", "Straight lines between your points. The real way is longer."))
        } else if p.straightMeters > 50 {
            out.append(CatalogPhrase("routePlan.note.partStraight", "Part of it is a straight line because no path was found there."))
        }
        if !p.canBeFollowed { out.append(CatalogPhrase("routePlan.note.short", "Too short to follow in a workout yet.")) }
        if p.isFull { out.append(CatalogPhrase("routePlan.note.full", "This route has as many points as it can hold.")) }
        return out
    }

    public static func refusal(_ r: PlannedRouteBook.Refusal) -> CatalogPhrase {
        switch r {
        case .file: return CatalogPhrase("routePlan.refusal.file", "There is no route in this file. GPX, TCX and FIT files work.")
        case .tooShort: return CatalogPhrase("routePlan.refusal.tooShort", "The route in this file is too short.")
        case .tooLong: return CatalogPhrase("routePlan.refusal.tooLong", "The route in this file is longer than 1,000 km.")
        case .notReady: return CatalogPhrase("routePlan.refusal.notReady", "Set at least two points first.")
        case .notFound: return CatalogPhrase("routePlan.refusal.notFound", "This route is no longer there.")
        }
    }
}
