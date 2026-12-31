import Foundation
import WhoopProtocol

/// Pure helpers for reading a strength session's heart rate from stored samples.
public enum StrengthSessionHeartRate {
    public static func activeSamples(_ samples: [HRSample], pauses: [(Int, Int)]) -> [HRSample] {
        guard !pauses.isEmpty else { return samples }
        return samples.filter { sample in !pauses.contains { sample.ts >= $0.0 && sample.ts < $0.1 } }
    }

    public static func activeSeconds(start: Int, end: Int, pauses: [(Int, Int)]) -> Int {
        let paused = pauses.reduce(0) { total, pause in
            let lo = max(start, pause.0), hi = min(end, pause.1)
            return total + max(0, hi - lo)
        }
        return max(0, end - start - paused)
    }

    /// Share of active seconds that carry a sample, or nil when there is nothing to report.
    public static func coverage(sampleCount: Int, activeSeconds: Int) -> Double? {
        guard sampleCount > 0, activeSeconds > 0 else { return nil }
        return min(1, Double(sampleCount) / Double(activeSeconds))
    }

    /// The running session at a glance: its Effort so far and its heart rate thinned to about `points` for a small line.
    public static func soFar(_ samples: [HRSample], maxHR: Double, points: Int = 240) -> (strain: Double?, trace: [HRSample]) {
        let step = max(1, samples.count / max(1, points))
        let trace = samples.enumerated().filter { $0.offset % step == 0 }.map(\.element)
        return (StrainScorer.strain(samples, maxHR: maxHR, lowIntensity: .counted), trace)
    }
}
