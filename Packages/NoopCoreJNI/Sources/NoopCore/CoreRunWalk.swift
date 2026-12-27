import Foundation
import StrandCore
import StrandTraining
import WhoopStore

/// Running with walking breaks on Android (`studio.runWalk.*`) over the shared `StudioRunWalk` and `StudioPlanSync`.
///
/// Ops: `offer` {runPlan?} the question with its answers; `start` {now, days, weekStartsOn, runPlan?} makes the plan and
/// takes it up, `endOlderPlan` in the answer tells the host to clear `training.runPlan`; `state` where the plan stands;
/// `finish` {week, sessionId, seconds, finished, answer?} after a session; `change` {change} the wearer's own word;
/// `breaks` {choice?} walking breaks in the followed plan's easy and long runs, without one they go.
///
/// Analysis migration required: no.
@MainActor
enum CoreRunWalk {
    static func run(_ op: String, _ args: [String: Any], studio: StudioController, host: CoreStudio.Host) async -> String? {
        let store = host.reader.store, today = studio.today, now = CoreClock(args).now
        let older = LadderPlan.decode(args["runPlan"] as? String).flatMap { $0.kind == .run && $0.tier == .beginner ? $0 : nil }
        switch op {
        case "studio.runWalk.offer":
            let step = try? await olderStep(older, store: store, today: today)
            var out: [String: Any] = [
                "title": CorePhrase.text(RunWalkText.title), "pitch": CorePhrase.text(RunWalkText.pitch),
                "question": CorePhrase.text(RunWalkText.question), "safety": CorePhrase.text(RunWalkText.safety),
                "easy": CorePhrase.text(RunWalkText.easy), "blocked": host.limits.stop, "clearance": host.limits.clearance,
                "minDays": StudioRunWalk.dayRange.lowerBound, "maxDays": StudioRunWalk.dayRange.upperBound,
                "suggested": StudioFirstSteps.suggestedDays(today: today, count: 3).map(\.rawValue),
                "answers": StudioRunWalk.Now.allCases.map { n in
                    ["key": n.rawValue, "text": CorePhrase.text(RunWalkText.now(n)), "first": CorePhrase.text(RunWalkText.step(StudioRunWalk.ladder[n.step]))]
                }]
            out["declined"] = (try? await OfferAnswers.answer(.runWalk, store: store)) == .no
            if let step {
                out["olderPlan"] = CorePhrase.text(RunWalkText.olderPlan)
                out["olderStep"] = step
            }
            return CoreStudio.object(out)
        case "studio.runWalk.start":
            let days = Set((args["days"] as? [Any] ?? []).compactMap { ($0 as? NSNumber)?.intValue }.compactMap(TrainingWeekday.init(rawValue:)))
            guard StudioRunWalk.dayRange.contains(days.count) else { return CoreStudio.error("days") }
            guard !host.limits.stop else { return CoreStudio.error("blocked") }
            let kept: Int?
            do { kept = try await olderStep(older, store: store, today: today) } catch { return CoreStudio.error("store") }
            guard let step = kept ?? (args["now"] as? String).flatMap(StudioRunWalk.Now.init(rawValue:))?.step else { return CoreStudio.error("args") }
            let start = StudioFirstSteps.weeksStart(today: PlannedWeek.addDays(today, -1), days: days, weekStart: CoreTrainingWeek.weekStart(args))
            let plan = StudioRunWalk.plan(startStep: step, days: Array(days), startDay: start, today: today,
                                          title: CorePhrase.text(RunWalkText.title), now: now)
            // The older plan goes only once the new one stands.
            guard await studio.activate(plan, repo: host) else { return CoreStudio.error("store") }
            if older != nil { await LadderPlanSync.end(store: store, kind: .run, today: today) }
            var out = await state(studio, store: store, today: today)
            out["endOlderPlan"] = older != nil
            return CoreStudio.object(out)
        case "studio.runWalk.state":
            return CoreStudio.object(await state(studio, store: store, today: today))
        case "studio.runWalk.finish":
            guard let plan = studio.active, plan.runWalk != nil, let week = (args["week"] as? NSNumber)?.intValue,
                  let id = args["sessionId"] as? String, let session = plan.week(week).first(where: { $0.id == id }) else { return CoreStudio.error("session") }
            let answer = (args["answer"] as? String).flatMap(LadderProgress.Outcome.init(rawValue:))
            let outcome = StudioRunWalk.outcome(session: session, activeSeconds: (args["seconds"] as? NSNumber)?.intValue ?? 0,
                                                finished: args["finished"] as? Bool ?? false, tooHard: answer == .again, painful: answer == .painful)
            let stored = (try? await StudioPlanSync.recordRunWalk(store: store, rowId: StudioMaterialize.rowId(planId: plan.id, week: week, sessionId: id),
                                                                  outcome: outcome, today: today, now: now)) ?? false
            guard stored else { return CoreStudio.error("session") }
            await studio.load(repo: host)
            await host.studioRemindersChanged()
            var out = await state(studio, store: store, today: today)
            out["outcome"] = outcome.rawValue
            out["outcomeText"] = CorePhrase.text(RunWalkText.outcome(outcome))
            return CoreStudio.object(out)
        case "studio.runWalk.change":
            guard let plan = studio.active, plan.runWalk != nil,
                  let change = (args["change"] as? String).flatMap(StudioRunWalk.Change.init(rawValue:)) else { return CoreStudio.error("args") }
            // Without the days done nobody knows where the plan stands, and a step set from that would stay.
            guard let rows = try? await store.plannedDays(source: .studio),
                  await studio.update(StudioRunWalk.changed(plan, change, rows: rows, today: today, now: now), repo: host) else { return CoreStudio.error("store") }
            return CoreStudio.object(await state(studio, store: store, today: today))
        case "studio.runWalk.breaks":
            // The programme has its own walking; every other plan can take breaks in its easy and long runs.
            guard var plan = studio.active, plan.runWalk == nil else { return CoreStudio.error("plan") }
            if args.keys.contains("choice") {
                plan.setup.walkBreaks = (args["choice"] as? String).flatMap(WalkBreaks.Choice.init(rawValue:))?.breaks
                plan.updatedAt = now
                guard await studio.update(plan, repo: host) else { return CoreStudio.error("store") }
            }
            let suggested = WalkBreaks.suggested(longestRecentMinutes: studio.profile.longestRecentMinutes[.running])
            return CoreStudio.object([
                "title": CorePhrase.text(RunWalkText.breaksTitle), "why": CorePhrase.text(RunWalkText.breaksWhy),
                "hasRuns": (0..<plan.totalWeeks).contains { plan.week($0).contains { $0.family == .running } },
                "choices": WalkBreaks.Choice.allCases.map { c in
                    ["key": c.rawValue, "text": CorePhrase.text(RunWalkText.breaks(c, miles: CoreRunning.miles(args))), "suggested": c == suggested,
                     "chosen": plan.setup.walkBreaks == c.breaks] as [String: Any]
                }])
        default: return nil
        }
    }

