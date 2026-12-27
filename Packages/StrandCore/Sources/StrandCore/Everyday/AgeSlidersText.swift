// i18n: data (catalogue phrases; English and German stand in docs/fork/handoff/core-everyday-strings.md until the catalogue has them)
import Foundation
import StrandAnalytics

/// The words of the sliders on the AgeLess page and of the way to a wished age. Always "would be": it is what the model
/// says for other values, not a promise.
public enum AgeSlidersText {
    public static let title = CatalogPhrase("ageSliders.title", "What if?")
    public static let notReady = CatalogPhrase("ageSliders.notReady", "The sliders need an AgeLess age first.")
    public static let shownLater = CatalogPhrase("ageSliders.shownLater", "AgeLess averages about half a year, so the page would show the full change only about %lld weeks after that.", [.int(HealthspanSliders.shownAfterWeeks)])
    public static let model = CatalogPhrase("ageSliders.model", "This is a calculation from studies of large groups. It cannot say what would happen to you, and it counts at your age today.")

    /// "38.4" in the phone's own way of writing numbers is the host's; the phrase carries the number.
    public static func outcome(_ o: HealthspanSliders.Outcome) -> CatalogPhrase {
        let years = (o.change * 10).rounded() / 10
        if o.values.isEmpty { return CatalogPhrase("ageSliders.today", "Today your AgeLess age is %.1f.", [.double(o.age)]) }
        if years == 0 { return CatalogPhrase("ageSliders.same", "With these values your AgeLess age would be %.1f, about the same as today.", [.double(o.age)]) }
        return years < 0
            ? CatalogPhrase("ageSliders.younger", "With these values your AgeLess age would be %.1f, %.1f years younger than today.", [.double(o.age), .double(-years)])
            : CatalogPhrase("ageSliders.older", "With these values your AgeLess age would be %.1f, %.1f years older than today.", [.double(o.age), .double(years)])
    }

    public static func answer(_ a: HealthspanSliders.Answer, wished: Double) -> CatalogPhrase {
        switch a {
        case .alreadyThere(let today): return CatalogPhrase("ageSliders.alreadyThere", "Your AgeLess age is already %.1f.", [.double(today)])
        case .way(let w):
            return w.weeks == 1 ? CatalogPhrase("ageSliders.wayOne", "With every one of these steps you would reach an AgeLess age of %.1f in one week at the earliest. It lasts as long as you keep them up.", [.double(wished)])
                : CatalogPhrase("ageSliders.way", "With every one of these steps you would reach an AgeLess age of %.1f in %lld weeks at the earliest. It lasts as long as you keep them up.", [.double(wished), .int(w.weeks)])
        case .tooFar(let w):
            return w.weeks == 1 ? CatalogPhrase("ageSliders.tooFarOne", "%.1f is further than a year of these steps would lead. The nearest would be %.1f, after about one week.", [.double(wished), .double(w.age)])
                : CatalogPhrase("ageSliders.tooFar", "%.1f is further than a year of these steps would lead. The nearest would be %.1f, after about %lld weeks.", [.double(wished), .double(w.age), .int(w.weeks)])
        case .nothingToGain: return CatalogPhrase("ageSliders.nothing", "These measures would not make your AgeLess age any younger.")
        }
    }

    /// The weekly step in words. Rounded so it can be done: minutes and points whole, steps to fifty. Lean mass is said as
    /// fat lost in the wearer's unit, or as a share without a weight.
    public static func step(_ s: HealthspanSliders.Step, weightKg: Double?, imperial: Bool) -> CatalogPhrase {
        let by = abs(s.perWeek)
        func whole(_ v: Double, _ unit: Double = 1) -> Int { Int(max(unit, (v / unit).rounded() * unit)) }
        switch s.component {
        case .sleepDuration: return CatalogPhrase("ageSliders.step.sleep", "Each week, %lld minutes more sleep a night than the week before", [.int(whole(by * 60))])
        case .sleepConsistency: return CatalogPhrase("ageSliders.step.regular", "Each week, go to bed and get up a little closer to the same times (%.1f points more regular)", [.double(max(0.1, by))])
        case .dailySteps: return CatalogPhrase("ageSliders.step.steps", "Each week, about %lld steps a day more than the week before", [.int(whole(by, 50))])
        case .zone13: return CatalogPhrase("ageSliders.step.moderate", "Each week, %lld minutes more of moderate activity than the week before", [.int(whole(by))])
        case .zone45: return CatalogPhrase("ageSliders.step.vigorous", "Each week, %lld minutes more of vigorous activity than the week before", [.int(whole(by))])
        case .strength: return CatalogPhrase("ageSliders.step.strength", "Each week, %lld minutes more of strength training than the week before", [.int(whole(by))])
        case .vo2max: return CatalogPhrase("ageSliders.step.vo2max", "Regular endurance training: VO₂max about %.1f higher each month", [.double(max(0.1, by * 30.44 / 7))])
        case .restingHR: return CatalogPhrase("ageSliders.step.pulse", "Regular endurance training: sleeping heart rate about %.1f beats lower each month", [.double(max(0.1, by * 30.44 / 7))])
        case .leanMass:
            guard let weightKg, let after = HealthspanSliders.weightKg(atLeanMass: s.from + by, from: s.from, weightKg: weightKg) else {
                return CatalogPhrase("ageSliders.step.lean", "Lean mass %.1f points higher each month: lose fat slowly and keep strength training", [.double(max(0.1, by * 30.44 / 7))])
            }
            let kg = weightKg - after
            return imperial ? CatalogPhrase("ageSliders.step.fatLb", "About %.1f lb less body fat each week, with strength training so the muscle stays", [.double(max(0.1, kg * 2.204_622_621_8))])
                : CatalogPhrase("ageSliders.step.fatKg", "About %.1f kg less body fat each week, with strength training so the muscle stays", [.double(max(0.1, kg))])
        }
    }

    /// The body weight that goes with a moved share of lean mass (`HealthspanSliders.weightKg`), in the wearer's unit.
    public static func weight(_ kg: Double, imperial: Bool) -> CatalogPhrase {
        imperial ? CatalogPhrase("ageSliders.weightLb", "With your muscle kept, that would be a body weight of about %.0f lb", [.double(kg * 2.204_622_621_8)])
            : CatalogPhrase("ageSliders.weightKg", "With your muscle kept, that would be a body weight of about %.0f kg", [.double(kg)])
    }

    public static func pace(_ p: HealthspanSliders.Pace) -> CatalogPhrase {
        p.isStudied ? CatalogPhrase("ageSliders.studied", "A study reached this pace") : CatalogPhrase("ageSliders.estimated", "This pace is an estimate")
    }
}
