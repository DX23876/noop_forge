// i18n: data (catalogue phrases; English and German stand in docs/fork/handoff/core-endurance-strings.md until the catalogue has them)
import Foundation
import StrandTraining
import WhoopStore

// WayBook.swift: the map of all ways and the places kept private, for both phones.
//
// Analysis migration required: no. Computed when shown; the places are the wearer's input (`raceRecord`, privacyPlace).

public enum WayBook {
    public struct Page: Codable, Equatable, Sendable {
        public var map: WayMap
        /// The filters there is something for, whatever is chosen now.
        public var years: [Int]
        public var families: [PlannedDay.Family]
    }

    /// `forSharing` hides what `SharedGround` says, also around every start and end nobody marked, whatever the filters are; the wearer's own
    /// screen shows everything. `now` is written beside a circle that is new.
    public static func page(store: WhoopStore, families: Set<PlannedDay.Family>? = nil, year: Int? = nil, detailM: Double = 5,
                            forSharing: Bool = false, now: Int, timeZone: TimeZone) async throws -> Page {
        let sessions = try await RouteDigests.sessions(store: store, tracks: true, timeZone: timeZone)
        let ways = sessions.compactMap { s in
            s.track.map { WayMap.Way(family: s.family, day: s.day, track: $0) }
        }
        let filters = WayMap.filters(ways)
        // Without the places nothing may leave, so a failed read is an error here and not an empty list.
        let hidden = forSharing ? try await SharedGround.hiding(sessions.compactMap(\.track), usual: [], store: store, now: now) : []
        return Page(map: WayMap.build(ways, families: families, year: year, detailM: detailM, hiding: hidden),
                    years: filters.years, families: filters.families)
    }

    // MARK: Places kept private

    public enum PlaceRefusal: String, Error, Codable, CaseIterable, Sendable {
        case position
        /// A stored place cannot be read: nothing is shared until it is removed or marked again.
        case unreadable
    }

    public static func places(store: WhoopStore) async throws -> [PrivacyPlace] {
        try await store.raceRecords(.privacyPlace).map { row in
            guard let p: PrivacyPlace = RaceLibrary.read(row) else { throw PlaceRefusal.unreadable }
            return p
        }
    }

    /// Marks a place, or changes the name, the position and the size of one. Near a middle that was in use before, also
    /// one of a deleted place, the new circle has that middle, so no two pictures say more than one of them.
    public static func savePlace(id: String? = nil, name: String, lat: Double, lon: Double, radiusM: Double = PrivacyPlace.usualRadiusM,
                                 store: WhoopStore, now: Int) async throws -> PrivacyPlace {
        let name = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        let marked = try await places(store: store), old = marked.first { $0.id == id }
        let former: [HiddenMiddle] = try await store.raceRecords(.formerPrivacyMiddle).compactMap(RaceLibrary.read)
        var random = SystemRandomNumberGenerator()
        guard let p = PrivacyPlace(id: id ?? UUID().uuidString, name: name, lat: lat, lon: lon, radiusM: radiusM,
                                   earlier: (old.map { [$0.middle] } ?? []) + marked.map(\.middle) + former, using: &random) else { throw PlaceRefusal.position }
        if let old, old.middle != p.middle { try await remember(old.middle, store: store, now: now) }
        try await RaceLibrary.write(.privacyPlace, id: p.id, p, store: store, now: now)
        return p
    }

    /// The place goes; the middle of its circle stays on the phone, without a name, for the case that the same door is
    /// marked again.
    public static func deletePlace(_ id: String, store: WhoopStore, now: Int) async throws {
        if let row = try await store.raceRecord(.privacyPlace, id: id), let old: PrivacyPlace = RaceLibrary.read(row) {
            try await remember(old.middle, store: store, now: now)
        }
        try await store.deleteRaceRecord(.privacyPlace, id: id)
    }

    /// Keeps a middle in use for good, so that the same door never gets a second circle.
    static func remember(_ m: HiddenMiddle, store: WhoopStore, now: Int) async throws {
        try await RaceLibrary.write(.formerPrivacyMiddle, id: "\(m.lat),\(m.lon)", m, store: store, now: now)
    }

    /// The ids of stored places that cannot be read. While there is one nothing is shared; the page offers to remove it.
    public static func unreadablePlaces(store: WhoopStore) async throws -> [String] {
        try await store.raceRecords(.privacyPlace).filter { (RaceLibrary.read($0) as PrivacyPlace?) == nil }.map(\.id)
    }

    /// The readable ones, for the wearer's own page. Sharing goes through `places`, which stops at one that is not.
    public static func readablePlaces(store: WhoopStore) async throws -> [PrivacyPlace] {
        try await store.raceRecords(.privacyPlace).compactMap(RaceLibrary.read)
    }

    /// The length of what a picture shows. A picture that prints this number says nothing about the hidden part; the whole
    /// distance beside a cut line tells how much is hidden, and with it about how far the door is.
    public static func shownMeters(_ lines: [[RouteFix]]) -> Double { lines.reduce(0) { $0 + RouteMatch.length($1) } }

    /// What a picture of one line may show: a route of the wearer, a round the app found. Its start and its end are hidden like those of a
    /// workout unless `showsEnds`. Empty: all of it lies near something hidden, and there is nothing to draw.
    public static func shared(_ line: [RouteFix], showsEnds: Bool = false, store: WhoopStore, now: Int, timeZone: TimeZone, toleranceM: Double = 5) async throws -> [[RouteFix]] {
        let line = line.filter(RouteTrack.isValid)
        guard line.count >= 2 else { return [] }
        let usual = try await SharedGround.habits(before: now, store: store, timeZone: timeZone)
        let hiding = try await SharedGround.hiding([RouteTrack(fixes: line, times: [], breaks: [])], usual: usual, showsEnds: showsEnds, store: store, now: now)
        return RoutePrivacy.forSharing(line, places: hiding, toleranceM: toleranceM)
    }
}

/// The words of the map and the private places.
public enum WayText {
    public static let empty = CatalogPhrase("ways.empty", "No ways yet. Record a session with a route.")
    public static let emptyFilter = CatalogPhrase("ways.emptyFilter", "No ways for this choice.")
    public static func uses(_ n: Int) -> CatalogPhrase {
        n == 1 ? CatalogPhrase("ways.uses.one", "Used once") : CatalogPhrase("ways.uses", "Used %lld times", [.int(n)])
    }
    public static let privacy = CatalogPhrase("ways.privacy", "Around these places no route is shown in pictures you share. The hidden circle is moved a little, so its middle is not the place itself.")
    public static let privacyLimit = CatalogPhrase("ways.privacy.limit", "If a picture also shows the distance of the whole session, others can estimate how much of the route is hidden. Files you export hold the whole route.")
    public static let nothingToShare = CatalogPhrase("ways.privacy.nothing", "All of this route lies near its start, its end, a stop or a place you keep private. There is no line to share.")

    public static func refusal(_ r: WayBook.PlaceRefusal) -> CatalogPhrase {
        switch r {
        case .position: return CatalogPhrase("ways.refusal.position", "This place has no usable position.")
        case .unreadable: return CatalogPhrase("ways.refusal.unreadable", "A private place could not be read. Remove it and mark it again before you share a route.")
        }
    }
}
