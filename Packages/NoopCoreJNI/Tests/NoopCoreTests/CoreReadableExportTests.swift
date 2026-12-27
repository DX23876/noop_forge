import XCTest
@testable import NoopCore

/// How far "Export everything" is, as Android's page asks it while the export runs.
///
/// Analysis migration required: no.
final class CoreReadableExportTests: XCTestCase {
    func testProgressAnswersTheFilesWrittenSoFar() async {
        CoreReadableExport.note(.init(done: 3, total: 24))
        let running = await CoreCall.run("export.readable.progress", "{}")
        XCTAssertTrue(running.contains("\"done\":3"), running)
        XCTAssertTrue(running.contains("\"total\":24"), running)

        CoreReadableExport.note(.init())
        let idle = await CoreCall.run("export.readable.progress", "{}")
        XCTAssertTrue(idle.contains("\"total\":0"), idle)
    }
}
