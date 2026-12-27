#if os(iOS)
import CoreGraphics
import Foundation
import StrandTraining

/// Where a point of the earth lands on a small drawing or a shared picture: the same scale both ways, everything inside, in the
/// middle. For places where no map lies under the line.
struct WayFit {
    private let west: Double, north: Double, shrink: Double, perMeter: Double, left: Double, top: Double
    private static let metersPerDegree = 111_320.0

    /// `bounds`: south, west, north, east. nil when there is nothing to draw.
    init?(bounds: [Double]?, size: CGSize, margin: Double) {
        guard let b = bounds, b.count == 4, size.width > 2 * margin, size.height > 2 * margin else { return nil }
        west = b[1]
        north = b[2]
        shrink = Self.metersPerDegree * cos((b[0] + b[2]) / 2 * .pi / 180)
        let wide = (b[3] - b[1]) * shrink, high = (b[2] - b[0]) * Self.metersPerDegree
        // Never closer than a hundred metres, so that a short way is not blown up to a zigzag.
        perMeter = min((size.width - 2 * margin) / max(wide, 100), (size.height - 2 * margin) / max(high, 100))
        left = (size.width - wide * perMeter) / 2
        top = (size.height - high * perMeter) / 2
    }

    func point(_ p: RouteFix) -> CGPoint {
        CGPoint(x: left + (p.lon - west) * shrink * perMeter, y: top + (north - p.lat) * Self.metersPerDegree * perMeter)
    }

    static func bounds(_ lines: [[RouteFix]]) -> [Double]? {
        let all = lines.joined()
        guard let south = all.map(\.lat).min(), let west = all.map(\.lon).min(), let north = all.map(\.lat).max(), let east = all.map(\.lon).max() else { return nil }
        return [south, west, north, east]
    }
}
#endif
