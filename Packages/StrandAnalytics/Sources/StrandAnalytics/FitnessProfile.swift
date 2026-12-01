import Foundation

// FitnessProfile.swift — "Your fitness" (Training Load plan §9.3 Paket 4, Q30, Q33, Q34 as replaced by Q74;
// release C). Each dimension is compared with the wearer's own value of about eight weeks ago, never with other
// people, and there is no total and no weighting:
//   - endurance: the measured VO₂max (`MeasuredVO2`, never an estimate);
//   - strength: the estimated maximum of the main lifts, against the wearer's own history;
//   - everyday movement: average daily steps over four weeks;
//   - body (off by default, never in the headline): waist to height.
// The headline is the dimension that changed most beyond what its measurement can tell apart (Q74, Q75): "Endurance:
// better than eight weeks ago". A change smaller than the smallest change a dimension can show is "about the same".
// The smallest changes are NOOP's own round figures, named here as such: 1.5 ml/kg/min for VO₂max (about the spread
// of repeated watch or field tests), 2.5 % for the strength estimate, 10 % for daily steps, 0.01 for waist to height.

public enum FitnessProfile {

    public enum Dimension: String, Codable, CaseIterable, Sendable {
        case endurance, strength, movement, body
    }

    public enum Direction: String, Codable, Sendable {
        case better, same, worse, unknown
    }

    /// One dimension's value now and about eight weeks ago.
    public struct Reading: Codable, Equatable, Sendable {
        public let dimension: Dimension
        public let now: Double?
        public let before: Double?

        public init(dimension: Dimension, now: Double?, before: Double?) {
            self.dimension = dimension; self.now = now; self.before = before
        }
    }

    public struct Change: Codable, Equatable, Sendable {
        public let dimension: Dimension
        public let direction: Direction
        /// The change against before, as a share of before (0.05 is 5 %), nil without both values.
        public let relative: Double?
    }

    public struct Profile: Codable, Equatable, Sendable {
        public let changes: [Change]
        /// The dimension that leads, nil when none changed beyond its smallest change.
        public let headline: Change?
    }

    /// How many weeks back "before" is.
    public static let compareWeeks = 8

    /// The smallest change each dimension can tell apart (NOOP's own figures, see the header).
    public static func smallestChange(_ d: Dimension, before: Double) -> Double {
        switch d {
        case .endurance: return 1.5
        case .strength: return before * 0.025
        case .movement: return before * 0.10
        case .body: return 0.01
        }
    }

    /// Whether a higher value is better: waist to height is the one dimension where lower is better.
    static func higherIsBetter(_ d: Dimension) -> Bool { d != .body }

    public static func change(_ r: Reading) -> Change {
        guard let now = r.now, let before = r.before, before > 0 else {
            return Change(dimension: r.dimension, direction: .unknown, relative: nil)
        }
        let delta = now - before
        let relative = delta / before
        guard abs(delta) >= smallestChange(r.dimension, before: before) else {
            return Change(dimension: r.dimension, direction: .same, relative: relative)
        }
        let up = delta > 0
        return Change(dimension: r.dimension, direction: up == higherIsBetter(r.dimension) ? .better : .worse,
                      relative: relative)
    }

    /// The profile: every shown dimension's change, and the one that leads. The body dimension is shown only when
    /// the wearer turned it on, and never leads.
    public static func profile(_ readings: [Reading], showBody: Bool = false) -> Profile {
        let shown = readings.filter { $0.dimension != .body || showBody }
        let changes = shown.map(change)
        let headline = changes.filter { $0.dimension != .body && ($0.direction == .better || $0.direction == .worse) }
            .max { abs($0.relative ?? 0) < abs($1.relative ?? 0) }
        return Profile(changes: changes, headline: headline)
    }
}
