import XCTest
import WhoopProtocol
@testable import StrandAnalytics

/// Two beats either side of a hole in the recording were never neighbours, so their difference is not a beat-to-beat
/// change (DX23876/noop_forge#141).
final class RecordingHoleTests: XCTestCase {
    /// `count` beats of `rr` ms with a small, known alternation, stamped at whole seconds from `ts`.
    private func run(from ts: Int, count: Int, rr: Int, swing: Int = 10) -> [RRInterval] {
        var ms = 0
        return (0..<count).map { i in
            let v = rr + (i % 2 == 0 ? swing : -swing)
            ms += v
            return RRInterval(ts: ts + ms / 1_000, rrMs: v)
        }
    }

    private func holes(_ rr: [RRInterval]) -> [Int] {
        HRVAnalyzer.recordingHoles(tsSec: rr.map(\.ts), rrMs: rr.map { Double($0.rrMs) }).enumerated()
            .filter(\.element).map(\.offset)
    }

    /// 900 ms before a two-minute dropout, 1,050 ms after it: within the 20 % rule, so cleaning alone keeps both.
    private var acrossAHole: [RRInterval] { run(from: 1_000, count: 30, rr: 900) + run(from: 1_150, count: 30, rr: 1_050) }

    func testAHoleIsFoundWhereTimeIsMissing() {
        XCTAssertEqual(holes(acrossAHole), [30])
    }

    /// Several hole lengths, not one: anything beyond what the beats and the whole-second stamps explain.
    func testTheHoleIsMeasuredAgainstTheBeats() {
        for missing in [4, 10, 60, 600] {
            let first = run(from: 1_000, count: 30, rr: 900)
            XCTAssertEqual(holes(first + run(from: first.last!.ts + missing, count: 30, rr: 900)), [30], "\(missing) s")
        }
        XCTAssertEqual(holes(run(from: 1_000, count: 600, rr: 1_037)), [])
        XCTAssertEqual(holes(run(from: 1_000, count: 600, rr: 1_950)), [])
    }

    /// Records that stamp all their beats with one second, at its start or its end, are not full of holes.
    func testBeatsStampedByTheRecordAreContinuous() {
        let record = [1_050, 1_080, 1_100, 1_090, 1_070, 1_060]   // 6.45 s
        let banked = (0..<50).flatMap { r in record.map { RRInterval(ts: 1_000 + Int(Double(r) * 6.45), rrMs: $0) } }
        XCTAssertEqual(holes(banked), [])
        // A record of six beats followed by one of a single beat, whichever end the stamp names.
        let uneven = record.map { RRInterval(ts: 1_000, rrMs: $0) } + [RRInterval(ts: 1_006, rrMs: 1_000), RRInterval(ts: 1_007, rrMs: 1_000)]
        XCTAssertEqual(holes(uneven), [])
    }

    func testRMSSDSkipsTheDifferenceAcrossAHole() throws {
        let r = try XCTUnwrap(HRVAnalyzer.analyze(acrossAHole).rmssd)
        XCTAssertEqual(r, 20, accuracy: 0.01)   // the alternation alone; the jump of about 150 ms would read near 28
    }

    func testARecordingWithoutHolesReadsAsBefore() {
        let whole = run(from: 1_000, count: 300, rr: 950, swing: 21)
        XCTAssertEqual(HRVAnalyzer.analyze(whole), HRVAnalyzer.analyze(rawRR: whole.map { Double($0.rrMs) }))
    }

    func testTheNightsWindowsSkipIt() throws {
        let w = SleepStager.sessionHrvWindows(start: 1_000, end: 1_290, rr: acrossAHole, stages: [])
        XCTAssertEqual(try XCTUnwrap(w.first?.rmssd), 20, accuracy: 0.01)
    }

    func testTheRollingLineSkipsIt() throws {
        let last = try XCTUnwrap(HRVAnalyzer.rollingRmssd(rr: acrossAHole, windowSec: 300).last)
        XCTAssertEqual(last.rmssd, 20, accuracy: 0.01)
    }
}
