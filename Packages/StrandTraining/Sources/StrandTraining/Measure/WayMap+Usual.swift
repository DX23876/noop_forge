import Foundation

extension WayMap {
    /// South, west, north, east of the area most of what was run and ridden lies in. A map opened on all of `bounds` shows a
    /// continent as soon as one way was recorded on a holiday; this is what it opens on. nil when nothing is drawn.
    ///
    /// Assumption: an area is three by three fields of a quarter of a degree by 0.35 degrees, in middle latitudes about 80 km across.
    public var usualBounds: [Double]? {
        struct Field: Hashable { var y: Int, x: Int }
        var weights: [Field: Double] = [:], placed: [(field: Field, points: [RouteFix])] = []
        for line in lines {
            guard let points = RouteMatch.decode(line.polyline), let first = points.first else { continue }
            let field = Field(y: Int((first.lat / 0.25).rounded(.down)), x: Int((first.lon / 0.35).rounded(.down)))
            weights[field, default: 0] += Double(line.uses) * max(1, RouteMatch.length(points))
            placed.append((field, points))
        }
        func around(_ f: Field) -> Double {
            var sum = 0.0
            for y in -1...1 { for x in -1...1 { sum += weights[Field(y: f.y + y, x: f.x + x)] ?? 0 } }
            return sum
        }
        // The same answer every time, also when two areas weigh the same.
        let fields = weights.keys.sorted { ($0.y, $0.x) < ($1.y, $1.x) }.map { (field: $0, weight: around($0)) }
        guard let best = fields.max(by: { $0.weight < $1.weight })?.field else { return nil }
        let near = placed.filter { abs($0.field.y - best.y) <= 1 && abs($0.field.x - best.x) <= 1 }.flatMap(\.points)
        guard let south = near.map(\.lat).min(), let west = near.map(\.lon).min(), let north = near.map(\.lat).max(), let east = near.map(\.lon).max() else { return nil }
        return [south, west, north, east]
    }
}
