// i18n: data (catalogue phrases; English and German stand in docs/fork/handoff/core-running-strings.md until the catalogue has them)
import Foundation
import StrandTraining

/// The words of running with walking breaks (`StudioRunWalk`, `WalkBreaks`), for both phones.
///
/// Analysis migration required: no. Words only.
public enum RunWalkText {
    public static let title = CatalogPhrase("runWalk.title", "Run with walking breaks")
    /// Where the plan leads, over the picture of its first page: the name stands above it already.
    public static let goal = CatalogPhrase("runWalk.step.fiveK", "Run 5 km in one go")
    public static let pitch = CatalogPhrase("runWalk.pitch", "Run a little, walk a little, up to 5 km in one go. You set the pace of the plan.")
    public static let question = CatalogPhrase("runWalk.question", "What can you do today without stopping?")
    public static let safety = CatalogPhrase("runWalk.safety", "Do you have a heart problem, pain in your chest or have you been ill for long? Then ask a doctor before you start. Stop when something hurts.")
    public static let easy = CatalogPhrase("runWalk.easy", "Run so slowly that you can still talk in whole sentences.")
    public static let olderPlan = CatalogPhrase("runWalk.olderPlan", "You already follow the running plan. This one goes on from the same step and takes its place.")

    public static func now(_ n: StudioRunWalk.Now) -> CatalogPhrase {
        switch n {
        case .walkThirty: return CatalogPhrase("runWalk.now.walkThirty", "Walk for 30 minutes")
        case .runOne: return CatalogPhrase("runWalk.now.runOne", "Run for one or two minutes")
        case .runFive: return CatalogPhrase("runWalk.now.runFive", "Run for five minutes")
        case .runTen: return CatalogPhrase("runWalk.now.runTen", "Run for ten minutes")
        case .runTwenty: return CatalogPhrase("runWalk.now.runTwenty", "Run for twenty minutes")
        }
    }

    /// What a step holds: "Run 3 min, walk 2 min, 5 times".
    public static func step(_ s: LadderStep) -> CatalogPhrase {
        if s.id == "run-5k" { return goal }
        let run = s.blocks.first { $0.kind == .easyRun }
        let minutes = run?.minutes ?? 0
        guard let run, run.repeats > 1, let walk = s.blocks.first(where: { $0.kind == .walk && $0.repeats == run.repeats }) else {
            return CatalogPhrase("runWalk.step.continuous", "Run %lld min in one go", [.int(Int(minutes))])
        }
        if minutes == 1.5 {
            return CatalogPhrase("runWalk.step.oneAndAHalf", "Run a minute and a half, walk %lld min, %lld times", [.int(Int(walk.minutes)), .int(run.repeats)])
        }
        return CatalogPhrase("runWalk.step.breaks", "Run %lld min, walk %lld min, %lld times", [.int(Int(minutes)), .int(Int(walk.minutes)), .int(run.repeats)])
    }

    /// The name of a run or walk step while it is played (`StudioCue.easyRun`, `.walkBreak`), nil for any other cue.
    public static func cue(_ key: String?) -> CatalogPhrase? {
        switch key {
        case StudioCue.easyRun: return CatalogPhrase("runWalk.cue.run", "Run easily")
        case StudioCue.walkBreak: return CatalogPhrase("runWalk.cue.walk", "Walk now")
        default: return nil
        }
    }

    public static func stage(_ at: StudioRunWalk.Standing) -> CatalogPhrase {
        CatalogPhrase("runWalk.stage", "Stage %lld of %lld", [.int(at.step + 1), .int(StudioRunWalk.ladder.count)])
    }

    /// What comes next, in one sentence.
    public static func next(_ at: StudioRunWalk.Standing) -> CatalogPhrase {
        if at.reachedOn != nil { return CatalogPhrase("runWalk.reached", "You ran 5 km in one go.") }
        if at.held { return CatalogPhrase("runWalk.held", "The step waits while you spare your knee, hip or ankle.") }
        if at.step == StudioRunWalk.ladder.count - 1 { return CatalogPhrase("runWalk.last", "This is the run over 5 km. Take all the time you need.") }
        if at.managed > 0 { return CatalogPhrase("runWalk.onceMore", "Once more like this, then you go one step further.") }
        return CatalogPhrase("runWalk.twice", "Two runs like this, then you go one step further.")
    }

    public static func outcome(_ o: LadderProgress.Outcome) -> CatalogPhrase {
        switch o {
        case .managed: return CatalogPhrase("runWalk.outcome.managed", "Done. That counts toward the next step.")
        case .again: return CatalogPhrase("runWalk.outcome.again", "Done. You run this step once more, that is part of the plan.")
        case .painful: return CatalogPhrase("runWalk.outcome.painful", "Done. The step stays until running does not hurt. If the pain comes back, have it looked at.")
        }
    }

    public static let askHow = CatalogPhrase("runWalk.ask", "How was it?")
    public static func answer(_ o: LadderProgress.Outcome) -> CatalogPhrase {
        switch o {
        case .managed: return CatalogPhrase("runWalk.answer.managed", "It went well")
        case .again: return CatalogPhrase("runWalk.answer.again", "It was too much")
        case .painful: return CatalogPhrase("runWalk.answer.painful", "Something hurt")
        }
    }

    public static func change(_ c: StudioRunWalk.Change) -> CatalogPhrase {
        switch c {
        case .again: return CatalogPhrase("runWalk.change.again", "Run this step again")
        case .easier: return CatalogPhrase("runWalk.change.easier", "One step easier")
        case .harder: return CatalogPhrase("runWalk.change.harder", "One step further")
        }
    }

    // MARK: Longer runs

    public static let breaksTitle = CatalogPhrase("runWalk.breaks.title", "Walking breaks in easy and long runs")
    public static let breaksWhy = CatalogPhrase("runWalk.breaks.why", "In a study with 42 recreational runners, a marathon with short walking breaks took about as long and left less muscle pain. It did not strain the heart less.")
    public static func breaks(_ c: WalkBreaks.Choice, miles: Bool = false) -> CatalogPhrase {
        switch c {
        case .fourOne: return CatalogPhrase("runWalk.breaks.fourOne", "Run 4 min, walk 1 min")
        case .nineOne: return CatalogPhrase("runWalk.breaks.nineOne", "Run 9 min, walk 1 min")
        case .everyMile where miles: return CatalogPhrase("runWalk.breaks.everyMile.miles", "Walk 1 min every 1.5 mi")
        case .everyMile: return CatalogPhrase("runWalk.breaks.everyMile", "Walk 1 min every 2.4 km")
        }
    }
}
