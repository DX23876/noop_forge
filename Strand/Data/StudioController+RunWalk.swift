import Foundation
import StrandCore
import StrandTraining
import WhoopStore

// Running with walking breaks (`StudioRunWalk`) for both phones: taking the programme up, where it stands, how a run went and
// the wearer's own word on the pace of the plan. Android reaches this through `CoreRunWalk`.
//
// Analysis migration required: no.

extension StudioController {
    enum RunWalkRefusal: String, Error { case args, days, blocked, store, session, plan }

    /// A run of the programme and what was said about it.
    struct RunWalkAsk: Equatable {
        var week: Int
        var session: StudioSession
        var day: String
        /// Nil while the session is still open.
        var chosen: LadderProgress.Outcome?
    }

    struct RunWalkState {
        var plan: StudioPlan
        var at: StudioRunWalk.Standing
        /// The step of the next run: in a lighter week it is the one below.
        var shown: Int
        var today: StudioSession?
        /// The week of the plan today lies in, nil before it begins.
        var week: Int?
        /// Today's run is done.
        var todayDone: Bool
        /// The latest run of the last seven days, whose answer can still be given or changed.
        var latest: RunWalkAsk?
        /// The pause today lies in.
        var pause: PlanPause?
    }

    // MARK: Taking it up

    /// The older running plan for beginners, which this programme goes on from.
    static func olderRunPlan(_ raw: String?) -> LadderPlan? {
        LadderPlan.decode(raw).flatMap { $0.kind == .run && $0.tier == .beginner ? $0 : nil }
    }

    func olderRunStep(_ older: LadderPlan?, repo: any StudioRepository) async throws -> Int? {
        guard let older else { return nil }
        guard let store = await repo.studioStore(),
              let done = try? await store.plannedDays(from: older.startedOn, to: today, source: .runPlan) else { throw RunWalkRefusal.store }
        return LadderProgress.currentStep(plan: older, done: done, today: today)
    }

    /// Takes the programme up. A step the older plan had reached comes before the answer; that plan goes only once the new
    /// one stands, and the caller then clears its setting.
    func startRunWalk(answer: StudioRunWalk.Now?, days: Set<TrainingWeekday>, older: LadderPlan?, weekStart: TrainingWeekStart, limits: PlanLimits,
                      now: Int = Int(Date().timeIntervalSince1970), repo: any StudioRepository) async throws {
        guard StudioRunWalk.dayRange.contains(days.count) else { throw RunWalkRefusal.days }
        guard !limits.stop else { throw RunWalkRefusal.blocked }
        guard let step = try await olderRunStep(older, repo: repo) ?? answer?.step else { throw RunWalkRefusal.args }
        let start = StudioFirstSteps.weeksStart(today: PlannedWeek.addDays(today, -1), days: days, weekStart: weekStart)
        let plan = StudioRunWalk.plan(startStep: step, days: Array(days), startDay: start, today: today, title: RunWalkText.title.words, now: now)
        guard await activate(plan, repo: repo) else { throw RunWalkRefusal.store }
        if older != nil, let store = await repo.studioStore() { await LadderPlanSync.end(store: store, kind: .run, today: today) }
    }

    // MARK: Where it stands

    /// Nil while another plan or none is followed.
    func runWalkState(repo: any StudioRepository) async -> RunWalkState? {
        guard let plan = active, plan.runWalk != nil, let store = await repo.studioStore() else { return nil }
        let rows = (try? await store.plannedDays(source: .studio)) ?? []
        guard let at = StudioRunWalk.standing(plan, rows: rows, today: today) else { return nil }
        let mine = rows.compactMap { ask($0, plan: plan) }.sorted { ($0.day, $0.session.id) < ($1.day, $1.session.id) }
        let todays = plan.sessions(on: today).first { StudioRunWalk.step(of: $0) != nil }
        let next = todays ?? plan.nextSession(after: today)?.session
        return RunWalkState(plan: plan, at: at, shown: next.flatMap(StudioRunWalk.step(of:)) ?? at.step, today: todays, week: plan.weekIndex(of: today),
                            todayDone: mine.contains { $0.day == today && $0.chosen != nil },
                            latest: mine.last { $0.chosen != nil && $0.day <= today && $0.day > StudioDay.add(today, -7) },
                            pause: plan.pause(on: today)?.pause)
    }

