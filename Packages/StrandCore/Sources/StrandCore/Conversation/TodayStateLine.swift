// i18n: data
import Foundation
import StrandAnalytics

/// The one line under Today's rings that says what state today is in (plan "lebendig" 2026-12-17, step 2.6). Before
/// it the line only ever said where a carried Charge came from; a day that was waiting for its night, a strap that had
/// gone quiet or a wearer back after days away read exactly like an ordinary morning.
///
/// One resolver over plain inputs and one supplied clock, so both phones and the tests read the same answer
/// (AGENT_RULES "Readout and CI invariants"). It decides WHICH state holds; the words live in the app layer
/// (`TodayStateLineText`), built from the sources that already word each fact (`UnsettledNightReadout`,
/// `CarriedRecovery.caption`, the wearer's `ActivityStatus`), so the line and the cards beside it cannot disagree.
///
/// Priority, highest first:
/// 1. The wearer said they are ill or injured.
/// 2. Last night is still on the strap, being scored.
/// 3. The strap has been silent for a while, and no strap warning card already says so.
/// 4. The wearer is back after two or more days away: how many nights arrived meanwhile.
/// 5. Charge is carried from an earlier night: whose night it is.
public enum TodayStateLine {
    public enum State: Equatable, Sendable {
        /// The wearer's own status: ill, or injured when `injured`.
        case unwell(injured: Bool)
        /// The night ending at `wakeTs` is still being scored; `fetching` while an offload runs.
        case nightPending(wakeTs: Int, fetching: Bool)
        /// Nothing has arrived from the strap since `since` (unix seconds).
        case strapSilent(since: Int)
        /// Back after `awayDays` days without opening; `nights` nights arrived meanwhile.
        case welcomeBack(nights: Int, awayDays: Int)
        /// Charge is carried from `day`, stamped against `anchorDay` (`TodaySnapshot.Charge.carried`), so the caption
        /// reads "Latest sleep" past the freshness cap exactly as the ring's own does.
        case carried(day: String, anchorDay: String)
    }

    /// Days without opening the app that make a return worth a word.
    public static let awayDays = 2
    /// How long the strap may be silent before the line says so: the gap the strap warning itself allows history
    /// (`StrapSyncHealth.historyGap`), so the line never calls a strap quiet that the warning calls fine.
    public static let silentAfter = Int(StrapSyncHealth.historyGap)

    public struct Inputs: Equatable, Sendable {
        /// `ActivityStatus.State` raw value: active, sick, injured or onBreak.
        public var status: String
        /// The wake of a night still being scored (`nightStillOnStrap`, or the coach's same verdict on Apple).
        public var nightPendingWakeTs: Int?
        /// An offload is running right now.
        public var fetching: Bool
        /// A WHOOP strap is set up.
        public var hasStrap: Bool
        public var connected: Bool
        /// The strap warning card (`StrapSyncHealth`) shows: it carries the strap's silence, the line does not.
        public var strapWarningShown: Bool
        /// The strap's last history or contact, whichever is later.
        public var lastContactTs: Int?
        /// The days the app was opened (`OpenLog`).
        public var openLog: OpenLog
        /// The main nights whose wake day lies after the day the wearer was last here.
        public var nightsWhileAway: Int
        /// The night a carried Charge comes from and the day it is stamped against (`TodaySnapshot.Charge.carried`).
        public var carriedDay: String?
        public var carriedAnchorDay: String?

        public init(status: String = "active", nightPendingWakeTs: Int? = nil, fetching: Bool = false,
                    hasStrap: Bool = false, connected: Bool = false, strapWarningShown: Bool = false,
                    lastContactTs: Int? = nil, openLog: OpenLog = OpenLog(), nightsWhileAway: Int = 0,
                    carriedDay: String? = nil, carriedAnchorDay: String? = nil) {
            self.status = status; self.nightPendingWakeTs = nightPendingWakeTs; self.fetching = fetching
            self.hasStrap = hasStrap; self.connected = connected; self.strapWarningShown = strapWarningShown
            self.lastContactTs = lastContactTs; self.openLog = openLog; self.nightsWhileAway = nightsWhileAway
            self.carriedDay = carriedDay; self.carriedAnchorDay = carriedAnchorDay
        }
    }

