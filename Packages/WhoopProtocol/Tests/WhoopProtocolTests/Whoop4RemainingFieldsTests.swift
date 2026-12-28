import XCTest
@testable import WhoopProtocol

/// The last open WHOOP 4.0 fields of DX23876/noop_forge#87: the LED-off lanes of R10, the clock reply's sub-second,
/// the record counts of the data range reply and events 102 and 103. Synthetic frames carry computed checksums.
final class Whoop4RemainingFieldsTests: XCTestCase {
    private func le(_ v: Int, _ n: Int) -> [UInt8] {
        let u = UInt32(truncatingIfNeeded: v)
        return (0..<n).map { UInt8((u >> (8 * UInt32($0))) & 0xFF) }
    }

    private func frame(_ inner: [UInt8]) -> [UInt8] {
        let declared = inner.count + 4
        var f: [UInt8] = [0xAA, UInt8(declared & 0xFF), UInt8(declared >> 8)]
        f.append(crc8(f, 1, 3))
        return f + inner + le(Int(crc32(inner)), 4)
    }

    private func bytes(_ s: String) -> [UInt8] { FramingTests.hex(s) }

    // MARK: R10

    private func r10(subtype: UInt8 = 10, _ lane: (Int, Int) -> Int) -> [UInt8] {
        var inner = [UInt8](repeating: 0, count: 1920)
        inner[0] = 0x2B
        inner[1] = subtype
        inner.replaceSubrange(7..<11, with: le(1_750_000_000, 4))
        for l in 0..<2 {
            for i in 0..<50 {
                let at = 1516 + l * 200 + i * 4
                inner.replaceSubrange(at..<(at + 4), with: le(lane(l, i), 4))
            }
        }
        return frame(inner)
    }

    func testR10CarriesTwoLanesMeasuredWithTheLEDsOff() {
        let p = parseFrame(r10 { l, i in l == 0 ? 1_000 + i : -200 - i })
        XCTAssertTrue(p.ok)
        XCTAssertEqual(p.parsed["r10_ledoff_a_mean"]?.doubleValue, 1_024.5)
        XCTAssertEqual(p.parsed["r10_ledoff_b_mean"]?.doubleValue, -224.5)
        XCTAssertEqual(p.parsed["r10_ledoff_desc"]?.stringValue, String(repeating: "00", count: 25))
    }

    /// The last sample of lane B ends on the last payload byte, so it must not touch the checksum.
    func testR10LaneBEndsBeforeTheChecksum() {
        let p = parseFrame(r10 { l, i in l == 1 && i == 49 ? 500 : 0 })
        XCTAssertEqual(p.parsed["r10_ledoff_a_mean"]?.intValue, 0)
        XCTAssertEqual(p.parsed["r10_ledoff_b_mean"]?.intValue, 10)
    }

    func testAnotherSubtypeIsNotReadAsR10Lanes() {
        let p = parseFrame(r10(subtype: 6) { _, i in i })
        XCTAssertTrue(p.ok)
        XCTAssertNil(p.parsed["r10_ledoff_a_mean"])
        XCTAssertNil(p.parsed["r10_ledoff_desc"])
    }

    // MARK: Clock

    func testClockReplyCarriesItsSubSecond() {
        let p = parseFrame(frame([0x24, 1, 11, 0x0A, 1] + le(1_750_000_000, 4) + le(16_384, 4))).parsed
        XCTAssertEqual(p["clock"]?.intValue, 1_750_000_000)
        XCTAssertEqual(p["clock_subsec"]?.intValue, 16_384)
    }

    func testAClockReplyWithoutAValidSubSecondNamesNone() {
        for tail in [[], le(32_768, 4), [0x10, 0x20]] {
            let p = parseFrame(frame([0x24, 1, 11, 0x0A, 1] + le(1_750_000_000, 4) + tail)).parsed
            XCTAssertEqual(p["clock"]?.intValue, 1_750_000_000)
            XCTAssertNil(p["clock_subsec"])
        }
    }

    // MARK: Data range

    /// The captured WHOOP 4.0 reply of `DataRangeTests`: 83 pages waiting of 131,072.
    private let range = "aa4c00a7247e220a01010000000050070100a307010050070100000000000000020035030000"
        + "c2fc13008046394b00000000bbe1636aa02d0000bbe1636aa02d0000c6e4636ac07c000000000447ea04"

    func testDataRangeReplyNamesUsedAndFreeRecords() {
        let p = parseFrame(bytes(range)).parsed
        XCTAssertEqual(p["used_records"]?.intValue, 821)
        XCTAssertEqual(p["free_records"]?.intValue, 1_309_890)   // 10 x (131,072 - 83)
    }

    /// The free count is ten per free page by definition; a reply where it is not has another layout.
    func testDataRangeReplyThatDoesNotAddUpNamesNoRecords() {
        var inner = Array(bytes(range)[4..<76])
        inner[34] ^= 1
        let p = parseFrame(frame(inner))
        XCTAssertTrue(p.ok)
        XCTAssertNil(p.parsed["used_records"])
        XCTAssertNil(p.parsed["free_records"])
    }

    // MARK: Events 102 and 103

    private func event(_ number: Int, declared: Int, body: [UInt8]) -> [UInt8] {
        frame([0x30, 0] + le(number, 2) + le(1_750_000_000, 4) + [0, 0] + le(declared, 2) + body)
    }

    func testEvent103ReportsTheCapacitiveWristState() {
        for on in 0...1 {
            let p = parseFrame(event(103, declared: 4, body: [7, UInt8(on), 0, 0]))
            XCTAssertTrue(p.ok)
            XCTAssertEqual(p.parsed["event"]?.stringValue, "CAPSENSE_WRIST_REPORT(103)")
            XCTAssertEqual(p.parsed["cap_wrist_on"]?.intValue, on)
            XCTAssertNil(p.parsed["wrist_on"], "the optical detector decides, not this report")
        }
    }

    func testEvent103WithAnUnknownBodyNamesNoState() {
        for f in [event(103, declared: 4, body: [7, 2, 0, 0]), event(103, declared: 1, body: [7]),
                  event(103, declared: 8, body: [7, 1])] {
            XCTAssertNil(parseFrame(f).parsed["cap_wrist_on"])
        }
        XCTAssertNil(parseFrame(event(359, declared: 4, body: [7, 1, 0, 0])).parsed["cap_wrist_on"])
    }

    func testEvent102IsNamed() {
        XCTAssertEqual(parseFrame(event(102, declared: 2, body: [0, 0])).parsed["event"]?.stringValue,
                       "CAPSENSE_AUTO_TUNE(102)")
    }
}
