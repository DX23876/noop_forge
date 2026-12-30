import Foundation
import StrandCore
import StrandTraining
import WhoopStore

/// The wearer's own routes on Android: `routes.own` over `OwnRouteBook`.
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
    struct PlannedWire: Encodable { var id: String, title: String, family: String, distanceM: Double, climbText: String, isLoop: Bool, canBeFollowed: Bool, polyline: String, creditText: String? }
    struct Wire: Encodable { var routes: [RouteWire]; var courses: [CourseWire]; var planned: [PlannedWire]; var families: [FamilyWire]; var emptyText = CorePhrase.text(RouteSuggestionText.missing(.noRoutes)) }

    static func run(_ args: [String: Any], store: WhoopStore) async -> String {
        let clock = CoreClock(args)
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
            PlannedWire(id: p.id, title: p.name.isEmpty ? StudioKind.name(p.family) : p.name, family: p.family.rawValue, distanceM: p.distanceM,
                        climbText: CorePhrase.text(RoutePlanText.climb(p.climbAboutM.map(Double.init))), isLoop: p.isLoop, canBeFollowed: p.canBeFollowed,
                        polyline: RouteMatch.encode(p.line), creditText: p.usesMapData ? CorePhrase.text(RouteCredits.line) : nil)
        }, families: page.families.map(FamilyWire.init)))
    }
}
