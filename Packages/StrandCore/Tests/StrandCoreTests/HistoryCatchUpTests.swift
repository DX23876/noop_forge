import XCTest
@testable import StrandCore

/// The progress of a longer strap backlog against scripted downloads: what it shows, and above all what it must not.
final class HistoryCatchUpTests: XCTestCase {
    private let t0: Double = 1_790_000_000
    private let ring = 131_072

    /// A download as the strap runs it: chunks of `step` pages, `every` seconds apart. The records' time follows the
    /// pages, from `hours` before the start.
    private struct Download {
        var state = HistoryCatchUp()
        var now: Double
        var page: Int
        var seen: [Int] = []
        let ring: Int
        let kind: HistoryCatchUp.Kind

        mutating func chunk(pages: Int, newest: Int?, after: Double = 2, token: UInt32? = nil) {
            now += after
            page = (page + pages) % ring
            state.chunk(token: token ?? UInt32(page), newest: newest, now: now)
            if let percent = state.readout?.percent { seen.append(percent) }
        }
    }

    private func start(_ kind: HistoryCatchUp.Kind = .whoop4, acked: Int = 1_000, behind: Int = 3_600,
                       strap: String = "A") -> Download {
        var d = Download(now: t0, page: acked, ring: ring, kind: kind)
        d.state.range(strap: strap, kind: kind, acked: acked, behind: behind, capacity: ring, now: t0)
        d.state.began(strap: strap, kind: kind, now: t0)
        return d
    }

    /// The time of the record on page `done` of a 4.0 backlog of `behind` pages.
    private func time(_ done: Int, of behind: Int = 3_600) -> Int { Int(t0) - (behind - done) * 10 }

    private func assertNeverFalls(_ seen: [Int], file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(seen, seen.sorted(), file: file, line: line)
        XCTAssertLessThan(seen.max() ?? 0, 100, file: file, line: line)
    }

    // MARK: The normal run

    func testALongBacklogCountsUpAndEndsWhenTheStrapSaysSo() {
        var d = start()
        XCTAssertEqual(d.state.readout, HistoryCatchUp.Readout(percent: 0))
        for n in 1...90 { d.chunk(pages: 40, newest: time(n * 40)) }
        XCTAssertEqual(d.seen[35], 40, "36 of 90 chunks")
        assertNeverFalls(d.seen)
        XCTAssertEqual(d.seen.last, 99, "everything counted, but the strap has not said so")
        XCTAssertEqual(d.state.readout?.reachedUnix, time(3_600))
        d.state.ended(.complete, rows: 9_000, now: d.now)
        XCTAssertNil(d.state.readout)
        XCTAssertNil(d.state.standing)
    }

    func testAShortSyncStaysQuiet() {
        var d = start(behind: 90)
        for n in 1...9 { d.chunk(pages: 10, newest: time(n * 10, of: 90)); XCTAssertNil(d.state.readout) }
        d.state.ended(.complete, rows: 900, now: d.now)
        XCTAssertNil(d.state.standing)
    }

    func testTheEndOfOneSliceIsNotTheEndOfTheBacklog() {
        var d = start()
        for n in 1...30 { d.chunk(pages: 40, newest: time(n * 40)) }
        d.state.ended(.complete, rows: 3_000, now: d.now)
        XCTAssertNil(d.state.readout, "nothing is running")
        XCTAssertNotNil(d.state.standing)
        d.state.began(strap: "A", kind: .whoop4, now: d.now + 3)
        XCTAssertEqual(d.state.readout?.percent, 33)
        for n in 31...60 { d.chunk(pages: 40, newest: time(n * 40)) }
        XCTAssertEqual(d.state.readout?.percent, 66)
        assertNeverFalls(d.seen)
    }

    func testAnInterruptedOffloadIsNeverTakenForDone() {
        var d = start()
        for n in 1...90 { d.chunk(pages: 40, newest: time(n * 40)) }
        d.state.ended(.broken, rows: 9_000, now: d.now)
        XCTAssertNotNil(d.state.standing)
    }

