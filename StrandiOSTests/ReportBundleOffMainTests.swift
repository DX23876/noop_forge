import XCTest
@testable import NOOP_Staging

/// The slow part of a problem report runs off the main thread (`LogBuilder.buildReport`). It crashed there on
/// iPhone, because it read the sideloaded flag through `IOSDiagnostics.capture()`, which asks `UIApplication`.
/// Only the iOS build reads that flag, so the macOS suite cannot see the crash.
final class ReportBundleOffMainTests: XCTestCase {
    @MainActor
    func testTheReportIsFinishedOffTheMainThreadWithItsBuildFacts() async throws {
        let gathered = TestBundleAssembler.gather(profile: .sleep, live: LiveState())
        let (entries, onMain) = await Task.detached {
            (TestBundleAssembler.finish(gathered, storage: nil, strapModel: nil), pthread_main_np() != 0)
        }.value
        XCTAssertFalse(onMain, "the test must build the report where the app does")

        XCTAssertTrue(entries.contains { $0.name == "report.txt" })
        let data = try XCTUnwrap(entries.first { $0.name == "meta.json" }?.data)
        let build = try JSONDecoder().decode(TestBundleMeta.self, from: data).build
        // The same answer the main-actor snapshot gives, worded as before.
        let sideloaded = try XCTUnwrap(IOSDiagnostics.capture().isSideloaded)
        XCTAssertEqual(build.channel, sideloaded ? "sideload" : "App Store")
        XCTAssertEqual(build.signed, !sideloaded)
    }
}
