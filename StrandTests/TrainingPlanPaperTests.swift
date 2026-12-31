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

    /// A note longer than a page is handed over in pieces, or its end would run off the paper.
    func testALongNoteComesInPieces() {
        XCTAssertEqual(TrainingPlanPDFPage.pieces(nil), [])
        XCTAssertEqual(TrainingPlanPDFPage.pieces("Slowly down\nfast up"), ["Slowly down\nfast up"])
        let lines = (1...60).map { "Line \($0)" }
        let byLine = TrainingPlanPDFPage.pieces(lines.joined(separator: "\n"))
        XCTAssertEqual(byLine.count, 5)
        XCTAssertEqual(byLine.joined(separator: "\n"), lines.joined(separator: "\n"))
        let one = Array(repeating: "word", count: 1_000).joined(separator: " ")
        let byWord = TrainingPlanPDFPage.pieces(one)
        XCTAssertTrue(byWord.allSatisfy { $0.count <= 900 })
        XCTAssertEqual(byWord.joined(separator: " "), one)
    }

    @MainActor
    func testAShortPlanStaysOnOnePage() throws {
        let url = try XCTUnwrap(TrendsReportRenderer.makePaper(parts: [AnyView(Text(verbatim: "One"))],
                                                               fileName: "paper-test-short.pdf"))
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertEqual(try XCTUnwrap(PDFDocument(url: url)).pageCount, 1)
    }
}
