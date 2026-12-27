import Foundation

/// Where a night's figure stands against its usual range, shared by iOS (`ForgeToday.place`) and the Android core:
/// both on a 0 to 100 track with the range in its middle third. The range itself is `VitalReadout`'s.
enum DriverUsualRange {
    /// A value and a range on one 0 to 100 track: the range sits in the middle third, the track widens so a value
    /// far outside it still lands on the track.
    static func place(_ value: Double, low: Double, high: Double) -> (position: Double, band: ClosedRange<Double>) {
        let width = max(high - low, abs(high) * 0.02, 0.1)
        let start = min(low - width, value - width * 0.25)
        let end = max(high + width, value + width * 0.25)
        func p(_ x: Double) -> Double { (x - start) / (end - start) * 100 }
        return (p(value), p(low)...p(high))
    }
}
