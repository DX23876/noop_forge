import Foundation
import StrandCore
import StrandTraining
import WhoopStore

/// The wearer's own routes on Android: `routes.own` over `OwnRouteBook`, `routes.shelf` and `routes.favourite` over `RouteShelf`.
@MainActor
enum CoreOwnRoutes {
    /// A sport with its word and its symbol, as the Studio names them.
    struct FamilyWire: Encodable {
        var id: String, text: String, symbol: String
        init(_ f: PlannedDay.Family) { id = f.rawValue; text = StudioKind.name(f); symbol = StudioKind.symbol(f) }
    }
    struct RouteWire: Encodable { var route: OwnRoutes.Own; var polyline: String; var usesText: String; var climbUnknownText: String? }
    struct CourseWire: Encodable { var course: OwnRouteBook.Course; var polyline: String }
    /// A way the wearer planned. `title` is their name for it, or the sport's word.
    /// `name` is empty for a route without one; `title` then says the sport.
    struct PlannedWire: Encodable { var id: String, name: String, title: String, family: String, distanceM: Double, climbAboutM: Int?, climbText: String, isLoop: Bool, canBeFollowed: Bool, polyline: String, creditText: String?
        /// Set when part of it came from Apple Maps on an iPhone: what the line lacks, and what a file holds.
        var bareText: String?, exportText: String? }
    struct Wire: Encodable { var routes: [RouteWire]; var courses: [CourseWire]; var planned: [PlannedWire]; var families: [FamilyWire]
        /// Handed back to `routes.shelf` as they are. The first `few` of its answer without a wish stand on the page itself.
        var items: [RouteShelf.Item], few = RouteShelf.few
        var orders = RouteShelf.Order.allCases.map { CoreWayPlan.Choice(id: $0.rawValue, text: CorePhrase.text(RouteShelfText.order($0))) }
        var emptyText = CorePhrase.text(RouteSuggestionText.missing(.noRoutes)) }

    /// A way of the list with how far it starts from the wearer, where that was asked for.
    struct ShelfRow: Encodable { var id: String, isFavourite: Bool, awayM: Double? }
    struct ShelfWire: Encodable { var rows: [ShelfRow], emptyText: String? }

    static func run(_ op: String, _ args: [String: Any], store: WhoopStore) async -> String {
        let clock = CoreClock(args)
        switch op {
        case "routes.shelf":
            guard let items: [RouteShelf.Item] = CoreMeasures.decode(args["items"]) else { return #"{"error":"args"}"# }
            var from: RouteFix?
            if let lat = (args["lat"] as? NSNumber)?.doubleValue, let lon = (args["lon"] as? NSNumber)?.doubleValue { from = RouteFix(lat: lat, lon: lon) }
            let order = (args["order"] as? String).flatMap(RouteShelf.Order.init(rawValue:)) ?? .favourites
            let family = (args["family"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            let wish = RouteShelf.Wish(search: args["search"] as? String ?? "", family: family, order: order, from: from)
            let rows = RouteShelf.shown(items, wish).map { i -> ShelfRow in
                let away: Double? = from.flatMap { f in i.start.map { RouteMatch.distance($0, f) } }
                return ShelfRow(id: i.id, isFavourite: i.isFavourite, awayM: away)
            }
            return CoreRead.json(ShelfWire(rows: rows, emptyText: rows.isEmpty ? CorePhrase.text(RouteShelfText.nothing) : nil))
        case "routes.favourite":
            guard let id = args["way"] as? String, let line = (args["polyline"] as? String).flatMap(RouteMatch.decode) else { return #"{"error":"args"}"# }
            if let on = args["on"] as? Bool {
                do { try await RouteShelf.mark(id, line: line, isFavourite: on, store: store, now: clock.now) } catch { return #"{"error":"write"}"# }
            }
            guard let marked = try? await RouteShelf.isFavourite(id, line: line, store: store) else { return #"{"error":"read"}"# }
            return CoreRead.json(["isFavourite": marked])
        case "routes.own": break
        default: return #"{"error":"unknownOp"}"#
        }
        guard let page = try? await OwnRouteBook.page(store: store, now: clock.now, timeZone: clock.timeZone) else { return #"{"error":"read"}"# }
        return CoreRead.json(Wire(routes: page.routes.map { r in
            var bare = r
            bare.line = []
            return RouteWire(route: bare, polyline: RouteMatch.encode(r.line), usesText: CorePhrase.text(WayText.uses(r.times)),
                             climbUnknownText: r.climbM == nil ? CorePhrase.text(RouteSuggestionText.climbUnknown) : nil)
        }, courses: page.courses.map { c in
            var bare = c
            bare.line = []
            return CourseWire(course: bare, polyline: RouteMatch.encode(c.line))
        }, planned: page.planned.map { p in
            PlannedWire(id: p.id, name: p.name, title: p.name.isEmpty ? StudioKind.name(p.family) : p.name, family: p.family.rawValue, distanceM: p.distanceM,
                        climbAboutM: p.climbAboutM, climbText: CorePhrase.text(RoutePlanText.climb(p.climbAboutM.map(Double.init))), isLoop: p.isLoop, canBeFollowed: p.canBeFollowed,
                        polyline: RouteMatch.encode(p.keptLine), creditText: p.usesMapData ? CorePhrase.text(RouteCredits.line) : nil,
                        bareText: p.isBare ? CorePhrase.text(RoutePlanText.bare) : nil, exportText: p.usesApple ? CorePhrase.text(RoutePlanText.onlyPoints) : nil)
        }, families: page.families.map(FamilyWire.init), items: RouteShelf.items(page) { StudioKind.name($0) }))
    }
}
