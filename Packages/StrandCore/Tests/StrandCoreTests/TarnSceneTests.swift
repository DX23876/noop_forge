import XCTest
@testable import StrandCore

/// The expected numbers were printed by the prototype's own sky and air code for the same moments.
final class TarnSceneTests: XCTestCase {
    private func date(_ unix: TimeInterval) -> Date { Date(timeIntervalSince1970: unix) }

    func testNoonInDecember() {
        let state = TarnSky().state(date(1_798_284_000))   // 2026-12-26 12:20 in Berlin
        XCTAssertEqual(state.sunAlt, 0.2904, accuracy: 0.0001)
        XCTAssertEqual(state.moonAlt, -0.2465, accuracy: 0.0001)
        XCTAssertEqual(state.moonLit, 0.914, accuracy: 0.001)
    }

    func testMist() {
        XCTAssertEqual(TarnWeather.mist(recovery: 90), 0)
        XCTAssertEqual(TarnWeather.mist(recovery: 74), 0)
        XCTAssertEqual(TarnWeather.mist(recovery: 49), 0.5, accuracy: 1e-9)
        XCTAssertEqual(TarnWeather.mist(recovery: 24), 1)
    }

    /// Not knowing is never drawn as a bad night.
    func testUnknownRecoveryNeverMakesMist() {
        for nights in 0...30 {
            let air = TarnWeather.air(recovery: nil, nightsLearned: nights)
            XCTAssertEqual(air.mist, 0)
            XCTAssertGreaterThan(air.cloud, 0)
        }
    }

    func testAirHasOneColourPerCellAndTenLights() {
        let air = TarnAir(sun: [0, 0.28, 0.96], sunAlt: 0.29, moon: [0, -0.24, 0.97], moonAlt: -0.2465, moonLit: 0.9,
                          width: 440, horizon: 420, k: 0.0022)
        XCTAssertEqual(air.sky.count, TarnAir.wide * TarnAir.high * 4)
        XCTAssertEqual(air.light.count, 10)
        XCTAssertTrue(air.sky.allSatisfy { $0.isFinite && $0 >= 0 })
    }
}

extension TarnSceneTests {
    /// The painters read these structs byte for byte: the shader's `SceneU` is 128 bytes, its `PlaceU` 256.
    func testUniformsKeepTheShaderLayout() {
        XCTAssertEqual(MemoryLayout<TarnSceneUniforms>.stride, 128)
        XCTAssertEqual(MemoryLayout<TarnPlaceUniforms>.stride, 256)
    }

    /// The trail runs through every mark, eight points to a stretch, and a file with too few marks comes back unchanged.
    func testTheTrailGoesThroughEveryMark() {
        let marks: [[Double]] = [[0, 100], [10, 80], [30, 70], [40, 20], [60, 0]]
        let trail = TarnPlace.trail(marks)
        XCTAssertEqual(trail.count, 4 * 8 + 1)
        for (i, mark) in marks.enumerated() {
            XCTAssertEqual(trail[i * 8][0], mark[0], accuracy: 1e-9)
            XCTAssertEqual(trail[i * 8][1], mark[1], accuracy: 1e-9)
        }
        XCTAssertEqual(TarnPlace.trail([[1, 2], [3, 4]]), [[1, 2], [3, 4]])
        XCTAssertEqual(TarnPlace.trail([]), [])
    }
}
