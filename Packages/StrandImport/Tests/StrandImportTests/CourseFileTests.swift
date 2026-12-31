import XCTest
@testable import StrandImport

final class CourseFileTests: XCTestCase {
    private func gpx(_ body: String) -> Data { Data("<?xml version=\"1.0\"?><gpx version=\"1.1\">\(body)</gpx>".utf8) }

    func testReadsATrackAndAPlannedRouteWithoutTimes() throws {
        let track = try XCTUnwrap(CourseFile.read(gpx("<trk><trkseg><trkpt lat=\"48\" lon=\"11\"><ele>500</ele></trkpt><trkpt lat=\"48.01\" lon=\"11\"/></trkseg></trk>")))
        XCTAssertEqual(track.points.map(\.elevationM), [500, nil])
        let route = try XCTUnwrap(CourseFile.read(gpx("<rte><rtept lat=\"1\" lon=\"2\"/><rtept lat=\"1.1\" lon=\"2\"/><rtept lat=\"1.2\" lon=\"2\"/></rte>")))
        XCTAssertEqual(route.points.map(\.lat), [1, 1.1, 1.2])
    }

    func testAWayComesOutOfEveryKindOfFile() throws {
        let route = (0..<20).map { RoutePoint(lat: 48 + Double($0) / 1_000, lon: 11) }
        let fit = RouteExporter.render(.fit, route: route, startTs: 1_790_000_000, endTs: 1_790_001_000, sport: "running")
        let read = try XCTUnwrap(CourseFile.readAny(fit))
        XCTAssertEqual(read.points.count, 20); XCTAssertEqual(try XCTUnwrap(read.points.last).lat, 48.019, accuracy: 0.00001)
        XCTAssertNil(CourseFile.read(fit), "a race takes a GPX file only")
        let points = ["48", "48.01"].map { "<Trackpoint><Position><LatitudeDegrees>\($0)</LatitudeDegrees><LongitudeDegrees>11</LongitudeDegrees></Position><AltitudeMeters>500</AltitudeMeters></Trackpoint>" }.joined()
        let tcx = "<TrainingCenterDatabase><Activities><Activity Sport=\"Running\"><Lap><Track>\(points)</Track></Lap></Activity></Activities></TrainingCenterDatabase>"
        XCTAssertEqual(CourseFile.readAny(Data(tcx.utf8))?.points.map(\.elevationM), [500, 500])
        XCTAssertEqual(CourseFile.readAny(gpx("<rte><rtept lat=\"1\" lon=\"2\"/><rtept lat=\"1.1\" lon=\"2\"/></rte>"))?.points.count, 2)
        XCTAssertNil(CourseFile.readAny(Data("hello".utf8)))
    }

    func testWaypointsAloneOrAnotherFileAreNoCourse() {
        XCTAssertNil(CourseFile.read(gpx("<wpt lat=\"1\" lon=\"2\"/><wpt lat=\"1.1\" lon=\"2\"/>")))
        XCTAssertNil(CourseFile.read(Data("hello".utf8)))
    }
}
