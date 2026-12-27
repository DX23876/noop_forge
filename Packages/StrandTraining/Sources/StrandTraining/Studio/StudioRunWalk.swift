import Foundation

// MARK: - Training Studio: running with walking breaks up to five kilometres
//
// The run-walk ladder (`LadderCatalog.runWalkToFiveK`) as an ordinary `StudioPlan`: its sessions carry real run and walk
// steps, so the guided player, the voice, the watch and the strap play them like any interval session. Which step
// stands is never stored: it is read from the days marked done, by the one rule both running plans use
// (`LadderProgress.climb`). Two managed sessions climb a step. A session that ended early or was too much, and a week
// the wearer wants again, repeat the step; nothing is counted against anyone.
//
// Basis: published beginner programmes (NHS: nine weeks, three runs a week, a rest day between, five minutes of walking
// before and after, from one-minute runs to thirty minutes) and the ladder the app had before; the steps are the app's
// own and no programme is reproduced. In 532 novices a slower 13-week build-up brought no fewer injuries than an 8-week
// one (Buist et al. 2008, Am J Sports Med 36:33-39), so the pace follows the runner and not a fixed calendar.
// Assumptions: two sessions per step, "managed" from four fifths of the running time, a lighter week every third week.
//
// Analysis migration required: no. The plan is the wearer's input.

public struct StudioRunWalk: Codable, Equatable, Hashable, Sendable {
    /// A day from which the wearer set the step themselves: the start, a week repeated, a step easier or harder. The
    /// replay begins at the latest one.
    public struct Anchor: Codable, Equatable, Hashable, Sendable {
        public var day: String
        public var step: Int
        /// Sessions of that day already done when the step was set; a session done later the same day counts from here on.
        public var settled: [String]
        public init(day: String, step: Int, settled: [String] = []) { self.day = day; self.step = step; self.settled = settled }
    }

    public var startedOn: String
    public var anchors: [Anchor]

    public init(startedOn: String, startStep: Int) {
        self.startedOn = startedOn
        self.anchors = [Anchor(day: startedOn, step: min(max(0, startStep), Self.ladder.count - 1))]
    }

    public static var ladder: [LadderStep] { LadderCatalog.runWalkToFiveK }
    public static let goalMeters = 5_000.0
    static let idPrefix = sessionPrefix
    /// What the ids of the programme's sessions begin with, in the plan and in its rows.
    public static let sessionPrefix = "runwalk-"
    /// The plan never writes more weeks than this ahead of its start.
    static let maxWeeks = 52
    /// Weekdays the plan can be built on; the published programmes use three with a day between.
    public static let dayRange = 2...4

    // MARK: Where to start

    /// What the wearer says they can do now.
    public enum Now: String, Codable, CaseIterable, Sendable {
        case walkThirty, runOne, runFive, runTen, runTwenty

        /// The step it stands for (`LadderCatalog.runWalk`: 1, 5, 10 and 20 minutes in one go).
        public var step: Int {
            func first(_ minutes: Double) -> Int {
                StudioRunWalk.ladder.firstIndex { StudioRunWalk.runMinutes($0) >= minutes } ?? 0
            }
            switch self {
            case .walkThirty: return 0
            case .runOne: return first(1.5)
            case .runFive: return first(5)
            case .runTen: return first(10)
            case .runTwenty: return first(20)
            }
        }
    }

    /// The longest stretch of running in one go of a step, minutes.
    public static func runMinutes(_ step: LadderStep) -> Double {
        step.blocks.filter { $0.kind == .easyRun }.map(\.minutes).max() ?? 0
    }

    /// Whether a step is run without a walking break.
    public static func isContinuous(_ step: LadderStep) -> Bool {
        step.blocks.filter { $0.kind == .easyRun }.allSatisfy { $0.repeats == 1 }
    }

    // MARK: One step as a session

