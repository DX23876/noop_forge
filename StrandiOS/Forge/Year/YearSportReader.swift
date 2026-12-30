#if os(iOS)
import Foundation
import StrandCore
import StrandTraining
import WhoopStore

/// Reads the year in sport, the medals and the suggestion for the week for the pages of this folder. It only gathers what the
/// core asks for (`YearInSport`, `Medals`, `Quests`, `AfterWorkout`), as `CoreYear` and `CoreMedals` do on Android.
///
/// Analysis migration required: no.
@MainActor
enum YearSportReader {
    private static var now: Int { Int(Date().timeIntervalSince1970) }

    /// As the wearer entered it, nil when nothing was entered.
    static var sex: String? { UserDefaults.standard.string(forKey: "profile.sex").flatMap { $0.isEmpty ? nil : $0 } }

    /// The goals the wearer closed as reached.
    private static var reachedGoals: [TrainingFacts.Goal] {
        CoachGoalStore.shared.goals.compactMap { goal in
            guard let closure = goal.closure, closure.kind == .achieved else { return nil }
            return TrainingFacts.Goal(id: goal.id.uuidString, title: goal.title,
                                      day: WallClock.reading(Int(closure.date.timeIntervalSince1970), timeZone: .current).day,
                                      target: goal.target, unit: goal.kind.unit.isEmpty ? nil : goal.kind.unit)
        }
    }

    private static func reader(_ repo: Repository) async -> StoreReader? {
        await repo.storeHandle().map { repo.storeReader($0) }
    }

    private static func guidance(_ repo: Repository) async -> TrainingGuidanceReader.Snapshot? {
        if repo.trainingGuidance == nil { await repo.refreshTrainingGuidance() }
        return repo.trainingGuidance
    }

    // MARK: The year

    static func door(_ repo: Repository) async throws -> YearSportDoor? {
        guard let reader = await reader(repo) else { return nil }
        return try await YearInSport.entry(reader: reader, dismissedDetectedSpans: repo.dismissedDetectedWorkoutSpans, now: now, timeZone: .current)
            .map(YearSportDoor.init)
    }

    /// One year, or without a number the one the page opens with. Nil when the store is not there.
    static func year(_ repo: Repository, _ year: Int?) async throws -> YearInSport? {
        guard let reader = await reader(repo) else { return nil }
        let source = try await YearInSport.source(reader: reader, goals: reachedGoals, dismissedDetectedSpans: repo.dismissedDetectedWorkoutSpans,
                                                  now: now, timeZone: .current)
        return await YearInSport.read(source, year: year ?? source.openingYear, reader: reader)
    }

    // MARK: Medals

    /// The growing medals (`MedalSeries`) with their steps and what comes next.
    static func collection(_ repo: Repository) async throws -> MedalCollection? {
        guard let reader = await reader(repo) else { return nil }
        let read = try await medals(repo, reader)
        return MedalCollection(read.standings, records: read.records, person: person)
    }

    /// The person the medals' drawings show, from the profile.
    private static var person: MedalSeries.Person? {
        let d = UserDefaults.standard
        return MedalSeries.Person(sex: d.string(forKey: "profile.sex") ?? "", bodyFormulaSex: d.string(forKey: "profile.bodyFormulaSex") ?? "")
    }

    static func seen(_ ids: [String], repo: Repository) async {
        guard !ids.isEmpty, let store = await repo.storeHandle() else { return }
        // Not written down: they are marked as new once more the next time.
        try? await store.markMedalsSeen(ids, at: now)
    }

    private static func medals(_ repo: Repository, _ reader: StoreReader) async throws -> (standings: [MedalSeries.Standing], records: [Medals.Medal]) {
        let quiet = await guidance(repo)?.safety.noCelebrations ?? false
        return try await MedalSeries.sync(reader: reader, goals: reachedGoals, weekGoals: PeriodGoalStore.shared.reachedWeeks,
                                          dismissedDetectedSpans: repo.dismissedDetectedWorkoutSpans, now: now, timeZone: .current, quiet: quiet,
                                          units: MedalCollection.units)
    }

    /// What a workout just saved brought, as one line.
    static func news(_ repo: Repository, row: WorkoutRow) async throws -> AfterWorkoutNews? {
        guard let reader = await reader(repo), let key = await SessionMeasures.key(startTs: row.startTs, sport: row.sport, store: reader.store) else { return nil }
        let quiet = await guidance(repo)?.safety.noCelebrations ?? false
        let read = try await medals(repo, reader)
        let answer = try await AfterWorkout.read(
            key, source: row.source, medals: read.records, quiet: quiet,
            reader: reader, dismissed: repo.dismissedDetectedWorkoutSpans, timeZone: .current)
        let day = WallClock.reading(key.startTs, timeZone: .current).day
        return AfterWorkoutNews(answer, earned: quiet ? nil : MedalCollection.earned(read.standings, on: day, start: key.startTs, person: person))
    }

    // MARK: The week

    static func suggestion(_ repo: Repository) async throws -> WeekSuggestion? {
        guard let reader = await reader(repo), let board = try await board(repo, reader) else { return nil }
        return WeekSuggestion(board)
    }

    /// Takes a suggestion, leaves it, or with nil takes the answer back.
    static func answer(_ choice: Quests.Choice?, kind id: String, repo: Repository) async throws -> WeekSuggestion? {
        guard let kind = Quests.Kind(rawValue: id), let reader = await reader(repo), let before = try await board(repo, reader) else { return nil }
        if let choice {
            // No longer offered (the week has turned): the board read below shows what is.
            if case .success(let row) = Quests.choose(choice, kind: kind, board: before, now: now) { try await reader.store.saveQuest(row) }
        } else {
            try await reader.store.deleteQuest(weekStart: before.weekStart, kind: kind.rawValue)
        }
        return try await board(repo, reader).flatMap(WeekSuggestion.init)
    }

    private static func board(_ repo: Repository, _ reader: StoreReader) async throws -> Quests.Board? {
        guard let s = await guidance(repo) else { return nil }
        return try await Quests.read(
            reader: reader, advice: Quests.Advice(stance: s.advice.stance, noProgression: s.safety.noProgression || s.safety.stop,
                                                  comeback: s.comeback.away || s.comeback.lightWeek),
            now: now, timeZone: .current, firstWeekday: TrainingWeekStart.stored().firstWeekday,
            dismissedDetectedSpans: repo.dismissedDetectedWorkoutSpans)
    }

    // MARK: Photos of the states

    /// `--demo-year <word>`: the state or the card a picture of the page shows (DEBUG only).
    static var demo: String? {
        #if DEBUG
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--demo-year"), i + 1 < args.count else { return nil }
        return args[i + 1]
        #else
        return nil
        #endif
    }
}
#endif
