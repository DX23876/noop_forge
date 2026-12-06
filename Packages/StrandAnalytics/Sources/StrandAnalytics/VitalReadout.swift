import Foundation

/// The answers every readout of the nightly vitals shares (heart rate variability, resting heart rate,
/// breathing, skin temperature, blood oxygen): which night a shown value belongs to, the wearer's usual band
/// around it, and the one sentence that sums the vitals up.
///
/// Today's tiles, the Health tab's tiles and head, and the heart page's bands all read these, so the same
/// night can never be "last night" on one screen and undated on another, nor "in your usual range" in a
/// tile and outside it in the sentence above. Pure and database-free: the day keys and the clock's day are
/// passed in, never read here.
public enum VitalReadout {

    // MARK: - Which night a value belongs to

    /// How a vital's newest reading stands against today's logical day.
    public enum Recency: Equatable, Sendable {
        /// Measured on today's logical day, which for a nightly vital is last night.
        case lastNight
        /// An older night still inside the carry window (`Baselines.vitalCarryDays`): shown, with its date.
        case earlier(day: String)
        /// The newest reading is older than the carry window: not shown as the current value, only its date.
        case stale(lastDay: String)
        /// Nothing stored at all.
        case none

        /// Whether the value may stand as the current reading.
        public var showsValue: Bool {
            switch self {
            case .lastNight, .earlier: return true
            case .stale, .none: return false
            }
        }
    }

    /// The recency of a reading taken on `day`, against `todayKey` (both `yyyy-MM-dd`). The carry window is
    /// the one every "latest vital" resolver uses (`Baselines.cutoffKey`), so a value this calls stale is the
    /// value those resolvers blank.
    public static func recency(day: String?, todayKey: String,
                               carryDays: Int = Baselines.vitalCarryDays) -> Recency {
        guard let day, !day.isEmpty else { return .none }
        // A row keyed after today cannot be newer than last night; it is read as last night, not as the future.
        if day >= todayKey { return .lastNight }
        if day >= Baselines.cutoffKey(todayKey: todayKey, carryDays: carryDays) { return .earlier(day: day) }
        return .stale(lastDay: day)
    }

    // MARK: - The usual band

    /// A value on the wearer's usual band: the band itself in the vital's own units and the verdict that goes
    /// with it. The verdict is `VitalBands.band` on the same inputs, so a value inside `low...high` is exactly
    /// a value `VitalBands` calls in range.
    public struct UsualBand: Equatable, Sendable {
        public let result: VitalBands.Result
        /// The band's edges. On a personal basis the baseline ± `VitalBands.sigmaK` spreads, held inside the
        /// measure's physiological bounds; otherwise the typical adult range.
        public let low: Double
        public let high: Double
        /// The personal centre, nil while the value is judged against the typical range.
        public let usual: Double?

        public init(result: VitalBands.Result, low: Double, high: Double, usual: Double?) {
            self.result = result
            self.low = low
            self.high = high
            self.usual = usual
        }

        public var isInside: Bool { result.band == .inRange }

        /// The value's distance from the wearer's usual, nil on the typical-range basis (there is no usual yet).
        public func offset(of value: Double) -> Double? { usual.map { value - $0 } }
    }

    /// The usual band for `value`, from the same history, typical range and config `VitalBands.band` takes.
    public static func usualBand(value: Double, history: [Double?],
                                 populationRange: ClosedRange<Double>, cfg: MetricCfg?) -> UsualBand {
        let result = VitalBands.band(value: value, history: history, populationRange: populationRange, cfg: cfg)
        if result.basis == .personal, let cfg {
            // The personal verdict is |z| <= sigmaK against this very state, so these edges are its edges.
            let state = Baselines.foldHistory(history, cfg: cfg)
            let reach = VitalBands.sigmaK * Baselines.sigma(state)
            return UsualBand(result: result,
                             low: max(state.baseline - reach, cfg.minVal),
                             high: min(state.baseline + reach, cfg.maxVal),
                             usual: state.baseline)
        }
        return UsualBand(result: result, low: populationRange.lowerBound, high: populationRange.upperBound, usual: nil)
    }

    // MARK: - The sentence over the vitals

    /// What one line can truthfully say about the shown vitals together.
    public enum Headline: Equatable, Sendable {
        /// No vital has a current value.
        case nothingScored
        /// Values exist, but none is judged against a personal baseline yet.
        case noUsualYet(scored: Int)
        /// How many of the scored vitals sit inside their band.
        case counted(inRange: Int, of: Int)
    }

    /// The headline over a set of verdicts (one per shown vital). A verdict without data is left out.
    public static func headline(_ results: [VitalBands.Result]) -> Headline {
        let scored = results.filter { $0.band != .noData }
        guard !scored.isEmpty else { return .nothingScored }
        guard scored.contains(where: { $0.basis == .personal }) else { return .noUsualYet(scored: scored.count) }
        return .counted(inRange: scored.filter { $0.band == .inRange }.count, of: scored.count)
    }

    /// True when every scored vital sits inside its band and at least one is judged against the wearer's own
    /// baseline: the condition a "calm so far" line may claim.
    public static func allInsideUsual(_ headline: Headline) -> Bool {
        if case .counted(let inRange, let of) = headline { return of > 0 && inRange == of }
        return false
    }
}