    /// A ladder step as a session the guided player plays. Works for a day of the older running plan as well
    /// (`LadderProgress.step(of:)`). The walk before it warms up, the last walk of a run-walk session cools down.
    public static func session(_ step: LadderStep, id: String, weekday: TrainingWeekday, startMinute: Int? = nil,
                               serves: [String] = []) -> StudioSession {
        var steps: [StudioStep] = []
        var i = 0
        func seconds(_ minutes: Double) -> StudioStepLength { .seconds(Int((minutes * 60).rounded())) }
        func walk(_ role: StudioStep.Role, _ minutes: Double, _ n: Int) -> StudioStep {
            StudioStep(id: "walk-\(n)", role: role, length: seconds(minutes), target: .effort(.recovery), cue: StudioCue.walkBreak)
        }
        while i < step.blocks.count {
            let block = step.blocks[i]
            let next = i + 1 < step.blocks.count ? step.blocks[i + 1] : nil
            if block.kind == .easyRun, block.repeats > 1, let next, next.kind == .walk, next.repeats == block.repeats {
                let run = StudioStep(id: "run-\(i)", role: .work, length: seconds(block.minutes), target: .effort(.easy),
                                     cue: StudioCue.easyRun)
                steps.append(StudioStep(id: "set-\(i)", role: .work, length: .open, children: [run, walk(.recover, next.minutes, i)],
                                        repeats: block.repeats))
                i += 2
                continue
            }
            switch block.kind {
            case .walk, .briskWalk, .incline:
                for _ in 0..<block.repeats {
                    steps.append(walk(steps.isEmpty ? .warmup : .cooldown, block.minutes, steps.count))
                }
            case .easyRun, .steadyRun, .hardRun:
                let length: StudioStepLength = step.id == "run-5k" ? .meters(goalMeters) : seconds(block.minutes)
                for _ in 0..<block.repeats {
                    steps.append(StudioStep(id: "run-\(steps.count)", role: .steady, length: length, target: .effort(.easy),
                                            cue: StudioCue.easyRun))
                }
            }
            i += 1
        }
        return StudioSession(id: id, family: .running, effort: .easy, title: StudioSessionTitle.easy.english(.running),
                             weekday: weekday, startMinute: startMinute, minutes: step.minutes, serves: serves,
                             content: .endurance(StudioEndurance(steps: steps)), reasons: [.easyVolume])
    }

    // MARK: The plan

    /// A new plan on `days`, from `startStep` on; its weeks as they come when every session is managed.
    public static func plan(startStep: Int, days: [TrainingWeekday], startMinute: Int? = nil, startDay: String, today: String,
                            title: String, now: Int) -> StudioPlan {
        let step = ladder[min(max(0, startStep), ladder.count - 1)]
        let goal = StudioGoal(id: "running", kind: .endurance, family: .running)
        let days = Array(Set(days)).sorted { $0.rawValue < $1.rawValue }
        let template = days.map {
            session(step, id: idPrefix + "\($0.rawValue)", weekday: $0, startMinute: startMinute, serves: [goal.id])
        }
        var plan = StudioPlan(id: "run-walk-\(startDay)-\(now)", title: title, goals: StudioGoalStack([goal]),
                              availability: StudioAvailability(days: days.map { .init(weekday: $0, minutes: 60, preferredStart: startMinute) }),
                              setup: StudioSetup(place: .outside, experience: .beginner), startDay: startDay,
                              phases: [StudioPhase(id: "run-walk", kind: .base, weeks: 1, template: template)], createdAt: now)
        plan.runWalk = StudioRunWalk(startedOn: today, startStep: startStep)
        if startDay < today { plan.overrides[0] = plan.datedWeek(0).filter { $0.day >= today }.map(\.session) }
        return advanced(plan, rows: [], today: today, now: now)
    }

    // MARK: Where the wearer stands

    public struct Standing: Equatable, Sendable {
        /// Index into `ladder`.
        public var step: Int
        /// Sessions managed on it, of `LadderProgress.sessionsPerStep`.
        public var managed: Int
        /// Sessions done since the start, whatever became of them.
        public var done: Int
        /// The day five kilometres were run in one go.
        public var reachedOn: String?
        /// The step waits because a spared knee, hip or ankle holds it.
        public var held: Bool
    }