    private func ask(_ row: PlannedDay, plan: StudioPlan) -> RunWalkAsk? {
        guard StudioMaterialize.belongs(row, to: plan.id), let week = StudioMaterialize.week(ofRow: row, planId: plan.id),
              let session = StudioMaterialize.session(of: row), StudioRunWalk.step(of: session) != nil else { return nil }
        return RunWalkAsk(week: week, session: session, day: row.day,
                          chosen: row.status == .done ? LadderProgress.Outcome(evidence: row.completionEvidence) : nil)
    }

    // MARK: How it went

    /// The programme's run a recorded workout stands for, nil when it was something else.
    func runWalkAsk(day: String, sport: String, repo: any StudioRepository) async -> RunWalkAsk? {
        guard let plan = active, plan.runWalk != nil, let store = await repo.studioStore() else { return nil }
        let family = AthleteModelPass.family(sport: sport, kind: .other)
        guard family == .running || family == .walking else { return nil }
        let rows = (try? await store.plannedDays(from: day, to: day, source: .studio)) ?? []
        return rows.lazy.compactMap { self.ask($0, plan: plan) }.first
    }

    /// Stores how a run went and writes the coming weeks from it. What nobody measured (`seconds`, `distanceM`) is believed.
    @discardableResult
    func answerRunWalk(week: Int, sessionId: String, seconds: Int?, distanceM: Double?, answer: LadderProgress.Outcome?,
                       now: Int = Int(Date().timeIntervalSince1970), repo: any StudioRepository) async throws -> LadderProgress.Outcome {
        guard let plan = active, plan.runWalk != nil, let store = await repo.studioStore() else { throw RunWalkRefusal.plan }
        let id = StudioMaterialize.rowId(planId: plan.id, week: week, sessionId: sessionId)
        let row = (try? await store.plannedDay(id: id)) ?? nil
        guard let session = row.flatMap(StudioMaterialize.session(of:)) ?? plan.week(week).first(where: { $0.id == sessionId }),
              StudioRunWalk.step(of: session) != nil else { throw RunWalkRefusal.session }
        let outcome = StudioRunWalk.outcome(session: session, seconds: seconds, distanceM: distanceM, answer: answer)
        guard (try? await StudioPlanSync.recordRunWalk(store: store, rowId: id, outcome: outcome, today: today, now: now)) == true else {
            throw RunWalkRefusal.session
        }
        await load(repo: repo)
        await repo.studioRemindersChanged()
        return outcome
    }

    // MARK: The wearer's own word

    func changeRunWalk(_ change: StudioRunWalk.Change, now: Int = Int(Date().timeIntervalSince1970), repo: any StudioRepository) async throws {
        guard let plan = active, plan.runWalk != nil else { throw RunWalkRefusal.plan }
        // Without the days done nobody knows where the plan stands, and a step set from that would stay.
        guard let store = await repo.studioStore(), let rows = try? await store.plannedDays(source: .studio),
              await update(StudioRunWalk.changed(plan, change, rows: rows, today: today, now: now), repo: repo) else { throw RunWalkRefusal.store }
    }

    // MARK: Walking breaks in another plan

    /// Whether the plan has easy or long runs that can take walking breaks. The programme itself has its own.
    static func takesWalkBreaks(_ plan: StudioPlan) -> Bool {
        plan.runWalk == nil && (0..<plan.totalWeeks).contains { plan.week($0).contains { $0.family == .running && !$0.effort.isHard && !$0.isRace } }
    }

    var suggestedWalkBreaks: WalkBreaks.Choice { WalkBreaks.suggested(longestRecentMinutes: profile.longestRecentMinutes[.running]) }

    /// Nil takes the breaks out again.
    func setWalkBreaks(_ choice: WalkBreaks.Choice?, now: Int = Int(Date().timeIntervalSince1970), repo: any StudioRepository) async throws {
        guard var plan = active, plan.runWalk == nil else { throw RunWalkRefusal.plan }
        plan.setup.walkBreaks = choice?.breaks
        plan.updatedAt = now
        guard await update(plan, repo: repo) else { throw RunWalkRefusal.store }
    }
}
