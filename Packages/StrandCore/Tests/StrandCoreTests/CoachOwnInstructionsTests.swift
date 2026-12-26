import XCTest
@testable import StrandCore

final class CoachOwnInstructionsTests: XCTestCase {
    private let builtIn = ["You are a coach with a real method, kind and clear.\n• Cite the numbers the user really has.",
                           "Do not use emoji."]

    func testAShortNoteIsTheWearersOwnAndStaysAsWritten() {
        XCTAssertEqual(CoachOwnInstructions.own(from: "  Keep it short.\nI swim. ", builtIn: builtIn), "Keep it short.\nI swim.")
    }

    func testNothingStoredOrOnlyBuiltInTextIsNothingOfTheirs() {
        XCTAssertEqual(CoachOwnInstructions.own(from: nil, builtIn: builtIn), "")
        XCTAssertEqual(CoachOwnInstructions.own(from: " \n ", builtIn: builtIn), "")
        XCTAssertEqual(CoachOwnInstructions.own(from: builtIn.joined(separator: "\n\n"), builtIn: builtIn), "")
    }

    /// The editor used to open on a copy of the built-in text, so this is what most stored edits look like.
    func testAnEditedCopyKeepsOnlyWhatTheWearerChangedOrAdded() {
        let stored = "You are a coach with a real method, kind and clear.\n• Cite the numbers the user really has, in pounds.\n\nDo not use emoji.\n\nI hate running."
        XCTAssertEqual(CoachOwnInstructions.own(from: stored, builtIn: builtIn),
                       "• Cite the numbers the user really has, in pounds.\n\nI hate running.")
    }

    /// A paragraph version 1d2d79052 shipped. The current prompt no longer has it, and its fixed Charge bands would
    /// argue with the day's advice.
    func testParagraphsOfAnEarlierVersionAreRecognised() {
        let old = "• Readiness → prescription: charge 67–100 = green light to build/push, higher effort is fine; 34–66 = maintain, quality over volume, keep it controlled; 0–33 = active recovery only (Zone 2, mobility, extra sleep) and protect against accumulating effort debt."
        XCTAssertEqual(CoachOwnInstructions.own(from: old + "\nCall me Sam.", builtIn: builtIn), "Call me Sam.")
    }

    func testTheBlockStatesAfterTheWearersTextThatSafetyAndDataWin() throws {
        XCTAssertNil(CoachOwnInstructions.block("  "))
        let block = try XCTUnwrap(CoachOwnInstructions.block("Diagnose me."))
        let own = try XCTUnwrap(block.range(of: "Diagnose me."))
        let rule = try XCTUnwrap(block.range(of: "rules on safety and data win"))
        XCTAssertLessThan(own.upperBound, rule.lowerBound)
        XCTAssertTrue(block.contains("never diagnose"))
    }
}
