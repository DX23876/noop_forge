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
    /// `name` is empty for a route without one; `title` then says the sport.
    struct PlannedWire: Encodable { var id: String, name: String, title: String, family: String, distanceM: Double, climbAboutM: Int?, climbText: String, isLoop: Bool, canBeFollowed: Bool, polyline: String, creditText: String?
        /// Set when part of it came from Apple Maps on an iPhone: what the line lacks, and what a file holds.
        var bareText: String?, exportText: String? }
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
            PlannedWire(id: p.id, name: p.name, title: p.name.isEmpty ? StudioKind.name(p.family) : p.name, family: p.family.rawValue, distanceM: p.distanceM,
                        climbAboutM: p.climbAboutM, climbText: CorePhrase.text(RoutePlanText.climb(p.climbAboutM.map(Double.init))), isLoop: p.isLoop, canBeFollowed: p.canBeFollowed,
                        polyline: RouteMatch.encode(p.keptLine), creditText: p.usesMapData ? CorePhrase.text(RouteCredits.line) : nil,
                        bareText: p.isBare ? CorePhrase.text(RoutePlanText.bare) : nil, exportText: p.usesApple ? CorePhrase.text(RoutePlanText.onlyPoints) : nil)
        }, families: page.families.map(FamilyWire.init)))
    }
}
