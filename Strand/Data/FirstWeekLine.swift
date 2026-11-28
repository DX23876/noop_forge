import Foundation
import StrandAnalytics
import WhoopStore

/// The line at the top of Today in the wearer's first week (owner 2026-11-28, onboarding round 7): what NOOP is
/// doing right now, so a new wearer knows why Charge is still empty and when it fills. It goes after seven days.
///
/// One resolver for both apps (Android reads it through `today.firstWeek`). The baseline count comes from the same
/// `RecoveryScorer.calibrationNights` the Charge ring reads (`ChargeDisplay`), so the line and the ring cannot
/// disagree about whether NOOP is still learning. The line never repeats the ring's "N of 4": it says what happens
/// and when, which the ring does not.
///
/// Analysis migration required: no. Presentation of values already stored.
enum FirstWeekLine {
    /// How long the line stays: the first seven days from the first recorded day.
    static let days = 7

    enum State: Equatable {
        /// Data has arrived but no night yet.
        case waitingForFirstNight
        /// Nights are coming in; the baseline is not set yet.
        case learning(day: Int)
        /// The baseline is set; it keeps settling for two weeks.
        case settling(day: Int)
        /// The week is over: a short look back, once, until put away (days 8 to 10).
        case recap(nights: Int)
    }

    /// The look back was put away.
    static let recapSeenKey = "help.firstWeek.recapSeen"

    static func dismissRecap(defaults: UserDefaults = .standard) { defaults.set(true, forKey: recapSeenKey) }

    /// The state for `days` (oldest first) on `todayKey`, or nil outside the first week or without data.
    static func state(days: [DailyMetric], todayKey: String, recapSeen: Bool = false) -> State? {
        let recorded = days.filter { $0.day <= todayKey }
        guard let first = recorded.first?.day else { return nil }
        let day = TrainingHistory.daysBetween(first, todayKey) + 1
        if (Self.days + 1...Self.days + 3).contains(day) {
            guard !recapSeen else { return nil }
            let week = recorded.filter { TrainingHistory.daysBetween(first, $0.day) < Self.days }
            let nights = week.filter { $0.avgHrv != nil }.count
            return nights > 0 ? .recap(nights: nights) : nil
        }
        guard (1...Self.days).contains(day) else { return nil }
        let hasNight = recorded.contains { $0.avgHrv != nil || $0.recovery != nil }
        guard hasNight else { return .waitingForFirstNight }
        let today = recorded.last { $0.day == todayKey }
        let learning = RecoveryScorer.calibrationNights(nightlyHrv: recorded.map(\.avgHrv),
                                                        dayKeys: recorded.map(\.day),
                                                        hasRecovery: today?.recovery != nil) != nil
        return learning ? .learning(day: day) : .settling(day: day)
    }

    static func text(_ state: State) -> String {
        switch state {
        case .waitingForFirstNight:
            return String(localized: "Wear your strap tonight. Tomorrow morning you see your first night.")
        case .learning(let day):
            return String(localized: "Day \(day) of your first week. NOOP is learning your usual values from your nights. Charge appears after four of them.")
        case .settling(let day):
            return String(localized: "Day \(day) of your first week. Charge has a first baseline now and settles over two weeks.")
        case .recap(let nights):
            return String(localized: "Your first week is done, with nights recorded: \(nights). NOOP knows your usual values now. From here on Charge, Rest and Effort measure you against yourself.")
        }
    }

    /// The line and whether it can be put away (only the look back can).
    static func line(days: [DailyMetric], todayKey: String,
                     defaults: UserDefaults = .standard) -> (text: String, dismissible: Bool)? {
        state(days: days, todayKey: todayKey, recapSeen: defaults.bool(forKey: recapSeenKey)).map { state in
            if case .recap = state { return (text(state), true) }
            return (text(state), false)
        }
    }
}