    /// The standing from the plan's own rows (`StudioMaterialize`); nil for a plan of another kind.
    public static func standing(_ plan: StudioPlan, rows: [PlannedDay], today: String) -> Standing? {
        guard let programme = plan.runWalk else { return nil }
        let done = rows.filter {
            StudioMaterialize.belongs($0, to: plan.id) && $0.status == .done && $0.day <= today
                && ($0.id.split(separator: ":").last.map { $0.hasPrefix(idPrefix) } ?? false)
        }.sorted { ($0.day, $0.id) < ($1.day, $1.id) }
        // The latest anchor speaks.
        let anchor = programme.anchors.filter { $0.day <= today }.last ?? programme.anchors.first
            ?? Anchor(day: programme.startedOn, step: 0)
        let held = !plan.setup.spare.filter(\.carriesSteps).isEmpty
        let counted = done.filter { $0.day > anchor.day || ($0.day == anchor.day && !anchor.settled.contains($0.id)) }
        let last = ladder.count - 1
        let at = LadderProgress.climb(start: anchor.step, last: last,
                                      sessions: counted.map { ($0.day, LadderProgress.Outcome(evidence: $0.completionEvidence),
                                                               StudioMaterialize.session(of: $0).flatMap(step(of:))) },
                                      today: today, holdProgression: held)
        let reached = done.first {
            LadderProgress.Outcome(evidence: $0.completionEvidence) == .managed
                && StudioMaterialize.session(of: $0).map(runsGoal) ?? false
        }?.day
        return Standing(step: at.step, managed: at.managed, done: done.count, reachedOn: reached, held: held)
    }

    /// The step a session holds, read from what is run in it; nil for one the ladder does not know.
    public static func step(of s: StudioSession) -> Int? { contents.firstIndex(of: s.content) }
    private static let contents = ladder.map { session($0, id: "", weekday: .monday).content }

    static func runsGoal(_ s: StudioSession) -> Bool {
        guard case .endurance(let e) = s.content else { return false }
        return e.steps.contains { $0.length == .meters(goalMeters) }
    }

    /// The plan with its coming weeks written from what was managed. Days gone by and days already answered stay, and
    /// a session the wearer put on another day stays there; only what is run changes. The plan grows or shrinks to the
    /// week in which five kilometres come when every session from here on is managed.
    public static func advanced(_ plan: StudioPlan, rows: [PlannedDay], today: String, now: Int) -> StudioPlan {
        guard let programme = plan.runWalk, let at = standing(plan, rows: rows, today: today), at.reachedOn == nil,
              let template = plan.phases.first?.template, !template.isEmpty else { return plan }
        let answered = Set(rows.filter { StudioMaterialize.belongs($0, to: plan.id) && !$0.status.isOpen }.map(\.id))
        var out = plan
        var step = at.step, managed = at.managed, reached = false
        let last = ladder.count - 1
        var week = plan.weekIndexOrNext(of: today)
        let first = week
        // Written back is the week as the plan holds it: a pause only lies over it and can be taken back.
        func held(_ p: StudioPlan) -> [(day: String, session: StudioSession)] { p.dated(p.plainWeek(week), week: week) }
        var waits = false
        while week < maxWeeks || week == first {
            let known = week < plan.totalWeeks
            var dated = known ? held(plan) : []
            if !known {
                var fresh = plan
                fresh.phases[0].weeks = week + 1
                fresh.overrides = [:]
                dated = held(fresh)
            }
            let lighter = week > 0 && (week + 1) % 3 == 0
            for i in dated.indices {
                let (day, s) = dated[i]
                guard s.id.hasPrefix(idPrefix), day >= today, day >= programme.startedOn,
                      !answered.contains(StudioMaterialize.rowId(planId: plan.id, week: week, sessionId: s.id)) else { continue }
                if plan.withoutPauses([(day, s)]).isEmpty {
                    // Off that day. Without an end nobody can say which step comes after it.
                    if plan.pause(on: day)?.pause.back == nil { waits = true }
                    continue
                }
                // Easier days are a step lower here, as in a lighter week: easing the session itself would join its runs to one
                // without a break. After two weeks off the ladder goes back by itself as well (`LadderProgress.climb`).
                let back = (plan.pauses ?? []).contains { $0.pause.rounds(on: day) > 0 && (!$0.around || $0.pause.loads(s)) }
                let shown = reached ? last - 2 : (lighter || back) && step < last ? max(0, step - 1) : step
                var new = session(ladder[shown], id: s.id, weekday: s.weekday, startMinute: s.startMinute, serves: s.serves)
                new.title = s.title
                // A day the wearer chose stays theirs, and a week that is eased already is not eased again.
                new.reasons += s.reasons.filter { $0 == .dayChosen || $0 == .wantedByWearer }
                if back { new.reasons.append(.afterPause) }
                dated[i].session = new
                if reached { continue }
                if shown == last { reached = true; continue }
                // The step itself still wants its sessions (`LadderProgress.climb`).
                if shown < step { continue }
                managed += 1
                if managed >= LadderProgress.sessionsPerStep, !at.held { step = min(step + 1, last); managed = 0 }
            }
            out.overrides[week] = dated.map(\.session)
            week += 1
            if reached || (at.held && week >= first + 4) { break }
            if waits { week = max(week, plan.totalWeeks); break }
        }
        out.phases = [StudioPhase(id: plan.phases[0].id, kind: .base, weeks: week, template: template)]
        out.overrides = out.overrides.filter { $0.key < week }
        if out != plan { out.updatedAt = now }
        return out
    }

