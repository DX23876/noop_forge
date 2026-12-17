import Foundation
import StrandAnalytics
import WhoopStore

// MARK: - Today's rings, resolved once (code-health 2026-12-08 item 2, 2026-12-17 item 4)
//
// The day's Charge, Rest and Effort were assembled in the Forge Today view's `load()`, again in the home screen
// widget's publish and again in the watch snapshot, each from the same rules spread over `Repository`,
// `ChargeDisplay`, `DashboardRestScore`, `TodayView` and `CarriedRecovery` in the app. Those rules live here now,
// pure and database-free, and the app's helpers forward to them, so no surface can show other rings than Today.
// Android reads the same block through `NoopCoreJNI` (`today.snapshot`), for today and for a day it pages back to.
// Analysis migration required: no; nothing here writes a stored value.

/// The last scored night Today carries over while today has no Charge yet (#543), and how long it stays
/// "last night" (#779). The localized caption stays in the app (`CarriedRecovery.caption`).
public enum TodayCarry {
    /// How many days a carried score stays "last night" before it reads as "latest sleep" (#779).
    public static let freshnessDays = 2

    /// The freshest scored row before `selectedDayKey` to carry, or nil unless it is today, today is unscored and
    /// the baseline is not calibrating (calibration owns its own copy).
    /// `notBefore` is the first night a recalibration still counts (`TodaySnapshot.recalibrationFloor`); a row
    /// before it is never carried.
    public static func lastScored(days: [DailyMetric], selectedDayKey: String,
                                  isToday: Bool, todayScored: Bool, isCalibrating: Bool,
                                  notBefore: String? = nil) -> DailyMetric? {
        guard isToday, !todayScored, !isCalibrating else { return nil }
        // Defensive future-day guard (#547): never a day after today's key.
        return days.last(where: { row in
            row.recovery != nil && row.day < selectedDayKey && (notBefore.map { row.day >= $0 } ?? true)
        })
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

        /// For a carried Charge, whether its night is older than the freshness cap (#779: "Latest sleep", not
        /// "Last night"); nil for any other state.
        public var carriedIsStale: Bool? {
            guard case .carried(_, let day, let anchorDay) = self else { return nil }
            return TodayCarry.isStale(priorDayKey: day, todayKey: anchorDay)
        }
    }

    /// The logical day (#144) of the moment the snapshot was built.
    public let logicalKey: String
    /// The calendar day of the same moment; differs from `logicalKey` only between midnight and the rollover.
    public let localKey: String
    /// The day the rings describe: `logicalKey` for today, or the past day a page went back to.
    public let dayKey: String
    /// True when the rings are today's (a carry, the calibration count and the live Effort apply only then).
    public let isToday: Bool
    /// Today's own row (`resolveTodayRow`), the row Today's rings read; a past day's own row.
    public let todayRow: DailyMetric?
    /// The row Charge, HRV and resting heart rate describe off the app's pages (widget, watch, Live Activity):
    /// today's when scored, else the freshest strictly-prior scored row (#911).
    public let recoveryRow: DailyMetric?
    /// Today's Charge ring.
    public let charge: Charge
    /// Today's Rest ring.
    public let rest: Double?

    /// The row of the night a carried Charge comes from, or nil when Charge is not carried.
    public func carriedRow(in days: [DailyMetric]) -> DailyMetric? {
        guard case .carried(_, let day, _) = charge else { return nil }
        return days.last(where: { $0.day == day })
    }

    /// The row Rest and Effort are read from off the app's pages: today's own, or the carried row when today has
    /// none, so a widget is never blank.
    public var metricRow: DailyMetric? { todayRow ?? recoveryRow }

    /// The stored Effort the ring floors at: today's row only when it is the logical day's own; a past day's row.
    public var storedEffort: Double? {
        guard isToday else { return todayRow?.strain }
        return todayRow?.day == logicalKey ? todayRow?.strain : nil
    }

    /// Today's Effort ring: the live figure floored at the stored row, so it never visibly drops.
    public func effort(live: Double?) -> Double? {
        StrainScorer.effectiveEffort(live: live, stored: storedEffort)
    }

