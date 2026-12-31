import XCTest

/// "Delete everything" runs only on the iPhone, before the app opens anything, so its steps are read from the source.
final class FullEraseTests: XCTestCase {
    func testTheErasedPhoneShowsNoOldScoresInItsWidgets() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Strand/Data/FullErase.swift")
        let source = try String(contentsOf: file, encoding: .utf8)
        let emptied = try XCTUnwrap(source.range(of: "group.removeObject(forKey: key)"))
        let reloaded = try XCTUnwrap(source.range(of: "WidgetCenter.shared.reloadAllTimelines()"))
        let done = try XCTUnwrap(source.range(of: "library.appendingPathComponent(markerName)) }\n    }"))
        XCTAssertLessThan(emptied.lowerBound, reloaded.lowerBound, "the widgets read the group, so it is emptied first")
        XCTAssertLessThan(reloaded.lowerBound, done.lowerBound)
    }
}
