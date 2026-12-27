// i18n: data (catalogue phrases; English and German stand in docs/fork/handoff/core-running-strings.md until the catalogue has them)
import Foundation
import StrandTraining

/// The words of the test week for strength (`StrengthTestWeek`), for both phones.
///
/// Analysis migration required: no. Words only.
public enum StrengthTestText {
    public static let title = CatalogPhrase("strengthTest.title", "Find your weights")
    public static let pitch = CatalogPhrase("strengthTest.pitch", "A week that finds the weights you can start with. You begin light and go up a little each set. Nobody has to give everything.")
    public static let safety = CatalogPhrase("strengthTest.safety", "Do you have pain, a heart problem or high blood pressure, or are you pregnant? Then ask a doctor before you start. Stop an exercise as soon as it hurts.")
    public static let beginner = CatalogPhrase("strengthTest.beginner", "New to this? Learn each movement with little weight first and have somebody show it to you.")
    public static let breathe = CatalogPhrase("strengthTest.breathe", "Breathe out as you lift, do not hold your breath.")
    public static let question = CatalogPhrase("strengthTest.question", "How many more could you have done?")
    public static let hurts = CatalogPhrase("strengthTest.hurts", "It hurts")
    public static let first = CatalogPhrase("strengthTest.first", "Start with this or anything else that feels light.")
    public static let done = CatalogPhrase("strengthTest.done", "That is enough for this exercise.")
    public static let pain = CatalogPhrase("strengthTest.pain", "Stopped because it hurt. There is no weight for this exercise. If the pain stays, have it looked at.")
    public static let confirm = CatalogPhrase("strengthTest.confirm", "Use these weights")
    public static let estimate = CatalogPhrase("strengthTest.estimate", "These are starting weights on the careful side, no maximum. Change any of them.")

    public static func left(_ l: StrengthTestWeek.Left) -> CatalogPhrase {
        switch l {
        case .none: return CatalogPhrase("strengthTest.left.none", "None")
        case .one: return CatalogPhrase("strengthTest.left.one", "One")
        case .twoOrThree: return CatalogPhrase("strengthTest.left.twoOrThree", "Two or three")
        case .fourOrFive: return CatalogPhrase("strengthTest.left.fourOrFive", "Four or five")
        case .more: return CatalogPhrase("strengthTest.left.more", "Many more")
        }
    }

    /// `weight` as the phone writes it, "42.5 kg" or "95 lb".
    public static func set(_ weight: String, reps: Int, number: Int) -> CatalogPhrase {
        CatalogPhrase("strengthTest.set", "Set %lld: %lld times with %@", [.int(number), .int(reps), .text(weight)])
    }
    public static func suggestion(_ s: StrengthTestWeek.Suggestion, weight: String) -> CatalogPhrase {
        if s.tooHeavy { return CatalogPhrase("strengthTest.suggestion.tooHeavy", "%@ is still too much for %lld times. Do fewer or take an easier exercise.", [.text(weight), .int(s.reps)]) }
        if s.atLeast { return CatalogPhrase("strengthTest.suggestion.atLeast", "%@ for %lld times. It was still very easy, so go up soon.", [.text(weight), .int(s.reps)]) }
        return CatalogPhrase("strengthTest.suggestion", "%@ for %lld times", [.text(weight), .int(s.reps)])
    }
    public static func next(day: String) -> CatalogPhrase { CatalogPhrase("strengthTest.next", "That is all for today. It goes on on %@.", [.text(day)]) }
    /// Why there is nothing to lift today although a day is open.
    public static func waits(_ w: StrengthTestWeek.Wait) -> CatalogPhrase {
        switch w {
        case .limits: return CatalogPhrase("strengthTest.waits.limits", "Not now. Your test week waits until heavier weights are all right again.")
        case .paused: return CatalogPhrase("strengthTest.waits.paused", "Your training is paused, and your test week with it. The open day stays open.")
        case .rest: return CatalogPhrase("strengthTest.waits.rest", "Today is for resting. The open day stays open.")
        }
    }
    /// The line of the running week while a day is open.
    public static func today(_ exercises: Int) -> CatalogPhrase {
        exercises == 1 ? CatalogPhrase("strengthTest.today.one", "One exercise is open today.") : CatalogPhrase("strengthTest.today", "%lld exercises are open today.", [.int(exercises)])
    }
    public static let days = CatalogPhrase("strengthTest.days", "Choose two to four days. About an hour each is enough.")
    /// How many days the week takes, and the line under a button that waits for them.
    public static let dayCount = 2...4
    public static let tooFewDays = CatalogPhrase("strengthTest.days.tooFew", "Choose at least two days to start.")
    public static let tooManyDays = CatalogPhrase("strengthTest.days.tooMany", "Choose four days at most to start.")
    /// Why the week cannot start with `days` chosen, or nil when it can.
    public static func missing(days: Int) -> CatalogPhrase? {
        days < dayCount.lowerBound ? tooFewDays : days > dayCount.upperBound ? tooManyDays : nil
    }
    public static let begin = CatalogPhrase("strengthTest.begin", "Start the test week")
    public static func perSide(_ plates: String) -> CatalogPhrase { CatalogPhrase("strengthTest.perSide", "On each side: %@", [.text(plates)]) }
    public static let bar = CatalogPhrase("strengthTest.bar", "Only the bar, no plates")
    public static let weights = CatalogPhrase("strengthTest.weights", "Your weights")
    public static let inPlan = CatalogPhrase("strengthTest.inPlan", "These weights are in your plan now.")
    public static let kept = CatalogPhrase("strengthTest.kept", "These weights are noted. Your sets are saved as workouts, so your next plan starts from them.")
    public static let end = CatalogPhrase("strengthTest.end", "End the test week")
    public static let endAsk = CatalogPhrase("strengthTest.endAsk", "End the test week? Your sets stay. Weights you have not taken over are not kept.")

    /// Why the week could not start or a set could not be kept.
    public static func refusal(_ code: String) -> CatalogPhrase? {
        switch code {
        case "blocked", "waits": return waits(.limits)
        case "days": return days
        case "planned": return CatalogPhrase("strengthTest.refusal.planned", "Your plan already has strength on one of these days. Choose others.")
        case "nothing": return CatalogPhrase("strengthTest.refusal.nothing", "There is no exercise here that needs a weight. Choose another place.")
        default: return nil
        }
    }
    public static let finished = CatalogPhrase("strengthTest.finished", "You are through. Look at your weights and take them over.")
}
