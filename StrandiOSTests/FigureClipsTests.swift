#if os(iOS)
import XCTest
import UIKit
import StrandCore
@testable import NOOP_Staging

/// How a clip carries the figure over the page. Android's twin is `FigureClipsTest`.
final class FigureClipsTests: XCTestCase {
    private func clips() throws -> FigureClips {
        let text = """
        {"pixelsPerPoint": 2, "framesPerSecond": 24, "clips": [
          {"name": "walkL", "frames": 2, "width": 200, "height": 340, "anchor": 120, "floor": 330, "way": [0, -10, -30]},
          {"name": "halt", "frames": 1, "width": 160, "height": 344, "anchor": 80, "floor": 336, "way": [0, -4]}]}
        """
        return FigureClips(book: try JSONDecoder().decode(FigureClips.Book.self, from: Data(text.utf8)), folder: URL(fileURLWithPath: "/"))
    }

    func testAClipCarriesTheFigureBetweenItsFrames() throws {
        let walk = try XCTUnwrap(clips().clips(["walkL"]).first)
        XCTAssertEqual(walk.moved(-1), 0)
        XCTAssertEqual(walk.moved(0.5), -5, accuracy: 0.001)
        XCTAssertEqual(walk.moved(1.5), -20, accuracy: 0.001)
        XCTAssertEqual(walk.moved(9), -30)
    }

    func testAWayCountsOnlyWhenEveryClipOfItIsThere() throws {
        let clips = try clips()
        XCTAssertEqual(clips.clips(["walkL", "halt", "speak"]).map(\.name), ["walkL", "halt"])
        XCTAssertEqual(FigureClips.way(clips.clips(["walkL", "halt"])), -34)
        XCTAssertTrue(clips.has(["walkL", "halt"]))
        XCTAssertFalse(clips.has(["start", "walkR"]))
        XCTAssertFalse(clips.has([]))
    }

    /// Every figure has every clip the core plays of it, or it would stand still in the middle of a gesture.
    func testEveryFigureHasAllClips() throws {
        for person in Figure.Person.allCases {
            let clips = try XCTUnwrap(FigureClips.load(person), person.rawValue)
            XCTAssertEqual(Set(clips.book.clips.map(\.name)), Set(person.clips), person.rawValue)
            for clip in clips.book.clips { XCTAssertTrue(FileManager.default.fileExists(atPath: clips.url(clip).path), clip.name) }
        }
    }

    /// Every pose of every figure has its still in the app, or there would be an empty place on Today.
    func testEveryPoseHasItsPicture() {
        for person in Figure.Person.allCases {
            for name in Figure.Pose.allCases.flatMap({ person.stills($0) }) { XCTAssertNotNil(UIImage(named: name), name) }
            for name in Figure.Gesture.allCases.map({ person.scene($0) }).flatMap({ [$0.stand, $0.end] }) { XCTAssertNotNil(UIImage(named: name), name) }
            for name in Figure.Outfit.allCases.flatMap({ person.stills(.calm, $0) }) { XCTAssertNotNil(UIImage(named: name), name) }
        }
    }
}
#endif
