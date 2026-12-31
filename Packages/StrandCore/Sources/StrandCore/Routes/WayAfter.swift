// i18n: data (catalogue phrases)
import Foundation
import StrandTraining
import WhoopStore

// WayAfter.swift: after a way was taken. How it went against even effort, and the best time on a way.
//
// Analysis migration required: no. Computed when shown.

public enum WayAfter {
    public struct Read: Sendable {
        /// The planned route that was taken, else the session's own way, as pages and "follow" name it.
        public var wayId: String
        /// The wearer's name for the planned route.
        public var name: String?
        public var family: PlannedDay.Family
        /// What may be kept of the way and followed again.
        public var line: [RouteFix]
        /// nil for a way without times.
        public var review: RouteReview?
    }

    /// nil for a session without a way that can be followed again. The usual pace is the one from before that session: it must not measure itself.
    public static func read(_ key: WorkoutKey, store: WhoopStore, timeZone: TimeZone) async throws -> Read? {
        let family = SessionMeasures.family(sport: key.sport)
        guard RoutePlan.families.contains(family), let (track, _) = await WayPace.recorded(key, store: store), let own = RouteToFollow(track.fixes) else { return nil }
        let id = RouteDigests.id(key), before = key.startTs - 1
        for planned in try await PlannedRouteBook.all(store: store) where planned.plan.family == family {
            guard let route = RouteToFollow(planned.plan.line), !RouteMatch.matches(route.fixes, in: [track.fixes]).isEmpty,
                  let ghost = RouteGhost(track, on: route, id: id, day: "") else { continue }
            let pacing = try await WayPace.pacing(.plan(planned.id), store: store, now: before, timeZone: timeZone)
            return Read(wayId: "plan:" + planned.id, name: planned.name.isEmpty ? nil : planned.name, family: family,
                        line: PlannedRouteBook.Entry(planned).keptLine, review: RouteReview(ghost, pacing: pacing))
        }
        var review: RouteReview?
        if let ghost = RouteGhost(track, on: own, id: id, day: "") {
            review = RouteReview(ghost, pacing: try await WayPace.pacing(.session(key), store: store, now: before, timeZone: timeZone))
        }
        return Read(wayId: "session:" + id, name: nil, family: family, line: RouteMatch.simplified(own.fixes, toleranceM: 3), review: review)
    }

    public struct Best: Codable, Equatable, Sendable {
        public var seconds: Double
        public var day: String
        /// `RouteDigests.id` of the session.
        public var session: String
    }

    /// The wearer's best time over a line in its direction. nil when all of it was never taken with times.
    public static func best(_ line: [RouteFix], family: PlannedDay.Family, store: WhoopStore, timeZone: TimeZone) async -> Best? {
        guard let route = RouteToFollow(line), let g = await RunningBook.ghost(on: route, family: family, store: store, timeZone: timeZone) else { return nil }
        return Best(seconds: g.totalS, day: g.day, session: g.id)
    }
}

/// The words for both phones.
public enum WayAfterText {
    public static let title = CatalogPhrase("wayAfter.title", "Section by section")
    public static let method = CatalogPhrase("wayAfter.method", "Beside your time stands the difference to even effort at the pace that was usual for you before this day.")
    public static let again = CatalogPhrase("wayAfter.again", "Take this route again")
    public static let best = CatalogPhrase("wayAfter.best", "Your best time on this route")

    /// The whole way in one sentence. nil without a usual pace.
    public static func sum(_ r: RouteReview) -> CatalogPhrase? {
        guard let usual = r.usualSeconds else { return nil }
        return CatalogPhrase("wayAfter.sum", "You needed %@. Even effort at your usual pace would have taken %@.", [.text(RunningText.clock(r.seconds)), .text(RunningText.clock(usual))])
    }

    /// At most two sentences: how the climbs went, and the second half.
    public static func findings(_ r: RouteReview) -> [CatalogPhrase] {
        var out: [CatalogPhrase] = []
        switch r.climbs {
        case .harder: out.append(CatalogPhrase("wayAfter.climbs.harder", "You took the climbs harder than the rest of the way."))
        case .easier: out.append(CatalogPhrase("wayAfter.climbs.easier", "You took the climbs easier than the rest of the way."))
        case .even: out.append(CatalogPhrase("wayAfter.climbs.even", "You spread your strength evenly between the climbs and the rest."))
        case nil: break
        }
        switch r.secondHalf {
        case .harder: out.append(CatalogPhrase("wayAfter.half.harder", "In the second half you went harder than in the first."))
        case .easier: out.append(CatalogPhrase("wayAfter.half.easier", "In the second half you went easier than in the first."))
        case .even: out.append(CatalogPhrase("wayAfter.half.even", "Both halves went at about the same effort."))
        case nil: break
        }
        return out
    }
}
