import Foundation
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopStore

/// What a followed plan has for today, for the page of the day's session on both phones: its sessions still to do with their
/// names, lengths and starts, or that they are done, or that today is a rest day. The one plan of the week (`PlannedWeek`)
/// decides, the same rows the Training tab and the guidance read.
///
/// Analysis migration required: no.
enum PlannedDaySession {
    enum Start {
        /// An endurance or mobility session of the Studio plan, played step by step.
        case guided(StudioSession)
        /// A routine for the logger.
        case routine(TrainingRoutine)
        /// The plan's own page takes the answer: a coach day, a running or walking plan.
        case none
    }

    struct Item: Identifiable {
        let id: String
        let title: String
        let minutes: Int?
        let family: PlannedDay.Family
        let start: Start

        var howLong: String? { minutes.flatMap { $0 > 0 ? DaySessionText.about(minutes: $0).words : nil } }
    }

    enum Answer {
        case sessions([Item])
        case done
        case rest(String)
    }
}

extension StudioController {
    /// `load(repo:)` ran before.
    func plannedDay(repo: any StudioRepository, now: Int = Int(Date().timeIntervalSince1970)) async -> PlannedDaySession.Answer? {
        guard let store = await repo.studioStore(),
              let day = await TrainingGuidanceReader.plannedDay(store: store, today: today, now: now, firstWeekday: Calendar.current.firstWeekday)
        else { return nil }
        let items = day.items.filter { $0.intent != .rest }
        let open = items.filter(\.status.isOpen)
        if open.isEmpty {
            if items.contains(where: { $0.status == .done }) { return .done }
            if let active, let next = active.nextSession(after: today) {
                return .rest(String(localized: "Nothing today. Next: \(StudioSessionText.title(next.session)), \(StudioDateText.weekday(next.day))."))
            }
            return .rest(DaySessionText.planRest.words)
        }
        let sessions = active?.sessions(on: today) ?? []
        let week = active?.weekIndex(of: today)
        let routines = open.contains { $0.source == .routine } ? (try? await store.trainingRoutines()) ?? [] : []
        return .sessions(open.map { row in
            var title = row.source == .coach ? WorkoutSource.localizedDisplaySport(row.title) : row.title
            var minutes = row.durationMin, family = row.family ?? .other
            var start = PlannedDaySession.Start.none
            if let step = LadderProgress.step(of: row) { title = TrainingFlagshipText.session(step) }
            if let active, let week, let session = sessions.first(where: { StudioMaterialize.rowId(planId: active.id, week: week, sessionId: $0.id) == row.id }) {
                title = StudioSessionText.title(session)
                minutes = session.minutes
                family = session.family
                switch session.content {
                case .endurance, .mobility: start = .guided(session)
                case .strength:
                    // This session's own routine, never the day's first: a missing one shows no start rather than a wrong one.
                    if let own = StudioMaterialize.routine(of: session, planId: active.id, week: week, among: todayRoutines) { start = .routine(own) }
                default: break
                }
            } else if row.source == .routine, let own = routines.first(where: { $0.id == row.routineId }) {
                start = .routine(own)
            }
            return PlannedDaySession.Item(id: row.id, title: title, minutes: minutes, family: family, start: start)
        })
    }
}
