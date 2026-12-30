// i18n: data (catalogue phrases; the translations travel with the package's text file until the catalogue has them)
import Foundation
import StrandTraining

/// The words of the record day, for both phones. "Possible" and "in reach", never "you will".
///
/// `distance` and `weight` arrive written out in the app's language and the wearer's unit; `weekday` is a day's name.
///
/// Analysis migration required: no. Words only.
public enum RecordDayText {
    public static let title = CatalogPhrase("recordDay.title", "Record day")
    public static let subtitle = CatalogPhrase("recordDay.subtitle", "A new best when your body is ready for it")
    public static let start = CatalogPhrase("recordDay.start", "Try it")
    public static let notToday = CatalogPhrase("recordDay.notToday", "Not today")
    public static let whenTitle = CatalogPhrase("recordDay.whenTitle", "When it comes")
    public static let when = CatalogPhrase("recordDay.when", "Rarely. You slept well, nothing hard is in your legs and your last sessions point to a new best. Then it shows on Today.")
    public static let care = CatalogPhrase("recordDay.care", "Stop as soon as it does not feel right. There will be another day for it.")
    public static let careLift = CatalogPhrase("recordDay.careLift", "Use safety bars or have somebody beside you. Stop when your form goes.")

    /// "5 km under 25:00", "7 × 80 kg", "12 repetitions".
    public static func goal(_ g: RecordGoal, distance: String, weight: String) -> CatalogPhrase {
        switch g {
        case .run(_, let under): return CatalogPhrase("recordDay.goal.run", "%@ under %@", [.text(distance), .text(RunningText.clock(under))])
        case .lift(_, _, let reps): return CatalogPhrase("recordDay.goal.lift", "%lld × %@", [.int(reps), .text(weight)])
        case .bodyweight(_, let reps): return CatalogPhrase("recordDay.goal.reps", "%lld repetitions", [.int(reps)])
        }
    }

    /// The words above the large figure of the goal.
    public static func under(_ distance: String) -> CatalogPhrase { CatalogPhrase("recordDay.under", "%@ under", [.text(distance)]) }
    public static let today = CatalogPhrase("recordDay.today", "Possible today")
    public static let repsToday = CatalogPhrase("recordDay.repsToday", "Repetitions in one go")

    public static func chance(_ c: RecordCall.Chance) -> CatalogPhrase {
        switch c {
        case .even: return CatalogPhrase("recordDay.chance.even", "Possible today. It could go either way.")
        case .good: return CatalogPhrase("recordDay.chance.good", "This is in reach today.")
        case .strong: return CatalogPhrase("recordDay.chance.strong", "This is well in reach today.")
        }
    }

    public static func why(_ w: RecordCall.Why, weekday: String?) -> CatalogPhrase {
        switch w {
        case .recentRun:
            return weekday.map { CatalogPhrase("recordDay.why.runOn", "Your hard run on %@ points to it.", [.text($0)]) }
                ?? CatalogPhrase("recordDay.why.runs", "Your hard runs of the last weeks point to it.")
        case .recentSet:
            return weekday.map { CatalogPhrase("recordDay.why.setsOn", "Your sets on %@ point to it.", [.text($0)]) }
                ?? CatalogPhrase("recordDay.why.sets", "Your last sets point to it.")
        case .coolAir: return CatalogPhrase("recordDay.why.cool", "The air is cool enough to run fast.")
        case .rested: return CatalogPhrase("recordDay.why.rested", "You slept well and are rested.")
        case .freshLegs: return CatalogPhrase("recordDay.why.fresh", "Your last hard session was some days ago.")
        }
    }

    /// Repetitions of a best or a result; nil for a run, whose time is `RunningText.clock`.
    public static func reps(_ v: Double, of g: RecordGoal) -> CatalogPhrase? {
        g.isRun ? nil : CatalogPhrase("recordDay.goal.reps", "%lld repetitions", [.int(Int(v))])
    }
    public static func best(_ value: String) -> CatalogPhrase { CatalogPhrase("recordDay.best", "Your best so far: %@", [.text(value)]) }

    /// The headline and the line under it once somebody tried.
    public static func outcome(_ c: RecordCall, value: String) -> (head: CatalogPhrase, line: CatalogPhrase)? {
        switch c.outcome {
        case .reached: return (CatalogPhrase("recordDay.out.reached", "New best: %@", [.text(value)]), CatalogPhrase("recordDay.out.reachedLine", "You earned this one. Take it easy tomorrow."))
        case .close: return (CatalogPhrase("recordDay.out.close", "So close: %@", [.text(value)]), CatalogPhrase("recordDay.out.closeLine", "A strong attempt. One more good night can be the difference."))
        case .notToday: return (CatalogPhrase("recordDay.out.not", "Not this time: %@", [.text(value)]), CatalogPhrase("recordDay.out.notLine", "That happens to everybody. The training counts all the same."))
        case .notTried, nil: return nil
        }
    }

