// i18n: data (catalogue phrases)
import Foundation
import StrandTraining
import WhoopStore

// RouteShelf.swift: the wearer's routes as one list: which are favourites, what a search finds and in which order they stand.
//
// A recorded way is named by its last session, so its name changes when it is taken again. A favourite therefore keeps the line and is found by the
// ground it covers (`OwnRoutes`), the same rule by which the list holds a way once.
//
// Analysis migration required: no. The wearer's input (`raceRecord`, favouriteRoute), part of a backup.

public enum RouteShelf {
    /// One way of the list, light enough to be sorted while the wearer types.
    public struct Item: Codable, Equatable, Sendable, Identifiable {
        /// `session:<id>`, `course:<id>` or `plan:<id>`, as a workout names the way it follows.
        public var id: String
        /// What a search looks at: its name and its sport.
        public var words: String
        public var family: String?
        public var distanceM: Double
        /// nil when it is not known.
        public var climbM: Double?
        public var start: RouteFix?
        public var isFavourite: Bool
    }

    public enum Order: String, Codable, CaseIterable, Sendable { case favourites, shortest, longest, climb, nearest }

    /// What the list is asked for.
    public struct Wish: Codable, Equatable, Sendable {
        public var search: String, family: String?, order: Order
        /// Where the wearer is, for `nearest`. Used here and nowhere kept.
        public var from: RouteFix?
        public init(search: String = "", family: String? = nil, order: Order = .favourites, from: RouteFix? = nil) {
            self.search = search; self.family = family; self.order = order; self.from = from
        }
    }

    public struct Favourite: Codable, Equatable, Sendable {
        public var id: String
        /// An encoded polyline.
        public var line: String
        public var addedAt: Int
    }

    /// How many stand on the page of the routes itself.
    public static let few = 6

    /// Planned ones first, then the courses of races, then what was recorded, the often used first. `sport` is the host's word for a family.
    public static func items(_ page: OwnRouteBook.Page, sport: (PlannedDay.Family) -> String) -> [Item] {
        let marked = Set(page.favourites)
        func item(_ id: String, _ words: String, _ family: PlannedDay.Family?, _ meters: Double, _ climb: Double?, _ line: [RouteFix]) -> Item {
            Item(id: id, words: words, family: family?.rawValue, distanceM: meters, climbM: climb, start: line.first, isFavourite: marked.contains(id))
        }
        var out: [Item] = page.planned.map { p in item(planned(p), p.name + " " + sport(p.family), p.family, p.distanceM, p.climbAboutM.map(Double.init), p.line) }
        out += page.courses.map { c in item(course(c), c.name, nil, c.distanceM, c.climbM, c.line) }
        out += page.routes.map { r in item(session(r), sport(r.family), r.family, r.distanceM, r.climbM, r.line) }
        return out
    }
    static func planned(_ p: PlannedRouteBook.Entry) -> String { "plan:" + p.id }
    static func course(_ c: OwnRouteBook.Course) -> String { "course:" + c.id }
    static func session(_ r: OwnRoutes.Own) -> String { "session:" + r.sessionId }

    /// The ways that fit the wish, in its order. Ways without a known climb stand behind the others when it decides.
    public static func shown(_ items: [Item], _ wish: Wish) -> [Item] {
        let parts = plain(wish.search).split(separator: " ")
        let fitting = items.filter { i in
            if let family = wish.family, i.family != family { return false }
            guard !parts.isEmpty else { return true }
            let words = plain(i.words)
            return parts.allSatisfy { words.contains($0) }
        }
        // A tie keeps the order they came in.
        func sorted(_ key: (Item) -> Double) -> [Item] {
            let keyed = fitting.enumerated().map { (offset: $0.offset, key: key($0.element), item: $0.element) }
            return keyed.sorted { $0.key == $1.key ? $0.offset < $1.offset : $0.key < $1.key }.map(\.item)
        }
        let last = Double.greatestFiniteMagnitude
        switch wish.order {
        case .favourites: return sorted { $0.isFavourite ? 0 : 1 }
        case .shortest: return sorted { $0.distanceM }
        case .longest: return sorted { -$0.distanceM }
        case .climb: return sorted { i in i.climbM.map { -$0 } ?? last }
        case .nearest:
            guard let from = wish.from else { return shown(items, Wish(search: wish.search, family: wish.family)) }
            return sorted { i in i.start.map { RouteMatch.distance($0, from) } ?? last }
        }
    }

    private static func plain(_ s: String) -> String { s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil) }

    // MARK: Favourites

    public static func favourites(store: WhoopStore) async throws -> [Favourite] {
        try await store.raceRecords(.favouriteRoute).compactMap(RaceLibrary.read)
    }

    /// The ids of the page's ways that are favourites.
    static func marked(_ page: OwnRouteBook.Page, by favourites: [Favourite]) -> [String] {
        guard !favourites.isEmpty else { return [] }
        let ids = Set(favourites.map(\.id))
        var out = page.planned.map(planned) + page.courses.map(course) + page.routes.map(session)
        out = out.filter(ids.contains)
        let found = Set(out)
        // Recorded ways that were taken again since.
        for f in favourites where f.id.hasPrefix("session:") && !found.contains(f.id) {
            guard let line = RouteMatch.decode(f.line), let i = OwnRoutes.index(of: line, in: page.routes.map(\.line)) else { continue }
            let id = session(page.routes[i])
            if !out.contains(id) { out.append(id) }
        }
        return out
    }

    /// Marks a way or takes the mark away. `id` as `Item.id`.
    public static func mark(_ id: String, line: [RouteFix], isFavourite: Bool, store: WhoopStore, now: Int) async throws {
        if isFavourite {
            let kept = RouteMatch.encode(RouteMatch.simplified(line, toleranceM: 10))
            try await RaceLibrary.write(.favouriteRoute, id: id, Favourite(id: id, line: kept, addedAt: now), store: store, now: now)
            return
        }
        try await store.deleteRaceRecord(.favouriteRoute, id: id)
        guard id.hasPrefix("session:") else { return }
        // The mark may stand under the session that was the last one then.
        for f in try await favourites(store: store) where f.id.hasPrefix("session:") {
            guard let other = RouteMatch.decode(f.line), OwnRoutes.index(of: line, in: [other]) != nil else { continue }
            try await store.deleteRaceRecord(.favouriteRoute, id: f.id)
        }
    }

    public static func isFavourite(_ id: String, line: [RouteFix], store: WhoopStore) async throws -> Bool {
        try await favourites(store: store).contains { f in
            if f.id == id { return true }
            guard id.hasPrefix("session:"), f.id.hasPrefix("session:"), let other = RouteMatch.decode(f.line) else { return false }
            return OwnRoutes.index(of: line, in: [other]) != nil
        }
    }
}

/// The words of the list, for both phones.
public enum RouteShelfText {
    public static func order(_ o: RouteShelf.Order) -> CatalogPhrase {
        switch o {
        case .favourites: return CatalogPhrase("routeShelf.order.favourites", "Favorites first")
        case .shortest: return CatalogPhrase("routeShelf.order.shortest", "Shortest first")
        case .longest: return CatalogPhrase("routeShelf.order.longest", "Longest first")
        case .climb: return CatalogPhrase("routeShelf.order.climb", "Most climb first")
        case .nearest: return CatalogPhrase("routeShelf.order.nearest", "Nearest start first")
        }
    }
    public static let nothing = CatalogPhrase("routeShelf.nothing", "None of your routes fits this choice.")
}
