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
    /// How the way is named when a workout follows it: `session:<device|start|sport>`, `course:<id>`, `plan:<id>` or `line:<polyline>`.
    let id: String
    let title: String
    let line: [RouteFix]
    /// What may be kept and given on of it, where that is less than what is shown (`RoutePlan.kept`).
    var keptLine: [RouteFix]?
    let facts: [Fact]
    /// Sentences under the figures: why it fits, what to look out for.
    var notes: [String] = []
    /// "Used 12 times", for a row.
    var taken: String?
    /// The last workout on it.
    var workout: Workout?
    /// Set when the way comes out of map data.
    var credit: String?
    /// Set for a route the wearer planned: it can be changed, deleted and given on as a file.
    var plannedId: String?
    /// What a file or a picture of it leaves out.
    var exportNote: String?
    /// The sport it is meant for, for the start of a workout on it.
    var family: PlannedDay.Family?
    /// Following asks for a line of some length.
    var canBeFollowed = true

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

    /// `way` when the session of the day asked: then the page says why it fits.
    init(_ s: OwnRoutes.Suggestion, way: SessionWay?) {
        id = "session:\(s.sessionId)"
        title = RaceUnits.distance(s.distanceM)
        line = s.line
        facts = [Fact(label: String(localized: "Distance"), value: RaceUnits.distance(s.distanceM)), Self.climb(s.climbM), Self.time(s.fromSeconds, s.toSeconds),
                 Fact(label: String(localized: "Shape"), value: Self.shape(isLoop: s.isLoop)),
                 Fact(label: String(localized: "Times taken"), value: WayText.uses(s.times).words),
                 Fact(label: String(localized: "Last time"), value: StudioDateText.dayOfMonth(s.lastDay))].compactMap { $0 }
        notes = way.map { [RouteSuggestionText.why(s, $0).words] } ?? []
        workout = Workout(sessionId: s.sessionId)
    }

    init(_ t: OwnRoutes.Turned) {
        id = "line:\(RouteMatch.encode(t.line))"
        title = RaceUnits.distance(t.distanceM)
        line = t.line
        facts = [Fact(label: String(localized: "Distance"), value: RaceUnits.distance(t.distanceM)), Fact(label: String(localized: "Shape"), value: RoutePlanText.shape(.outAndBack).words),
                 Fact(label: LoopText.turnsAfter.words, value: RaceUnits.distance(t.turnsAtM)), Self.time(t.seconds, nil),
                 Fact(label: String(localized: "Times taken"), value: WayText.uses(t.times).words)].compactMap { $0 }
        notes = [LoopText.turned.words]
        taken = "\(LoopText.turnsAfter.words) \(RaceUnits.distance(t.turnsAtM))"
        workout = Workout(sessionId: t.sessionId)
        family = workout.map { SessionMeasures.family(sport: $0.sport) }
    }

    init(_ s: LoopRoutes.Suggestion) {
        let known = s.knownShare.map { LoopText.known($0).words }
        id = "line:\(RouteMatch.encode(s.line))"
        title = RaceUnits.distance(s.meters)
        line = s.line
        facts = [Fact(label: String(localized: "Distance"), value: RaceUnits.distance(s.meters)),
                 Fact(label: String(localized: "Climb"), value: String(localized: "About \(RaceUnits.height(Double(s.climbAboutM)))")),
                 Self.time(s.seconds, nil), Fact(label: String(localized: "Up and down"), value: LoopText.terrain(s.terrain).words),
                 Fact(label: String(localized: "Surface"), value: LoopText.ground(s.ground).words),
                 known.map { Fact(label: String(localized: "Known ways"), value: $0) }].compactMap { $0 }
        notes = s.notes.map { LoopText.note($0).words }
        taken = known
        credit = RouteCredits.line.words
    }

    /// `seconds` at the wearer's own pace, where it is known.
    init(_ planned: PlannedRouteBook.Entry, seconds: Double? = nil) {
        id = LiveWorkoutExtras.Follow.planned + planned.id
        title = planned.name.isEmpty ? "\(StudioKind.name(planned.family)), \(RaceUnits.distance(planned.distanceM))" : planned.name
        line = planned.line
        facts = [Fact(label: String(localized: "Distance"), value: RaceUnits.distance(planned.distanceM)),
                 Fact(label: String(localized: "Climb"), value: Self.climbWords(aboutM: planned.climbAboutM)), Self.time(seconds, nil),
                 Fact(label: String(localized: "Sport"), value: StudioKind.name(planned.family)),
                 Fact(label: String(localized: "Shape"), value: Self.shape(isLoop: planned.isLoop))].compactMap { $0 }
        taken = String(localized: "Planned by you")
        credit = planned.usesMapData ? RouteCredits.line.words : nil
        plannedId = planned.id
        if planned.usesApple {
            keptLine = planned.keptLine
            exportNote = RoutePlanText.onlyPoints.words
        }
        if planned.isBare { notes = [RoutePlanText.bare.words] }
        family = planned.family
        canBeFollowed = planned.canBeFollowed
    }

    /// Climb out of map data or a file, rounded, in the wearer's unit.
    static func climbWords(aboutM: Int?) -> String {
        guard let aboutM, aboutM > 0 else { return RoutePlanText.climb(aboutM.map(Double.init)).words }
        return String(localized: "About \(RaceUnits.height(Double(aboutM)))")
    }

    /// How a workout takes it along.
    func follow(isReversed: Bool = false) -> LiveWorkoutExtras.Follow {
        .init(id: id, title: title, line: RouteMatch.encode(keptLine ?? line), isReversed: isReversed, found: keptLine == nil ? nil : RouteMatch.encode(line))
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

    /// The figures with the time that came out section by section, where there is one.
    func facts(seconds: Double?) -> [Fact] {
        guard let time = Self.time(seconds, nil) else { return facts }
        return facts.contains { $0.id == time.id } ? facts.map { $0.id == time.id ? time : $0 } : facts
    }

    /// The two figures that tell it from the others, for a row.
    var summary: String {
        // A name of the wearer's own does not say how far it is.
        let shown = plannedId == nil ? facts.dropFirst().prefix(2) : facts.prefix(2)
        return shown.map(\.value).joined(separator: " · ")
    }
}

extension RouteFix {
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: lat, longitude: lon) }
}
#endif
