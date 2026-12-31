import Foundation
import StrandCore
import StrandTraining
import WhoopStore

/// The wearer's own routes for today on Android: `routes.suggest` over `RouteSuggestions`.
@MainActor
enum CoreRouteSuggestions {
    struct SuggestionWire: Encodable { var suggestion: OwnRoutes.Suggestion; var polyline: String; var whyText: String?; var usesText: String; var climbUnknownText: String?
        /// `way` when the session of the day asked: then there is a reason to give.
        init(_ s: OwnRoutes.Suggestion, _ way: SessionWay?) {
            suggestion = s
            suggestion.line = []
            polyline = RouteMatch.encode(s.line)
            whyText = way.map { CorePhrase.text(RouteSuggestionText.why(s, $0)) }
            usesText = CorePhrase.text(WayText.uses(s.times))
            climbUnknownText = s.climbM == nil ? CorePhrase.text(RouteSuggestionText.climbUnknown) : nil
        }
    }
    struct Wire: Encodable {
        var way: SessionWay?
        var ways: Int
        var suggestions: [SuggestionWire]
        var missing: OwnRoutes.Missing?
        var missingText: String?
        var nearestM: Double?
        var nearestText: String?
        var title = CorePhrase.text(RouteSuggestionText.title)
        var methodText = CorePhrase.text(RouteSuggestionText.method)
    }

    /// `session` (a `StudioSession`), or `kind` and `family` with `meters` or `minutes`; `near` as `{lat, lon}` when the phone knows it.
    static func run(_ args: [String: Any], store: WhoopStore) async -> String {
        let clock = CoreClock(args)
        func number(_ key: String) -> Double? { (args[key] as? NSNumber)?.doubleValue }
        let ask: RouteSuggestions.Ask
        if let raw = args["session"] {
            guard let s: StudioSession = CoreMeasures.decode(raw) else { return #"{"error":"args"}"# }
            ask = .session(s)
        } else {
            guard let kind = (args["kind"] as? String).flatMap(SessionWay.Kind.init(rawValue:)),
                  let family = (args["family"] as? String).flatMap(PlannedDay.Family.init(rawValue:)),
                  number("meters") != nil || number("minutes") != nil else { return #"{"error":"args"}"# }
            ask = .length(kind, family, meters: number("meters"), seconds: number("minutes").map { $0 * 60 })
        }
        let near: RouteFix? = CoreMeasures.decode(args["near"])
        if args["near"] != nil, near == nil || abs(near!.lat) > 90 || abs(near!.lon) > 180 { return #"{"error":"args"}"# }
        guard let r = try? await RouteSuggestions.read(ask, near: near, store: store, now: clock.now, timeZone: clock.timeZone) else { return #"{"error":"read"}"# }
        return CoreRead.json(Wire(way: r.way, ways: r.ways, suggestions: r.way.map { way in
            r.suggestions.map { SuggestionWire($0, way) }
        } ?? [], missing: r.missing, missingText: r.missing.map { CorePhrase.text(RouteSuggestionText.missing($0)) }, nearestM: r.nearestM,
                                  nearestText: r.nearestM == nil ? nil : CorePhrase.text(RouteSuggestionText.nearest)))
    }
}
