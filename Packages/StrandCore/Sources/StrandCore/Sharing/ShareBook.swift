// i18n: data (catalogue phrases; English and German stand in docs/fork/handoff/core-sharing-and-voice-strings.md until the catalogue has them)
import Foundation
import StrandTraining
import WhoopStore

// ShareBook.swift: a picture of one workout for somebody else, for both phones.
//
// The core says what the picture may hold; the page only draws it. What is on this list can be on the picture, and nothing else: no clock
// time, no place name, no title or note the wearer wrote, no weight, no medication, cycle or sober counter.
//
// Analysis migration required: no. Computed when shown. The answer "this is no private place" is the wearer's input (`raceRecord`).

public enum ShareBook {
    public enum Field: String, Codable, CaseIterable, Sendable {
        case sport, day, distance, time, pace, climb, pulse
        /// Shown unless the wearer switches it off. The pulse is a health value and waits for a yes.
        public var isOnByDefault: Bool { self != .pulse }
    }

    public struct Options: Equatable, Sendable {
        /// Which distance stands beside a cut line. The whole one tells others how much is hidden.
        public enum Distance: String, Codable, CaseIterable, Sendable { case drawn, whole }
        public var fields: Set<Field> = Set(Field.allCases.filter(\.isOnByDefault))
        public var distance = Distance.drawn
        /// The start and the end of this one session may be seen: a race, a trip. Marked places stay hidden.
        public var showsEnds = false
        public var toleranceM = 5.0
        public init() {}
    }

    public struct Picture: Equatable, Sendable {
        public var lines: [[RouteFix]]
        public var family: PlannedDay.Family
        /// Set only for the fields that are on and known.
        public var sport: String?, day: String?
        public var distanceM: Double?, seconds: Double?, secondsPerKm: Double?, climbM: Double?, pulse: Double?
        /// Part of the way is hidden, so the figures are those of the drawn part (or the whole ones, by the wearer's choice).
        public var isCut: Bool
        /// The session has a way, and all of it lies near a hidden place.
        public var allHidden: Bool
        /// Asked for and left out: not known, or it would say how much is hidden.
        public var leftOut: [Field]
        public var note: CatalogPhrase?
    }

    // MARK: The picture

    /// Pure: what the picture holds, from the session's own figures.
    static func picture(row: WorkoutRow, day: String, family: PlannedDay.Family, climbM: Double?, track: RouteTrack?, hiding: [PrivacyPlace], options o: Options) -> Picture {
        let route = track.map { SharedRoute($0, hiding: hiding, toleranceM: o.toleranceM) }
        let drawn = route.map { !$0.lines.isEmpty } ?? false, cut = drawn && route?.isCut == true
        let whole = row.distanceM.flatMap { $0 > 0 ? $0 : nil } ?? track?.meters, wholeS = row.durationS ?? Double(row.endTs - row.startTs)
        var meters = whole, seconds: Double? = wholeS > 0 ? wholeS : nil
        // With no line on it the picture gives nothing away with the whole length.
        if let r = route, cut, o.distance == .drawn {
            // The stored distance and the drawn way differ by a percent or two: the share is what counts.
            meters = whole.map { $0 * min(1, r.drawnM / max(1, r.wholeM)) } ?? r.drawnM
            seconds = r.drawnS
        }
        var out = Picture(lines: route?.lines ?? [], family: family, isCut: cut, allHidden: route != nil && !drawn, leftOut: [])
        func put<T>(_ f: Field, _ v: T?, _ set: (T) -> Void) {
            guard o.fields.contains(f) else { return }
            if let v { set(v) } else { out.leftOut.append(f) }
        }
        put(.sport, row.sport as String?) { out.sport = $0 }
        put(.day, day as String?) { out.day = $0 }
        put(.distance, meters) { out.distanceM = $0 }
        put(.time, seconds) { out.seconds = $0 }
        let pace: Double? = meters.flatMap { m in seconds.flatMap { m >= 100 ? $0 / m * 1_000 : nil } }
        put(.pace, pace) { out.secondsPerKm = $0 }
        // The climb of the drawn part is not known, and beside the shorter distance the whole one would be wrong.
        put(.climb, cut && o.distance == .drawn ? nil : climbM) { out.climbM = $0 }
        put(.pulse, row.avgHr.map(Double.init)) { out.pulse = $0 }
        out.note = out.allHidden ? WayText.nothingToShare : cut ? (o.distance == .drawn ? ShareText.drawnOnly : WayText.privacyLimit) : nil
        return out
    }

