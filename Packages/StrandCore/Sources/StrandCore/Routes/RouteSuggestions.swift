// i18n: data (catalogue phrases; English and German stand in docs/fork/handoff/core-training-care-strings.md until the catalogue has them)
import Foundation
import StrandTraining
import WhoopStore

// RouteSuggestions.swift: up to three of the wearer's own recorded ways for the session of the day.
//
// Reads what the pages for best times and the map read (`RouteDigests`); call `RouteDigests.refresh` first, as they do. A line
// that leaves the app goes through `WayBook.shared`, as every other one.
//
// Analysis migration required: no. Computed when shown.

public enum RouteSuggestions {
    /// What today asks for: a session of the plan, or a kind and a length for a plan without steps.
    public enum Ask: Sendable {
        case session(StudioSession)
        case length(SessionWay.Kind, PlannedDay.Family, meters: Double?, seconds: Double?)

        var family: PlannedDay.Family { switch self { case .session(let s): return s.family; case .length(_, let f, _, _): return f } }
        func way(easy: Double?) -> SessionWay? {
            switch self {
            case .session(let s): return SessionWay(s, easyMetersPerSecond: easy)
            case .length(let k, let f, let m, let t): return SessionWay(k, f, meters: m, seconds: t, easyMetersPerSecond: easy)
            }
        }
    }

    /// `near` is used for this answer and written nowhere.
    public static func read(_ ask: Ask, near: RouteFix? = nil, store: WhoopStore, now: Int, timeZone: TimeZone) async throws -> OwnRoutes.Result {
        // Whether the session needs a way at all does not hang on the pace.
        guard ask.way(easy: 1) != nil else { var none = OwnRoutes.Result(); none.missing = .noSession; return none }
        let (past, easy) = try await past(ask.family, store: store, now: now, timeZone: timeZone)
        guard let way = ask.way(easy: easy) else { var none = OwnRoutes.Result(); none.missing = past.isEmpty ? .noRoutes : .noPace; return none }
        return OwnRoutes.suggest(way, past: past, near: near, today: WallClock.reading(now, timeZone: timeZone).day)
    }

    /// The wearer's easy speed in a sport, metres a second, for the time of a way they plan. nil until a session with a route is there.
    public static func easySpeed(_ family: PlannedDay.Family, store: WhoopStore, now: Int, timeZone: TimeZone) async throws -> Double? {
        try await past(family, store: store, now: now, timeZone: timeZone).easy
    }

    /// The recorded ways of a sport, and the wearer's easy speed on them in metres a second.
    static func past(_ family: PlannedDay.Family, store: WhoopStore, now: Int, timeZone: TimeZone) async throws -> (ways: [OwnRoutes.Past], easy: Double?) {
        let sessions = try await RouteDigests.sessions(store: store, tracks: true, families: [family], timeZone: timeZone).filter { $0.startTs <= now }
        let heights = Dictionary(grouping: try await store.workoutElevations(from: (sessions.map(\.startTs).min() ?? now) - 86_400, to: now), by: { $0.key.startTs })
        let past = sessions.compactMap { s in
            s.track.map { track in
                // The climb of whichever copy of the session has one, chosen as on the workout page.
                let climb = s.keys.lazy.compactMap { k in
                    heights[k.startTs].flatMap { WorkoutElevationRow.resolve(startTs: k.startTs, sport: k.sport, rowSource: k.deviceId, in: Dictionary(uniqueKeysWithValues: $0.map { ($0.key, $0.value) })) }
                }.first?.ascentM
                return OwnRoutes.Past(id: s.id, day: s.day, startTs: s.startTs, track: track, seconds: s.seconds, climbM: climb)
            }
        }
        let easy = OwnRoutes.easySpeed(past, best: BestTimes.boards(sessions.map(RouteBook.entry), family: family), family: family)
        return (past, easy)
    }
}

/// The words around the suggestions.
public enum RouteSuggestionText {
    public static let title = CatalogPhrase("ownRoutes.title", "Your routes for today")
    public static let method = CatalogPhrase("ownRoutes.method", "From routes you recorded. The time comes from your usual pace.")
    public static let climbUnknown = CatalogPhrase("ownRoutes.climbUnknown", "Climb not measured")

    /// Why a way fits, in one sentence.
    public static func why(_ s: OwnRoutes.Suggestion, _ way: SessionWay) -> CatalogPhrase {
        let flat = s.isFlat == true
        switch way.kind {
        case .recovery:
            return flat ? CatalogPhrase("ownRoutes.why.recovery.flat", "About the right length for a recovery day, and flat.") : CatalogPhrase("ownRoutes.why.recovery", "About the right length for a recovery day.")
        case .easy:
            return flat ? CatalogPhrase("ownRoutes.why.easy.flat", "About the right length for an easy day, and flat.") : CatalogPhrase("ownRoutes.why.easy", "About the right length for an easy day.")
        case .long: return CatalogPhrase("ownRoutes.why.long", "About as long as your long session today.")
        case .steady:
            return flat ? CatalogPhrase("ownRoutes.why.steady.flat", "About the right length, and flat enough to hold one pace.") : CatalogPhrase("ownRoutes.why.steady", "About the right length for today's steady session.")
        case .intervals:
            return flat ? CatalogPhrase("ownRoutes.why.intervals.flat", "About the right length, and flat enough for your intervals.") : CatalogPhrase("ownRoutes.why.intervals", "About the right length for today's intervals.")
        case .hills: return CatalogPhrase("ownRoutes.why.hills", "About the right length, with the climbs today asks for.")
        }
    }

    /// Why there is nothing. The distance for `noneThisLong` stands beside it as a number (`nearestM`).
    public static func missing(_ m: OwnRoutes.Missing) -> CatalogPhrase {
        switch m {
        case .noSession: return CatalogPhrase("ownRoutes.missing.noSession", "Today's plan has no run or ride that needs a route.")
        case .noPace: return CatalogPhrase("ownRoutes.missing.noPace", "Your plan gives a time today, and your pace is not known yet. Record a run or ride with its route.")
        case .noRoutes: return CatalogPhrase("ownRoutes.missing.noRoutes", "You have no recorded route for this sport yet. After your first one it can appear here.")
        case .noneNear: return CatalogPhrase("ownRoutes.missing.noneNear", "None of your routes begins near here.")
        case .noneThisLong: return CatalogPhrase("ownRoutes.missing.noneThisLong", "None of your routes here is about as long as today's session.")
        case .tooHilly: return CatalogPhrase("ownRoutes.missing.tooHilly", "Your routes of this length climb too much for today's session.")
        case .noHills: return CatalogPhrase("ownRoutes.missing.noHills", "None of your routes of this length is known to have the climbs today asks for.")
        }
    }
    /// Beside `noneThisLong`, before the distance.
    public static let nearest = CatalogPhrase("ownRoutes.nearest", "Closest in length")
}