    public static func quiet(_ q: RecordDay.Quiet) -> CatalogPhrase {
        switch q {
        case .stop: return CatalogPhrase("recordDay.quiet.stop", "No record today. Have the warning sign looked at first.")
        case .unwell: return CatalogPhrase("recordDay.quiet.unwell", "No record today. Get well first.")
        case .held: return CatalogPhrase("recordDay.quiet.held", "Records are not suggested to you at the moment, because of what you told us about your health.")
        case .waiting: return CatalogPhrase("recordDay.quiet.waiting", "Once your night is read you will see whether a record is in reach.")
        case .trained: return CatalogPhrase("recordDay.quiet.trained", "You trained today. A record needs fresh legs.")
        case .tired: return CatalogPhrase("recordDay.quiet.tired", "Not today. Your night or your body asks for less.")
        case .loaded: return CatalogPhrase("recordDay.quiet.loaded", "Not today. You did a lot lately and need the rest first.")
        case .lighter: return CatalogPhrase("recordDay.quiet.lighter", "Not today. You are in an easier week.")
        case .planEasy: return CatalogPhrase("recordDay.quiet.planEasy", "Not today. Your plan has an easy day or a rest day.")
        case .raceClose: return CatalogPhrase("recordDay.quiet.raceClose", "Not now. Your race is close, so save it for then.")
        case .recentHard: return CatalogPhrase("recordDay.quiet.recentHard", "Not today. Your last hard session is too fresh.")
        case .recentCall: return CatalogPhrase("recordDay.quiet.recentCall", "There was a record day not long ago. The next one needs some weeks of training.")
        case .noData: return CatalogPhrase("recordDay.quiet.noData", "This needs some weeks of your runs or your strength training first.")
        case .notClose: return CatalogPhrase("recordDay.quiet.notClose", "You are rested, but your last sessions do not point to a new best yet.")
        }
    }

    // MARK: While it runs

    public enum Live {
        public static let warmUp = CatalogPhrase("recordDay.live.warmUp", "Warm up first, about ten minutes easy. Then tap to start the record.")
        public static let begin = CatalogPhrase("recordDay.live.begin", "Start the record now")
        public static let again = CatalogPhrase("recordDay.live.again", "Start again")
        public static let stop = CatalogPhrase("recordDay.live.stop", "Leave it for today")
        public static let finished = CatalogPhrase("recordDay.live.finished", "You ran the distance. Slow down and walk a little.")
        public static let finishedNote = CatalogPhrase("recordDay.live.finishedNote", "Your exact time is worked out once you save the workout.")
        public static let even = CatalogPhrase("recordDay.live.even", "Right on pace")
        public static let gone = CatalogPhrase("recordDay.live.gone", "Not this time. Run home easy, it still counts as training.")
        public static let noRoute = CatalogPhrase("recordDay.live.noRoute", "A record needs your route. Allow the location, or your time cannot be measured.")
        public static func ahead(_ s: Double) -> CatalogPhrase {
            let n = Int(abs(s).rounded())
            if n < 2 { return even }
            return s > 0 ? CatalogPhrase("recordDay.live.ahead", "%lld seconds ahead", [.int(n)]) : CatalogPhrase("recordDay.live.behind", "%lld seconds behind", [.int(n)])
        }
        /// `pace` is `RunningText.pace`.
        public static func hold(_ pace: String) -> CatalogPhrase { CatalogPhrase("recordDay.live.hold", "Hold %@", [.text(pace)]) }
        public static func rest(_ pace: String) -> CatalogPhrase { CatalogPhrase("recordDay.live.rest", "The rest at %@", [.text(pace)]) }
    }

    // MARK: The list

    public static let listTitle = CatalogPhrase("recordDay.list", "Your attempts")
    public static let listEmpty = CatalogPhrase("recordDay.list.empty", "Your attempts will stand here, also the ones that did not work out.")
    public static let listNote = CatalogPhrase("recordDay.list.note", "Each goal is set before the attempt and never changed afterwards.")
    public static func tally(reached: Int, tried: Int) -> CatalogPhrase { CatalogPhrase("recordDay.tally", "%lld of %lld reached", [.int(reached), .int(tried)]) }
    public static func word(_ o: RecordCall.Outcome?) -> CatalogPhrase {
        switch o {
        case .reached: return CatalogPhrase("recordDay.word.reached", "Reached")
        case .close: return CatalogPhrase("recordDay.word.close", "Close")
        case .notToday: return CatalogPhrase("recordDay.word.not", "Not this time")
        case .notTried: return CatalogPhrase("recordDay.word.untried", "Not tried")
        case nil: return CatalogPhrase("recordDay.word.open", "Open")
        }
    }
}
