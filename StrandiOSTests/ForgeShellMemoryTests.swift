import SwiftUI
import XCTest
@testable import NOOP_Staging

/// The stacks of the remembered tabs, stored and read back as a restart does it.
final class ForgeShellMemoryTests: XCTestCase {
    /// Every kind of page a remembered tab can store. Settings is reached from the search, and its hub opens its pages
    /// by `SettingsPage`.
    func testARestartKeepsEveryKindOfPage() {
        var path = NavigationPath()
        path.append(TabRoute.metricExplorer)
        path.append(ForgeRoute.search)
        path.append(MoreDestination.settings)
        path.append(SettingsPage.training)
        let stored = ForgeShellMemory.encode([path])
        XCTAssertEqual(ForgeShellMemory.decode(stored, into: [NavigationPath()]), [path])
    }
}
