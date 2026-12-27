import Foundation
import StrandCore
import StrandTraining
import WhoopStore

/// Running with walking breaks on Android (`studio.runWalk.*`) over the shared `StudioRunWalk` and `StudioPlanSync`.
///
/// Ops: `offer` {runPlan?} the question with its answers; `start` {now, days, weekStartsOn, runPlan?} makes the plan and
/// takes it up, `endOlderPlan` in the answer tells the host to clear `training.runPlan`; `state` where the plan stands;
/// `finish` {week, sessionId, seconds?, distanceM?, finished?, answer?} how a session went; `ask` {startTs, answer?} the
/// programme's run a recorded workout stands for, and with an answer how it went; `change` {change} the wearer's own word; `breaks` {choice?} walking breaks in
/// the followed plan's easy and long runs: without `choice` they are only read, with a null they go.
///
/// Analysis migration required: no.
@MainActor
enum CoreRunWalk {
    static func run(_ op: String, _ args: [String: Any], studio: StudioController, host: CoreStudio.Host) async -> String? {
        let store = host.reader.store, today = studio.today, now = CoreClock(args).now
        let older = StudioController.olderRunPlan(args["runPlan"] as? String)
        func refused(_ error: Error) -> String { CoreStudio.error((error as? StudioController.RunWalkRefusal)?.rawValue ?? "store") }
        switch op {
        case "studio.runWalk.offer":
            let step = try? await studio.olderRunStep(older, repo: host)
            var out: [String: Any] = [
                "title": CorePhrase.text(RunWalkText.title), "pitch": CorePhrase.text(RunWalkText.pitch),
                "question": CorePhrase.text(RunWalkText.question), "safety": CorePhrase.text(RunWalkText.safety),
                "easy": CorePhrase.text(RunWalkText.easy), "blocked": host.limits.stop, "clearance": host.limits.clearance,
                "photo": StudioKind.photo(.running),
                "dayNames": TrainingWeekday.allCases.map { ["key": $0.rawValue, "short": StudioWeekdayText.short($0), "name": StudioWeekdayText.name($0)] as [String: Any] },
                "minDays": StudioRunWalk.dayRange.lowerBound, "maxDays": StudioRunWalk.dayRange.upperBound,
                "suggested": StudioFirstSteps.suggestedDays(today: today, count: 3).map(\.rawValue),
                "answers": StudioRunWalk.Now.allCases.map { n in
                    ["key": n.rawValue, "text": CorePhrase.text(RunWalkText.now(n)), "first": CorePhrase.text(RunWalkText.step(StudioRunWalk.ladder[n.step]))]
                }]
            out["declined"] = (try? await OfferAnswers.answer(.runWalk, store: store)) == .no
            if let step {
                out["olderPlan"] = CorePhrase.text(RunWalkText.olderPlan)
                out["olderStep"] = step
                out["olderStepText"] = CorePhrase.text(RunWalkText.step(StudioRunWalk.ladder[step]))
            }
            return CoreStudio.object(out)
        case "studio.runWalk.start":
            let days = Set((args["days"] as? [Any] ?? []).compactMap { ($0 as? NSNumber)?.intValue }.compactMap(TrainingWeekday.init(rawValue:)))
            do {
                try await studio.startRunWalk(answer: (args["now"] as? String).flatMap(StudioRunWalk.Now.init(rawValue:)), days: days, older: older,
                                              weekStart: CoreTrainingWeek.weekStart(args), limits: host.limits, now: now, repo: host)
            } catch { return refused(error) }
            var out = await state(studio, host: host)
            out["endOlderPlan"] = older != nil
            return CoreStudio.object(out)
        case "studio.runWalk.state":
            return CoreStudio.object(await state(studio, host: host))
        case "studio.runWalk.finish":
            guard let week = (args["week"] as? NSNumber)?.intValue, let id = args["sessionId"] as? String else { return CoreStudio.error("session") }
            let finished = args["finished"] as? Bool ?? false
            let outcome: LadderProgress.Outcome
            do {
                outcome = try await studio.answerRunWalk(week: week, sessionId: id, seconds: finished ? nil : (args["seconds"] as? NSNumber)?.intValue,
                                                         distanceM: finished ? nil : (args["distanceM"] as? NSNumber)?.doubleValue,
                                                         answer: (args["answer"] as? String).flatMap(LadderProgress.Outcome.init(rawValue:)), now: now, repo: host)
            } catch { return refused(error) }
            var out = await state(studio, host: host)
            out["outcome"] = outcome.rawValue
            out["outcomeText"] = CorePhrase.text(RunWalkText.outcome(outcome))
            return CoreStudio.object(out)
        case "studio.runWalk.ask":
            guard let start = (args["startTs"] as? NSNumber)?.intValue else { return CoreStudio.error("args") }
            guard let row = await host.studioWorkoutRows(days: 14).first(where: { $0.startTs == start }) else { return CoreStudio.object([:]) }
            let day = StoreReader.localDayKey(Date(timeIntervalSince1970: TimeInterval(start)))
            guard var found = await studio.runWalkAsk(day: day, sport: row.sport, repo: host) else { return CoreStudio.object([:]) }
            if let said = (args["answer"] as? String).flatMap(LadderProgress.Outcome.init(rawValue:)) {
                do {
                    found.chosen = try await studio.answerRunWalk(week: found.week, sessionId: found.session.id, seconds: Int(row.durationS ?? Double(row.endTs - row.startTs)),
                                                                  distanceM: row.distanceM, answer: said, now: now, repo: host)
                } catch { return refused(error) }
            }
            return CoreStudio.object(["ask": ask(found)])
        case "studio.runWalk.change":
            guard let change = (args["change"] as? String).flatMap(StudioRunWalk.Change.init(rawValue:)) else { return CoreStudio.error("args") }
            do { try await studio.changeRunWalk(change, now: now, repo: host) } catch { return refused(error) }
            return CoreStudio.object(await state(studio, host: host))
        case "studio.runWalk.breaks":
            // The programme has its own walking; every other plan can take breaks in its easy and long runs.
            if args.keys.contains("choice") {
                do { try await studio.setWalkBreaks((args["choice"] as? String).flatMap(WalkBreaks.Choice.init(rawValue:)), now: now, repo: host) }
                catch { return refused(error) }
            }
            guard let plan = studio.active, plan.runWalk == nil else { return CoreStudio.error("plan") }
            let suggested = studio.suggestedWalkBreaks
            return CoreStudio.object([
                "title": CorePhrase.text(RunWalkText.breaksTitle), "why": CorePhrase.text(RunWalkText.breaksWhy),
                "hasRuns": StudioController.takesWalkBreaks(plan), "none": plan.setup.walkBreaks == nil, "noneText": String(localized: "Without walking breaks"),
                "choices": WalkBreaks.Choice.allCases.map { c in
                    ["key": c.rawValue, "text": CorePhrase.text(RunWalkText.breaks(c, miles: CoreRunning.miles(args))), "suggested": c == suggested,
                     "chosen": plan.setup.walkBreaks == c.breaks] as [String: Any]
                }])
        default: return nil
        }
    }