    /// The picture of a stored workout. The circles around its ends are drawn once and kept, so that the next picture from the same door
    /// hides the same ground.
    public static func picture(of key: WorkoutKey, options: Options = Options(), store: WhoopStore, now: Int, timeZone: TimeZone) async throws -> Picture? {
        guard let s = try await session(key, store: store) else { return nil }
        // A place that cannot be read stops everything: `places` throws.
        var hiding = try await WayBook.places(store: store)
        if let track = s.track, !options.showsEnds {
            let former: [HiddenMiddle] = try await store.raceRecords(.formerPrivacyMiddle).compactMap(RaceLibrary.read)
            var random = SystemRandomNumberGenerator()
            let ends = SharedRoute.ends(of: track, earlier: hiding.map(\.middle) + former, using: &random)
            for p in ends where !(hiding.map(\.middle) + former).contains(p.middle) { try await WayBook.remember(p.middle, store: store, now: now) }
            hiding += ends
        }
        return picture(row: s.row, day: WallClock.reading(s.row.startTs, timeZone: timeZone).day, family: SessionMeasures.family(s.row), climbM: s.climbM, track: s.track,
                       hiding: hiding, options: options)
    }

    private static func session(_ key: WorkoutKey, store: WhoopStore) async throws -> (row: WorkoutRow, track: RouteTrack?, climbM: Double?)? {
        let near = SessionMeasures.group(await SessionMeasures.rows(store: store, from: key.startTs - 86_400, to: key.startTs + 86_400))
        guard let group = near.first(where: { $0.contains { $0.key == key } }), let row = group.first(where: { $0.key == key })?.row else { return nil }
        let keys = [key] + group.map(\.key).filter { $0 != key }
        var track: RouteTrack?
        for k in keys where track == nil { track = try await store.routeDigest(k).flatMap(RouteDigests.packed) }
        let climbs = try await store.workoutElevations(from: key.startTs - 86_400, to: key.startTs + 86_400)
        return (row, track, keys.lazy.compactMap { climbs[$0]?.ascentM }.first)
    }

    // MARK: A private place, suggested once

    public struct Question: Equatable, Sendable {
        public var spot: UsualSpot.Spot
        public var radiusM = PrivacyPlace.usualRadiusM
        public var text: CatalogPhrase
    }

    struct NoPlace: Codable { var lat: Double, lon: Double }

    /// Before a session is shared: many of the wearer's sessions begin or end where this one does, and the spot is not marked. Yes is
    /// `WayBook.savePlace`, no is `notPrivate`; either way it is not asked again for this spot.
    public static func placeQuestion(for key: WorkoutKey, store: WhoopStore, now: Int, timeZone: TimeZone) async throws -> Question? {
        let from = min(now, key.startTs) - UsualSpot.window * 86_400
        let all = try await RouteDigests.sessions(store: store, tracks: true, from: from, timeZone: timeZone)
        func ends(_ s: RouteDigests.Session) -> UsualSpot.Session? {
            guard let a = s.track?.fixes.first, let b = s.track?.fixes.last else { return nil }
            return UsualSpot.Session(id: s.id, day: s.day, start: a, end: b)
        }
        guard let mine = all.first(where: { $0.keys.contains(key) }).flatMap(ends) else { return nil }
        let declined: [NoPlace] = try await store.raceRecords(.noPrivatePlace).compactMap(RaceLibrary.read)
        guard let spot = UsualSpot.suggest(about: mine, among: all.compactMap(ends), marked: try await WayBook.places(store: store),
                                           declined: declined.map { RouteFix(lat: $0.lat, lon: $0.lon) }) else { return nil }
        return Question(spot: spot, text: ShareText.question(sessions: spot.sessions))
    }

    public static func notPrivate(lat: Double, lon: Double, store: WhoopStore, now: Int) async throws {
        try await RaceLibrary.write(.noPrivatePlace, id: "\(lat),\(lon)", NoPlace(lat: lat, lon: lon), store: store, now: now)
    }
}

/// The words of sharing a workout.
public enum ShareText {
    public static func question(sessions: Int) -> CatalogPhrase {
        CatalogPhrase("share.place.question", "%lld of your sessions begin or end at this spot. Is it your home, or another place nobody needs to see?", [.int(sessions)])
    }
    public static let yes = CatalogPhrase("share.place.yes", "Keep it private")
    public static let no = CatalogPhrase("share.place.no", "No, show it")
    public static let what = CatalogPhrase("share.place.what", "Around a private place no picture shows your route. You can change this at any time.")
    public static let drawnOnly = CatalogPhrase("share.drawnOnly", "The start and the end are hidden. Distance, time and pace are those of the line you see.")
    public static let showEnds = CatalogPhrase("share.showEnds", "Show the start and the end")
    public static let wholeDistance = CatalogPhrase("share.wholeDistance", "Use the whole distance")
    public static func field(_ f: ShareBook.Field) -> CatalogPhrase {
        switch f {
        case .sport: return CatalogPhrase("share.field.sport", "Sport")
        case .day: return CatalogPhrase("share.field.day", "Date")
        case .distance: return CatalogPhrase("share.field.distance", "Distance")
        case .time: return CatalogPhrase("share.field.time", "Time")
        case .pace: return CatalogPhrase("share.field.pace", "Pace")
        case .climb: return CatalogPhrase("share.field.climb", "Climb")
        case .pulse: return CatalogPhrase("share.field.pulse", "Average pulse")
        }
    }
}
