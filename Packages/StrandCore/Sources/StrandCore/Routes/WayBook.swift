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

    /// `forSharing` hides the marked places; the wearer's own screen shows everything.
    public static func page(store: WhoopStore, families: Set<PlannedDay.Family>? = nil, year: Int? = nil, detailM: Double = 5,
                            forSharing: Bool = false, timeZone: TimeZone) async throws -> Page {
        let ways = try await RouteDigests.sessions(store: store, tracks: true, timeZone: timeZone).compactMap { s in
            s.track.map { WayMap.Way(family: s.family, day: s.day, track: $0) }
        }
        let filters = WayMap.filters(ways)
        // Without the places nothing may leave, so a failed read is an error here and not an empty list.
        let hidden = forSharing ? try await places(store: store) : []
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

    /// Marks a place, or changes the name and size of one. A place that is moved by more than a few metres is drawn
    /// anew; the same position keeps its hidden shift, so pictures from before and after give nothing more away.
    public static func savePlace(id: String? = nil, name: String, lat: Double, lon: Double, radiusM: Double = PrivacyPlace.usualRadiusM,
                                 store: WhoopStore, now: Int) async throws -> PrivacyPlace {
        let name = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        var random = SystemRandomNumberGenerator()
        guard var p = PrivacyPlace(id: id ?? UUID().uuidString, name: name, lat: lat, lon: lon, radiusM: radiusM, using: &random) else { throw PlaceRefusal.position }
        if let id, var old = try await places(store: store).first(where: { $0.id == id }),
           RouteMatch.length([RouteFix(lat: old.lat, lon: old.lon), RouteFix(lat: lat, lon: lon)]) < 25 {
            old.name = name
            old.resize(radiusM)
            p = old
        }
        try await RaceLibrary.write(.privacyPlace, id: p.id, p, store: store, now: now)
        return p
    }

    public static func deletePlace(_ id: String, store: WhoopStore) async throws { try await store.deleteRaceRecord(.privacyPlace, id: id) }

    /// What a picture of one line may show. Empty: all of it lies near a marked place, and there is nothing to draw.
    public static func shared(_ line: [RouteFix], store: WhoopStore, toleranceM: Double = 5) async throws -> [[RouteFix]] {
        RoutePrivacy.forSharing(line, places: try await places(store: store), toleranceM: toleranceM)
    }
}

/// The words of the map and the private places.
public enum WayText {
    public static let empty = CatalogPhrase("ways.empty", "No ways yet. Record a session with a route.")
    public static let emptyFilter = CatalogPhrase("ways.emptyFilter", "No ways for this choice.")
    public static func uses(_ n: Int) -> CatalogPhrase {
        n == 1 ? CatalogPhrase("ways.uses.one", "Used once") : CatalogPhrase("ways.uses", "Used %lld times", [.int(n)])
    }
    public static let privacy = CatalogPhrase("ways.privacy", "Around these places no route is shown in pictures you share. The hidden circle is moved a little, so its middle does not give the place away.")
    public static let privacyLimit = CatalogPhrase("ways.privacy.limit", "Distance and time on a picture still count the whole session. Files you export hold the whole route.")
    public static let nothingToShare = CatalogPhrase("ways.privacy.nothing", "This route lies near a place you keep private. There is no line to share.")

    public static func refusal(_ r: WayBook.PlaceRefusal) -> CatalogPhrase {
        switch r {
        case .position: return CatalogPhrase("ways.refusal.position", "This place has no usable position.")
        case .unreadable: return CatalogPhrase("ways.refusal.unreadable", "A private place could not be read. Remove it and mark it again before you share a route.")
        }
    }
}
