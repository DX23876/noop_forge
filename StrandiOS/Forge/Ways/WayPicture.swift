#if os(iOS)
import StrandCore
import StrandTraining

/// What stands on a shared picture of ways. The lines have been through the core's hiding already.
struct WayPicture {
    struct Line {
        let points: [RouteFix]
        let level: Int
    }

    let lines: [Line]
    let bounds: [Double]?
    /// "Cycling, 2026".
    let title: String?
    let figure: String
    /// The name of the switch for `figure`.
    let option: String
    let credit: String?

    /// The map of all ways: where most of them lie, so that one far trip does not shrink the rest to a dot.
    init(_ map: WayMap, choice: WaysChoice) {
        lines = map.lines.compactMap { l in RouteMatch.decode(l.polyline).map { Line(points: $0, level: l.level) } }.sorted { $0.level < $1.level }
        bounds = map.usualBounds
        title = choice.words
        figure = String(localized: "\(map.sessions) workouts")
        option = String(localized: "Number of workouts")
        credit = nil
    }

    /// One way in the parts that may be seen. The figure is the length of those parts, so it does not give away what is hidden.
    init(_ shown: [[RouteFix]], credit: String?) {
        lines = shown.map { Line(points: $0, level: 3) }
        bounds = WayFit.bounds(shown)
        title = nil
        figure = RaceUnits.distance(WayBook.shownMeters(shown))
        option = String(localized: "Length of the line you see")
        self.credit = credit
    }
}
#endif
