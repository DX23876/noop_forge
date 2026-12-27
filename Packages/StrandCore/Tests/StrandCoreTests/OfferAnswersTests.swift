import WhoopStore
import XCTest
@testable import StrandCore

final class OfferAnswersTests: XCTestCase {
    func testAnAnswerToAnOfferIsKeptAndCanBeTakenBack() async throws {
        let store = try await WhoopStore.inMemory()
        XCTAssertNil(OfferAnswers.Offer(rawValue: "")); XCTAssertNil(OfferAnswers.Offer(rawValue: "a b"))
        XCTAssertEqual(OfferAnswers.Offer(rawValue: "runWalk"), .runWalk)
        try await OfferAnswers.set(.no, for: .runWalk, store: store, now: 1)
        var a = try await OfferAnswers.answer(.runWalk, store: store)
        XCTAssertEqual(a, .no)
        a = try await OfferAnswers.answer(.strengthTest, store: store); XCTAssertNil(a)
        try await OfferAnswers.set(nil, for: .runWalk, store: store, now: 2)
        a = try await OfferAnswers.answer(.runWalk, store: store); XCTAssertNil(a)
    }
}
