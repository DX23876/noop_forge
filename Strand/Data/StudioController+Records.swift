import Foundation
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopStore

// The record in reach today (`RecordDay`): the reads behind it, for both phones. The day comes from the guidance both
// phones show already, so the morning advice and the record can never say opposite things. The long history of runs and
// sets is read only on a day that is one for a record at all.
//
// Analysis migration required: no.

struct RecordDayAnswer {
    var day: RecordDay.Day
    /// Every call made so far, the newest first.
    var calls: [RecordCall]
    /// A run is in reach and the wearer allowed the weather, but today's is not here yet: fetch it and ask again.
    var wantsWeather = false
}

extension StudioController {
    private static let recordRunDays = 28, recordSetDays = 365

    /// `load(repo:)` ran before. With `final` the answer stands without the weather and a call is kept.
    func recordDay(guidance: TrainingGuidanceReader.Snapshot?, maxHeartRate: Double?, painReports: String?, final: Bool,
                   now: Int = Int(Date().timeIntervalSince1970), timeZone: TimeZone = .current, repo: any StudioRepository) async -> RecordDayAnswer {
        guard let store = await repo.studioStore() else { return .init(day: .quiet(.waiting), calls: []) }
        var calls = await RecordDayBook.calls(store)
        if calls.contains(where: { $0.outcome == nil }) {
            calls = await RecordDayBook.settle(calls, store: store, today: today, timeZone: timeZone, now: now)
        }
        guard let guidance, let level = MorningAdviceLevel(rawValue: guidance.advice.stance.rawValue) else {
            return .init(day: .quiet(.waiting), calls: calls)
        }
        var input = RecordDay.Input(today: today, now: now, advice: level)
        input.past = calls
        await readDay(guidance, into: &input, store: store, now: now, repo: repo)
        guard RecordDay.asksHistory(input) else { return .init(day: RecordDay.day(input), calls: calls) }

        let rows = await repo.studioWorkoutRows(days: Self.recordRunDays).filter { WorkoutSource.classify($0.source) != .detected && $0.endTs > $0.startTs }
        readLastHard(rows, maxHeartRate: maxHeartRate, into: &input)
        guard RecordDay.asksHistory(input) else { return .init(day: RecordDay.day(input), calls: calls) }

        await readHistory(rows, painReports: painReports, maxHeartRate: maxHeartRate, into: &input, store: store, now: now, timeZone: timeZone)
        let day = RecordDay.day(input)
        guard case .call(let call) = day else { return .init(day: day, calls: calls) }
        if call.goal.isRun, input.weather == nil, !final, await RaceWeatherKeeper.consent(store) == true {
            recordRunDay = today
            return .init(day: .quiet(.waiting), calls: calls, wantsWeather: true)
        }
        do { try await RecordDayBook.keep(call, store: store, now: now) } catch { return .init(day: .quiet(.waiting), calls: calls) }
        return .init(day: day, calls: [call] + calls)
    }

    /// The day itself: how the wearer is, what the plan has, which races are near.
    private func readDay(_ g: TrainingGuidanceReader.Snapshot, into i: inout RecordDay.Input, store: WhoopStore, now: Int, repo: any StudioRepository) async {
        let s = g.safety
        i.limited = g.advice.limitedLane.flatMap { MorningAdviceLane(rawValue: $0.rawValue) }
        i.stop = s.stop
        i.held = s.noPush || s.noProgression || s.noTests || s.noMaxStrengthGoals || (1..<18).contains(repo.studioProfileAge)
        i.unwell = g.advice.reason == .illness
        i.lighter = g.comeback.away || g.comeback.lightWeek || g.lowEnergy
        i.loaded = g.scale.strain.holdsBack || g.recovery == .strained || [g.strengthBand, g.cardioBand].contains(.muchHigher)
        i.waiting = g.advice.state == .waitingForNight
        i.trainedToday = g.advice.state == .done
        i.noFullSpeed = !EnduranceSafety(repo.studioSafety, age: repo.studioProfileAge > 0 ? repo.studioProfileAge : nil).strategies.contains(.allOut)
        let legs: Set<BodyCare.Part> = [.hip, .knee, .ankle, .back]
        i.legsSpared = g.bodyCare.contains { legs.contains($0.part) }
        // What loads a part the wearer spares is no exercise for a record either.
        let muscles = Set(g.bodyCare.flatMap(\.part.muscles))
        if !muscles.isEmpty {
            i.heldExercises = Set(exercises.filter { e in e.primaryMuscleId.map(muscles.contains) ?? false }.map(\.id))
        }

        for p in await PlanPauseBook.all(store) {
            if p.covers(today) { i.unwell = true } else if p.rounds(on: today) > 0 { i.lighter = true }
        }

        let nights = await repo.studioDailyMetrics(fromDay: StudioDay.add(today, -Self.recordRunDays), toDay: today)
        let last = nights.last { $0.day == today }
        i.charge = last?.recovery
        i.sleptMin = last?.totalSleepMin
        let usual = nights.filter { $0.day != today }.compactMap(\.totalSleepMin).filter { $0 > 0 }.sorted()
        if usual.count >= 7 { i.usualSleepMin = usual[usual.count / 2] }
        await loadAppSignals(repo: repo)
        let rough: Set<PlanAdaptation.Because> = [.journalAlcohol, .journalStress, .cycleSymptoms, .sleepDebt]
        i.roughNight = !rough.isDisjoint(with: appSignals)

        if let active {
            i.raceDays = active.goals.goals.filter { $0.kind == .race }.compactMap(\.dueDay)
            if let week = active.weekIndex(of: today), let kind = active.phase(ofWeek: week)?.phase.kind,
               [StudioPhase.Kind.taper, .race, .recovery].contains(kind) { i.lighter = true }
        }
        i.plan = await recordPlan(store: store, now: now)
        if i.plan == .none, g.plannedToday { i.plan = .easyOrRest }
    }

