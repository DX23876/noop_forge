import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

/// The part of a goal's journey page that needs the coach's plan book and readiness (`JourneyView`): for a goal without
/// a catalog page its progress, route, trend, goal weeks and what was reached, and for every goal the sessions planned
/// for it against what happened. Worded by the shared `JourneyText` and `JourneyExplain`.
@MainActor
enum CoreGoalJourney {
    struct Progress: Encodable {
        var fraction: Double?, line: String?, count: String, explanation: String
        /// What the wearer did can be written down by hand; `placeholder` is the field's example.
        var canLog: Bool, placeholder: String
    }
    struct Waypoint: Encodable {
        var id: String, value: Double, unit: String, text: String, day: String, date: String
        var isReached: Bool, isNext: Bool, isEdited: Bool, reachedOn: String?
    }
    struct Week: Encodable { var label: String, state: String, spoken: String, isCurrent: Bool }
    struct Weeks: Encodable {
        var streak: Int, best: Int, planDone: Int, planTotal: Int, actionsDone: Int, actionsTotal: Int
        var weeks: [Week], explanation: String
    }
    struct Line: Encodable { var title: String, text: String }
    struct Planned: Encodable { var title: String, status: String, state: String, day: String, isAhead: Bool }
    struct Page: Encodable {
        var progress: Progress?
        var course: String?, route: [Waypoint] = []
        var trend: Line?, trendExplanation = ""
        var weeks: Weeks?
        var reached: [Line] = [], next: String?, reachedExplanation = ""
        var readiness: Line?, readinessExplanation = ""
        var planned: [Planned] = []
    }

    static func page(id: UUID, args: [String: Any], reader: StoreReader, settings: CoreGoals.Settings,
                     coach: AICoachEngine, now: Date = Date()) async -> Page? {
        guard let source = try? await CoreGoals.source(reader: reader, settings: settings, now: now) else { return nil }
        let evidence = await coach.goalEvidence()
        let plans = CoachPlanStore.shared
        let scale = EffortScale(rawValue: args["effortScale"] as? String ?? "") ?? .hundred
        return try? await CoreGoalState.read(store: reader.store) { context -> Page? in
            guard let goal = context.goals.goal(id: id) else { return nil }
            var page = Page()
            page.planned = planned(id, plans: plans, scale: scale, today: StoreReader.localDayKey(now))
            // A catalog goal's own page already shows its measure; the cards below judge by kind instead.
            guard goal.templateId == nil else { return page }
            let snapshot = CoreGoals.evaluate(source: source, context: context, now: now).snapshot(for: id)
            let done = plans.completedSessions(forGoal: id, since: StoreReader.localDayKey(goal.createdAt)).count
            fill(&page, goal: goal, snapshot: snapshot, done: done, now: now)
            let days = Calendar.current.dateComponents([.day], from: goal.createdAt, to: now).day ?? 0
            let inputs = JourneyMilestones.Inputs(
                daysSinceGoalCreated: max(0, days), completedSessionCount: done, longestRunKm: evidence.longestRecentRunKm,
                recentAvgCharge: coach.meanTrustedCharge(lastDays: 7),
                priorAvgCharge: coach.meanTrustedCharge(lastDays: 7, endingDaysAgo: 7),
                hasRecentCautionSkip: plans.recentCautionSkip() != nil)
            page.reached = JourneyMilestones.achieved(inputs).map { Line(title: $0.title, text: $0.detail) }
            page.next = JourneyMilestones.nextSuggestion(inputs)
            page.reachedExplanation = JourneyText.reachedExplanation(goal.kind)
            let readiness = coach.currentReadiness()
            page.readiness = Line(title: JourneyText.readinessWord(readiness.level).localizedCatalogValue, text: readiness.summary)
            page.readinessExplanation = JourneyExplain.readinessExplanation
            return page
        }
    }

    private static func fill(_ page: inout Page, goal: CoachGoal, snapshot: GoalTrackingSnapshot?, done: Int, now: Date) {
        let measured = snapshot.flatMap { JourneyText.measured($0, goal: goal) }
        let rule = JourneyExplain.sessionRule(for: goal.kind)
        page.progress = Progress(fraction: measured?.fraction, line: measured?.line,
                                 count: JourneyExplain.countLine(for: goal.kind, count: done),
                                 explanation: JourneyExplain.progressExplanation(for: goal.kind) + "\n\n" + rule.definition,
                                 canLog: rule.allowsManualLog && goal.status == .active,
                                 placeholder: JourneyText.logPlaceholder(goal.kind))
        page.course = snapshot?.course.map { JourneyText.course($0, goal: goal) }
        page.route = goal.milestones.map { waypoint($0, goal: goal, next: snapshot?.nextMilestone?.id) }
        let trend = snapshot?.trend ?? JourneyExplain.trend(goal: goal, current: nil)
        page.trend = Line(title: JourneyExplain.label(for: trend.verdict), text: trend.line)
        page.trendExplanation = JourneyExplain.trendExplanation
        if let snapshot {
            var weeks: [Week] = snapshot.recentWeeks.map { week($0, isCurrent: false) }
            weeks.append(week(snapshot.currentWeek, isCurrent: true))
            page.weeks = Weeks(streak: snapshot.currentStreak, best: snapshot.bestStreak,
                               planDone: snapshot.currentWeek.planCompleted, planTotal: snapshot.currentWeek.planPlanned,
                               actionsDone: snapshot.currentWeek.actionCompleted,
                               actionsTotal: snapshot.currentWeek.actionPlanned, weeks: weeks,
                               explanation: JourneyText.weeksExplanation)
        }
    }

