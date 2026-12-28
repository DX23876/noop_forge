import SwiftUI
import XCTest
@testable import Strand

final class RestoredPathTests: XCTestCase {
    private struct Other: Hashable, Codable { var id: Int }

    private func stored(_ path: NavigationPath) throws -> NavigationPath.CodableRepresentation {
        let data = try JSONEncoder().encode(XCTUnwrap(path.codable))
        return try JSONDecoder().decode(NavigationPath.CodableRepresentation.self, from: data)
    }

    /// Equal is what a `NavigationStack` needs to leave the open pages alone.
    func testARestoredPathEqualsTheOneThatWasStored() throws {
        var path = NavigationPath([TabRoute.metricExplorer])
        path.append(TabRoute.metricSourced(key: "hrv", source: "my-whoop"))
        XCTAssertEqual(RestoredPath.path(try stored(path), of: [Int.self, TabRoute.self]), path)
        XCTAssertEqual(RestoredPath.path(try stored(NavigationPath()), of: [TabRoute.self]), NavigationPath())
    }

    func testItEndsBeforeAPageThatNoLongerReads() throws {
        var path = NavigationPath([TabRoute.metricExplorer])
        path.append(Other(id: 1))
        path.append(TabRoute.battery)
        XCTAssertEqual(RestoredPath.path(try stored(path), of: [TabRoute.self]), NavigationPath([TabRoute.metricExplorer]))
    }
}
