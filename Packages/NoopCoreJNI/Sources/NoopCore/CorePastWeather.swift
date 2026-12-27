import Foundation
import StrandCore
import StrandTraining
import WhoopStore

/// The one yes or no for the weather of past workouts, on Android, over the shared `PastWeather`.
enum CorePastWeather {
    struct WeatherWire: Encodable { var consent: Bool?; var title: String, text: String, yes: String, no: String, off: String }

    struct DueWire: Encodable { var requests: [OpenMeteo.PastRequest] }

    /// `weather.past.read` and `weather.past.set {on}`; `weather.past.due {needs}` names the addresses for the hours a page is missing,
    /// `weather.past.keep {requests, bodies}` takes the answers in their order, null for one that failed.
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
            case "weather.past.due":
                guard let needs: [HeatNeed] = CoreMeasures.decode(args["needs"]) else { return #"{"error":"args"}"# }
                return CoreRead.json(DueWire(requests: try await PastWeather.due(needs, store: store, now: CoreClock(args).now)))
            case "weather.past.keep":
                guard let requests: [OpenMeteo.PastRequest] = CoreMeasures.decode(args["requests"]) else { return #"{"error":"args"}"# }
                let bodies = (args["bodies"] as? [Any] ?? []).map { ($0 as? String)?.data(using: .utf8) }
                return CoreRead.json(["new": try await PastWeather.keep(bodies, for: requests, store: store, now: CoreClock(args).now)])
            default: return #"{"error":"unknownOp"}"#
            }
        } catch { return #"{"error":"write"}"# }
    }
}
