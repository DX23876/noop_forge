#if os(iOS)
import CoreLocation
import Foundation
import StrandCore
import StrandTraining

/// One way as its page shows it, whatever it comes from: a route the wearer took, the course of a race, a suggestion for a
/// session or a new loop.
///
/// Analysis migration required: no.
struct ShownWay: Identifiable, Equatable {
    /// How the way is named when a workout follows it: `session:<device|start|sport>`, `course:<id>` or `line:<polyline>`.
    let id: String
    let title: String
    let line: [RouteFix]
    let facts: [Fact]
    /// Sentences under the figures: why it fits, what to look out for.
    var notes: [String] = []
    /// "Used 12 times", for a row.
    var taken: String?
    /// The last workout on it.
    var workout: Workout?
    /// Set when the way comes out of map data.
    var credit: String?

    struct Fact: Identifiable, Equatable {
        let label: String
        let value: String
        var id: String { label }
    }

    struct Workout: Equatable {
        let startTs: Int
        let sport: String

        /// "device|start|sport", as the core names a session.
        init?(sessionId: String) {
            let parts = sessionId.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false)
            guard parts.count == 3, let start = Int(parts[1]) else { return nil }
            startTs = start
            sport = String(parts[2])
        }
    }

    init(_ own: OwnRoutes.Own) {
        id = "session:\(own.sessionId)"
        title = "\(StudioKind.name(own.family)), \(RaceUnits.distance(own.distanceM))"
        line = own.line
        facts = [Fact(label: String(localized: "Distance"), value: RaceUnits.distance(own.distanceM)), Self.climb(own.climbM),
                 Fact(label: String(localized: "Shape"), value: Self.shape(isLoop: own.isLoop)),
                 Fact(label: String(localized: "Times taken"), value: WayText.uses(own.times).words),
                 Fact(label: String(localized: "Last time"), value: StudioDateText.dayOfMonth(own.lastDay))]
        taken = WayText.uses(own.times).words
        workout = Workout(sessionId: own.sessionId)
    }

    init(_ course: OwnRouteBook.Course) {
        id = "course:\(course.id)"
        title = course.name
        line = course.line
        facts = [Fact(label: String(localized: "Distance"), value: RaceUnits.distance(course.distanceM)), Self.climb(course.climbM)]
        notes = [String(localized: "The course of your race, from the file you loaded.")]
    }

    init(_ s: OwnRoutes.Suggestion, way: SessionWay) {
        id = "session:\(s.sessionId)"
        title = RaceUnits.distance(s.distanceM)
        line = s.line
        facts = [Fact(label: String(localized: "Distance"), value: RaceUnits.distance(s.distanceM)), Self.climb(s.climbM), Self.time(s.fromSeconds, s.toSeconds),
                 Fact(label: String(localized: "Shape"), value: Self.shape(isLoop: s.isLoop)),
                 Fact(label: String(localized: "Times taken"), value: WayText.uses(s.times).words),
                 Fact(label: String(localized: "Last time"), value: StudioDateText.dayOfMonth(s.lastDay))].compactMap { $0 }
        notes = [RouteSuggestionText.why(s, way).words]
        workout = Workout(sessionId: s.sessionId)
    }

    init(_ s: LoopRoutes.Suggestion) {
        id = "line:\(RouteMatch.encode(s.line))"
        title = RaceUnits.distance(s.meters)
        line = s.line
        facts = [Fact(label: String(localized: "Distance"), value: RaceUnits.distance(s.meters)),
                 Fact(label: String(localized: "Climb"), value: String(localized: "About \(RaceUnits.height(Double(s.climbAboutM)))")),
                 Fact(label: String(localized: "Up and down"), value: LoopText.terrain(s.terrain).words), Self.time(s.seconds, nil),
                 Fact(label: String(localized: "Surface"), value: LoopText.ground(s.ground).words)].compactMap { $0 }
        notes = s.notes.map { LoopText.note($0).words }
        credit = RouteCredits.line.words
    }

    static func shape(isLoop: Bool) -> String { isLoop ? String(localized: "Loop") : String(localized: "One way") }

    private static func climb(_ meters: Double?) -> Fact {
        Fact(label: String(localized: "Climb"), value: meters.map(RaceUnits.height) ?? RouteSuggestionText.climbUnknown.words)
    }

    private static func time(_ from: Double?, _ to: Double?) -> Fact? {
        guard let from else { return nil }
        let first = DurationText.words(from / 60), last = to.map { DurationText.words($0 / 60) }
        return Fact(label: String(localized: "Time"), value: last.flatMap { $0 == first ? nil : String(localized: "\(first) to \($0)") } ?? first)
    }

    /// The two figures that tell it from the others, for a row.
    var summary: String { facts.dropFirst().prefix(2).map(\.value).joined(separator: " · ") }
}

extension RouteFix {
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: lat, longitude: lon) }
}
#endif
