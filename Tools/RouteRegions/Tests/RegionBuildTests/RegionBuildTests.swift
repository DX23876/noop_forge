import XCTest
import StrandTraining
@testable import RegionBuild

/// The build tool on an invented town: streets every 150 metres, bent a little, a main road every tenth street.
final class RegionBuildTests: XCTestCase {
    private static let side = 81
    private static func id(_ x: Int, _ y: Int) -> UInt64 { UInt64(y * 1_000 + x) }
    private static func point(_ x: Int, _ y: Int) -> WayPoint {
        let bend = Double((x * 7 + y * 13) % 5 - 2) * 12
        return WayPoint(50 + (Double(y) * 150 + bend) / 111_195, 8 + (Double(x) * 150 - bend) / (111_195 * cos(50 * .pi / 180)))
    }
    private static func town(kind: (Int) -> WayKind = { $0 % 10 == 0 ? .primary : .residential }, surface: WaySurface = .paved, access: WayAccess = [.foot, .ride, .rideBack]) -> [RawWay] {
        var out: [RawWay] = []
        for y in 0..<side { for x in 0..<side {
            if x + 1 < side { out.append(RawWay(a: id(x, y), b: id(x + 1, y), kind: kind(y), surface: surface, access: access, line: [point(x, y), point(x + 1, y)])) }
            if y + 1 < side { out.append(RawWay(a: id(x, y), b: id(x, y + 1), kind: kind(x), surface: surface, access: access, line: [point(x, y), point(x, y + 1)])) }
        } }
        return out
    }
    private static let flat = RegionBuilder.build(town()) { _ in 100 }.region

    private func climb(_ h: [Double]) -> Double { CourseRoute.climb(h) }

    func testAlikeWaysAreJoinedIslandsAndDeadEndsLeftOut() {
        func p(_ m: Double) -> WayPoint { WayPoint(50 + m / 111_195, 8) }
        // Three pieces in a row to a crossing, one of them another surface; and a small network of its own.
        var ways = Self.town()
        let far = Self.id(0, 0)
        ways.append(RawWay(a: 900_001, b: 900_002, kind: .path, line: [p(-300), p(-200)]))
        ways.append(RawWay(a: 900_003, b: 900_002, kind: .path, access: [.foot], line: [p(-100), p(-200)]))
        ways.append(RawWay(a: 900_003, b: far, kind: .path, access: [.foot], line: [p(-100), Self.point(0, 0)]))
        ways.append(RawWay(a: 800_001, b: 800_002, kind: .residential, line: [WayPoint(51, 9), WayPoint(51.01, 9)]))
        let (all, report) = RegionBuilder.build(ways) { _ in 0 }
        XCTAssertEqual(report.islands, 1)
        // The path's piece, the two walkers' pieces as one, and the corner they reach, which is a crossing now.
        XCTAssertEqual(all.edgeCount, Self.flat.edgeCount + 3)
        let (short, cut) = RegionBuilder.build(ways, withoutDeadEnds: true) { _ in 0 }
        XCTAssertEqual(cut.deadEnds, 3)
        XCTAssertEqual(short.edgeCount, Self.flat.edgeCount)
    }

    func testTheTurningHeightsKeepTheClimb() {
        for seed in 1...40 {
            let k = Double(seed)
            let ground = (0...60).map { 200 + 14 * sin(Double($0) * k / 23) + 5 * sin(Double($0) * k / 7) }
            let kept = [ground[0]] + RegionBuilder.turning(ground) + [ground[60]]
            XCTAssertEqual(climb(kept), climb(ground), accuracy: max(6, climb(ground) * 0.12), "seed \(seed)")
        }
        XCTAssertEqual(RegionBuilder.turning([10, 11, 10, 12, 11]), [])
        XCTAssertEqual(RegionBuilder.turning([10, 30, 10]), [30])
        XCTAssertEqual(climb([10, 12, 10, 12, 10]), 0, "less than a step is noise")
        XCTAssertEqual(climb([10, 20, 15, 25]), 20)
    }

    func testAMadeRegionSurvivesItsFile() throws {
        var ways = Self.town()
        ways[0].line.insert(WayPoint(lat: ways[0].line[0].lat + 60, lon: ways[0].line[0].lon + 90), at: 1)
        ways[5].access = .foot; ways[5].kind = .path; ways[5].surface = .gravel
        let made = RegionBuilder.build(ways) { 100 + 40 * sin(Double($0.lat) / 90) }.region, data = WayRegionFile.encode(made, id: "town", date: "2026-12-16")
        let read = try WayRegionFile(data).region()
        XCTAssertEqual(read.points, made.points); XCTAssertEqual(read.heights, made.heights)
        for e in 0..<Int32(made.edgeCount) { XCTAssertEqual(read.shape(e << 1), made.shape(e << 1)) }
        XCTAssertEqual(WayRegionFile.encode(read, id: "town", date: "2026-12-16"), data)
    }
}