    private static func olderStep(_ plan: LadderPlan?, store: WhoopStore, today: String) async throws -> Int? {
        guard let plan else { return nil }
        let done = try await store.plannedDays(from: plan.startedOn, to: today, source: .runPlan)
        return LadderProgress.currentStep(plan: plan, done: done, today: today)
    }

    static func state(_ studio: StudioController, store: WhoopStore, today: String) async -> [String: Any] {
        let rows = (try? await store.plannedDays(source: .studio)) ?? []
        guard let plan = studio.active, let at = StudioRunWalk.standing(plan, rows: rows, today: today) else { return ["standing": "none"] }
        let next = plan.sessions(on: today).first { StudioRunWalk.step(of: $0) != nil } ?? plan.nextSession(after: today)?.session
        let held = next.flatMap(StudioRunWalk.step(of:))
        var out: [String: Any] = [
            "standing": at.reachedOn != nil ? "reached" : at.held ? "held" : "running", "planId": plan.id,
            "step": at.step, "stepCount": StudioRunWalk.ladder.count, "managed": at.managed, "needed": LadderProgress.sessionsPerStep,
            "done": at.done, "weeks": plan.totalWeeks, "stage": CorePhrase.text(RunWalkText.stage(at)), "next": CorePhrase.text(RunWalkText.next(at)),
            // What is run today comes first: in a lighter week it is the step below.
            "now": CorePhrase.text(RunWalkText.step(StudioRunWalk.ladder[held ?? at.step])), "easier": (held ?? at.step) < at.step, "easy": CorePhrase.text(RunWalkText.easy),
            "steps": StudioRunWalk.ladder.map { CorePhrase.text(RunWalkText.step($0)) }, "ask": CorePhrase.text(RunWalkText.askHow),
            "answers": LadderProgress.Outcome.allCases.map { ["key": $0.rawValue, "text": CorePhrase.text(RunWalkText.answer($0))] },
            "changes": StudioRunWalk.Change.allCases.map { ["key": $0.rawValue, "text": CorePhrase.text(RunWalkText.change($0))] }]
        out["week"] = plan.weekIndex(of: today)
        out["reachedOn"] = at.reachedOn
        if let session = plan.sessions(on: today).first(where: { $0.id.hasPrefix("runwalk-") }) { out["today"] = CoreStudio.encode(session) }
        return out
    }
}
