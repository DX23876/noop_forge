import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

// Analysis migration required: no. Words and ranges over stored days, nothing is written.

/// What stands beside the three scores in the kinds of Today's header that say more than the rings: the wearer's usual
/// range of each score, and last night in a sentence. Both phones read `read`: the iPhone directly, Android through the
/// core op `today.header`.
///
/// Every sentence is one fixed template, so each language can order it its own way. The night is compared with the same
/// figure as the Last night card (`SleepGlance`), a score with the same range as its page (`UsualRange`).
enum TodayHeaderText {
    struct Usual: Codable, Equatable, Sendable {
        var low: Double
        var high: Double
    }

    struct Reading: Codable, Equatable, Sendable {
        /// Whole sentences, the night first. Never empty.
        var sentences: [String]
        /// On the stored 0 to 100 axis; nil while there are too few days for a range of one's own.
        var charge: Usual?
        var effort: Usual?
        var rest: Usual?
    }

    /// `asleepMinutes` and `wakeDay` are the newest night as the Last night card shows it. `charge` is today's own
    /// Charge, nil for one carried from an earlier night: that is no news about today.
    static func read(asleepMinutes: Int?, wakeDay: String?, charge: Double?, days: [DailyMetric],
                     rest: [(day: String, value: Double)], today: String) -> Reading {
        let charges = days.compactMap { d in d.recovery.map { (day: d.day, value: $0) } }
        let efforts = days.compactMap { d in d.strain.map { (day: d.day, value: $0) } }
        var sentences = [night(asleepMinutes: asleepMinutes, wakeDay: wakeDay, days: days, today: today)]
        if let charge, let place = UsualRange.place(latest: charge, on: today, readings: charges, key: "recovery", today: today),
           case .judged(let verdict, _) = place {
            sentences.append(chargeSentence(verdict))
        }
        return Reading(sentences: sentences, charge: usual(charges, key: "recovery", today: today),
                       effort: usual(efforts, key: "strain", today: today),
                       rest: usual(rest, key: "sleep_performance", today: today))
    }

    static func usual(_ readings: [(day: String, value: Double)], key: String, today: String) -> Usual? {
        switch UsualRange.place(latest: 0, on: today, readings: readings, key: key, today: today) {
        case .judged(_, let range)?, .running(let range?)?:
            return Usual(low: max(0, range.lowerBound), high: min(100, range.upperBound))
        default: return nil
        }
    }

    static func night(asleepMinutes: Int?, wakeDay: String?, days: [DailyMetric], today: String) -> String {
        let glance = SleepGlance.make(asleepMinutes: asleepMinutes, wakeDay: wakeDay,
                                      days: days.map { (day: $0.day, asleepMin: $0.totalSleepMin) }, today: today)
        guard let asleepMinutes, asleepMinutes > 0, let wakeDay else { return String(localized: "No night yet.") }
        let slept = MomentumBuilder.durationText(asleepMinutes)
        // An older night stays the one it was: nothing about last night is claimed.
        guard wakeDay >= today else { return String(localized: "You slept \(slept) on your last measured night.") }
        guard let delta = glance.deltaMinutes else { return String(localized: "You slept \(slept) last night.") }
        let difference = MomentumBuilder.durationText(abs(delta))
        if delta > 0 { return String(localized: "You slept \(slept), \(difference) longer than usual.") }
        if delta < 0 { return String(localized: "You slept \(slept), \(difference) less than usual.") }
        return String(localized: "You slept \(slept), as long as usual.")
    }

    private static func chargeSentence(_ verdict: MetricDetailTrend.RangeVerdict) -> String {
        switch verdict {
        case .above: return String(localized: "Your Charge is higher than usual.")
        case .below: return String(localized: "Your Charge is lower than usual.")
        case .inRange: return String(localized: "Your Charge is as usual.")
        }
    }
}
