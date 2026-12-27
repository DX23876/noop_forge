import Foundation

// HealthspanSliders.swift: "what if" for the AgeLess page. The wearer moves a measure and reads the age that would follow,
// and for an age they wish for, the fewest weeks of small steps that would lead there.
//
// Everything is priced by `HealthspanEngine.compute`, the page's own model, on the inputs of the page's own week. Without
// a moved slider the inputs go through untouched, so the number is exactly the one on the page. There is no second model
// and no other input: what the sober counter or any other page knows does not come in here.
//
// The age is counted at today's calendar age, for the sliders and for the way alike. The page averages most measures over
// 26 weeks (`HealthspanWindow.ageWindowDays`), so it shows a change in full only that much later (`shownAfterWeeks`).
//
// Analysis migration required: no. Nothing is stored.

public enum HealthspanSliders {
    public typealias Component = HealthspanEngine.Component
    public typealias Inputs = HealthspanEngine.Inputs

    // MARK: Sliders

    public struct Slider: Equatable, Sendable, Identifiable {
        public let component: Component
        /// Today's value, unrounded: stops lie `step` apart counted from it, so the slider can return to it.
        public let value: Double
        public let low: Double
        public let high: Double
        public let step: Double
        /// What the measure adds to the age today (negative: takes off).
        public let years: Double
        public var id: String { component.rawValue }

        /// The values the slider stops at, rising: today's, every `step` from it to either side, and the two ends.
        public var stops: [Double] {
            let down = Int((value - low) / step + 1e-9), up = Int((high - value) / step + 1e-9)
            var out = (-down...up).map { value + Double($0) * step }
            if let first = out.first, first - low > step * 1e-6 { out.insert(low, at: 0) }
            if let last = out.last, high - last > step * 1e-6 { out.append(high) }
            return out
        }
    }

    /// The ages a wearer can wish for: the half years below today's, nearest first, as far as fifteen years down.
    public static func wishes(below today: Double) -> [Double] {
        let first = (today * 2 - 1e-9).rounded(.down) / 2
        // Less than a tenth below today would read as the same number.
        let start = today - first < 0.1 ? first - 0.5 : first
        return (0..<30).map { start - Double($0) / 2 }.filter { $0 > 0 }
    }

    /// The limits of a slider, never leaving today's value out. What the wearer does can take any everyday value; what
    /// the body shows moves only as far as a person could plausibly change.
    /// ASSUMPTION: the ends are reasoned, not taken from a study.
    static func limits(_ c: Component, value v: Double) -> ClosedRange<Double> {
        let range: ClosedRange<Double>
        switch c {
        case .sleepDuration: range = 4...10
        case .sleepConsistency: range = 30...100
        case .dailySteps: range = 1_000...20_000
        case .zone13: range = 0...600
        case .zone45: range = 0...120
        case .strength: range = 0...180
        case .vo2max: range = max(15, v - 10)...max(15, min(85, v + 10))
        case .restingHR: range = max(38, v - 15)...max(38, min(100, v + 15))
        case .leanMass: range = max(50, v - 10)...max(50, min(95, v + 10))
        }
        return min(range.lowerBound, v)...max(range.upperBound, v)
    }

    static func step(_ c: Component) -> Double {
        switch c {
        case .sleepDuration: return 0.25
        case .sleepConsistency, .restingHR: return 1
        case .dailySteps: return 500
        case .zone13, .strength: return 10
        case .zone45: return 5
        case .vo2max, .leanMass: return 0.5
        }
    }

    /// One slider per measure the week has. A measure without a reading has none: there is nothing to start from.
    public static func sliders(_ inputs: Inputs) -> [Slider] {
        guard let now = HealthspanEngine.compute(inputs) else { return [] }
        return now.contributions.compactMap { c in
            c.value.map { v in
                let r = limits(c.component, value: v)
                return Slider(component: c.component, value: v, low: r.lowerBound, high: r.upperBound, step: step(c.component), years: c.years)
            }
        }
    }