    /// The state today is in, or nil for an ordinary day with nothing to say. `nowTs` and `today` are one clock: the
    /// caller derives the day key from the same moment.
    public static func resolve(_ i: Inputs, nowTs: Int, today: String) -> State? {
        if i.status == "sick" { return .unwell(injured: false) }
        if i.status == "injured" { return .unwell(injured: true) }
        if let wake = i.nightPendingWakeTs { return .nightPending(wakeTs: wake, fetching: i.fetching) }
        if let since = strapSilentSince(hasStrap: i.hasStrap, connected: i.connected,
                                        warningShown: i.strapWarningShown, lastContactTs: i.lastContactTs,
                                        nowTs: nowTs) {
            return .strapSilent(since: since)
        }
        if let away = i.openLog.awayDays(today: today), away >= awayDays {
            return .welcomeBack(nights: i.nightsWhileAway, awayDays: away)
        }
        if let day = i.carriedDay { return .carried(day: day, anchorDay: i.carriedAnchorDay ?? today) }
        return nil
    }

    /// Since when the strap has been silent, or nil: a strap set up, not connected now, its last contact longer ago
    /// than `silentAfter`, and no strap warning on screen (that card names the same silence and the step that helps).
    public static func strapSilentSince(hasStrap: Bool, connected: Bool, warningShown: Bool, lastContactTs: Int?,
                                        nowTs: Int) -> Int? {
        guard hasStrap, !connected, !warningShown, let last = lastContactTs, nowTs - last > silentAfter else {
            return nil
        }
        return last
    }

    /// The wake of last night while it is still on the strap, or nil: the night's data ends where the synced data
    /// ends (`SleepWindowSettledness.awaitingSync`), the wearer has not vouched for the wake time today, and the night
    /// ended less than `deadlineSeconds` ago. The rule of `AICoachEngine.unconfirmedWakeNeedingReview`, for a host
    /// without the coach (Android); the habitual wake does not enter the `awaitingSync` verdict.
    public static func nightStillOnStrap(latestNightEndTs: Int?, lastHrSampleTs: Int?, nowTs: Int,
                                         wakeConfirmed: Bool, deadlineSeconds: Int) -> Int? {
        guard let end = latestNightEndTs, !wakeConfirmed, nowTs - end < deadlineSeconds else { return nil }
        let verdict = SleepWindowSettledness.verdict(sessionEndTs: end, lastHrSampleTs: lastHrSampleTs, nowTs: nowTs,
                                                     habitualWakeSec: nil, offsetSec: 0)
        return verdict == .awaitingSync ? end : nil
    }

    /// The main nights (at least `MissingNightRule.mainNightSeconds` long) whose wake day lies after `since` and not
    /// after `today`. `wakeDay` turns a night's end into its local day key.
    public static func nightsAfter(_ since: String, today: String, nights: [(start: Int, end: Int)],
                                   wakeDay: (Int) -> String) -> Int {
        Set(nights.filter { $0.end - $0.start >= MissingNightRule.mainNightSeconds }
            .map { wakeDay($0.end) }.filter { $0 > since && $0 <= today }).count
    }

    /// The days the app was opened: the last one and the one before it, so a return reads the same all day long
    /// whichever reader rolls the log first.
    public struct OpenLog: Codable, Equatable, Sendable {
        public var lastDay: String?
        public var previousDay: String?

        public init(lastDay: String? = nil, previousDay: String? = nil) {
            self.lastDay = lastDay; self.previousDay = previousDay
        }

        /// The log once the app is open on `today`: unchanged on a day already logged.
        public func rolled(today: String) -> OpenLog {
            lastDay == today ? self : OpenLog(lastDay: today, previousDay: lastDay)
        }

        /// The day the wearer was here before today, or nil on the first day ever.
        public func before(today: String) -> String? {
            lastDay == today ? previousDay : lastDay
        }

        /// Whole days between the last visit before today and today, or nil on the first day ever.
        public func awayDays(today: String) -> Int? {
            before(today: today).flatMap { ConversationLedger.dayGap(from: $0, to: today) }
        }

        public static let defaultsKey = "today.stateLine.openLog"

        public static func load(_ defaults: UserDefaults) -> OpenLog {
            defaults.data(forKey: defaultsKey).flatMap { try? JSONDecoder().decode(OpenLog.self, from: $0) } ?? OpenLog()
        }

        public func save(_ defaults: UserDefaults) {
            defaults.set(try? JSONEncoder().encode(self), forKey: Self.defaultsKey)
        }
    }
}
