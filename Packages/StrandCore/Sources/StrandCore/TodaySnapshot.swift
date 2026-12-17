import Foundation
import StrandAnalytics
import WhoopStore

// MARK: - Today's rings, resolved once (code-health 2026-12-08 item 2, 2026-12-17 item 4)
//
// The day's Charge, Rest and Effort were assembled in the Forge Today view's `load()`, again in the home screen
// widget's publish and again in the watch snapshot, each from the same rules spread over `Repository`,
// `ChargeDisplay`, `DashboardRestScore`, `TodayView` and `CarriedRecovery` in the app. Those rules live here now,
// pure and database-free, and the app's helpers forward to them, so a surface can only differ from Today where it
// says so (the widget and the watch carry Charge from the anchor row, not through the calibration state).
// Android can read the same block through `NoopCoreJNI` later. Analysis migration required: no; every figure is
// computed exactly as before.

/// The last scored night Today carries over while today has no Charge yet (#543), and how long it stays
/// "last night" (#779). The localized caption stays in the app (`CarriedRecovery.caption`).
public enum TodayCarry {
    /// How many days a carried score stays "last night" before it reads as "latest sleep" (#779).
    public static let freshnessDays = 2

    /// The freshest scored row before `selectedDayKey` to carry, or nil unless it is today, today is unscored and
    /// the baseline is not calibrating (calibration owns its own copy).
    public static func lastScored(days: [DailyMetric], selectedDayKey: String,
                                  isToday: Bool, todayScored: Bool, isCalibrating: Bool) -> DailyMetric? {
        guard isToday, !todayScored, !isCalibrating else { return nil }
        // Defensive future-day guard (#547): never a day after today's key.
        return days.last(where: { $0.recovery != nil && $0.day < selectedDayKey })
    }

    /// True when the carried scored day is older than the freshness cap (#779). An unparseable key reads as fresh.
    public static func isStale(priorDayKey: String, todayKey: String) -> Bool {
        guard let prior = dayKeyParser.date(from: priorDayKey),
              let today = dayKeyParser.date(from: todayKey) else { return false }
        let days = Calendar.current.dateComponents([.day], from: prior, to: today).day ?? 0
        return days > freshnessDays
    }

    /// `yyyy-MM-dd` in the device's zone, as every stored day key.
    public static let dayKeyParser: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
}

/// What Today's rings show for the day in progress, built by one initializer from the stored days, the imported
/// Rest, the stored Rest traits and the Rest series. Effort's live figure is read separately (it is the heaviest
/// read) and laid over the stored row with `effort(live:)`.
public struct TodaySnapshot: Equatable, Sendable {

    /// What the Charge ring can honestly say (`ChargeDisplay` in the app adds the carried night's caption).
    public enum Charge: Equatable, Sendable {
        /// The day scored its own Charge.
        case scored(pct: Double)
        /// No score for the day; a real prior night's, `day`, stamped against `anchorDay`.
        case carried(pct: Double, day: String, anchorDay: String)
        /// The baseline is still learning, `nights` of its seed.
        case calibrating(nights: Int)
        /// Nothing honest to show.
        case noData

        /// The number the ring draws, or nil for an empty ring.
        public var pct: Double? {
            switch self {
            case .scored(let p), .carried(let p, _, _): return p
            case .calibrating, .noData: return nil
            }
        }
    }

    /// The logical day (#144) the snapshot describes.
    public let logicalKey: String
    /// The calendar day of the same moment; differs from `logicalKey` only between midnight and the rollover.
    public let localKey: String
    /// Today's own row (`resolveTodayRow`), the row Today's rings read.
    public let todayRow: DailyMetric?
    /// The row Charge, HRV and resting heart rate describe off the app's pages (widget, watch, Live Activity):
    /// today's when scored, else the freshest strictly-prior scored row (#911).
    public let recoveryRow: DailyMetric?
    /// Today's Charge ring.
    public let charge: Charge
    /// Today's Rest ring.
    public let rest: Double?

    /// The row Rest and Effort are read from off the app's pages: today's own, or the carried row when today has
    /// none, so a widget is never blank.
    public var metricRow: DailyMetric? { todayRow ?? recoveryRow }

    /// The stored Effort Today's ring floors at: today's row only when it is the logical day's own.
    public var storedEffort: Double? { todayRow?.day == logicalKey ? todayRow?.strain : nil }

    /// Today's Effort ring: the live figure floored at the stored row, so it never visibly drops.
    public func effort(live: Double?) -> Double? {
        StrainScorer.effectiveEffort(live: live, stored: storedEffort)
    }

