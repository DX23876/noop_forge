import Foundation

/// The trend line of a glance tile. Thirty daily values in a third of a phone's width drew as a saw blade, six times on
/// one page, and the direction of the measure was lost in it. The tile draws the same values eased: each day leans on
/// its neighbours, and the days are joined by a curve. The first and the last value stay exact, so the line ends at the
/// figure above it. For tiles only: a chart with an axis draws its values as they are.
public enum TileTrendLine {
    /// Points drawn from one day to the next.
    static let steps = 4

    public static func eased(_ values: [Double]) -> [Double] {
        guard values.count >= 5 else { return values }
        var days = values
        for _ in 0..<2 {
            let last = days
            for i in 1..<(last.count - 1) { days[i] = (last[i - 1] + 2 * last[i] + last[i + 1]) / 4 }
        }
        var line = [days[0]]
        for i in 0..<(days.count - 1) {
            let before = days[max(i - 1, 0)], from = days[i], to = days[i + 1], after = days[min(i + 2, days.count - 1)]
            for step in 1...steps {
                let t = Double(step) / Double(steps)
                let bend = (2 * before - 5 * from + 4 * to - after) * t * t + (3 * from - before - 3 * to + after) * t * t * t
                line.append(step == steps ? to : 0.5 * (2 * from + (to - before) * t + bend))
            }
        }
        return line
    }
}