    // MARK: The wearer's own word

    public enum Change: String, Codable, CaseIterable, Sendable { case again, easier, harder }

    /// The plan from `today` on with the step repeated, one easier or one harder.
    public static func changed(_ plan: StudioPlan, _ change: Change, rows: [PlannedDay], today: String, now: Int) -> StudioPlan {
        guard let at = standing(plan, rows: rows, today: today), var programme = plan.runWalk else { return plan }
        let step = at.step + (change == .easier ? -1 : change == .harder ? 1 : 0)
        let settled = rows.filter { $0.day == today && $0.status == .done }.map(\.id).sorted()
        programme.anchors.append(Anchor(day: today, step: min(max(0, step), ladder.count - 1), settled: settled))
        // Only the days matter that a replay can still reach.
        programme.anchors = [programme.anchors[0]] + programme.anchors.dropFirst().suffix(20)
        var out = plan
        out.runWalk = programme
        out.updatedAt = now
        return advanced(out, rows: rows, today: today, now: now)
    }

    /// Share of the planned running time from which a session counts as managed (assumption).
    public static let managedShare = 0.8

    /// How a guided session counts: `activeSeconds` is how long it was played. Running time only, so leaving out the
    /// last walk costs nothing. A last step measured in metres counts when the script reached its end.
    public static func outcome(session: StudioSession, activeSeconds: Int, finished: Bool, tooHard: Bool = false,
                               painful: Bool = false) -> LadderProgress.Outcome {
        if painful { return .painful }
        if tooHard { return .again }
        if finished { return .managed }
        guard case .endurance(let e) = session.content, !runsGoal(session) else { return .again }
        var left = max(0, activeSeconds), ran = 0, planned = 0
        for step in e.flattened {
            guard case .seconds(let n) = step.length else { continue }
            let here = min(left, n)
            left -= here
            if step.role == .work || step.role == .steady { planned += n; ran += here }
        }
        return planned > 0 && Double(ran) >= Double(planned) * managedShare ? .managed : .again
    }

    /// Share of the five kilometres a measured distance has to show, so that a satellite signal running short costs nobody
    /// the goal (assumption).
    static let goalShare = 0.97

    /// The same for a run that was recorded or is told afterwards. What nobody measured is nil and then believed: the
    /// wearer was there.
    public static func outcome(session: StudioSession, seconds: Int?, distanceM: Double?, answer: LadderProgress.Outcome?) -> LadderProgress.Outcome {
        let finished = runsGoal(session) ? distanceM.map { $0 >= goalMeters * goalShare } ?? true : seconds == nil
        return outcome(session: session, activeSeconds: seconds ?? 0, finished: finished, tooHard: answer == .again, painful: answer == .painful)
    }
}

extension StudioCue {
    /// Run easily, able to talk in whole sentences.
    public static let easyRun = "run.easy"
    /// A walking break.
    public static let walkBreak = "walk.break"
}

// MARK: - Walking breaks in longer runs

/// Walking breaks for easy and long runs of any plan. In 42 recreational marathon runners, breaks of a minute led to
/// similar finish times (4:14 against 4:08 hours, no clear difference) and less muscle pain and fatigue afterwards, but
/// not to less strain on the heart (Hottenrott et al. 2016, J Sci Med Sport 19:64-68). A press report gives the breaks as
/// one minute every 1.5 miles; the paper itself was not opened. The two shorter rhythms are the app's own.
public struct WalkBreaks: Codable, Equatable, Hashable, Sendable {
    /// Running time between two breaks, or the distance.
    public var everySeconds: Int?
    public var everyMeters: Double?
    public var walkSeconds: Int

