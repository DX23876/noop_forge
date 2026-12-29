import Foundation

/// What recovery does to the air over the lake, and the rule for a recovery that is not known.
public enum TarnWeather {
    /// How much mist lies on the water, 0 to 1. Clear from `clearAt` up; at `fullAt` it is covered and the mountain stands above it.
    public static func mist(recovery: Double, clearAt: Double = 74, fullAt: Double = 24) -> Double {
        let x = min(1, max(0, (clearAt - recovery) / (clearAt - fullAt)))
        return x * x * (3 - 2 * x)
    }

    /// The air of a page: mist on the water and cloud on the summit. An unknown recovery is never mist: the lake is clear
    /// and the summit is hidden, less with every night the app has learned from.
    public static func air(recovery: Double?, nightsLearned: Int) -> (mist: Double, cloud: Double) {
        if let recovery { return (mist(recovery: recovery), 0) }
        let cloud: Double
        switch nightsLearned {
        case ..<2: cloud = 0.88
        case 2..<4: cloud = 0.62
        default: cloud = 0.85   // enough nights learned, but none recorded for this day
        }
        return (0, cloud)
    }
}
