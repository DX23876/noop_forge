import StrandTraining
import XCTest
@testable import StrandImport

/// The two ways a workout file was read wrong although every value in it is right (issue 211): a file with several
/// legs kept only the last one, and a track with a pause counted the way between its parts.
final class ActivityFileLegsTests: XCTestCase {
    private static let start: UInt32 = 1_000_000

    /// One FIT `session`: sport, start and elapsed seconds, metres, kcal, cycles, climb, average and highest pulse.
    private struct Leg {
        var sport: UInt32, at: UInt32, seconds: UInt32, metres: UInt32, kcal: UInt32
        var cycles: UInt32 = 0xFFFF_FFFF, climb: UInt32 = 0xFFFF, average: UInt32 = 0xFF, highest: UInt32 = 0xFF
    }

    private func fit(_ legs: [Leg], records: [(at: UInt32, hr: UInt32, cadence: UInt32)] = []) -> Data {
        var body: [UInt8] = []
        func put(_ v: UInt32, _ size: Int) { for k in 0..<size { body.append(UInt8((v >> UInt32(8 * k)) & 0xFF)) } }
        func define(_ local: UInt8, _ global: UInt32, _ fields: [(UInt8, UInt8)]) {
            body += [0x40 | local, 0, 0]; put(global, 2); body.append(UInt8(fields.count))
            for f in fields { body += [f.0, f.1, 0x02] }
        }
        define(1, 20, [(253, 4), (3, 1), (4, 1)])
        for r in records { body.append(1); put(Self.start + r.at, 4); put(r.hr, 1); put(r.cadence, 1) }
        define(0, 18, [(2, 4), (5, 1), (7, 4), (9, 4), (11, 2), (10, 4), (22, 2), (16, 1), (17, 1)])
        for l in legs {
            body.append(0)
            put(Self.start + l.at, 4); put(l.sport, 1); put(l.seconds * 1_000, 4); put(l.metres * 100, 4); put(l.kcal, 2)
            put(l.cycles, 4); put(l.climb, 2); put(l.average, 1); put(l.highest, 1)
        }
        var head: [UInt8] = [12, 0x10, 0, 0]
        for k in 0..<4 { head.append(UInt8((body.count >> (8 * k)) & 0xFF)) }
        return Data(head + Array(".FIT".utf8) + body + [0, 0])
    }

    private func activity(_ data: Data, _ name: String = "a.fit") throws -> ActivityFile {
        try XCTUnwrap(ActivityFileImporter.parse(data: data, filename: name).activity)
    }

    private let triathlon = [
        Leg(sport: 5, at: 0, seconds: 1_000, metres: 750, kcal: 150, cycles: 400),
        Leg(sport: 3, at: 1_000, seconds: 100, metres: 200, kcal: 10),
        Leg(sport: 2, at: 1_100, seconds: 2_000, metres: 20_000, kcal: 500, cycles: 3_000, climb: 120, average: 140, highest: 171),
        Leg(sport: 3, at: 3_100, seconds: 100, metres: 150, kcal: 10),
        Leg(sport: 1, at: 3_200, seconds: 1_000, metres: 5_000, kcal: 350, cycles: 2_500, climb: 30, average: 170, highest: 185),
    ]

    func testATriathlonKeepsEveryLeg() throws {
        let a = try activity(fit(triathlon))
        XCTAssertEqual(a.sport, "Triathlon")
        XCTAssertEqual(a.start.timeIntervalSince1970, 631_065_600 + Double(Self.start))
        XCTAssertEqual(a.durationS, 4_200)
        XCTAssertEqual(a.distanceM, 26_100)
        XCTAssertEqual(a.energyKcal, 1_020)
        XCTAssertEqual(a.ascentM, 150)
        XCTAssertEqual(a.steps, 5_000, "only the run has steps; strokes and pedalling are none")
        XCTAssertEqual(a.avgHr, 150, "by the length of the legs that have one: (140 × 2000 + 170 × 1000) / 3000")
        XCTAssertEqual(a.maxHr, 185)
    }