    /// What the one plan of the week has for today. A day with only easy sessions, a rest day and a plan's empty day are the same here.
    private func recordPlan(store: WhoopStore, now: Int) async -> RecordDay.Plan {
        let followed = active != nil ? true : await StudioPlanSync.followed(store: store, today: today)
        guard followed else { return .none }
        let day = await TrainingGuidanceReader.plannedDay(store: store, today: today, now: now, firstWeekday: Calendar.current.firstWeekday)
        let open = (day?.items ?? []).filter(\.status.isOpen)
        // A strength routine carries no word of how hard it is; it is the day for lifting all the same.
        let hard = open.filter { $0.intent == .hard || ($0.family == .strength && $0.intent != .easy && $0.intent != .rest) }.compactMap(\.family)
        return hard.isEmpty ? .easyOrRest : .hard(Set(hard))
    }

    private func readLastHard(_ rows: [WorkoutRow], maxHeartRate: Double?, into i: inout RecordDay.Input) {
        func key(_ ts: Int) -> String { StoreReader.localDayKey(Date(timeIntervalSince1970: TimeInterval(ts))) }
        // Strength has its own spacing by exercise.
        let quiet: Set<PlannedDay.Family> = [.walking, .mobility, .strength]
        let endurance = rows.filter { !quiet.contains(AthleteModelPass.family(sport: $0.sport, kind: .other)) }
        if endurance.contains(where: { $0.avgHr == nil && $0.maxHr == nil && key($0.startTs) > StudioDay.add(today, -StudioDaySession.hardAfterDays) }) {
            i.lastHard = .unknown
        } else if let day = endurance.filter({ AthleteModel.wasHard($0, maxHeartRate: maxHeartRate) }).map({ key($0.startTs) }).max() {
            i.lastHard = .on(day)
        }
        if rows.contains(where: { key($0.startTs) == today && AthleteModelPass.family(sport: $0.sport, kind: .other) != .walking }) { i.trainedToday = true }
    }

    private func readHistory(_ rows: [WorkoutRow], painReports: String?, maxHeartRate: Double?, into i: inout RecordDay.Input, store: WhoopStore, now: Int,
                             timeZone: TimeZone) async {
        i.sets = RecordDayBook.lifts(await LoggedReps.read(store, from: now - Self.recordSetDays * 86_400, to: now), timeZone: timeZone)
        i.heldExercises.formUnion(ExerciseSwap.held(ExerciseSwap.decode(painReports), today: today))
        guard !i.noFullSpeed, !i.legsSpared else { return }
        i.runDays = Array(Set(rows.filter { AthleteModelPass.family(sport: $0.sport, kind: .other) == .running }
            .map { StoreReader.localDayKey(Date(timeIntervalSince1970: TimeInterval($0.startTs))) }))
        let boards = (try? await RouteBook.bests(.running, store: store, timeZone: timeZone))?.boards ?? []
        i.runBests = boards.compactMap { board -> RecordDay.RunBest? in
            board.places.first.map { RecordDay.RunBest(distanceM: board.distanceM, seconds: $0.seconds, day: $0.day, sessionId: $0.sessionId, sessions: board.sessions) }
        }
        guard !i.runBests.isEmpty else { return }
        i.shown = await RunningBook.shown(store: store, maxHeartRate: maxHeartRate, now: now, timeZone: timeZone).stretches
        i.criticalSpeed = profile.criticalSpeed
        if let saved = await RaceWeatherKeeper.saved(WeatherWish.trainingId, store: store), saved.kind == .forecast, saved.wish.day == today {
            // The coolest hour still ahead by daylight: that is when somebody would try it.
            let clock = WallClock.reading(now, timeZone: timeZone)
            let hours = (saved.answers.first?.hours ?? []).filter { $0.day == today && $0.hour >= max(7, clock.minute / 60) && $0.hour <= 21 }
            i.weather = hours.map(\.conditions).min { $0.temperatureC < $1.temperatureC }
        }
    }

    // MARK: Trying it

    /// The run or the lift, ready to start. A lift becomes a routine for the logger.
    func recordSession(_ call: RecordCall, title: String) -> StudioSession {
        RecordDay.session(call, title: title, weekday: StudioDay.weekday(today) ?? .monday)
    }
}
