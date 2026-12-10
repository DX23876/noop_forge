import Foundation
import StrandAnalytics
import StrandTraining

// MARK: - Training Studio: what a plan does to AgeLess
//
// AgeLess adds up per measure (`HealthspanEngine.compute`), so what a plan changes depends only on the three training
// measures, before and after: minutes at 40 to 80 % of the heart-rate reserve, minutes at 80 % and above, and strength
// minutes a week. Sleep, steps, fitness and resting pulse stay as they are. The plan's usual week is the mean over all
// its weeks, its steps priced by the same heart-rate mapping the forecast uses (`PlanSimulation.timedSteps`). The
// start is the wearer's own newest AgeLess week when there is one, else the engine's own targets for the age: people
// who already do the recommended amount, which is deliberately modest (round-2 plan C.P2.1). The wearer's own fixed
// sessions (a club training, a match) count on the plan's side too, since the measured start counts them: a steady one
// as moderate minutes, a hard or key one with a quarter of its minutes hard (`fixedHardShare`; agent decision, owner
// checks), so a footballer's plan is not read as less training than today only because the plan does not price
// football.
//
// Analysis migration required: no. Computed when read, nothing stored.

public enum StudioAgeLess {
    /// Where the start values come from.
    public enum Level: String, Sendable { case measured, typical }

    /// Minutes a week in the three training measures.
    public struct Dose: Equatable, Sendable {
        public var zone13: Double
        public var zone45: Double
        public var strength: Double
        public init(zone13: Double, zone45: Double, strength: Double) {
            self.zone13 = zone13; self.zone45 = zone45; self.strength = strength
        }
    }

    public struct Gain: Equatable, Sendable {
        /// Years, one decimal, negative younger.
        public var years: Double
        public var level: Level
        public var before: Dose
        public var after: Dose
        /// Under a tenth of a year either way.
        public var isAboutTheSame: Bool { abs(years) < 0.1 }
    }

    /// Share of a hard or key fixed session's minutes counted as hard: team sports spend roughly a fifth to a third of
    /// a match above 85 % of maximal heart rate (Stølen 2005), the rest moderate.
    public static let fixedHardShare = 0.25

    /// The plan's usual week. A race day is left out; the wearer's fixed sessions count by their effort
    /// (`fixedHardShare`); mobility and rest count nothing.
    public static func dose(plan: StudioPlan, profile: AthleteProfile) -> Dose {
        guard plan.totalWeeks > 0 else { return Dose(zone13: 0, zone45: 0, strength: 0) }
        let hr = PlanSimulation.HeartRates(profile)
        var total = Dose(zone13: 0, zone45: 0, strength: 0)
        for index in 0..<plan.totalWeeks {
            for session in plan.week(index) where !session.isRace {
                switch session.content {
                case .strength: total.strength += Double(session.minutes)
                case .endurance:
                    for step in PlanSimulation.timedSteps(session, profile: profile) {
                        let percent = hr.reserveShare(step.heartRate) * 100
                        if percent >= HealthspanEngine.zone4LowerPctHRR { total.zone45 += step.minutes }
                        else if percent >= HealthspanEngine.zone1LowerPctHRR { total.zone13 += step.minutes }
                    }
                case .fixed:
                    let hard = session.effort.isHard || session.isKey ? fixedHardShare : 0
                    total.zone45 += Double(session.minutes) * hard
                    total.zone13 += Double(session.minutes) * (1 - hard)
                case .mobility, .rest: break
                }
            }
        }
        let weeks = Double(plan.totalWeeks)
        return Dose(zone13: total.zone13 / weeks, zone45: total.zone45 / weeks, strength: total.strength / weeks)
    }

    /// The start for a wearer without an AgeLess of their own: the engine's targets for the age.
    public static func typicalStart(age: Double, sex: HealthspanEngine.Sex) -> HealthspanEngine.Inputs {
        HealthspanEngine.Inputs(age: age, sex: sex,
                                zone13MinPerWeek: HealthspanEngine.target(.zone13, age: age, sex: sex),
                                zone45MinPerWeek: HealthspanEngine.target(.zone45, age: age, sex: sex),
                                strengthMinPerWeek: HealthspanEngine.target(.strength, age: age, sex: sex))
    }

    /// What the plan's usual week, held for good, would change AgeLess by. `measured` is the wearer's newest AgeLess
    /// week; a training measure it lacks starts from its target. Nil without an age.
    public static func gain(plan: StudioPlan, profile: AthleteProfile, measured: HealthspanEngine.Inputs?,
                            age: Double, sex: HealthspanEngine.Sex) -> Gain? {
        guard age > 0 else { return nil }
        let typical = typicalStart(age: age, sex: sex)
        var start = measured ?? typical
        start.age = age; start.sex = sex
        for c in [HealthspanEngine.Component.zone13, .zone45, .strength] where start.value(c) == nil {
            start.set(c, typical.value(c))
        }
        let before = Dose(zone13: start.zone13MinPerWeek ?? 0, zone45: start.zone45MinPerWeek ?? 0,
                          strength: start.strengthMinPerWeek ?? 0)
        let after = dose(plan: plan, profile: profile)
        guard let years = HealthspanEngine.years(changing: [.zone13: after.zone13, .zone45: after.zone45,
                                                            .strength: after.strength], from: start)
        else { return nil }
        return Gain(years: (years * 10).rounded() / 10, level: measured == nil ? .typical : .measured,
                    before: before, after: after)
    }
}
