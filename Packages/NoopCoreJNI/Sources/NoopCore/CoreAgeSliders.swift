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
        var name: String
        var value: Double, low: Double, high: Double, step: Double, years: Double
        /// The values the slider stops at with their words, so a drag needs no question for each.
        var stops: [Stop]
        var now: Int
    }
    struct Stop: Encodable { var value: Double; var text: String }
    struct ReadWire: Encodable { var title: String; var day: String; var today: Double; var wishes: [Double]; var sliders: [SliderWire]; var modelText: String; var shownLaterText: String }
    /// `lever` is the page's own next step (`CoreAgeLess.Lever`): there only when the value makes the age younger.
    struct ChangeWire: Encodable { var component: String; var value: Double; var years: Double; var lever: CoreAgeLess.Lever?; var weightKg: Double?; var weightText: String? }
    struct OutcomeWire: Encodable { var age: Double; var today: Double; var change: Double; var text: String; var changes: [ChangeWire] }
    struct StepWire: Encodable {
        var component: String, name: String, fromText: String, toText: String, from: Double, to: Double, perWeek: Double, years: Double, text: String
        var studied: Bool, paceText: String, citation: String?, url: String?, lever: CoreAgeLess.Lever?
    }
    struct WayWire: Encodable { var state: String; var text: String; var weeks: Int?; var age: Double?; var steps: [StepWire]; var studied: Bool?; var shownLaterText: String? }

    static func run(_ op: String, _ args: [String: Any], reader: StoreReader) async -> String {
        func number(_ k: String) -> Double? { (args[k] as? NSNumber)?.doubleValue }
        let age = ExactAge.years(dateOfBirthMillis: number("dobMillis"), fallback: number("age") ?? 0)
        let now = Date(timeIntervalSince1970: TimeInterval(CoreClock(args).now))
        // Without a sex the AgeLess page shows no age, so there is none to start from here either.
        guard age > 0, let sex = HealthspanEngine.Sex(profileValue: args["sex"] as? String ?? ""), let week = await HealthspanSnapshot.latestWeek(repo: CoreAgeLess.Reader(reader: reader, now: now), age: age, sex: sex) else {
            return CoreRead.json(["error": "noAge", "text": CorePhrase.text(AgeSlidersText.notReady)] as [String: String])
        }
        let x = week.inputs, body = HealthspanSliders.Body(weightKg: number("weightKg"), heightCm: number("heightCm")), weight = body?.weightKg
        let imperial = args["imperial"] as? Bool ?? false, goals = await CoreAgeLess.openGoals(reader)
        switch op {
        case "ageSliders.read":
            return CoreRead.json(ReadWire(title: CorePhrase.text(AgeSlidersText.title), day: week.day, today: week.result.healthspanAge, wishes: HealthspanSliders.wishes(below: week.result.healthspanAge),
                                          sliders: HealthspanSliders.sliders(x).map { s in
                                              SliderWire(component: s.component.rawValue, name: HealthspanComponentText.name(s.component), value: s.value, low: s.low, high: s.high,
                                                         step: s.step, years: s.years, stops: s.stops.map { Stop(value: $0, text: HealthspanText.value(s.component, $0)) },
                                                         now: s.stops.firstIndex(of: s.value) ?? 0)
                                          },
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
                    let lever = HealthspanSliders.lever(c, to: v, from: x, body: body)
                    let kg = c == .leanMass && lever != nil ? weight.flatMap { HealthspanSliders.weightKg(atLeanMass: v, from: x.leanMassPct ?? 0, weightKg: $0) } : nil
                    return ChangeWire(component: c.rawValue, value: v, years: o.changes[c] ?? 0, lever: lever.map { CoreAgeLess.lever($0, goals: goals) }, weightKg: kg,
                                      weightText: kg.map { CorePhrase.text(AgeSlidersText.weight($0, imperial: imperial)) })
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
                    StepWire(component: s.component.rawValue, name: HealthspanComponentText.name(s.component), fromText: HealthspanText.value(s.component, s.from),
                             toText: HealthspanText.value(s.component, s.to), from: s.from, to: s.to, perWeek: s.perWeek, years: s.years,
                             text: CorePhrase.text(AgeSlidersText.step(s, weightKg: weight, imperial: imperial)),
                             studied: s.pace.isStudied, paceText: CorePhrase.text(AgeSlidersText.pace(s.pace)), citation: s.pace.source?.citation, url: s.pace.source?.url,
                             lever: HealthspanSliders.lever(s.component, to: s.to, from: x, body: body).map { CoreAgeLess.lever($0, goals: goals) })
                }
            }
            return CoreRead.json(out)
        default:
            return #"{"error":"unknownOp"}"#
        }
    }
}
