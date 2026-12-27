import Foundation
import StrandCore
import StrandTraining
import WhoopStore

/// Best times and stretches on Android: every `routes.*` operation over the shared `RouteDigests` and `RouteBook`.
@MainActor
enum CoreRoutes {
    struct Refreshed: Encodable { var left: Int; var due: [Key]; /** All that still wait, for "12 of 480". */ var open: Int }
    struct Key: Encodable {
        var deviceId: String, startTs: Int, sport: String
        init(_ k: WorkoutKey) { deviceId = k.deviceId; startTs = k.startTs; sport = k.sport }
    }
    struct BoardWire: Encodable { var board: BestTimes.Board; var title: String }
    struct BestsWire: Encodable { var family: String; var boards: [BoardWire]; var methodText: String; var withoutTimesText: String?; var emptyText: String? }
    struct SessionBestWire: Encodable { var best: RouteBook.SessionBest; var title: String; /** Only on the one the page names. */ var headline: String? }
    /// `shortest`: the least a stretch may be long.
    struct WayWire: Encodable { var meters: Double; var points: [RouteBook.Way.Point]; var shortest = RouteStretch.minMeters }
    struct StretchText: Encodable { var passes: String; var previous: String? }
    /// `texts` by the stretch's id.
    struct StretchesWire: Encodable { var stretches: RouteBook.Stretches; var texts: [String: StretchText]; var foundName: String; var emptyText: String? }

    static func run(_ op: String, _ args: [String: Any], store: WhoopStore) async -> String {
        let clock = CoreClock(args)
        let family = (args["family"] as? String).flatMap(PlannedDay.Family.init(rawValue:))
        let badArgs = #"{"error":"args"}"#
        do {
            switch op {
            case "routes.refresh":
                // Fills what the store can fill, and names the workouts whose timed points the phone should hand over.
                let left = try await RouteDigests.refresh(store: store, files: args["files"] as? [String: String] ?? [:],
                                                          limit: (args["limit"] as? NSNumber)?.intValue ?? 200, now: clock.now)
                return CoreRead.json(Refreshed(left: left, due: try await RouteDigests.due(store: store).map(Key.init), open: try await RouteDigests.due(store: store, limit: .max).count))
            case "routes.put":
                guard let key = CoreMeasures.key(args), let points: [TimedFix] = CoreMeasures.decode(args["points"]) else { return badArgs }
                return CoreRead.json(["ok": try await RouteDigests.put(points, for: key, store: store, now: clock.now)])
            case "routes.best":
                guard let family else { return badArgs }
                let b = try await RouteBook.bests(family, store: store, timeZone: clock.timeZone)
                return CoreRead.json(BestsWire(family: family.rawValue, boards: b.boards.map { BoardWire(board: $0, title: CorePhrase.text(RouteText.distance($0.distanceM))) },
                                               methodText: CorePhrase.text(RouteText.method), withoutTimesText: RouteText.withoutTimes(b.withoutTimes).map(CorePhrase.text),
                                               emptyText: b.boards.isEmpty ? CorePhrase.text(RouteText.noBests) : nil))
            case "routes.session":
                guard let key = CoreMeasures.key(args) else { return badArgs }
                let bests = try await RouteBook.bests(in: key, store: store, timeZone: clock.timeZone), named = RouteBook.headline(bests)
                return CoreRead.json(bests.map { b in
                    let title = CorePhrase.text(RouteText.distance(b.mark.distanceM))
                    return SessionBestWire(best: b, title: title, headline: b == named ? RouteText.headline(b, distance: title).map(CorePhrase.text) : nil)
                })
            case "routes.way":
                // The way of a session with its metres, to mark a stretch; refused when it can hold none.
                guard let key = CoreMeasures.key(args) else { return badArgs }
                guard let way = try await RouteBook.way(key, store: store, timeZone: clock.timeZone) else { throw RouteBook.StretchRefusal.noRoute }
                return CoreRead.json(WayWire(meters: way.meters, points: way.points))
            case "routes.stretches":
                guard let family else { return badArgs }
                let s = try await RouteBook.stretches(family, store: store, timeZone: clock.timeZone)
                return CoreRead.json(StretchesWire(stretches: s, texts: Dictionary((s.named + s.found).map {
                    ($0.stretch.id, StretchText(passes: CorePhrase.text(RouteText.passes($0.rows.count)), previous: RouteText.sincePrevious($0.secondsToPrevious).map(CorePhrase.text)))
                }) { a, _ in a }, foundName: CorePhrase.text(RouteText.foundName),
                                                   emptyText: s.named.isEmpty && s.found.isEmpty ? CorePhrase.text(RouteText.noStretches) : nil))
            case "routes.nameStretch":
                guard let stretch: RouteStretch = CoreMeasures.decode(args["stretch"]) else { return badArgs }
                return CoreRead.json(try await RouteBook.name(stretch, args["name"] as? String ?? "", store: store, now: clock.now))
            case "routes.markStretch":
                guard let key = CoreMeasures.key(args), let from = (args["fromM"] as? NSNumber)?.doubleValue,
                      let to = (args["toM"] as? NSNumber)?.doubleValue else { return badArgs }
                return CoreRead.json(try await RouteBook.mark(args["name"] as? String ?? "", in: key, fromM: from, toM: to, store: store,
                                                              timeZone: clock.timeZone, now: clock.now))
            case "routes.forgetStretch":
                guard let id = args["id"] as? String else { return badArgs }
                try await RouteBook.forget(id, store: store)
                return #"{"ok":true}"#
            default:
                return #"{"error":"unknownOp"}"#
            }
        } catch let r as RouteBook.StretchRefusal {
            return CoreRead.json(["error": r.rawValue, "text": CorePhrase.text(RouteText.refusal(r))])
        } catch {
            return #"{"error":"write"}"#
        }
    }
}
