import Foundation

// LiveLine.swift: during a workout there is room for one extra line beside the big figures. This says whose line it is.
//
// Six things may want it. The order is fixed: off the route, then a turn close ahead, the change between walking and running, the lap on the track, the
// reserve, the beat. Something that has just happened or is about to comes before something that merely goes on, in that same order. So a
// wearer who has left the route for ten minutes still sees that the walking break begins.
//
// It decides about the line alone. What is said aloud or felt as a vibration comes from each feature itself and is never held back here.
//
// Analysis migration required: no.

public enum LiveLine {
    public enum Kind: String, Codable, CaseIterable, Sendable { case offRoute, turn, cue, lap, reserve, beat }

    /// What goes on, in seconds and shares, as the features report it. nil: not in use.
    public struct Input: Equatable, Sendable {
        /// Since when the wearer is off the route; nil while on it.
        public var offRouteFor: Double?
        /// A turn is close ahead.
        public var turn = false
        /// Walk and run: until the next change, and since the last.
        public var cueIn: Double?, cueSince: Double?
        /// Track mode: since the last lap was counted; infinity before the first.
        public var lapSince: Double?
        /// What is left for hard work, 0 to 1.
        public var reserve: Double?
        public var beat = false
        public init(offRouteFor: Double? = nil, turn: Bool = false, cueIn: Double? = nil, cueSince: Double? = nil, lapSince: Double? = nil, reserve: Double? = nil, beat: Bool = false) {
            self.offRouteFor = offRouteFor; self.turn = turn; self.cueIn = cueIn; self.cueSince = cueSince; self.lapSince = lapSince; self.reserve = reserve; self.beat = beat
        }
    }

    public struct Shown: Codable, Equatable, Sendable {
        public var kind: Kind
        /// It has just happened or is about to: the page may stress it.
        public var isNews: Bool
        public var since: Double
        public init(kind: Kind, isNews: Bool, since: Double) { self.kind = kind; self.isNews = isNews; self.since = since }
    }

    /// Assumptions: long enough to read at a glance on a moving arm.
    static let offRouteNews = 30.0, cueNews = 5.0, lapNews = 10.0
    static let lowReserve = 0.25
    /// A line stays this long, unless news comes that outranks it, or any news while it shows something that merely goes on.
    static let least = 4.0

    static func isOn(_ k: Kind, _ i: Input) -> Bool {
        switch k {
        case .offRoute: return i.offRouteFor != nil
        case .turn: return i.turn
        case .cue: return i.cueIn != nil || i.cueSince != nil
        case .lap: return i.lapSince != nil
        case .reserve: return i.reserve != nil
        case .beat: return i.beat
        }
    }

    static func isNews(_ k: Kind, _ i: Input) -> Bool {
        switch k {
        case .offRoute: return i.offRouteFor.map { $0 < offRouteNews } ?? false
        case .turn: return i.turn
        case .cue: return i.cueIn.map { $0 <= cueNews } ?? false || i.cueSince.map { $0 < cueNews } ?? false
        case .lap: return i.lapSince.map { $0 < lapNews } ?? false
        case .reserve: return i.reserve.map { $0 < lowReserve } ?? false
        case .beat: return false
        }
    }

    /// Asked with every new second. `now` is any clock that only runs forward; `before` is the last answer.
    public static func pick(_ i: Input, before: Shown?, now: Double) -> Shown? {
        let on = Kind.allCases.filter { isOn($0, i) }
        guard let best = on.first(where: { isNews($0, i) }) ?? on.first else { return nil }
        func rank(_ k: Kind) -> Int { Kind.allCases.firstIndex(of: k)! }
        if let b = before, on.contains(b.kind), b.kind != best, now >= b.since, now - b.since < least {
            let outranked = isNews(best, i) && (!isNews(b.kind, i) || rank(best) < rank(b.kind))
            if !outranked { return Shown(kind: b.kind, isNews: isNews(b.kind, i), since: b.since) }
        }
        return Shown(kind: best, isNews: isNews(best, i), since: before?.kind == best ? before!.since : now)
    }
}
