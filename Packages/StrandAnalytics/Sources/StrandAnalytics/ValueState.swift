import Foundation

// ValueState.swift: one language for values that are missing or uncertain.
//
// Every metric page, the curves of a day (`CurveGaps`) and both phones say why a number is missing with one of these cases, and the words
// for them stand once in `ValueStateText`. A case is only used when the stored data shows it; when the app cannot tell, it says `unclear` and
// guesses nothing.

public enum ValueState: Equatable, Sendable {
    case measured
    /// A value is shown, but not all of it was measured.
    case estimated(From)
    /// The wearer's own baseline is not there yet; `daysLeft` more nights or days with data.
    case learning(daysLeft: Int)
    /// Not enough data today. `secondsLeft` only where the rule behind the metric asks for a plain amount of time worn.
    case wornTooLittle(secondsLeft: Int?)
    /// Worn, but too much movement to measure.
    case moved
    case notWorn
    /// Nothing of it in the whole history yet, though the device measures it.
    case neverRecorded
    /// The device in use does not measure it, so waiting does not help.
    case notSupported
    /// It is read from a night, and tonight's is the next one.
    case afterNight
    /// Still on the strap.
    case notLoaded
    /// The strap is not connected, so no time worn can be promised to bring the value.
    case notConnected
    /// Worn, and no value, and the app cannot say why.
    case unclear

    /// What an estimate rests on.
    public enum From: String, Codable, CaseIterable, Sendable {
        /// The readings before and after a short gap.
        case neighbours
        /// Readings of a watch, which measures only now and then.
        case watch
        /// Only part of the usual inputs were there.
        case partial
        /// A baseline that is still short.
        case shortBaseline
        /// A night judged by the pulse alone, without the strap's motion.
        case pulseOnly
        /// Worked out from the time between heartbeats.
        case beats
        /// The strap's own figure, which nobody has confirmed.
        case unconfirmed
    }

    public var id: String {
        switch self {
        case .measured: return "measured"
        case .estimated: return "estimated"
        case .learning: return "learning"
        case .wornTooLittle: return "wornTooLittle"
        case .moved: return "moved"
        case .notWorn: return "notWorn"
        case .neverRecorded: return "neverRecorded"
        case .notSupported: return "notSupported"
        case .afterNight: return "afterNight"
        case .notLoaded: return "notLoaded"
        case .notConnected: return "notConnected"
        case .unclear: return "unclear"
        }
    }

    /// Whether a number stands beside it.
    public var hasValue: Bool { id == "measured" || id == "estimated" }
}

extension ValueState: Codable {
    private enum Key: String, CodingKey { case id, daysLeft, secondsLeft, from }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        try c.encode(id, forKey: .id)
        switch self {
        case .estimated(let f): try c.encode(f, forKey: .from)
        case .learning(let d): try c.encode(d, forKey: .daysLeft)
        case .wornTooLittle(let s): try c.encodeIfPresent(s, forKey: .secondsLeft)
        default: break
        }
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        switch try c.decode(String.self, forKey: .id) {
        case "measured": self = .measured
        case "estimated": self = .estimated(try c.decodeIfPresent(From.self, forKey: .from) ?? .partial)
        case "learning": self = .learning(daysLeft: try c.decode(Int.self, forKey: .daysLeft))
        case "wornTooLittle": self = .wornTooLittle(secondsLeft: try c.decodeIfPresent(Int.self, forKey: .secondsLeft))
        case "moved": self = .moved
        case "notWorn": self = .notWorn
        case "neverRecorded": self = .neverRecorded
        case "notSupported": self = .notSupported
        case "afterNight": self = .afterNight
        case "notLoaded": self = .notLoaded
        case "notConnected": self = .notConnected
        // A word from a newer version.
        default: self = .unclear
        }
    }
}
