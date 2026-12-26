import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

/// The sliders of the AgeLess page on Android: `ageSliders.read`, `ageSliders.outcome` and `ageSliders.way` over the
/// shared `HealthspanSliders`, priced on the page's own newest week (`HealthspanSnapshot.latestWeek`). Args every
/// operation takes: `age` or `dobMillis` and `sex`, as `ageless.latest` does, and optionally `weightKg`,
/// `heightCm` and `imperial`. Without weight and height no step loses fat (`HealthspanSliders.lowestBMI`).
@MainActor
enum CoreAgeSliders {
    struct SliderWire: Encodable {
        var component: String
        var value: Double, low: Double, high: Double, step: Double, years: Double
    }
    struct ReadWire: Encodable { var title: String; var day: String; var today: Double; var sliders: [SliderWire]; var modelText: String; var shownLaterText: String }
    /// What a moved measure hands the goal setup, as the iPhone's lever card does (`AgeLessGoalLink.prefill`).
    struct GoalWire: Encodable {
        var template: String, value: Double, stepSize: Double, higherIsBetter: Bool
        init?(_ lever: HealthspanEngine.Lever?) {
            guard let p = lever.flatMap(AgeLessGoalLink.prefill) else { return nil }
            template = p.template.rawValue; value = p.leverValue; stepSize = p.stepSize; higherIsBetter = p.higherIsBetter
        }
    }
    struct ChangeWire: Encodable { var component: String; var value: Double; var years: Double; var goal: GoalWire?; var weightKg: Double? }
    struct OutcomeWire: Encodable { var age: Double; var today: Double; var change: Double; var text: String; var changes: [ChangeWire] }
    struct StepWire: Encodable {
        var component: String, from: Double, to: Double, perWeek: Double, years: Double, text: String
        var studied: Bool, paceText: String, citation: String?, url: String?, goal: GoalWire?
    }
    struct WayWire: Encodable { var state: String; var text: String; var weeks: Int?; var age: Double?; var steps: [StepWire]; var studied: Bool?; var shownLaterText: String? }

    static func run(_ op: String, _ args: [String: Any], reader: StoreReader) async -> String {
        func number(_ k: String) -> Double? { (args[k] as? NSNumber)?.doubleValue }
        let age = ExactAge.years(dateOfBirthMillis: number("dobMillis"), fallback: number("age") ?? 0)
        let sex: HealthspanEngine.Sex = args["sex"] as? String == "female" ? .female : .male
        let now = Date(timeIntervalSince1970: TimeInterval(CoreClock(args).now))
        guard age > 0, let week = await HealthspanSnapshot.latestWeek(repo: CoreAgeLess.Reader(reader: reader, now: now), age: age, sex: sex) else {
            return CoreRead.json(["error": "noAge", "text": CorePhrase.text(AgeSlidersText.notReady)] as [String: String])
        }
        let x = week.inputs, body = HealthspanSliders.Body(weightKg: number("weightKg"), heightCm: number("heightCm")), weight = body?.weightKg
        switch op {
        case "ageSliders.read":
            return CoreRead.json(ReadWire(title: CorePhrase.text(AgeSlidersText.title), day: week.day, today: week.result.healthspanAge,
                                          sliders: HealthspanSliders.sliders(x).map { .init(component: $0.component.rawValue, value: $0.value, low: $0.low, high: $0.high, step: $0.step, years: $0.years) },
                                          modelText: CorePhrase.text(AgeSlidersText.model), shownLaterText: CorePhrase.text(AgeSlidersText.shownLater)))
        case "ageSliders.outcome":
            // {values: {component: value}}: the moved sliders only.
            var moved: [HealthspanEngine.Component: Double] = [:]
            for (k, v) in args["values"] as? [String: Any] ?? [:] {
                guard let c = HealthspanEngine.Component(rawValue: k), let v = v as? NSNumber else { return #"{"error":"args"}"# }
                moved[c] = v.doubleValue
            }
            guard let o = HealthspanSliders.outcome(x, moved: moved) else { return #"{"error":"args"}"# }
            return CoreRead.json(OutcomeWire(age: o.age, today: o.today, change: o.change, text: CorePhrase.text(AgeSlidersText.outcome(o)),
                                             changes: HealthspanEngine.Component.allCases.compactMap { c in
                o.values[c].map { v in
                    ChangeWire(component: c.rawValue, value: v, years: o.changes[c] ?? 0, goal: GoalWire(HealthspanSliders.lever(c, to: v, from: x, body: body)),
                               weightKg: c == .leanMass && HealthspanSliders.lever(c, to: v, from: x, body: body) != nil ? weight.flatMap { HealthspanSliders.weightKg(atLeanMass: v, from: x.leanMassPct ?? 0, weightKg: $0) } : nil)
                }
            }))
        case "ageSliders.way":
            // {wished, using: [component]}; all measures without `using`.
            guard let wished = number("wished") else { return #"{"error":"args"}"# }
            let answer = HealthspanSliders.way(to: wished, from: x, using: (args["using"] as? [String]).map { Set($0.compactMap(HealthspanEngine.Component.init(rawValue:))) }, body: body)
            var out = WayWire(state: "", text: CorePhrase.text(AgeSlidersText.answer(answer, wished: wished)), steps: [])
            switch answer {
            case .alreadyThere: out.state = "alreadyThere"
            case .nothingToGain: out.state = "nothingToGain"
            case .way(let w), .tooFar(let w):
                if case .way = answer { out.state = "way" } else { out.state = "tooFar" }
                out.weeks = w.weeks; out.age = w.age; out.studied = w.isStudied; out.shownLaterText = CorePhrase.text(AgeSlidersText.shownLater)
                out.steps = w.steps.map { s in
                    StepWire(component: s.component.rawValue, from: s.from, to: s.to, perWeek: s.perWeek, years: s.years,
                             text: CorePhrase.text(AgeSlidersText.step(s, weightKg: weight, imperial: args["imperial"] as? Bool ?? false)),
                             studied: s.pace.isStudied, paceText: CorePhrase.text(AgeSlidersText.pace(s.pace)), citation: s.pace.source?.citation, url: s.pace.source?.url,
                             goal: GoalWire(HealthspanSliders.lever(s.component, to: s.to, from: x, body: body)))
                }
            }
            return CoreRead.json(out)
        default:
            return #"{"error":"unknownOp"}"#
        }
    }
}
