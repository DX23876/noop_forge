import Foundation
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopStore

// One session for a day without a plan (`StudioDaySession`): the reads behind it, for both phones. The day itself comes
// from the guidance both phones show already (`TrainingGuidanceReader.Snapshot`), so the session and the morning advice
// are one answer.
//
// Analysis migration required: no.

extension StudioController {
    /// How far back "usually" looks.
    private static let usualDays = 28

    /// Today's session, its alternatives, or why there is none. `minutes` is what the wearer has today, nil without a word.
    /// Without a snapshot the morning advice is not read yet and nothing is said.
    func daySession(guidance: TrainingGuidanceReader.Snapshot?, minutes: Int?, place: PlanIntent.Place?, maxHeartRate: Double?,
                    limits: PlanLimits, equipmentProfiles: String?, painReports: String?, repo: any StudioRepository) async -> StudioDaySession.Day {
        guard let guidance, let level = MorningAdviceLevel(rawValue: guidance.advice.stance.rawValue) else { return .waiting }
        var input = StudioDaySession.Input(today: today, advice: level)
        input.limited = guidance.advice.limitedLane.flatMap { MorningAdviceLane(rawValue: $0.rawValue) }
        input.stop = guidance.safety.stop || limits.stop
        input.waiting = guidance.advice.state == .waitingForNight
        input.trainedToday = guidance.advice.state == .done
        input.spare = Set(guidance.bodyCare.map(\.part))
        input.planned = await followsPlan(guidance: guidance, repo: repo)
        if let store = await repo.studioStore() {
            let pauses = await PlanPauseBook.all(store)
            if let p = pauses.first(where: { $0.covers(today) }) {
                // Around an injured area training goes on: with the plan, or here without what loads it.
                let around = !p.seeDoctor && !p.parts.isEmpty && (active?.pause(on: today)?.around ?? true)
                if around { input.spare.formUnion(p.parts) } else { input.pause = p.seeDoctor ? .doctor : .away }
            }
            input.easeRounds = pauses.map { $0.rounds(on: today) }.max() ?? 0
        }
        input.noHard = guidance.safety.noPush || guidance.safety.noProgression || guidance.comeback.lightWeek || guidance.lowEnergy
        input.minutes = minutes.map { min(180, max(10, $0)) }
        for offer in guidance.offers {
            switch offer {
            case .cardio(let sport, let m):
                input.cardioRoom = m
                input.offered = AthleteModelPass.family(sport: sport, kind: .other)
            case .strength: input.strengthOffered = true
            default: break
            }
        }
        if let week = guidance.thisWeek {
            input.strengthDays = week.strengthDays
            input.strengthTarget = week.target.strengthDaysLow
        }

        func key(_ ts: Int) -> String { StoreReader.localDayKey(Date(timeIntervalSince1970: TimeInterval(ts))) }
        let rows = await repo.studioWorkoutRows(days: Self.usualDays).filter { WorkoutSource.classify($0.source) != .detected && $0.endTs > $0.startTs }
        input.usual = StudioDaySession.Usual.read(rows.map {
            (AthleteModelPass.family(sport: $0.sport, kind: .other), key($0.startTs), Int(($0.durationS ?? Double($0.endTs - $0.startTs)) / 60))
        })
        input.lastHardDay = rows.filter { AthleteModel.wasHard($0, maxHeartRate: maxHeartRate) }.map { key($0.startTs) }.max()
        let gentle: Set<PlannedDay.Family> = [.walking, .mobility]
        input.hardUnknown = rows.contains {
            $0.avgHr == nil && $0.maxHr == nil && !gentle.contains(AthleteModelPass.family(sport: $0.sport, kind: .other))
                && key($0.startTs) > StudioDay.add(today, -StudioDaySession.hardAfterDays)
        }
        let history = await repo.studioStrengthHistory(days: Self.usualDays).sessions
        input.lastStrengthDay = history.map { key($0.startTs) }.max()

        let day = StudioDaySession.day(input, profile: profile)
        guard case .session(let first, let others) = day, ([first] + others).contains(where: { $0.family == .strength }) else { return day }
        // The exercises come from the engine that makes the plans, with the wearer's equipment, joints and experience.
        var recent: [String: Int] = [:]
        for s in history.filter({ key($0.startTs) >= StudioDay.add(today, -10) }) {
            for id in s.exercises.compactMap(\.source.templateId) { recent[id, default: 0] += 1 }
        }
        var filled: [StudioDaySession.Choice?] = []
        for c in [first] + others {
            filled.append(c.family == .strength
                ? await dayStrength(c, place: place, limits: limits, equipmentProfiles: equipmentProfiles, painReports: painReports, recent: recent) : c)
        }
        let kept = filled.compactMap { $0 }
        return kept.first.map { .session($0, others: Array(kept.dropFirst())) } ?? .rest([])
    }

    /// A Studio plan, a programme on its days or the older running and walking plan: they speak for the day.
    private func followsPlan(guidance: TrainingGuidanceReader.Snapshot, repo: any StudioRepository) async -> Bool {
        if active != nil || guidance.offers.contains(where: { if case .planned = $0 { return true } else { return false } }) { return true }
        guard let store = await repo.studioStore() else { return false }
        return await StudioPlanSync.followed(store: store, today: today)
    }

    /// The one line under "Start training", nil on a day that needs none: a plan speaks for it, it is done, or the safety
    /// note above says what comes first.
    static func dayLine(_ day: StudioDaySession.Day) -> String? {
        switch day {
        case .stop, .paused(.doctor), .planned, .done: return nil
        case .session(let c, _): return "\(DaySessionText.what(c).words). \(DaySessionText.howLong(c).words)"
        case .paused, .waiting, .rest: return DaySessionText.day(day)?.words
        }
    }

    private func dayStrength(_ choice: StudioDaySession.Choice, place: PlanIntent.Place?, limits: PlanLimits, equipmentProfiles: String?,
                             painReports: String?, recent: [String: Int]) async -> StudioDaySession.Choice? {
        let steps = StudioFirstSteps(wish: .strength, minutes: choice.minutes, place: place ?? drafts.first?.setup.place ?? .home, startedOn: today)
        var b = StudioBuilderState()
        b.goals = steps.wish.goals
        b.setup = steps.setup(experience: profile.experience)
        b.availability = steps.probe(today: today)
        b.openEndedWeeks = StudioFirstSteps.weeks
        var request = b.request(profile: profile, limits: limits, today: today, age: age, preferred: [],
                                equipmentProfiles: equipmentProfiles, painReports: painReports)
        request.startDay = today
        guard let plan = await solved(request) else { return nil }
        let checked = validated(plan, limits: limits).plan
        return StudioDaySession.picked(choice, from: checked, recentExercises: recent)
    }
}