    /// What the import made of the file before, so that the app can replace it.
    func testATriathlonNamesTheSessionItsLastLegWasStoredAs() throws {
        let stored = try XCTUnwrap(activity(fit(triathlon, records: [(5, 120, 0xFF), (4_200, 180, 0xFF)])).onlyLastLeg)
        XCTAssertEqual(stored.sport, "Running")
        XCTAssertEqual(stored.start.timeIntervalSince1970, 631_065_600 + Double(Self.start) + 5)
        XCTAssertNil(try activity(fit([triathlon[2]])).onlyLastLeg)
    }

    func testOtherMixturesAndRepeatedSports() throws {
        XCTAssertEqual(try activity(fit([triathlon[4], triathlon[2]])).sport, "Multisport")
        let twice = try activity(fit([Leg(sport: 1, at: 0, seconds: 600, metres: 2_000, kcal: 100, cycles: 900),
                                      Leg(sport: 1, at: 900, seconds: 600, metres: 2_100, kcal: 110, cycles: 950)]))
        XCTAssertEqual(twice.sport, "Running")
        XCTAssertEqual(twice.distanceM, 4_100)
        XCTAssertEqual(twice.steps, 3_700)
        XCTAssertEqual(twice.durationS, 1_500)
    }

    func testOneLegReadsAsBefore() throws {
        let a = try activity(fit([triathlon[2]]))
        XCTAssertEqual(a.sport, "Cycling")
        XCTAssertEqual(a.distanceM, 20_000)
        XCTAssertEqual(a.avgHr, 140)
        XCTAssertNil(a.steps)
    }

    /// Strides become steps on the run only, and strokes are no cadence.
    func testEveryLegsSensorsAreReadForItsOwnSport() throws {
        let a = try activity(fit(triathlon, records: [(10, 120, 30), (1_200, 130, 90), (3_300, 160, 85)]))
        let cadence = try XCTUnwrap(a.series.first { $0.kind == .cadence })
        XCTAssertEqual(cadence.grid.values.compactMap { $0 }, [90, 170])
    }

    // MARK: - A pause in a GPX track

    private func gpx(_ segments: [[(lat: Double, ele: Double, minute: Int)]]) -> Data {
        let track = segments.map { points in
            "<trkseg>" + points.map {
                "<trkpt lat=\"\($0.lat)\" lon=\"11.5\"><ele>\($0.ele)</ele><time>2026-06-01T10:\(String(format: "%02d", $0.minute)):00Z</time></trkpt>"
            }.joined() + "</trkseg>"
        }.joined()
        return Data("<?xml version=\"1.0\"?><gpx version=\"1.1\"><trk><type>running</type>\(track)</trk></gpx>".utf8)
    }

    func testTheWayOverAPauseIsNoDistance() throws {
        let first = [(48.000, 500.0, 0), (48.001, 502.0, 1)], second = [(48.101, 900.0, 30), (48.102, 903.0, 31)]
        let a = try activity(gpx([first, second]), "a.gpx")
        XCTAssertEqual(try XCTUnwrap(a.distanceM), 222.4, accuracy: 0.5, "two parts of 111 m, not the 11 km between them")
        XCTAssertEqual(a.ascentM, 5, "nor the climb between them")
        XCTAssertEqual(a.gpsPointCount, 4)
        XCTAssertEqual(a.durationS, 1_860)
    }

    /// The first point after the pause can be without a place.
    func testAPauseIsSeenAlsoWhenItsFirstPointHasNoPlace() throws {
        let body = """
            <gpx><trk><trkseg><trkpt lat="48.0" lon="11.5"><time>2026-06-01T10:00:00Z</time></trkpt>\
            <trkpt lat="48.001" lon="11.5"><time>2026-06-01T10:01:00Z</time></trkpt></trkseg>\
            <trkseg><trkpt lat="0" lon="0"><time>2026-06-01T10:30:00Z</time></trkpt>\
            <trkpt lat="48.101" lon="11.5"><time>2026-06-01T10:31:00Z</time></trkpt></trkseg></trk></gpx>
            """
        XCTAssertEqual(try XCTUnwrap(activity(Data(body.utf8), "a.gpx").distanceM), 111.2, accuracy: 0.5)
    }
}