    public struct Outcome: Equatable, Sendable {
        /// The age that would follow, and the page's age today.
        public let age: Double
        public let today: Double
        /// What each moved measure would change the age by.
        public let changes: [Component: Double]
        /// The values it was priced with, held at the sliders' limits.
        public let values: [Component: Double]
        public var change: Double { age - today }
    }

    /// The age with some measures moved. A measure the week does not have cannot be moved.
    public static func outcome(_ inputs: Inputs, moved: [Component: Double]) -> Outcome? {
        guard let now = HealthspanEngine.compute(inputs) else { return nil }
        var after = inputs, values: [Component: Double] = [:]
        for (c, v) in moved {
            guard let today = inputs.value(c), v.isFinite, v != today else { continue }
            let r = limits(c, value: today), held = min(r.upperBound, max(r.lowerBound, v))
            after.set(c, held)
            values[c] = held
        }
        guard let then = HealthspanEngine.compute(after) else { return nil }
        let before = Dictionary(uniqueKeysWithValues: now.contributions.map { ($0.component, $0.years) })
        let changes = then.contributions.filter { values[$0.component] != nil }.map { ($0.component, $0.years - (before[$0.component] ?? 0)) }
        return Outcome(age: then.healthspanAge, today: now.healthspanAge, changes: Dictionary(uniqueKeysWithValues: changes), values: values)
    }

    /// A moved measure as the lever the goal setup already takes (`AgeLessGoalLink.prefill`). Nil when it would make
    /// the wearer no younger: that is nothing to set a goal for. Lean mass needs `body`, and none is handed over whose
    /// weight would lie under `lowestBMI`.
    public static func lever(_ c: Component, to value: Double, from inputs: Inputs, body: Body? = nil) -> HealthspanEngine.Lever? {
        guard let today = inputs.value(c), let moved = outcome(inputs, moved: [c: value]), let held = moved.values[c], moved.change < 0 else { return nil }
        if c == .leanMass, held > leanestShare(today, body) ?? 0 { return nil }
        return HealthspanEngine.Lever(component: c, currentValue: today, newValue: held, years: moved.change)
    }

    // MARK: The way there

    public struct Study: Equatable, Sendable {
        public let citation: String
        public let url: String
    }

    /// How fast a measure can change. `study`: a trial reached at least this pace; otherwise the pace is estimated, and
    /// `source` may still say what a study found about how far it goes.
    public struct Pace: Equatable, Sendable {
        public let perWeek: Double
        /// The most the way counts on in all.
        public let most: Double
        public let isStudied: Bool
        public let source: Study?
    }

    /// Longest way offered. ASSUMPTION: a plan of more than a year is no plan.
    public static let longestWeeks = 52
    /// Weeks until the page's average holds nothing but the new values.
    public static let shownAfterWeeks = HealthspanWindow.ageWindowDays / 7

