import Foundation

// MARK: - The turns of a route
//
// Read from the line alone: where it changes its direction within a few steps, there is a turn. The line does not know the streets, so a road
// that bends sharply counts as one too, and a crossing that is passed straight on is not named. A wide curve is none: whoever follows the road
// takes it without being told.
//
// Analysis migration required: no. Nothing here is stored.

public struct RouteTurn: Codable, Equatable, Hashable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable { case left, right, sharpLeft, sharpRight, around }
    /// Metres from the start of the route.
    public var atM: Double
    public var kind: Kind
    public init(atM: Double, kind: Kind) { self.atM = atM; self.kind = kind }
}

extension RouteToFollow {
    // Assumptions, every one. The direction is read over some metres before and after a place, because a recorded line cuts its corners.
    private static let stepM = 5.0, nearM = 5.0, reachM = 30.0
    private static let leastTurn = 50.0, sharpTurn = 115.0, aroundTurn = 155.0
    /// A change of direction that goes on for longer than this is a curve.
    private static let curveM = 75.0
    /// Two changes to the same side this close are one turn.
    private static let joinM = 25.0

    /// In order from the start.
    public var turns: [RouteTurn] {
        guard meters > 2 * Self.reachM + Self.stepM else { return [] }
        struct Bend { var from: Double, to: Double, at: Double, angle: Double }
        var bends: [Bend] = []
        var s = Self.reachM
        while s <= meters - Self.reachM {
            let before = RouteMatch.heading(point(at: s - Self.reachM), point(at: s - Self.nearM))
            let after = RouteMatch.heading(point(at: s + Self.nearM), point(at: s + Self.reachM))
            let angle = Self.signed(after - before)
            if abs(angle) >= Self.leastTurn {
                let isSame = bends.last.map { b in s - b.to <= Self.joinM && ((b.angle > 0) == (angle > 0) || min(abs(b.angle), abs(angle)) >= Self.aroundTurn) } ?? false
                if isSame {
                    let i = bends.count - 1
                    bends[i].to = s
                    if abs(angle) > abs(bends[i].angle) { bends[i].at = s; bends[i].angle = angle }
                } else {
                    bends.append(Bend(from: s, to: s, at: s, angle: angle))
                }
            }
            s += Self.stepM
        }
        return bends.compactMap { b in
            guard b.to - b.from <= Self.curveM else { return nil }
            let size = abs(b.angle)
            // The middle of a stretch that turns as much everywhere, not its first metre.
            let at = size < Self.aroundTurn ? (b.from + b.to) / 2 : b.at
            if size >= Self.aroundTurn { return RouteTurn(atM: at, kind: .around) }
            if size >= Self.sharpTurn { return RouteTurn(atM: at, kind: b.angle > 0 ? .sharpRight : .sharpLeft) }
            return RouteTurn(atM: at, kind: b.angle > 0 ? .right : .left)
        }
    }

    /// Degrees from -180 to 180, to the right above 0.
    private static func signed(_ d: Double) -> Double {
        let r = d.truncatingRemainder(dividingBy: 360)
        return r > 180 ? r - 360 : (r <= -180 ? r + 360 : r)
    }
}

/// Says each turn once, early enough to act on it.
public struct RouteTurnCaller: Equatable, Sendable {
    public struct Call: Codable, Equatable, Sendable {
        public var turn: RouteTurn
        public var inM: Double
    }

    public let turns: [RouteTurn]
    private var said = Set<Int>()

    /// Assumptions: so many seconds before the turn, within these metres; closer than `lateM` it is too late to say anything.
    static let leadSeconds = 15.0, leastLeadM = 40.0, mostLeadM = 200.0, lateM = 8.0

    public init(_ turns: [RouteTurn]) { self.turns = turns }

    static func lead(_ metersPerSecond: Double) -> Double { min(mostLeadM, max(leastLeadM, metersPerSecond * leadSeconds)) }

    /// The turn that comes next.
    public func next(after doneM: Double) -> Call? {
        turns.first { $0.atM > doneM }.map { Call(turn: $0, inM: $0.atM - doneM) }
    }

    /// The turn to be told now, or nil.
    public mutating func step(doneM: Double, metersPerSecond: Double) -> Call? {
        // Whoever went back comes past a turn again.
        said = said.filter { turns[$0].atM < doneM + 2 * Self.mostLeadM }
        guard let i = turns.firstIndex(where: { $0.atM > doneM }), !said.contains(i) else { return nil }
        let left = turns[i].atM - doneM
        guard left <= Self.lead(metersPerSecond) else { return nil }
        said.insert(i)
        return left >= Self.lateM ? Call(turn: turns[i], inM: left) : nil
    }
}