    private static func waypoint(_ m: CoachGoal.Milestone, goal: CoachGoal, next: UUID?) -> Waypoint {
        let shown = goal.kind.shown(m.value)
        let number = String(format: "%.1f", shown).replacingOccurrences(of: ".0", with: "")
        let short = (m.achievedAt ?? m.expectedDate).formatted(.dateTime.day().month(.abbreviated))
        return Waypoint(id: m.id.uuidString, value: shown, unit: goal.kind.shownUnit, text: number + " " + goal.kind.shownUnit,
                        day: StoreReader.localDayKey(m.expectedDate), date: short, isReached: m.achievedAt != nil,
                        isNext: next == m.id, isEdited: m.isCustom,
                        reachedOn: m.achievedAt.map { $0.formatted(.dateTime.day().month().year()) })
    }

    private static func week(_ w: GoalTrackingSnapshot.GoalWeek, isCurrent: Bool) -> Week {
        let state: String
        switch w.state {
        case .successful: state = "kept"
        case .unsuccessful: state = "missed"
        case .protected: state = "protected"
        case .neutral: state = "neutral"
        case .pending: state = "pending"
        }
        return Week(label: w.start.formatted(.dateTime.day().month(.abbreviated)), state: state,
                    spoken: JourneyText.week(w), isCurrent: isCurrent)
    }

    private static func planned(_ id: UUID, plans: CoachPlanStore, scale: EffortScale, today: String) -> [Planned] {
        func line(_ p: PlanProposal, ahead: Bool) -> Planned {
            Planned(title: p.summary(effortScale: scale), status: JourneyText.planStatus(p), state: p.status.rawValue,
                    day: p.day, isAhead: ahead)
        }
        let ahead = plans.commitments(fromDay: today).filter { $0.serves(id) }.prefix(5).map { line($0, ahead: true) }
        let past = plans.proposals.filter { $0.serves(id) && $0.day < today && $0.status.isDecided }
            .sorted { $0.day > $1.day }.prefix(10).map { line($0, ahead: false) }
        return Array(ahead) + Array(past)
    }

    /// Moves, removes or resets waypoints, or writes down something done for the goal.
    static func change(_ op: String, id: UUID, args: [String: Any], reader: StoreReader,
                       now: Date = Date()) async -> CoreGoals.Change {
        if op == "coach.goalLog" {
            let what = (args["text"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !what.isEmpty else { return CoreGoals.Change(ok: false, error: "invalid") }
            let plans = CoachPlanStore.shared
            plans.addUserSession(day: StoreReader.localDayKey(now), time: nil, sport: what, intent: .easy, goalId: id)
            // It already happened: a thing reported afterwards is completed, not scheduled.
            if let logged = plans.proposals.first(where: { $0.serves(id) && $0.sport == what && $0.status != .completed }) {
                plans.complete(logged.id)
            }
            return CoreGoals.Change(ok: true, error: nil)
        }
        let waypoint = (args["waypoint"] as? String).flatMap(UUID.init(uuidString:))
        let changed = try? await CoreGoalState.change(store: reader.store) { context -> CoreGoals.Change in
            guard let goal = context.goals.goal(id: id) else { return CoreGoals.Change(ok: false, error: "missing") }
            switch (args["action"] as? String ?? "", waypoint) {
            case ("reset", _):
                context.goals.resetMilestones(goalId: id, now: now)
            case ("remove", let waypoint?):
                context.goals.removeMilestone(goalId: id, milestoneId: waypoint)
            case ("move", let waypoint?):
                guard let value = (args["value"] as? NSNumber)?.doubleValue, value.isFinite,
                      let day = args["day"] as? String,
                      let date = PeriodGoalTracker.date(day, calendar: .autoupdatingCurrent) else {
                    return CoreGoals.Change(ok: false, error: "invalid")
                }
                context.goals.updateMilestone(goalId: id, milestoneId: waypoint, value: goal.kind.stored(fromShown: value),
                                              expectedDate: date)
            default:
                return CoreGoals.Change(ok: false, error: "invalid")
            }
            return CoreGoals.Change(ok: true, error: nil)
        }
        return changed ?? CoreGoals.Change(ok: false, error: "conflict")
    }
}
