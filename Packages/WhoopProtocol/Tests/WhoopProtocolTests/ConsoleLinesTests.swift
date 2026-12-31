import XCTest
@testable import WhoopProtocol

final class ConsoleLinesTests: XCTestCase {
    func testAnAddressCutInTwoComesOutInOneLine() {
        var lines = ConsoleLines()
        XCTAssertEqual(lines.add(" 42, 1: BLE Conn: Connected to conn id 1\n 42, 1: Address          = AA:BB"),
                       [" 42, 1: BLE Conn: Connected to conn id 1"])
        XCTAssertEqual(lines.add(":CC:DD:EE:FF\n 42, 2: DM"), [" 42, 1: Address          = AA:BB:CC:DD:EE:FF"])
        XCTAssertEqual(lines.add("_PHY\r\n\n"), [" 42, 2: DM_PHY"])
    }

    func testALineWithoutEndIsCut() {
        var lines = ConsoleLines()
        XCTAssertEqual(lines.add(String(repeating: "a", count: 200)), [])
        XCTAssertEqual(lines.add(String(repeating: "a", count: 200)), [String(repeating: "a", count: 300)])
        XCTAssertEqual(lines.add("b\n"), ["b"])
    }
}
