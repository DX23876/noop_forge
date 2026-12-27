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
    struct Wire: Encodable { var routes: [RouteWire]; var courses: [CourseWire]; var families: [FamilyWire]; var emptyText = CorePhrase.text(RouteSuggestionText.missing(.noRoutes)) }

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
        }, families: page.families.map(FamilyWire.init)))
    }
}
