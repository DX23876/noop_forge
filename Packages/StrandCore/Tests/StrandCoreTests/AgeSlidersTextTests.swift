import StrandAnalytics
import XCTest
@testable import StrandCore

final class AgeSlidersTextTests: XCTestCase {
    private let x = HealthspanEngine.Inputs(age: 44, sex: .male, sleepHours: 6, sleepConsistencyPct: 60, dailySteps: 5_000, zone13MinPerWeek: 40, zone45MinPerWeek: 3,
                                            strengthMinPerWeek: 10, vo2max: 36, restingHR: 66, leanMassPct: 72)

    private let body = HealthspanSliders.Body(weightKg: 80, heightCm: 175)

    func testTheWordsSayWouldAndNameTheUnit() throws {
        let today = try XCTUnwrap(HealthspanEngine.compute(x)).healthspanAge
        for moved: [HealthspanEngine.Component: Double] in [[.dailySteps: 9_000], [.dailySteps: 3_600], [.sleepDuration: 6.0001]] {
            let text = AgeSlidersText.outcome(try XCTUnwrap(HealthspanSliders.outcome(x, moved: moved))).english
            XCTAssertTrue(text.contains("would be"), text); XCTAssertFalse(text.contains("will"), text)
        }
        XCTAssertEqual(AgeSlidersText.outcome(try XCTUnwrap(HealthspanSliders.outcome(x, moved: [:]))).english, "Today your AgeLess age is \(String(format: "%.1f", today)).")
        for c in HealthspanEngine.Component.allCases {
            let a = HealthspanSliders.way(to: today - 30, from: x, using: [c], body: body)
            guard case .tooFar(let w) = a, let s = w.steps.first else { XCTFail(c.rawValue); continue }
            for text in [AgeSlidersText.answer(a, wished: today - 30), AgeSlidersText.step(s, weightKg: 80, imperial: false), AgeSlidersText.step(s, weightKg: nil, imperial: true)].map(\.english) {
                XCTAssertFalse(text.contains("%"), text); XCTAssertFalse(text.contains(" will "), text)
                XCTAssertNil(text.rangeOfCharacter(from: CharacterSet(charactersIn: "–—")), text)
            }
        }
        guard case .tooFar(let w) = HealthspanSliders.way(to: 1, from: x, using: [.leanMass], body: body), let s = w.steps.first else { return XCTFail() }
        XCTAssertTrue(AgeSlidersText.step(s, weightKg: 80, imperial: false).english.contains("0.4 kg"), AgeSlidersText.step(s, weightKg: 80, imperial: false).english)
        XCTAssertTrue(AgeSlidersText.step(s, weightKg: 80, imperial: true).english.contains("lb"))
    }
}
