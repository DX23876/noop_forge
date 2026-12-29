import XCTest
@testable import StrandImport

/// Off Apple's platforms `XMLParser` ends the app at a byte that is no text (FoundationXML unwraps it by force), so
/// a file is made valid UTF-8 before it is read. The Linux run and an Android phone are where these can fail hard.
final class XMLTextTests: XCTestCase {
    private func gpx(_ head: String = #"<?xml version="1.0" encoding="UTF-8"?>"#, name: [UInt8]) -> Data {
        Data((head + #"<gpx version="1.1" creator=""#).utf8) + Data(name)
            + Data(#""><trk><name>"#.utf8) + Data(name) + Data(#"</name><trkseg><trkpt lat="48.1" lon="11.5"/><trkpt lat="48.2" lon="11.6"/></trkseg></trk></gpx>"#.utf8)
    }

    func testAByteThatIsNoTextLeavesTheRouteReadable() {
        XCTAssertEqual(CourseFile.read(gpx(name: [0x4D, 0xFF, 0xC3]))?.points.count, 2)
    }

    func testValidTextIsPassedOnUntouched() {
        let data = gpx(name: Array("Mühle".utf8))
        XCTAssertEqual(XMLText.readable(data), data)
        XCTAssertEqual(XMLText.readable(Data([0xEF, 0xBB, 0xBF]) + data), data)
    }

    func testAnOldEncodingKeepsItsLetters() {
        for name in ["ISO-8859-1", "windows-1252"] {
            let read = XMLText.readable(gpx("<?xml version=\"1.0\" encoding=\"\(name)\"?>", name: [0x4D, 0xFC, 0x68]))
            let text = String(decoding: read, as: UTF8.self)
            XCTAssertTrue(text.hasPrefix("<gpx"), "the declaration would have it decoded twice")
            XCTAssertTrue(text.contains("<name>Müh</name>"), name)
        }
    }

    func testTwoByteTextIsRead() {
        let text = "\u{FEFF}<?xml version=\"1.0\" encoding=\"UTF-16\"?><gpx><name>Mühle</name></gpx>"
        for little in [true, false] {
            let data = Data(text.utf16.flatMap { little ? [UInt8($0 & 0xFF), UInt8($0 >> 8)] : [UInt8($0 >> 8), UInt8($0 & 0xFF)] })
            XCTAssertEqual(String(decoding: XMLText.readable(data), as: UTF8.self), "<gpx><name>Mühle</name></gpx>")
            XCTAssertFalse(XMLText.readable(data.dropLast()).isEmpty)
        }
    }

    func testAnUnknownEncodingAndNothingAtAll() {
        XCTAssertNotNil(String(data: XMLText.readable(gpx("<?xml version=\"1.0\" encoding=\"x\"?>", name: [0xFF])), encoding: .utf8))
        XCTAssertEqual(XMLText.readable(Data()), Data())
        XCTAssertNotNil(String(data: XMLText.readable(Data([0xFE])), encoding: .utf8))
    }

    /// Every reader of a whole XML file in this package goes through `XMLText`; the health export has its own cleaner.
    func testNoReaderOpensAFileBesideIt() throws {
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Sources/StrandImport").standardizedFileURL
        let files = try XCTUnwrap(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
        for case let file as URL in files where file.pathExtension == "swift" && file.lastPathComponent != "XMLText.swift" {
            XCTAssertFalse(try String(contentsOf: file, encoding: .utf8).contains("XMLParser(data:"), file.lastPathComponent)
        }
    }
}