    func testAStrapThatFallsSilentAtTheEndIsDoneAndInTheMiddleIsNot() {
        var d = start()
        for n in 1...45 { d.chunk(pages: 40, newest: time(n * 40)) }
        d.state.ended(.quiet, rows: 4_500, now: d.now)
        XCTAssertEqual(d.state.standing?.percent, 50)
        d.state.began(strap: "A", kind: .whoop4, now: d.now + 3)
        d.state.ended(.quiet, rows: 0, now: d.now + 60)
        XCTAssertNotNil(d.state.standing, "silence is no word from the strap")
        d.state.began(strap: "A", kind: .whoop4, now: d.now + 63)
        for n in 46...90 { d.chunk(pages: 40, newest: time(n * 40)) }
        d.state.ended(.quiet, rows: 4_500, now: d.now)
        XCTAssertNil(d.state.standing)
    }

    func testAStrapThatHasNothingMoreEndsItEvenWhenTheCountDisagrees() {
        var d = start()
        for n in 1...45 { d.chunk(pages: 40, newest: time(n * 40)) }
        d.state.ended(.complete, rows: 100, now: d.now)
        for expected in [true, false] {
            d.state.began(strap: "A", kind: .whoop4, now: d.now + 3)
            d.state.ended(.complete, rows: 0, now: d.now + 5)
            XCTAssertEqual(d.state.standing != nil, expected)
        }
    }

    // MARK: Disconnect and restart

    func testADisconnectInTheMiddleGoesOnWhereItWas() {
        var d = start()
        for n in 1...36 { d.chunk(pages: 40, newest: time(n * 40)) }
        d.state.linkLost()
        XCTAssertNil(d.state.readout)
        d.now += 1_800
        // The strap recorded 180 pages meanwhile.
        d.state.range(strap: "A", kind: .whoop4, acked: d.page, behind: 2_340, capacity: ring, now: d.now)
        d.state.began(strap: "A", kind: .whoop4, now: d.now)
        XCTAssertEqual(d.state.readout?.percent, 40)
        XCTAssertNil(d.state.readout?.minutesLeft, "the speed of the lost link says nothing about this one")
        for _ in 1...20 { d.chunk(pages: 40, newest: nil) }
        XCTAssertEqual(d.state.readout?.percent, 60)
        assertNeverFalls(d.seen)
    }

    func testARestartKeepsWhatWasReached() {
        var d = start()
        for n in 1...36 { d.chunk(pages: 40, newest: time(n * 40)) }
        let reached = d.state.readout?.reachedUnix
        d.state = HistoryCatchUp(stored: d.state.stored)
        XCTAssertNil(d.state.readout, "no link, so nothing runs")
        d.state.began(strap: "A", kind: .whoop4, now: d.now + 60)
        XCTAssertEqual(d.state.readout, HistoryCatchUp.Readout(percent: 40, reachedUnix: reached))
        XCTAssertEqual(HistoryCatchUp(stored: "nonsense"), HistoryCatchUp())
        XCTAssertEqual(HistoryCatchUp(stored: nil), HistoryCatchUp())
    }

    func testALongPauseMakesItAnotherBacklog() {
        var d = start()
        for n in 1...36 { d.chunk(pages: 40, newest: time(n * 40)) }
        d.state.linkLost()
        d.now += 6 * 3_600
        d.state.range(strap: "A", kind: .whoop4, acked: d.page, behind: 4_320, capacity: ring, now: d.now)
        d.state.began(strap: "A", kind: .whoop4, now: d.now)
        XCTAssertEqual(d.state.readout, HistoryCatchUp.Readout(percent: 0))
    }

