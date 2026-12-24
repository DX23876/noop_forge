import XCTest
@testable import WhoopProtocol

/// Event 63 on a WHOOP 4.0, the battery-gauge record, and the same record in the command 98 reply. Synthetic frames
/// with both checksums computed, except `real98`: the reply already published in ExtendedBatteryProbeTests.
final class ExtendedBatteryEventTests: XCTestCase {
    private let discharging = "aa2c005230013f0080e14e6800001c00016aff6bffec0e0c0128000f05c60321120200000101001a000000005a8331b5"
    private let charging = "aa2c005230013f0080e14e6800001c00011450324b35110c0128000f05c60321120200000101001a0000000062731df5"
    private let declares27 = "aa2c005230013f0080e14e6800001b00016aff6bffec0e0c0128000f05c60321120200000101001a00000000622a1300"
    private let event319 = "aa2c005230013f0180e14e6800001c00016aff6bffec0e0c0128000f05c60321120200000101001a000000004594c135"
    private let shortBody = "aa2400fa30013f0080e14e6800001c00016aff6bffec0e0c0128000f05c6032112020000a27b66f0"
    private let noVoltage = "aa2c005230013f0080e14e6800001c00010000000000000c0128000f05c60321120200000101001a00000000f7405756"
    private let failed98 = "aa2400fa24c6620d000165006bff820f0c0128000f05e90321120200010100001a0000005b884b59"
    private let real98 = "aa2400fa24c6620d010165006bff820f0c0128000f05e90321120200010100001a0000004675fe58"
    private let keys = ["gauge_current_raw", "gauge_avg_current_raw", "gauge_mV", "gauge_temp_c_x10", 
                        "gauge_throughput_count", "gauge_charge_mah_x10", "gauge_capacity_permille"]

    private func values(_ hex: String) -> [Int?] {
        let frame = parseFrame(FramingTests.hex(hex))
        XCTAssertTrue(frame.ok)
        return keys.map { frame.parsed[$0]?.intValue }
    }

    func testDischargingRecord() {
        XCTAssertEqual(values(discharging), [-150, -149, 3820, 268, 40, 1295, 966])
    }

    /// Charging voltages reach above 4,300 mV, where the old scan found nothing or another field.
    func testChargingRecord() {
        XCTAssertEqual(values(charging), [20500, 19250, 4405, 268, 40, 1295, 966])
    }

    /// Event 3 already gives this voltage to the battery series; event 63 must not add a second reading.
    func testNoBatterySample() {
        let parsed = parseFrame(FramingTests.hex(charging)).parsed
        for key in ["battery_mV", "battery_mV?", "battery_pct"] { XCTAssertNil(parsed[key], key) }
    }

    func testOtherFramesDecodeNoField() {
        for hex in [declares27, event319, shortBody, noVoltage, failed98] {
            XCTAssertEqual(values(hex), keys.map { _ in nil }, hex)
        }
    }

    func testCommand98CarriesTheSameRecord() {
        XCTAssertEqual(values(real98), [101, -149, 3970, 268, 40, 1295, 1001])
        XCTAssertEqual(parseFrame(FramingTests.hex(real98)).parsed["battery_mV"]?.intValue, 3970)
    }
}
