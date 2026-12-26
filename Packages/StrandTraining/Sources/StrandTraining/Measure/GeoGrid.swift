import Foundation

/// Points sorted into cells of a given size, to find what lies near a point without looking at all of them.
struct GeoGrid<Value> {
    struct Cell: Hashable { var row: Int32; var column: Int32 }
    let size: Double
    private(set) var cells: [Cell: [Value]] = [:]

    init(size: Double) { self.size = size }

    /// Rows are of equal height; the columns of a row take the width a degree has there.
    private func column(_ lon: Double, row: Int32) -> Int32 {
        let lat = (Double(row) + 0.5) * size / RouteMatch.metersPerDegree
        return Int32((lon * RouteMatch.metersPerDegree * max(0.01, cos(lat * .pi / 180)) / size).rounded(.down))
    }
    private func row(_ lat: Double) -> Int32 { Int32((lat * RouteMatch.metersPerDegree / size).rounded(.down)) }

    func cell(_ f: RouteFix) -> Cell { let r = row(f.lat); return Cell(row: r, column: column(f.lon, row: r)) }

    mutating func insert(_ v: Value, at f: RouteFix) { cells[cell(f), default: []].append(v) }

    /// Everything in the cell of a point and the eight around it: all values within `size`, and some beyond.
    func forEachNear(_ f: RouteFix, _ body: (Value) -> Void) {
        let r = row(f.lat)
        for q in (r - 1)...(r + 1) {
            let c = column(f.lon, row: q)
            for k in (c - 1)...(c + 1) { cells[Cell(row: q, column: k)]?.forEach(body) }
        }
    }
}
