import XCTest
@testable import WhoopProtocol

/// Frames a WHOOP MG (hardware WS50_r00, firmware 50.40.1.0) sent on 2026-12-31. None of them carries a serial, a name
/// or an address.
final class MGStrapCapture2026Tests: XCTestCase {
    private func parse(_ hex: String) -> ParsedFrame { parseFrame(bytes(hex), family: .whoop5) }

    private func bytes(_ hex: String) -> [UInt8] {
        stride(from: 0, to: hex.count, by: 2).map {
            let start = hex.index(hex.startIndex, offsetBy: $0)
            return UInt8(hex[start..<hex.index(start, offsetBy: 2)], radix: 16)!
        }
    }

    /// Firmware 50.40.1.0 does not know GET_HELLO revision 3: PENDING, then FAILURE, both with a zeroed body. That says
    /// nothing about where the version sits, so no "version not decoded" evidence may come from it.
    func testARefusedHelloCarriesNoFirmwareEvidence() {
        let zeros = String(repeating: "00", count: 106)
        for (head, crc, result) in [("aa01740001003fb124c491010201", "67674554", "PENDING"),
                                    ("aa01740001003fb124b491030001", "acebdc2f", "FAILURE")] {
            let frame = parse(head + zeros + crc)
            XCTAssertTrue(frame.ok, head)
            XCTAssertTrue(frame.parsed["result"]?.stringValue?.hasPrefix(result) ?? false, head)
            XCTAssertNil(frame.parsed["fw_gate"], head)
            XCTAssertNil(frame.parsed["fw_version"], head)
            XCTAssertNil(frame.parsed["lock_state"], head)
        }
    }

    /// An alarm set through the app rang 0 s after its minute: the strap's own account of it. "Haptics fired" is the
    /// motor being started, not a wearer feeling it.
    func testEventsOfAnAlarmThatRang() {
        for (hex, name) in [
            ("aa01280001002de1304f3800885d366b7a541800030108af376b00002f980000000000000000071e000000004887bbcc", "STRAP_DRIVEN_ALARM_SET(56)"),
            ("aa0110000100208130473900885d366beb1100007feeeee6", "STRAP_DRIVEN_ALARM_EXECUTED(57)"),
            ("aa011400010021b130483c00885d366b331304000000000035982d31", "HAPTICS_FIRED(60)"),
            ("aa011400010021b1305e6400a65d366b0a17040001000000e5059664", "HAPTICS_TERMINATED(100)"),
        ] {
            let frame = parse(hex)
            XCTAssertTrue(frame.ok, name)
            XCTAssertEqual(frame.parsed["event"]?.stringValue, name)
        }
    }

    /// Four of the 862 battery events the strap had kept from a full charge and two discharges. Charge, voltage and the
    /// charger flag ran evenly through all of them, from 0.1 % at 3138 mV to 98.8 % at 4455 mV on the charger.
    func testBatteryEventsAcrossTheWholeRange() {
        for (hex, percent, millivolts, charging) in [
            ("aa01240001002eb1303e03008ff0406a47411400020f000000010e000001000f0c2d000f0c2d000052dbc224", 1.5, 3585, 1),
            ("aa01240001002eb1306403000706416a1e05140002ce0200005710000001000f0c2d00250000000080dd1707", 71.8, 4183, 1),
            ("aa01240001002eb130f2030050dd436a47211400029f030000de10000000000f0c2d0015000000002fc61b93", 92.7, 4318, 0),
            ("aa01240001002eb1306f0300ee2a4a6a8f4214000201000000420c00000000220000002001000000a3c2ad07", 0.1, 3138, 0),
        ] {
            let frame = parse(hex)
            XCTAssertTrue(frame.ok)
            XCTAssertEqual(frame.parsed["battery_pct"]?.doubleValue ?? -1, percent, accuracy: 0.001)
            XCTAssertEqual(frame.parsed["battery_mV"]?.intValue, millivolts)
            XCTAssertEqual(frame.parsed["battery_charging"]?.intValue, charging)
        }
    }

    /// GET_DATA_RANGE answers on an MG, first PENDING and then with the range: six pages waiting, the first of them
    /// recorded twenty minutes before the newest.
    func testDataRangeReply() {
        let reply = bytes("aa014c00010032d124f3220d010140450000204500002645000020450000230000000000020006000000a6ff1d007df3266a"
                          + "287c00005b66366bd76300005b66366bd76300001f6b366b8f02000000004076acaa")
        XCTAssertTrue(parseFrame(reply, family: .whoop5).ok)
        XCTAssertEqual(DataRange.pagesBehind(from: reply, cmdOff: 10), 6)
        XCTAssertEqual(DataRange.firstWaitingUnix(from: reply, cmdOff: 10), 1_798_727_259)
        XCTAssertEqual(DataRange.newestUnix(from: reply, wallNowUnix: 1_798_728_491, futureSkewSeconds: 86_400), 1_798_728_479)
    }

    /// Asked for history five seconds after an abort, the strap sent only this END without a bookmark and no burst.
    func testAnEndWithoutABookmarkAfterAnAbort() {
        let frame = parse("aa011c00010023d131cd02256d366be11a0f000000ffffffffffffffff000000971341d7")
        XCTAssertTrue(frame.ok)
        XCTAssertEqual(classifyHistoricalMeta(frame), .end(unix: 1_798_728_997, trim: 0xFFFF_FFFF))
    }
}
