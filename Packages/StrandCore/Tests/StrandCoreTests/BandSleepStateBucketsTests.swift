import XCTest
import StrandCore

/// The Deep Timeline's day-scale band sleep_state buckets (0 wake / 1 still / 2 asleep / 3 up) show a state
/// the strap reported, never the mean of the codes. Synthetic rows: in the three mixtures below the
/// rounded mean is a state that was never reported.
final class BandSleepStateBucketsTests: XCTestCase {
    private let wake = 0, still = 1, asleep = 2, up = 3

    /// `counts` states in order, one row per second from `start`.
    private func rows(_ start: Int, _ counts: [(state: Int, n: Int)]) -> [(ts: Int, state: Int)] {
        var out: [(ts: Int, state: Int)] = []
        for (state, n) in counts { for _ in 0..<n { out.append((start + out.count, state)) } }
        return out
    }

    func testAWakeAndUpBucketNeverShowsStillOrAsleep() {
        // Means 1.01, 2.35 and 1.68: rounded, "still", "asleep", "asleep". Reported: only wake and up.
        let cases: [([(state: Int, n: Int)], Int)] = [
            ([(wake, 134), (up, 68)], wake),
            ([(wake, 65), (up, 235)], up),
            ([(wake, 132), (up, 168)], up),
        ]
        for (counts, expected) in cases {
            let out = BandSleepStateBuckets.dominant(rows(1_800_000_000, counts), bucketSeconds: 300)
            XCTAssertEqual(out.count, 1)
            XCTAssertEqual(out.first?.state, expected, "\(counts)")
        }
    }

    func testEveryBucketShowsAStateReportedInIt() {
        // Every non-empty set of states, in both orders, with uneven counts (some summing past one bucket).
        let sizes = [1, 7, 40, 75, 120]
        for mask in 1..<16 {
            let present = [wake, still, asleep, up].filter { mask & (1 << $0) != 0 }
            for order in [present, present.reversed()] {
            for shift in 0..<sizes.count {
            let counts = order.enumerated().map { (state: $0.element, n: sizes[($0.offset + shift) % sizes.count]) }
            let samples = rows(1_800_000_000, counts)
            for b in BandSleepStateBuckets.dominant(samples, bucketSeconds: 300) {
                let reported = Set(samples.filter { $0.ts / 300 * 300 == b.ts }.map(\.state))
                XCTAssertTrue(reported.contains(b.state), "\(counts) -> \(b)")
            }
            }
            }
        }
    }

    func testATieGoesToTheStateReportedLast() {
        let out = BandSleepStateBuckets.dominant(rows(1_800_000_000, [(asleep, 150), (wake, 150)]), bucketSeconds: 300)
        XCTAssertEqual(out.map(\.state), [wake])
        let back = BandSleepStateBuckets.dominant(rows(1_800_000_000, [(wake, 150), (asleep, 150)]), bucketSeconds: 300)
        XCTAssertEqual(back.map(\.state), [asleep])
    }

    func testSingleStateBucketsGapsAndOrderAreKept() {
        let start = 1_800_000_000   // a multiple of 300
        let samples = rows(start, [(asleep, 300)]) + rows(start + 1_200, [(still, 300)]).map { ($0.ts, $0.state) }
        let out = BandSleepStateBuckets.dominant(samples.reversed(), bucketSeconds: 300)
        XCTAssertEqual(out.map(\.ts), [start, start + 1_200], "no bucket invented for the gap")
        XCTAssertEqual(out.map(\.state), [asleep, still])
        XCTAssertTrue(BandSleepStateBuckets.dominant([], bucketSeconds: 300).isEmpty)
    }
}
