import Foundation
import StrandCore
import WhoopStore

/// The one yes or no for the weather of past workouts, on Android, over the shared `PastWeather`.
enum CorePastWeather {
    struct WeatherWire: Encodable { var consent: Bool?; var title: String, text: String, yes: String, no: String, off: String }

    /// `weather.past.read` and `weather.past.set {on}`.
    static func run(_ op: String, _ args: [String: Any], store: WhoopStore) async -> String {
        typealias T = PastWeatherText
        do {
            switch op {
            case "weather.past.read":
                return CoreRead.json(WeatherWire(consent: try await PastWeather.consent(store), title: CorePhrase.text(T.title), text: CorePhrase.text(T.text), yes: CorePhrase.text(T.yes), no: CorePhrase.text(T.no),
                                                 off: CorePhrase.text(T.off)))
            case "weather.past.set":
                guard let on = args["on"] as? Bool else { return #"{"error":"args"}"# }
                try await PastWeather.setConsent(on, store: store)
                return #"{"ok":true}"#
            default: return #"{"error":"unknownOp"}"#
            }
        } catch { return #"{"error":"write"}"# }
    }
}