    /// "How was it?" for one run, with the answer it has.
    static func ask(_ a: StudioController.RunWalkAsk) -> [String: Any] {
        var out: [String: Any] = ["week": a.week, "sessionId": a.session.id, "day": a.day, "text": CorePhrase.text(RunWalkText.askHow),
                                  "dayText": StudioDateText.weekday(a.day), "answered": a.chosen != nil, "answers": answers(a.chosen)]
        out["run"] = StudioRunWalk.step(of: a.session).map { CorePhrase.text(RunWalkText.step(StudioRunWalk.ladder[$0])) }
        out["outcomeText"] = a.chosen.map { CorePhrase.text(RunWalkText.outcome($0)) }
        return out
    }

    static func answers(_ chosen: LadderProgress.Outcome? = nil) -> [[String: Any]] {
        LadderProgress.Outcome.allCases.map { ["key": $0.rawValue, "text": CorePhrase.text(RunWalkText.answer($0)), "chosen": $0 == chosen] }
    }

    static func state(_ studio: StudioController, host: CoreStudio.Host) async -> [String: Any] {
        guard let s = await studio.runWalkState(repo: host) else { return ["standing": "none"] }
        let at = s.at, plan = s.plan
        var out: [String: Any] = [
            "standing": at.reachedOn != nil ? "reached" : at.held ? "held" : "running", "planId": plan.id,
            "step": at.step, "stepCount": StudioRunWalk.ladder.count, "managed": at.managed, "needed": LadderProgress.sessionsPerStep,
            "done": at.done, "weeks": plan.totalWeeks, "stage": CorePhrase.text(RunWalkText.stage(at)), "next": CorePhrase.text(RunWalkText.next(at)),
            // What is run today comes first: in a lighter week it is the step below.
            "now": CorePhrase.text(RunWalkText.step(StudioRunWalk.ladder[s.shown])), "shown": s.shown, "easier": s.shown < at.step, "easy": CorePhrase.text(RunWalkText.easy),
            "steps": StudioRunWalk.ladder.map { CorePhrase.text(RunWalkText.step($0)) }, "ask": CorePhrase.text(RunWalkText.askHow),
            "answers": answers(), "todayDone": s.todayDone, "startText": CorePhrase.text(DaySessionText.start), "photo": StudioKind.photo(.running), "backText": CorePhrase.text(PlanPauseText.imBack),
            "changes": StudioRunWalk.Change.allCases.map { ["key": $0.rawValue, "text": CorePhrase.text(RunWalkText.change($0))] }]
        out["pauseText"] = s.pause.map { PlanPauseWords.head(PlanPauseBook.state($0, plan: plan, today: studio.today)) }
        out["profile"] = CoreStudio.encode(plan.setup.effectiveProfile(studio.profile))
        out["week"] = s.week
        out["reachedOn"] = at.reachedOn
        if let session = s.today { out["today"] = CoreStudio.encode(session) }
        if let next = plan.nextSession(after: studio.today) { out["nextDay"] = PlanPauseWords.day(next.day) }
        out["latest"] = s.latest.map(ask)
        return out
    }
}
