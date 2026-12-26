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
    /// After a no the phone deletes the hours it kept.
    public static func setConsent(_ on: Bool, store: WhoopStore) async throws { try await store.setCoreSetting(key, on ? 1 : 0) }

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

    public static func gate(_ weather: [HeatHour], store: WhoopStore) async throws -> Gate {
        let c = try await consent(store)
        return Gate(weather: c == true ? weather : [], consent: c)
    }
}

public enum PastWeatherText {
    public static let title = CatalogPhrase("weather.past.title", "How warm was it?")
    public static let text = CatalogPhrase("weather.past.text", "Heat makes the same run harder. To take it into account, the app can ask Open-Meteo, a public weather service, about the hours of your workouts. It sends the day and the place rounded to about 10 km, and nothing about you.")
    public static let yes = CatalogPhrase("weather.past.yes", "Turn weather on")
    public static let no = CatalogPhrase("weather.past.no", "No, thanks")
    public static let off = CatalogPhrase("weather.past.off", "Without weather, heat is not taken into account.")
}