    /// The paces. The papers were read in their abstracts and in summaries, not in full.
    /// ASSUMPTION for every pace that is not `isStudied`, and for `most` where no source is named.
    static func pace(_ c: Component, value v: Double) -> Pace {
        switch c {
        case .sleepDuration:
            // Counselling took short sleepers from under 6.5 h to 1.2 h more within two weeks; here half an hour a week.
            return Pace(perWeek: 0.5, most: 1.2, isStudied: true,
                        source: Study(citation: "Tasali et al., JAMA Internal Medicine 2022", url: "https://pubmed.ncbi.nlm.nih.gov/35129580/")) // i18n: ignore citation, stays as published
        case .sleepConsistency: return Pace(perWeek: 2, most: 25, isStudied: false, source: nil)
        case .dailySteps:
            // Step counters brought about 2,500 steps a day more; the review gives no weekly pace.
            return Pace(perWeek: 500, most: 5_000, isStudied: false,
                        source: Study(citation: "Bravata et al., JAMA 2007", url: "https://pubmed.ncbi.nlm.nih.gov/18029834/")) // i18n: ignore citation, stays as published
        case .zone13: return Pace(perWeek: 15, most: 300, isStudied: false, source: nil)
        case .zone45: return Pace(perWeek: 5, most: 55, isStudied: false, source: nil)
        case .strength: return Pace(perWeek: 10, most: 60, isStudied: false, source: nil)
        case .vo2max:
            // Endurance training raised it by 4.9 against no training, in programmes from two weeks up; the pace spreads
            // that over twenty weeks.
            return Pace(perWeek: 0.25, most: 4.9, isStudied: false,
                        source: Study(citation: "Milanović et al., Sports Medicine 2015", url: "https://pubmed.ncbi.nlm.nih.gov/26243014/")) // i18n: ignore citation, stays as published
        case .restingHR:
            // Endurance training lowers it; how many beats a week the review does not say in its abstract.
            return Pace(perWeek: 0.25, most: 4, isStudied: false,
                        source: Study(citation: "Reimers et al., Journal of Clinical Medicine 2018", url: "https://pubmed.ncbi.nlm.nih.gov/30513777/")) // i18n: ignore citation, stays as published
        case .leanMass:
            // Athletes who lost 0.7 % of their weight a week with strength training kept, and gained, muscle. At half a
            // percent a week and with the muscle kept the share rises by this much.
            return Pace(perWeek: v * (1 / (1 - weightLossPerWeek) - 1), most: 8, isStudied: true,
                        source: Study(citation: "Garthe et al., International Journal of Sport Nutrition and Exercise Metabolism 2011", url: "https://pubmed.ncbi.nlm.nih.gov/21558571/")) // i18n: ignore citation, stays as published
        }
    }
    static let weightLossPerWeek = 0.005

    /// Where the page's curve of a measure stops giving, in the direction that helps; nil when there is nothing to gain
    /// or the only gain would be sleeping less.
    static func best(_ c: Component, from inputs: Inputs) -> Double? {
        guard let v = inputs.value(c), let now = outcome(inputs, moved: [:]) else { return nil }
        let r = limits(c, value: v), up = c != .restingHR
        let end = c == .sleepDuration ? 8 : up ? r.upperBound : r.lowerBound
        guard up ? end > v : end < v else { return nil }
        // Fine enough that the first point with the full gain is the end of the curve.
        let n = 400
        var best: (value: Double, age: Double) = (v, now.age)
        for i in 1...n {
            let x = v + (end - v) * Double(i) / Double(n)
            guard let age = outcome(inputs, moved: [c: x])?.age else { continue }
            if age < best.age - 1e-9 { best = (x, age) }
        }
        return best.value == v ? nil : best.value
    }

    public struct Step: Equatable, Sendable, Identifiable {
        public let component: Component
        public let from: Double
        public let to: Double
        /// Signed: a resting heart rate goes down.
        public let perWeek: Double
        /// What the whole change of this measure would take off.
        public let years: Double
        public let pace: Pace
        public var id: String { component.rawValue }
    }

    public struct Way: Equatable, Sendable {
        /// Weeks until the last step is taken.
        public let weeks: Int
        public let steps: [Step]
        /// The age that would follow, the same number the sliders give for the steps' ends.
        public let age: Double
        /// Every step rests on a study.
        public var isStudied: Bool { steps.allSatisfy(\.pace.isStudied) }
    }

    public enum Answer: Equatable, Sendable {
        /// The wish is not younger than the page says today.
        case alreadyThere(today: Double)
        case way(Way)
        /// A year of these steps would not reach it: the way to the nearest age.
        case tooFar(Way)
        /// Nothing the wearer chose would take anything off, or the measures are missing.
        case nothingToGain
    }