    public init(everySeconds: Int, walkSeconds: Int) {
        self.everySeconds = min(max(60, everySeconds), 3_600); self.everyMeters = nil
        self.walkSeconds = min(max(15, walkSeconds), 600)
    }
    public init(everyMeters: Double, walkSeconds: Int) {
        self.everySeconds = nil; self.everyMeters = min(max(400, everyMeters), 10_000)
        self.walkSeconds = min(max(15, walkSeconds), 600)
    }

    public enum Choice: String, Codable, CaseIterable, Sendable {
        case fourOne, nineOne, everyMile
        public var breaks: WalkBreaks {
            switch self {
            case .fourOne: return WalkBreaks(everySeconds: 240, walkSeconds: 60)
            case .nineOne: return WalkBreaks(everySeconds: 540, walkSeconds: 60)
            case .everyMile: return WalkBreaks(everyMeters: 2_400, walkSeconds: 60)
            }
        }
    }

    /// The rhythm to offer first, from the longest run of the last weeks (assumption).
    public static func suggested(longestRecentMinutes: Int?) -> Choice {
        switch longestRecentMinutes ?? 0 {
        case ..<45: return .fourOne
        case ..<90: return .nineOne
        default: return .everyMile
        }
    }

    /// Pace assumed only to count the breaks of a step whose length is in the other unit, seconds per kilometre.
    static let assumedPace = 420.0

    /// The session with breaks in its steady running; hard runs, races and sessions that already hold walking stay as
    /// they are. Timed steps keep their length, breaks included; steps in metres keep their metres and the breaks come on
    /// top.
    public func applied(_ s: StudioSession) -> StudioSession {
        guard s.family == .running, !s.isRace, !s.effort.isHard, !s.reasons.contains(.fieldTest),
              case .endurance(let e) = s.content,
              !e.flattened.contains(where: { $0.cue == StudioCue.walkBreak }) else { return s }
        var changed = false
        let steps = e.steps.flatMap { step -> [StudioStep] in
            guard step.role == .steady, !step.isGroup, !Self.isHard(step.target), let parts = split(step) else { return [step] }
            changed = true
            return parts
        }
        guard changed else { return s }
        var out = s
        out.content = .endurance(StudioEndurance(steps: steps))
        return out
    }

    private static func isHard(_ target: StudioTarget?) -> Bool {
        if case .effort(let e)? = target { return e.isHard }
        return false
    }

    private func split(_ step: StudioStep) -> [StudioStep]? {
        let count: Int, run: StudioStepLength, rest: StudioStepLength?
        switch step.length {
        case .seconds(let total):
            let every = everySeconds ?? Int((everyMeters ?? 0) / 1_000 * Self.assumedPace)
            count = total / (every + walkSeconds)
            let left = total - count * (every + walkSeconds)
            run = everySeconds.map { .seconds($0) } ?? .seconds(every)
            rest = left >= 30 ? .seconds(left) : nil
        case .meters(let total):
            let every = everyMeters ?? (Double(everySeconds ?? 0) / Self.assumedPace * 10).rounded() * 100
            // No break after the last metre.
            count = max(0, Int((total / every).rounded(.up)) - 1)
            run = .meters(every)
            let left = total - Double(count) * every
            rest = left > 0 ? .meters(left) : nil
        case .untilHeartRateBelow, .open: return nil
        }
        guard count > 0 else { return nil }
        let running = StudioStep(id: "\(step.id)-run", role: .work, length: run, target: step.target, cue: StudioCue.easyRun)
        let walking = StudioStep(id: "\(step.id)-walk", role: .recover, length: .seconds(walkSeconds), target: .effort(.recovery),
                                 cue: StudioCue.walkBreak)
        var out = [StudioStep(id: "\(step.id)-breaks", role: .work, length: .open, children: [running, walking], repeats: count)]
        if let rest { out.append(StudioStep(id: "\(step.id)-rest", role: .steady, length: rest, target: step.target, cue: StudioCue.easyRun)) }
        return out
    }

    /// Seconds per kilometre over running and walking together; walking counts ten minutes a kilometre (assumption).
    public func averagePace(running: Double, walking: Double = 600) -> Double {
        guard running > 0, walking > 0 else { return running }
        let runSeconds = everySeconds.map(Double.init) ?? (everyMeters ?? 0) / 1_000 * running
        let km = runSeconds / running + Double(walkSeconds) / walking
        return km > 0 ? (runSeconds + Double(walkSeconds)) / km : running
    }
}