    /// - Parameters:
    ///   - days: the whole stored history, oldest first.
    ///   - importedRest: the imported Rest percentage of `logicalKey`, if an import carried one.
    ///   - restSeries: the stored `sleep_performance` series, oldest first.
    public init(days: [DailyMetric], logicalKey: String, localKey: String, importedRest: Double?,
                restTraits: RestTraitLookup, restSeries: [(day: String, value: Double)]) {
        let rows = Self.resolveRows(days: days, logicalKey: logicalKey, localKey: localKey)
        self.logicalKey = logicalKey
        self.localKey = localKey
        self.todayRow = rows.todayRow
        self.recoveryRow = rows.recoveryRow
        self.charge = Self.resolveCharge(days: days, displayDay: rows.todayRow, selectedDayKey: logicalKey,
                                         isToday: true)
        self.rest = Self.resolveRest(todayKey: logicalKey, displayDay: rows.todayRow, days: days,
                                     importedPct: importedRest, restTraits: restTraits, series: restSeries)
    }

    // MARK: - Rows

    /// Today's row: the calendar day's when it differs from the logical day and has a banked night (#304),
    /// otherwise the logical day's (#144).
    public static func resolveTodayRow(days: [DailyMetric], logicalKey: String, localKey: String) -> DailyMetric? {
        if localKey != logicalKey,
           let localRow = days.last(where: { $0.day == localKey && $0.totalSleepMin != nil }) {
            return localRow
        }
        return days.last(where: { $0.day == logicalKey })
    }

    /// Today's row, the recovery row the off-page surfaces carry (#911) and the metric row they read Rest and
    /// Effort from.
    public static func resolveRows(days: [DailyMetric], logicalKey: String, localKey: String)
        -> (todayRow: DailyMetric?, recoveryRow: DailyMetric?, metricRow: DailyMetric?) {
        let todayRow = resolveTodayRow(days: days, logicalKey: logicalKey, localKey: localKey)
        let recoveryRow: DailyMetric?
        if todayRow?.recovery != nil {
            recoveryRow = todayRow
        } else {
            let carriedKey = todayRow?.day ?? logicalKey
            recoveryRow = days.last(where: { $0.recovery != nil && $0.day < carriedKey })
        }
        return (todayRow, recoveryRow, todayRow ?? recoveryRow)
    }

    // MARK: - Charge

    /// The Charge of `displayDay`: its own score, else (today only) the calibration count, else a carried prior
    /// night anchored on today's own row key, else nothing. A navigated past day never calibrates and never carries.
    public static func resolveCharge(days: [DailyMetric], displayDay: DailyMetric?,
                              selectedDayKey: String, isToday: Bool) -> Charge {
        let todayRecovery = displayDay?.recovery
        let calNights = isToday
            ? RecoveryScorer.calibrationNights(nightlyHrv: days.map(\.avgHrv),
                                               dayKeys: days.map(\.day),
                                               hasRecovery: todayRecovery != nil)
            : nil
        // Today's OWN banked key when there is a row, so neither the selection bound nor the caption's recency
        // anchor can echo the still-forming row or drift past it (#304).
        let anchor = displayDay?.day ?? selectedDayKey
        if let pct = todayRecovery { return .scored(pct: pct) }
        if let n = calNights { return .calibrating(nights: n) }
        let prior = TodayCarry.lastScored(days: days, selectedDayKey: anchor, isToday: isToday,
                                          todayScored: false, isCalibrating: false)
        guard let prior, let pct = prior.recovery else { return .noData }
        return .carried(pct: pct, day: prior.day, anchorDay: anchor)
    }

    // MARK: - Rest

    /// A day's Rest as the pass scored it: the imported figure first, else rebuilt from the day's row with the
    /// stored need and regularity (AI-34).
    public static func restValue(day: String, days: [DailyMetric], importedPct: Double?,
                                 restTraits: RestTraitLookup) -> Double? {
        if let importedPct { return importedPct }
        guard let daily = days.last(where: { $0.day == day }) else { return nil }
        return AnalyticsEngine.Rest.composite(daily: daily, inputs: restTraits.inputs(forDay: day))
    }

    /// The selected day's own Rest wins; otherwise, only on today, the last scored night while it is within the
    /// carry window (#977), so a strap whose sleep never scores does not freeze Rest on a weeks-old night.
    public static func freshRest(todayValue: Double?, lastDay: String?, lastValue: Double?,
                                 isTodaySelected: Bool, todayKey: String) -> Double? {
        if let v = todayValue { return v }
        guard isTodaySelected, let lastDay, let lastValue,
              !TodayCarry.isStale(priorDayKey: lastDay, todayKey: todayKey) else { return nil }
        return lastValue
    }

    /// Today's Rest as Today's ring draws it: `restValue` first, then the stored series while its last night is
    /// fresh. The series is read at the day of `displayDay`, today's own row when there is one.
    public static func resolveRest(todayKey: String, displayDay: DailyMetric?, days: [DailyMetric],
                                   importedPct: Double?, restTraits: RestTraitLookup,
                                   series: [(day: String, value: Double)]) -> Double? {
        if let resolved = restValue(day: todayKey, days: days, importedPct: importedPct, restTraits: restTraits) {
            return resolved
        }
        return freshRest(todayValue: displayDay.flatMap { row in series.last { $0.day == row.day }?.value },
                         lastDay: series.last?.day, lastValue: series.last?.value, isTodaySelected: true,
                         todayKey: todayKey)
    }
}
