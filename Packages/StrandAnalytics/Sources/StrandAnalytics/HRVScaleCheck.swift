import Foundation

/// Does Charge's HRV term fit this wearer's nights better as measured or on its logarithm? Report only: nothing
/// scores from it (DX23876/noop_forge#142, docs/fork/decisions.md).
///
/// Each night is placed against the baseline folded from the nights before it, once per scale, exactly as Charge does.
/// The scale whose placements lie evenly around the baseline (skew near 0) treats a good and a bad night alike.
public enum HRVScaleCheck {
    public struct Result: Equatable, Sendable {
        public let nights: Int
        public let skewMeasured: Double
        public let skewLog: Double
    }

    /// Nights placed before a skew is stated; with fewer it says more about single nights than about the scale.
    public static let minNights = 60

    /// `nights` oldest first; nil is a night without HRV.
    public static func compare(_ nights: [Double?]) -> Result? {
        func placements(_ values: [Double?], _ cfg: MetricCfg) -> [Double] {
            var state: BaselineState?
            var out: [Double] = []
            for v in values {
                if let v, let s = state, s.nValid >= Baselines.earlyAdaptNights {
                    out.append(RecoveryScorer.zScore(v, mean: s.baseline, spread: s.spread))
                }
                state = Baselines.update(state, value: v, cfg: cfg)
            }
            return out
        }
        let measured = placements(nights, Baselines.hrvCfg)
        let logged = placements(nights.map { $0.flatMap { $0 > 0 ? log($0) : nil } }, Baselines.readinessHRVLnCfg)
        guard measured.count >= minNights, let a = skew(measured), let b = skew(logged) else { return nil }
        return Result(nights: measured.count, skewMeasured: a, skewLog: b)
    }

    public static func logLine(_ nights: [Double?]) -> String? {
        compare(nights).map {
            String(format: "charge hrvScale nights=%d skewMeasured=%.2f skewLn=%.2f (nearer 0 fits better, report only)",
                   $0.nights, $0.skewMeasured, $0.skewLog)
        }
    }

    private static func skew(_ x: [Double]) -> Double? {
        let n = Double(x.count), mean = x.reduce(0, +) / n
        let m2 = x.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / n
        guard m2 > 1e-12 else { return nil }
        return x.reduce(0) { $0 + pow($1 - mean, 3) } / n / pow(m2, 1.5)
    }
}
