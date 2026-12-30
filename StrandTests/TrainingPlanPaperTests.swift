import PDFKit
import SwiftUI
import XCTest
@testable import Strand

final class TrainingPlanPaperTests: XCTestCase {
    /// Paper is A4 whatever the length, and a part never falls off a page.
    @MainActor
    func testPartsContinueOnTheNextPage() throws {
        let parts = (1...40).map { AnyView(Text(verbatim: "Part \($0)").frame(height: 50)) }
        let url = try XCTUnwrap(TrendsReportRenderer.makePaper(parts: parts, fileName: "paper-test.pdf"))
        defer { try? FileManager.default.removeItem(at: url) }
        let document = try XCTUnwrap(PDFDocument(url: url))
        // 770 points hold 15 parts of 50.
        XCTAssertEqual(document.pageCount, 3)
        for index in 0..<document.pageCount {
            let box = try XCTUnwrap(document.page(at: index)).bounds(for: .mediaBox)
            XCTAssertEqual(box.size, CGSize(width: 595, height: 842))
        }
    }

    @MainActor
    func testAShortPlanStaysOnOnePage() throws {
        let url = try XCTUnwrap(TrendsReportRenderer.makePaper(parts: [AnyView(Text(verbatim: "One"))],
                                                               fileName: "paper-test-short.pdf"))
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertEqual(try XCTUnwrap(PDFDocument(url: url)).pageCount, 1)
    }
}
