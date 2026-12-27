import XCTest
import WhoopProtocol
import StrandAnalytics

final class ReviewGuardTests: XCTestCase {
    func testMotionReviewCoverageAndScope() {
        let end = 20 * 60
        func candidate(_ kind: ActivityDetectionScore.Kind, cadence: Int? = 100) -> ActivityCandidates.Candidate {
            .init(track: .walk, start: 0, end: end, avgBpm: nil, peakBpm: nil, load: 0,
                  cadence: cadence, locomotionShare: nil, kinds: [kind])
        }
        let walk = candidate(.walk)
        func retained(_ samples: [GravitySample], row: ActivityCandidates.Candidate? = nil,
                      answers: [Range<Int>] = []) -> Bool {
            ActivityCandidates.reviewed([row ?? walk], bouts: [], answered: answers,
                                        gravity: samples) == [row ?? walk]
        }
        let rotating = (0..<end).map { GravitySample(ts: $0, x: $0 % 2 == 0 ? 1 : -1, y: 0, z: 0) }
        XCTAssertFalse(retained(rotating))
        XCTAssertFalse(retained(Array(rotating.prefix(15 * 60))))
        XCTAssertTrue(retained(Array(rotating.prefix(15 * 60 - 30))))
        XCTAssertTrue(retained(rotating.filter { $0.ts % 3 != 0 }))
        XCTAssertTrue(retained(rotating, answers: [60..<120]))
        XCTAssertTrue(retained(rotating, row: candidate(.run)))
        XCTAssertTrue(retained(rotating, row: candidate(.walk, cadence: nil)))
        XCTAssertTrue(retained([]))
        XCTAssertTrue(retained(rotating.map { .init(ts: $0.ts, x: .nan, y: 0, z: 0) }))
        XCTAssertTrue(retained(rotating.map { .init(ts: $0.ts, x: $0.x * 0.5, y: 0, z: 0.866) }))
        XCTAssertTrue(retained(rotating.map { .init(ts: $0.ts, x: $0.ts % 60 < 30 ? 1 : -1, y: 0, z: 0) }))
    }

    func testPhone() {
        let events = [PhoneUseEvent(ts: 100, unlocked: true), PhoneUseEvent(ts: 9000, unlocked: false)]
        let series = (100..<3700).map { (ts:$0,state:2) }
        func check(_ e: [PhoneUseEvent], _ b: [(ts:Int,state:Int)]) -> [[Int]] {
            guardedPhoneUse(e,end:10000,band:b).map { [$0.start,$0.end] }
        }
        XCTAssertEqual(check(events,series),[[100,220]])
        XCTAssertEqual(check(events.reversed(), Array(series.prefix(599))), [[100,3700]])
        XCTAssertEqual(check(events, Array(series.dropFirst(350))), [[100,450]])
        XCTAssertEqual(check([events[0],.init(ts:560,unlocked:true),events[1]],Array(series.prefix(900))), [[100,3700]])
        XCTAssertEqual(check(events,[]),[[100,3700]])
        XCTAssertEqual(check([events[0]],series),[[100,220]])
        XCTAssertEqual(check([events[0],.init(ts:1100,unlocked:false)],series),[[100,1100]])
        XCTAssertEqual(check(events,series.filter{$0.ts%400 != 0}),[[100,3700]])
        XCTAssertEqual(check(events,series.map{($0.ts,3)}),[[100,3700]])
        XCTAssertEqual(check([events[0],.init(ts:800,unlocked:true),events[1]],series),[[100,220],[800,920]])
    }
    func testReview() {
        func row(_ walk: Bool, _ bpm: Int) -> ActivityCandidates.Candidate {
            .init(track: walk ? .walk : .heartRate, start: walk ? 900 : 0, end: walk ? 3000 : 900,
                  avgBpm:bpm, peakBpm:170, load:120,cadence:nil,locomotionShare:nil,kinds:[])
        }
        let rows = [row(false,145),row(true,160)]
        let bout = [0..<2600]
        let result = ActivityCandidates.reviewed(rows,bouts:bout,answered:[])
        XCTAssertEqual(result.count,1)
        XCTAssertEqual(result.first?.start,0)
        XCTAssertEqual(result.first?.end,3000)
        XCTAssertEqual(result.first?.kinds.first,.other)
        XCTAssertEqual(ActivityCandidates.reviewed(rows,bouts:[],answered:[]), rows)
        XCTAssertEqual(ActivityCandidates.reviewed(rows,bouts:bout,answered:[920..<1000]),rows)
        XCTAssertEqual(ActivityCandidates.reviewed(rows,bouts:[0..<1700],answered:[]),rows)
        XCTAssertFalse(ActivityCandidates.vigorousPair(rows[0],row(true,101)))
    }

    func testMedianOnlyWithinSleep() {
        let hr = (0..<3000).map { HRSample(ts:$0,bpm:$0 < 900 ? 50 : ($0 < 2100 ? 150 : 61)) }
        let spans = [0..<900,2100..<3000]
        XCTAssertEqual(SleepStageTotals.medianAsleepHR(hr, asleep: spans),55.5)
        XCTAssertNil(SleepStageTotals.medianAsleepHR(Array(hr.prefix(2500)), asleep: spans))
        XCTAssertNil(SleepStageTotals.medianAsleepHR(hr, asleep: [0..<2000,900..<3000]))
        XCTAssertNil(SleepStageTotals.medianAsleepHR(hr, asleep: []))
    }

    func testIntervalReview() {
        let rows: [ActivityCandidates.Candidate] = [0,1].map { i in
            .init(track: i == 0 ? .heartRate : .walk, start: i*1200, end: (i+1)*1200,
                  avgBpm:150, peakBpm:182, load:120, cadence:nil, locomotionShare:nil, kinds:[])
        }
        func signal(_ high: Int, _ low: Int) -> [HRSample] {
            (0..<2400).map { HRSample(ts:$0, bpm: $0 % 300 < 120 ? high : low) }
        }
        func kind(_ h: [HRSample]) -> ActivityDetectionScore.Kind? {
            ActivityCandidates.reviewed(rows, bouts:[0..<2400], answered:[], hr:h, maxHR:190).first?.kinds.first
        }
        XCTAssertEqual(kind(signal(175,140)),.hiit)
        XCTAssertEqual(kind(signal(175,175)),.other)
        XCTAssertEqual(kind(signal(175,160)),.other)
        XCTAssertEqual(kind(signal(150,100)),.other)
        XCTAssertEqual(kind(signal(175,140).filter { $0.ts % 300 < 120 }),.other)
        XCTAssertEqual(kind(signal(175,140).filter { $0.ts % 30 == 0 }),.other)
    }

    func testReplayLeavesShippingClassificationAndVersionAlone() {
        #if FORGE_INTERVAL_REPLAY
        XCTAssertEqual(ActivityDetectionScore.Kind.of(sport: "HIIT"), .hiit)
        XCTAssertEqual(ActivityDetectionScore.Kind.of(sport: "High Intensity Interval Training"), .hiit)
        XCTAssertEqual(ActivityCandidates.ruleVersion, "activity-v3-replay-2")
        #else
        XCTAssertEqual(ActivityDetectionScore.Kind.of(sport: "HIIT"), .other)
        XCTAssertEqual(ActivityCandidates.ruleVersion, "activity-v3")
        #endif
    }
}