    /// - Parameters:
    ///   - days: the whole stored history, oldest first.
    ///   - importedRest: the imported Rest percentage of the described day, if an import carried one.
    ///   - restSeries: the stored `sleep_performance` series, oldest first.
    ///   - hrvEpoch, recoveryEpoch: the manual recalibration epochs (epoch seconds, 0 = none); nil reads the ones
    ///     this device stores (`Baselines`), which is what the iPhone does. Android passes its own.
    ///   - dayKey: a past day to describe instead of today; nil, or today's logical key, is today.
    public init(days: [DailyMetric], logicalKey: String, localKey: String, importedRest: Double?,
                restTraits: RestTraitLookup, restSeries: [(day: String, value: Double)],
                hrvEpoch: Double? = nil, recoveryEpoch: Double? = nil, dayKey: String? = nil) {
        let day = dayKey ?? logicalKey
        let isToday = day == logicalKey
        self.logicalKey = logicalKey
        self.localKey = localKey
        self.dayKey = day
        self.isToday = isToday
        if isToday {
            let rows = Self.resolveRows(days: days, logicalKey: logicalKey, localKey: localKey)
            let hrv = hrvEpoch ?? Baselines.hrvBaselineEpoch()
            let floor = Self.recalibrationFloor(hrvEpoch: hrv, recoveryEpoch: recoveryEpoch
                                                ?? Baselines.recoveryBaselineEpoch())
            self.todayRow = rows.todayRow
            self.recoveryRow = rows.recoveryRow
            self.charge = Self.resolveCharge(days: days, displayDay: rows.todayRow, selectedDayKey: logicalKey,
                                             isToday: true, hrvEpoch: hrv, carryFloor: floor)
            self.rest = Self.resolveRest(todayKey: logicalKey, displayDay: rows.todayRow, days: days,
                                         importedPct: importedRest, restTraits: restTraits, series: restSeries)
        } else {
            // A past day shows its own figures only, as iOS's day pager always has: no carry, no calibration count,
            // its own Rest (rebuilt or its series point), its stored Effort.
            let row = days.last(where: { $0.day == day })
            self.todayRow = row
            self.recoveryRow = row
            self.charge = Self.resolveCharge(days: days, displayDay: row, selectedDayKey: day, isToday: false)
            self.rest = Self.restValue(day: day, days: days, importedPct: importedRest, restTraits: restTraits)
                ?? restSeries.last(where: { $0.day == day })?.value
        }
    }

    /// The first night a carried Charge may come from after a manual recalibration, or nil when the wearer never
    /// recalibrated: the later epoch's first night (`Baselines.firstNightAfterRecalibration`). A Charge scored
    /// before it belongs to the old baseline and is never carried onto today (Android #94, both platforms since).
    public static func recalibrationFloor(hrvEpoch: Double, recoveryEpoch: Double) -> String? {
        Baselines.firstNightAfterRecalibration(epoch: max(hrvEpoch, recoveryEpoch))
    }

    /// `recalibrationFloor` of the epochs this device stores (`Baselines`), for the Apple surfaces that resolve
    /// Charge outside a snapshot (the Charge page, the dashboards), so they carry by the same floor.
    public static func storedRecalibrationFloor() -> String? {
        recalibrationFloor(hrvEpoch: Baselines.hrvBaselineEpoch(), recoveryEpoch: Baselines.recoveryBaselineEpoch())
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
    /// night anchored on today's own row key and not before `carryFloor`, else nothing. A navigated past day never
    /// calibrates and never carries. `hrvEpoch` nil reads the stored epoch, as `RecoveryScorer` does.
    public static func resolveCharge(days: [DailyMetric], displayDay: DailyMetric?,
                                     selectedDayKey: String, isToday: Bool,
                                     hrvEpoch: Double? = nil, carryFloor: String? = nil) -> Charge {
        let todayRecovery = displayDay?.recovery
        let calNights = isToday
            ? RecoveryScorer.calibrationNights(nightlyHrv: days.map(\.avgHrv),
                                               dayKeys: days.map(\.day),
                                               hasRecovery: todayRecovery != nil,
                                               baselineEpoch: hrvEpoch)
            : nil
        // Today's OWN banked key when there is a row, so neither the selection bound nor the caption's recency
        // anchor can echo the still-forming row or drift past it (#304).
        let anchor = displayDay?.day ?? selectedDayKey
        if let pct = todayRecovery { return .scored(pct: pct) }
        if let n = calNights { return .calibrating(nights: n) }
        let prior = TodayCarry.lastScored(days: days, selectedDayKey: anchor, isToday: isToday,
                                          todayScored: false, isCalibrating: false, notBefore: carryFloor)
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
