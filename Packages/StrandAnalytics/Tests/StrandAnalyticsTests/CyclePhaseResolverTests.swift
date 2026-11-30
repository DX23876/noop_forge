import XCTest
@testable import StrandAnalytics

/// Pins the one cycle phase (phase 3, Q54, Q59, Q60): logged period first, then the measured rise, then the engine;
/// one audience rule; a profile state switches phases off.
final class CyclePhaseResolverTests: XCTestCase {

    private func engine(_ phase: CyclePhaseEngine.Phase) -> CyclePhaseEngine.Result {
        CyclePhaseEngine.Result(phase: phase, confidence: .building, cycleDayLow: 18, cycleDayHigh: 22,
                                cycleLengthDays: nil, nextPeriodWindow: nil, shiftMarkers: [], note: "")
    }

    func testALoggedPeriodDayIsAPeriodDayWhateverTheEngineSays() {
        let r = CyclePhaseResolver.resolve(cycleDay: 2, periodLength: 5, shiftDay: nil, engine: engine(.luteal))
        XCTAssertEqual(r?.phase, .period)
        XCTAssertEqual(r?.source, .loggedPeriod)
        XCTAssertEqual(r?.cycleDay, 2)
    }

    func testTheMeasuredRiseComesBeforeTheEngine() {
        XCTAssertEqual(CyclePhaseResolver.resolve(cycleDay: 10, periodLength: 5, shiftDay: 15,
                                                  engine: engine(.luteal))?.phase, .follicular)
        XCTAssertEqual(CyclePhaseResolver.resolve(cycleDay: 15, periodLength: 5, shiftDay: 15, engine: nil)?.phase, .shift)
        let luteal = CyclePhaseResolver.resolve(cycleDay: 20, periodLength: 5, shiftDay: 15, engine: nil)
        XCTAssertEqual(luteal?.phase, .luteal)
        XCTAssertEqual(luteal?.source, .measuredShift)
    }

    func testTheEngineSpeaksLastAndNeverWhileLearning() {
        XCTAssertEqual(CyclePhaseResolver.resolve(cycleDay: nil, periodLength: 5, shiftDay: nil,
                                                  engine: engine(.periOvulatory))?.phase, .shift)
        XCTAssertNil(CyclePhaseResolver.resolve(cycleDay: nil, periodLength: 5, shiftDay: nil, engine: engine(.learning)))
        XCTAssertNil(CyclePhaseResolver.resolve(cycleDay: nil, periodLength: 5, shiftDay: nil, engine: engine(.unknown)))
        XCTAssertNil(CyclePhaseResolver.resolve(cycleDay: nil, periodLength: 5, shiftDay: nil, engine: nil))
    }

    func testOneAudienceRule() {
        XCTAssertTrue(CycleAudience.applies(sex: "female", bodyFormulaSex: "", trackingOn: true))
        XCTAssertTrue(CycleAudience.applies(sex: "Nonbinary", bodyFormulaSex: "female", trackingOn: true))
        XCTAssertFalse(CycleAudience.applies(sex: "nonbinary", bodyFormulaSex: "", trackingOn: true))
        XCTAssertFalse(CycleAudience.applies(sex: "male", bodyFormulaSex: "female", trackingOn: true))
        XCTAssertFalse(CycleAudience.applies(sex: "female", bodyFormulaSex: "", trackingOn: false))
    }

    func testAProfileStateSwitchesEveryPhaseOff() {
        for context in [CycleContext.hormonalContraception, .menopause, .irregular] {
            XCTAssertFalse(context.allowsPhase)
            XCTAssertFalse(CycleAudience.applies(sex: "female", bodyFormulaSex: "", trackingOn: true, context: context))
        }
        XCTAssertEqual(CycleContext.stored(nil), .none)
        XCTAssertEqual(CycleContext.stored("menopause"), .menopause)
    }

    /// Without a log and without the wearer's own cycle length the engine names no cycle day (never 28 days).
    func testNoCycleDayFromAnAssumedLength() {
        // One clear rise, too short a history for a personal length.
        var nights: [CyclePhaseEngine.Night] = []
        for i in 0..<45 {
            let day = CyclePhaseEngine.shiftDay("2026-01-01", by: i)!
            nights.append(.init(day: day, tempZ: i >= 30 ? 1.5 : -0.5, rhrZ: i >= 30 ? 0.8 : -0.2, hrvZ: i >= 30 ? -0.8 : 0.2))
        }
        let r = CyclePhaseEngine.classify(nights, baselineUsable: true)
        if r.cycleLengthDays == nil {
            XCTAssertNil(r.cycleDayLow)
            XCTAssertNil(r.cycleDayHigh)
        }
    }
}
