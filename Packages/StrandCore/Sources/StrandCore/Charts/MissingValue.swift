import Foundation
import StrandAnalytics

// Analysis migration required: no. What a page says where a value is not there yet.

/// What is still missing before a value or a chart can be shown and the one thing the wearer can do. Every page that would
/// otherwise say "no data" asks here, on both phones. Why a metric has no value is a `ValueState` with its own words
/// (`ValueStateText`); this adds what a page itself can count: days with a value, entries by hand, a missing source.
public enum MissingValue: Equatable, Sendable {
    /// Why there is no value. The metric decides whether the words speak of the night or of the day.
    case state(ValueState, MetricStates.Metric? = nil)
    /// So many more days with a value.
    case days(Int)
    /// So many more entries by hand (a weigh-in, a reading).
    case entries(Int)
    /// Nothing connected measures this.
    case source
    /// Nobody entered anything yet.
    case entry

    /// Nothing was ever recorded; how long to wear the strap for it is not known.
    public static let wearing = MissingValue.state(.neverRecorded)
    /// The strap has it and has not handed it over.
    public static let sync = MissingValue.state(.notLoaded)

    /// What the wearer can do about it, if anything.
    public enum Action: String, Sendable { case wear, sync, connect, enter, none }

    public var action: Action {
        switch self {
        case .state(let state, _):
            switch state {
            case .notLoaded, .notConnected: return .sync
            case .notSupported: return .connect
            case .measured, .estimated, .unclear: return .none
            default: return .wear
            }
        case .days: return .wear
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
            return syncPending ? .sync : .state(.learning(daysLeft: need - max(have, 0)), .sleep)
        case .days(let have, let need):
            guard have < need else { return nil }
            guard hasSource else { return .source }
            return syncPending ? .sync : .days(need - max(have, 0))
        case .reading:
            guard hasSource else { return .source }
            return syncPending ? .sync : .wearing
        }
    }
}