    func testAnotherStrapStartsAnew() {
        var d = start()
        for n in 1...36 { d.chunk(pages: 40, newest: time(n * 40)) }
        d.state.linkLost()
        d.state.began(strap: "B", kind: .whoop5, now: d.now + 5)
        XCTAssertNil(d.state.readout, "its backlog is not known yet")
        d.state.range(strap: "B", kind: .whoop5, acked: 5, behind: 960, capacity: ring, now: d.now + 6)
        XCTAssertEqual(d.state.readout, HistoryCatchUp.Readout(percent: 0))
    }

    // MARK: The ring

    func testTheCounterMayWrap() {
        var d = start(acked: 130_000)
        for n in 1...90 { d.chunk(pages: 40, newest: time(n * 40)) }
        XCTAssertLessThan(d.page, 130_000)
        XCTAssertEqual(d.seen[35], 40)
        assertNeverFalls(d.seen)
        XCTAssertEqual(d.seen.last, 99)
    }

    func testNewDataMeanwhileDoesNotMoveTheFigure() {
        var d = start(.whoop5, behind: 2_400)
        for _ in 1...30 { d.chunk(pages: 40, newest: nil, after: 10) }
        XCTAssertEqual(d.state.readout?.percent, 50)
        // The next offload asks again: 1,200 pages of the first count and 20 new ones.
        d.state.range(strap: "A", kind: .whoop5, acked: d.page, behind: 1_220, capacity: ring, now: d.now)
        XCTAssertEqual(d.state.readout?.percent, 50)
        for _ in 1...31 { d.chunk(pages: 40, newest: nil, after: 10) }
        assertNeverFalls(d.seen)
        XCTAssertEqual(d.seen.last, 99, "the strap goes on past the count and the figure waits")
        XCTAssertNotNil(d.state.leg, "what was recorded meanwhile is no nonsense")
    }

    // MARK: Nonsense

    func testTokensThatAreNoPagesLeaveTheFigureToTheRecordsTime() {
        var d = start()
        for n in 1...10 { d.chunk(pages: 40, newest: time(n * 40)) }
        XCTAssertEqual(d.state.readout?.percent, 11)
        for n in 11...50 { d.chunk(pages: 40, newest: time(n * 40), token: 0x9000_0000 &+ UInt32(n)) }
        assertNeverFalls(d.seen)
        XCTAssertEqual(d.state.leg?.isPages, false)
        XCTAssertEqual(Double(d.state.readout?.percent ?? 0), 55, accuracy: 3, "the time says 2,000 of 3,600 pages")
    }

    func testATokenThatNeverMovesIsGivenUp() {
        var d = start()
        for _ in 1...25 { d.chunk(pages: 0, newest: nil, token: 1_000) }
        XCTAssertEqual(d.state.readout, HistoryCatchUp.Readout(), "a longer sync, and no honest number for it")
    }

    func testTheEndMarkIsNoPage() {
        var d = start()
        for n in 1...9 { d.chunk(pages: 40, newest: time(n * 40)) }
        d.chunk(pages: 0, newest: nil, token: .max)
        XCTAssertEqual(d.state.readout?.percent, 10)
        XCTAssertEqual(d.state.leg?.isPages, true)
    }

    func testAnImpossibleRangeChangesNothing() {
        var state = HistoryCatchUp()
        state.began(strap: "A", kind: .whoop4, now: t0)
        state.range(strap: "A", kind: .whoop4, acked: 9, behind: 900, capacity: 0, now: t0)
        state.range(strap: "A", kind: .whoop4, acked: ring, behind: 900, capacity: ring, now: t0)
        state.range(strap: "A", kind: .whoop4, acked: 9, behind: ring + 1, capacity: ring, now: t0)
        XCTAssertNil(state.readout)
    }

    func testRecordsFromTheFutureOrOutOfOrderAreNotShownAsReached() {
        var d = start()
        d.chunk(pages: 40, newest: Int(t0) + 86_400)
        d.chunk(pages: 40, newest: 12)
        XCTAssertNil(d.state.readout?.reachedUnix)
        d.chunk(pages: 40, newest: time(3_000))
        XCTAssertNotNil(d.state.readout?.reachedUnix)
        d.chunk(pages: 40, newest: time(160))
        XCTAssertNil(d.state.readout?.reachedUnix, "newest first: nothing is loaded up to a moment")
        XCTAssertNotNil(d.state.readout?.percent, "the pages still count")
    }

