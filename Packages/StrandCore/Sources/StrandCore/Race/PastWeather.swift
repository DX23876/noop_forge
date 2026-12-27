// i18n: data (catalogue phrases; English and German stand in docs/fork/handoff/core-gaps-strings.md until the catalogue has them)
import Foundation
import StrandTraining
import WhoopStore

// PastWeather.swift: the one yes or no for the weather of past workouts.
//
// The heat form and "Are you getting fitter" both want to know how warm it was. Both ask the same question and read the same answer.
// It is not the yes for the weather of a race (`RaceWeatherKeeper.consent`): that one sends a place in the future, this one the places and
// days of workouts that were. Without a yes the core names no hours to fetch and uses none it is handed.
//
// Analysis migration required: no.

public enum PastWeather {
    /// `coreSetting`: 1 yes, 0 no, absent never asked. Both phones and a backup share it.
    static let key = "weather.past"

    public static func consent(_ store: WhoopStore) async throws -> Bool? { try await store.coreSetting(key).map { $0 > 0 } }
    /// A no also deletes the hours that were kept.
    public static func setConsent(_ on: Bool, store: WhoopStore) async throws {
        try await store.setCoreSetting(key, on ? 1 : 0)
        if !on { try await store.deleteRaceRecords(.pastWeather) }
    }

    /// What a page does about it.
    public struct Gate: Equatable, Sendable {
        /// The hours that may be read.
        public var weather: [HeatHour]
        var consent: Bool?
        /// The hours to fetch: none without a yes.
        public func needs(_ n: [HeatNeed]) -> [HeatNeed] { consent == true ? n : [] }
        /// Ask, because weather is missing and nobody was asked yet. A no is not asked again; the switch stays findable.
        public func asks(_ n: [HeatNeed]) -> Bool { consent == nil && !n.isEmpty }
    }

    /// `weather` are hours the caller has beside the kept ones.
    public static func gate(_ weather: [HeatHour] = [], store: WhoopStore) async throws -> Gate {
        let c = try await consent(store)
        return Gate(weather: c == true ? weather + (try await shelf(store)).hours : [], consent: c)
    }

    // MARK: Fetched once and kept

    /// The kept hours, and what could not be had, so that it is not asked for at every opening.
    struct Shelf: Codable {
        struct Tried: Codable { var need: HeatNeed; var until: Int }
        var hours: [HeatHour] = []
        var tried: [Tried] = []
    }
    private static let shelfId = "hours"
    /// Longer than the half year "Are you getting fitter" looks back.
    static let keepDays = 200
    /// The pause after a try without a connection, and after an answer without the hour.
    static let retryS = 1_800, unknownS = 86_400
    /// Requests of one pass; the page reads again after it and comes for the rest.
    static let pass = 24

    private static func shelf(_ store: WhoopStore) async throws -> Shelf {
        try await store.raceRecord(.pastWeather, id: shelfId).flatMap(RaceLibrary.read) ?? Shelf()
    }

    /// The addresses to read for the hours a page named (`needs`). None without a yes, and none for what was just tried.
    public static func due(_ needs: [HeatNeed], store: WhoopStore, now: Int) async throws -> [OpenMeteo.PastRequest] {
        guard try await consent(store) == true else { return [] }
        let shelf = try await shelf(store), blocked = Set(shelf.tried.filter { $0.until > now }.map(\.need)).union(shelf.hours.map { HeatNeed(lat: $0.lat, lon: $0.lon, ts: $0.ts) })
        return Array(OpenMeteo.past(needs.filter { !blocked.contains($0) }, now: now).prefix(pass))
    }

    /// Keeps what came back for `due`'s requests, in their order; nil for one that failed. True when an hour is new, so a page reads
    /// itself again. An answer that arrives after a no is dropped.
    @discardableResult
    public static func keep(_ bodies: [Data?], for requests: [OpenMeteo.PastRequest], store: WhoopStore, now: Int) async throws -> Bool {
        guard try await consent(store) == true else { return false }
        var s = try await shelf(store), new = false
        s.tried.removeAll { $0.until <= now }
        s.hours.removeAll { $0.ts < now - keepDays * 86_400 }
        var known = Set(s.hours.map { HeatNeed(lat: $0.lat, lon: $0.lon, ts: $0.ts) })
        for (body, request) in zip(bodies, requests) {
            let hours = body.flatMap { try? OpenMeteo.pastHours($0, for: request) } ?? []
            for h in hours where known.insert(HeatNeed(lat: h.lat, lon: h.lon, ts: h.ts)).inserted { s.hours.append(h); new = true }
            let until = now + (body == nil ? retryS : unknownS)
            s.tried += request.hours.filter { !known.contains($0) }.map { Shelf.Tried(need: $0, until: until) }
        }
        try await RaceLibrary.write(.pastWeather, id: shelfId, s, store: store, now: now)
        return new
    }
}

public enum PastWeatherText {
    public static let title = CatalogPhrase("weather.past.title", "How warm was it?")
    public static let text = CatalogPhrase("weather.past.text", "Heat makes the same run harder. To take it into account, the app can ask Open-Meteo, a public weather service, about the hours of your workouts. It sends the day and the place rounded to about 10 km, and nothing about you.")
    public static let yes = CatalogPhrase("weather.past.yes", "Turn weather on")
    public static let no = CatalogPhrase("weather.past.no", "No, thanks")
    public static let off = CatalogPhrase("weather.past.off", "Without weather, heat is not taken into account.")
}
