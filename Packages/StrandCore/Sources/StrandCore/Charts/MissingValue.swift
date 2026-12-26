import Foundation
import StrandAnalytics

// Analysis migration required: no. What a page says where a value is not there yet.

/// What is still missing before a value can be shown, how much of it, and the one thing the wearer can do. Every page
/// that would otherwise say "no data" asks here, on both phones. It only counts what a rule of the app really waits for;
/// where nothing says how long it takes, only the condition is named.
public enum MissingValue: Equatable, Sendable {
    /// So many more nights with the strap on.
    case nights(Int)
    /// So many more minutes of wear.
    case wear(minutes: Int)
    /// So many more days with a value.
    case days(Int)
    /// So many more entries by hand (a weigh-in, a reading).
    case entries(Int)
    /// The strap has it and has not handed it over.
    case sync
    /// Nothing connected measures this.
    case source
    /// Worn, but too little of it was usable. No time can be named.
    case signal
    /// The strap has to be worn; how long is not known.
    case wearing
    /// Nobody entered anything yet.
    case entry

    /// What the wearer can do about it, if anything.
    public enum Action: String, Sendable { case wear, sync, connect, enter }

    public var action: Action {
        switch self {
        case .nights, .wear, .days, .signal, .wearing: return .wear
        case .sync: return .sync
        case .source: return .connect
        case .entries, .entry: return .enter
        }
    }

    /// The values a page can ask about, by what they wait for.
    public enum Need: Equatable, Sendable {
        /// A score or range that rests on the wearer's own nights: how many there are and how many it takes.
        case ownNights(have: Int, need: Int)
        /// A line or a comparison that takes several days.
        case days(have: Int, need: Int)
        /// A curve through the day or a value of the day that takes some time on the wrist.
        case wear(minutes: Int, need: Int)
        /// A value the wearer enters.
        case entries(have: Int, need: Int)
        /// One reading of whatever measures it.
        case reading
    }

    /// What is missing, given what is there. `hasSource` is whether anything connected can deliver it, `syncPending`
    /// whether the strap holds data it has not handed over: that comes first, because what is counted as missing may be
    /// on its way. Nil when nothing is missing.
    public static func resolve(_ need: Need, hasSource: Bool = true, syncPending: Bool = false) -> MissingValue? {
        switch need {
        case .entries(let have, let need):
            guard have < need else { return nil }
            return have <= 0 && need <= 1 ? .entry : .entries(need - max(have, 0))
        case .ownNights(let have, let need):
            guard have < need else { return nil }
            guard hasSource else { return .source }
            return syncPending ? .sync : .nights(need - max(have, 0))
        case .days(let have, let need):
            guard have < need else { return nil }
            guard hasSource else { return .source }
            return syncPending ? .sync : .days(need - max(have, 0))
        case .wear(let minutes, let need):
            guard minutes < need else { return nil }
            guard hasSource else { return .source }
            return syncPending ? .sync : .wear(minutes: roundedUp(need - max(minutes, 0)))
        case .reading:
            guard hasSource else { return .source }
            return syncPending ? .sync : .wearing
        }
    }

    /// A rest of wear in steps a person can plan with: ten minutes below an hour, half an hour above.
    static func roundedUp(_ minutes: Int) -> Int {
        let step = minutes < 60 ? 10 : 30
        return max(step, (minutes + step - 1) / step * step)
    }

    /// The nights a personal range takes (`Baselines.minNightsTrust`) and a first score takes (`minNightsSeed`).
    public static var nightsForScore: Int { Baselines.minNightsSeed }
    public static var nightsForRange: Int { Baselines.minNightsTrust }
}