    // MARK: Without a range (5.0/MG on the iPhone and the Mac)

    func testWithoutARangeTheRecordsTimeCounts() {
        var d = Download(now: t0, page: 0, ring: ring, kind: .whoop5)
        d.state.began(strap: "A", kind: .whoop5, now: t0)
        XCTAssertNil(d.state.readout)
        d.chunk(pages: 10, newest: time(0))
        XCTAssertNil(d.state.readout, "one old chunk is no backlog")
        for n in 1...90 { d.chunk(pages: 10, newest: time(n * 40)) }
        XCTAssertEqual(Double(d.seen[35]), 40, accuracy: 1)
        assertNeverFalls(d.seen)
        d.state.ended(.complete, rows: 40, now: d.now)
        XCTAssertNil(d.state.standing, "the newest record is minutes old")
    }

    func testAnEverydaySyncWithoutARangeStaysQuiet() {
        var d = Download(now: t0, page: 0, ring: ring, kind: .whoop5)
        d.state.began(strap: "A", kind: .whoop5, now: t0)
        for n in 1...9 { d.chunk(pages: 10, newest: Int(t0) - 900 + n * 100); XCTAssertNil(d.state.readout) }
    }

    // MARK: The time left

    func testTheTimeLeftIsMeasuredAndRounded() {
        var d = start()
        for n in 1...30 {
            d.chunk(pages: 10, newest: time(n * 10))
            if d.now - t0 < 60 { XCTAssertNil(d.state.readout?.minutesLeft, "too early to say") }
        }
        for n in 31...60 { d.chunk(pages: 10, newest: time(n * 10)) }
        // 3,000 pages left at 5 pages a second are ten minutes.
        XCTAssertEqual(d.state.readout?.minutesLeft, 10)
        d.chunk(pages: 10, newest: nil, after: 120)
        XCTAssertNil(d.state.readout?.minutesLeft, "after a standstill it is measured anew")
    }

    func testRounding() {
        XCTAssertEqual([0.2, 4.3, 12, 33, 58, 96, 130, 200].map { HistoryCatchUp.rounded(minutes: $0) },
                       [2, 5, 10, 35, 60, 100, 120, 180])
        XCTAssertNil(HistoryCatchUp.rounded(minutes: .infinity))
        XCTAssertNil(HistoryCatchUp.rounded(minutes: 5_000))
    }

    // MARK: Words

    func testTheWords() {
        let r = HistoryCatchUp.Readout(percent: 40, reachedUnix: 1, minutesLeft: 25)
        XCTAssertEqual(HistoryCatchUpText.progress(r)?.english, "40 % loaded")
        XCTAssertEqual(HistoryCatchUpText.remaining(r)?.english, "About 25 minutes to go")
        XCTAssertEqual(HistoryCatchUpText.remaining(.init(minutesLeft: 180))?.english, "About 3 hours to go")
        XCTAssertEqual(HistoryCatchUpText.reached("3:10 AM").english, "Loaded up to 3:10 AM")
        XCTAssertNil(HistoryCatchUpText.progress(.init()))
        XCTAssertNil(HistoryCatchUpText.remaining(.init()))
    }

    func testAMomentOfAnotherDaySaysWhichDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let now = Date(timeIntervalSince1970: 1_790_000_000)   // 21 Sep 2026, 14:13 UTC
        func style(_ hours: Int) -> HistoryCatchUpText.Style {
            HistoryCatchUpText.style(1_790_000_000 - hours * 3_600, now: now, calendar: calendar)
        }
        XCTAssertEqual([style(1), style(20), style(6 * 24), style(7 * 24)], [.time, .weekday, .weekday, .date])
    }
}
