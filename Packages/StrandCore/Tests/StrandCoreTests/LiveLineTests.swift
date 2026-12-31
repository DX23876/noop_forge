import XCTest
@testable import StrandCore

final class LiveLineTests: XCTestCase {
    private let busy = LiveLine.Input(offRouteFor: 600, turn: true, cueIn: 60, cueSince: 60, lapSince: 40, reserve: 0.6, beat: true)

    func testTheOrderWhenNothingIsNew() {
        var i = busy, order: [LiveLine.Kind] = []
        while let s = LiveLine.pick(i, before: nil, now: 0) {
            order.append(s.kind)
            switch s.kind {
            case .offRoute: i.offRouteFor = nil
            case .turn: i.turn = false
            case .cue: i.cueIn = nil; i.cueSince = nil
            case .lap: i.lapSince = nil
            case .reserve: i.reserve = nil
            case .beat: i.beat = false
            }
        }
        XCTAssertEqual(order, [.turn, .offRoute, .cue, .lap, .reserve, .beat])
    }

    func testNewsComesBeforeWhatGoesOn() {
        var i = busy
        XCTAssertEqual(LiveLine.pick(i, before: nil, now: 0)?.kind, .turn, "a turn close ahead does not wait for what goes on")
        i.turn = false; i.cueIn = 4
        XCTAssertEqual(LiveLine.pick(i, before: nil, now: 0)?.kind, .cue)
        i.offRouteFor = 5
        XCTAssertEqual(LiveLine.pick(i, before: nil, now: 0)?.kind, .offRoute)
        i = busy; i.turn = false; i.reserve = 0.1
        XCTAssertEqual(LiveLine.pick(i, before: nil, now: 0)?.kind, .reserve)
    }

    func testALineStaysLongEnoughToRead() {
        var i = LiveLine.Input(lapSince: 0, beat: true)
        let first = LiveLine.pick(i, before: nil, now: 10)
        XCTAssertEqual(first, .init(kind: .lap, isNews: true, since: 10))
        i.reserve = 0.1
        XCTAssertEqual(LiveLine.pick(i, before: first, now: 12)?.kind, .lap)
        i.offRouteFor = 0
        XCTAssertEqual(LiveLine.pick(i, before: first, now: 12)?.kind, .offRoute, "what matters more does not wait")
        i.offRouteFor = nil; i.lapSince = 3
        XCTAssertEqual(LiveLine.pick(i, before: first, now: 13)?.kind, .lap, "read to the end")
        i.lapSince = 11
        XCTAssertEqual(LiveLine.pick(i, before: first, now: 21)?.kind, .reserve)
        i.lapSince = nil
        XCTAssertEqual(LiveLine.pick(i, before: first, now: 12)?.kind, .reserve, "what is over goes at once")
    }
}