    /// The fewest weeks to `wished`, moving the measures in `using` (all of them without a choice) side by side. Among
    /// the ways that take that long, the one with the fewest measures, and no further than the wish asks for.
    /// Losing fat is a step only with `body`, and never below `lowestBMI` at the end of the way.
    public static func way(to wished: Double, from inputs: Inputs, using chosen: Set<Component>? = nil, body: Body? = nil) -> Answer {
        guard wished.isFinite, let now = HealthspanEngine.compute(inputs) else { return .nothingToGain }
        if wished >= now.healthspanAge { return .alreadyThere(today: now.healthspanAge) }
        struct Reach { let c: Component; let from: Double; let by: Double; let pace: Pace }
        let reaches = Component.allCases.filter { chosen?.contains($0) ?? true }.compactMap { c -> Reach? in
            guard let v = inputs.value(c), var end = best(c, from: inputs) else { return nil }
            if c == .leanMass {
                guard let leanest = leanestShare(v, body), leanest > v else { return nil }
                end = min(end, leanest)
            }
            let p = pace(c, value: v), by = min(abs(end - v), p.most)
            return Reach(c: c, from: v, by: end > v ? by : -by, pace: p)
        }
        func values(_ list: [Reach], _ weeks: Int, _ share: Double = 1) -> [Component: Double] {
            Dictionary(uniqueKeysWithValues: list.map { r in
                let far = min(abs(r.by), r.pace.perWeek * Double(weeks)) * share
                return (r.c, r.from + (r.by < 0 ? -far : far))
            })
        }
        func age(_ list: [Reach], _ weeks: Int, _ share: Double = 1) -> Double {
            outcome(inputs, moved: values(list, weeks, share))?.age ?? now.healthspanAge
        }
        guard age(reaches, longestWeeks) < now.healthspanAge - 1e-9 else { return .nothingToGain }
        let reachable = age(reaches, longestWeeks), goal = max(wished, reachable)
        guard let weeks = (1...longestWeeks).first(where: { age(reaches, $0) <= goal + 1e-9 }) else { return .nothingToGain }

        // Leave out what is not needed for it, the smallest help first.
        func years(_ r: Reach) -> Double { age([r], weeks) - now.healthspanAge }
        var kept = reaches
        for r in reaches.sorted(by: { (years($0), $0.c.rawValue) > (years($1), $1.c.rawValue) }) {
            let rest = kept.filter { $0.c != r.c }
            if !rest.isEmpty, age(rest, weeks) <= goal + 1e-9 { kept = rest }
        }
        // And no further than asked for.
        var low = 0.0, high = 1.0
        for _ in 0..<50 {
            let mid = (low + high) / 2
            if age(kept, weeks, mid) <= goal { high = mid } else { low = mid }
        }
        let ends = values(kept, weeks, high), out = outcome(inputs, moved: ends)
        let steps = kept.compactMap { r -> Step? in
            guard let to = ends[r.c], to != r.from else { return nil }
            return Step(component: r.c, from: r.from, to: to, perWeek: (to - r.from) / Double(weeks), years: out?.changes[r.c] ?? 0, pace: r.pace)
        }
        let way = Way(weeks: weeks, steps: steps.sorted { ($0.years, $0.id) < ($1.years, $1.id) }, age: out?.age ?? now.healthspanAge)
        return wished < reachable - 1e-9 ? .tooFar(way) : .way(way)
    }

    // MARK: Weight

    public struct Body: Equatable, Sendable {
        public let weightKg: Double
        public let heightCm: Double
        /// Nil for a weight or a height no adult has: then nothing is known.
        public init?(weightKg: Double?, heightCm: Double?) {
            guard let weightKg, let heightCm, (25...400).contains(weightKg), (120...250).contains(heightCm) else { return nil }
            self.weightKg = weightKg; self.heightCm = heightCm
        }
    }

    /// Below a body mass index of 18.5 adults count as underweight (WHO), and nothing here leads there. Lean mass rises
    /// in this model by losing fat, so somebody light would otherwise be told to lose more.
    public static let lowestBMI = 18.5

    /// The highest share of lean mass a way may lead to: the one at the lowest weight that is not underweight. It can lie
    /// under today's. Nil without a body.
    static func leanestShare(_ today: Double, _ body: Body?) -> Double? {
        body.map { b in today * b.weightKg / (lowestBMI * (b.heightCm / 100) * (b.heightCm / 100)) }
    }

    /// The body weight that goes with a share of lean mass when the muscle stays: what changes is the fat.
    public static func weightKg(atLeanMass share: Double, from today: Double, weightKg: Double) -> Double? {
        guard share > 0, today > 0, weightKg > 0 else { return nil }
        return weightKg * today / share
    }
}
