import Foundation
import StrandCore
import StrandTraining
import WhoopStore

/// The picture of a workout for somebody else, on Android, over the shared `ShareBook`. A workout is named by `deviceId`, `startTs` and
/// `sport`. `share.workout.place` asks whether the usual start is a private place (yes is `ways.savePlace`, no is
/// `share.workout.notPrivate`), `share.workout.picture` gives what may be drawn.
@MainActor
enum CoreShare {
    struct FieldWire: Encodable { var key: String, text: String, onByDefault: Bool }
    struct PlaceWire: Encodable {
        var ask: Bool
        var lat: Double?, lon: Double?, radiusM: Double?, sessions: Int?
        var text: String?, whatText: String?, yesText: String?, noText: String?
    }
    struct PictureWire: Encodable {
        var polylines: [String]
        var family: String
        var sport: String?, day: String?
        var distanceM: Double?, seconds: Double?, secondsPerKm: Double?, climbM: Double?, pulse: Double?
        var isCut: Bool, allHidden: Bool
        var leftOut: [String]
        var noteText: String?
        var fields: [FieldWire], showEndsText: String, wholeDistanceText: String
    }

    static func run(_ op: String, _ args: [String: Any], store: WhoopStore) async -> String {
        let clock = CoreClock(args)
        func number(_ k: String) -> Double? { (args[k] as? NSNumber)?.doubleValue }
        do {
            if op == "share.workout.notPrivate" {
                guard let lat = number("lat"), let lon = number("lon") else { return #"{"error":"args"}"# }
                try await ShareBook.notPrivate(lat: lat, lon: lon, store: store, now: clock.now)
                return #"{"ok":true}"#
            }
            if op == "share.workout.place" {
                // A workout, any other line as `polyline`, or `map`: true for the map of all ways.
                let subject: ShareBook.Subject
                if let key = CoreMeasures.key(args) { subject = .workout(key) } else if let line = (args["polyline"] as? String).flatMap(RouteMatch.decode) { subject = .line(line) } else if args["map"] as? Bool == true { subject = .map } else { return #"{"error":"args"}"# }
                guard let q = try await ShareBook.placeQuestion(for: subject, store: store, now: clock.now, timeZone: clock.timeZone) else { return CoreRead.json(PlaceWire(ask: false)) }
                return CoreRead.json(PlaceWire(ask: true, lat: q.spot.lat, lon: q.spot.lon, radiusM: q.radiusM, sessions: q.spot.sessions, text: CorePhrase.text(q.text),
                                               whatText: CorePhrase.text(ShareText.what), yesText: CorePhrase.text(ShareText.yes), noText: CorePhrase.text(ShareText.no)))
            }
            guard let key = CoreMeasures.key(args) else { return #"{"error":"args"}"# }
            switch op {
            case "share.workout.picture":
                var o = ShareBook.Options()
                if let f = args["fields"] as? [String] { o.fields = Set(f.compactMap(ShareBook.Field.init(rawValue:))) }
                if let raw = args["distance"] as? String {
                    guard let d = ShareBook.Options.Distance(rawValue: raw) else { return #"{"error":"args"}"# }
                    o.distance = d
                }
                o.showsEnds = args["showEnds"] as? Bool ?? false
                o.toleranceM = number("toleranceM") ?? o.toleranceM
                guard let p = try await ShareBook.picture(of: key, options: o, store: store, now: clock.now, timeZone: clock.timeZone) else { return #"{"error":"workout"}"# }
                return CoreRead.json(PictureWire(polylines: p.lines.map(RouteMatch.encode), family: p.family.rawValue, sport: p.sport, day: p.day, distanceM: p.distanceM,
                                                 seconds: p.seconds, secondsPerKm: p.secondsPerKm, climbM: p.climbM, pulse: p.pulse, isCut: p.isCut, allHidden: p.allHidden,
                                                 leftOut: p.leftOut.map(\.rawValue), noteText: p.note.map(CorePhrase.text),
                                                 fields: ShareBook.Field.allCases.map { FieldWire(key: $0.rawValue, text: CorePhrase.text(ShareText.field($0)), onByDefault: $0.isOnByDefault) },
                                                 showEndsText: CorePhrase.text(ShareText.showEnds), wholeDistanceText: CorePhrase.text(ShareText.wholeDistance)))
            default: return #"{"error":"unknownOp"}"#
            }
        } catch let r as WayBook.PlaceRefusal {
            return CoreRead.json(["error": r.rawValue, "text": CorePhrase.text(WayText.refusal(r))])
        } catch { return #"{"error":"read"}"# }
    }
}
