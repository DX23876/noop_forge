import Foundation
import StrandTraining
import WhoopStore

/// The calls of the record day: kept as they were made, and settled once the day shows what came of them.
///
/// Analysis migration required: no.
public enum RecordDayBook {
    /// Every call, the newest first.
    public static func calls(_ store: WhoopStore) async -> [RecordCall] {
        ((try? await store.raceRecords(.recordCall)) ?? []).compactMap { RaceLibrary.read($0) as RecordCall? }.sorted { $0.day > $1.day }
    }

    /// Keeps a call the first time it is shown; a day has one, and it never changes afterwards.
    public static func keep(_ call: RecordCall, store: WhoopStore, now: Int) async throws {
        guard try await store.raceRecord(.recordCall, id: call.id) == nil else { return }
        try await RaceLibrary.write(.recordCall, id: call.id, call, store: store, now: now)
    }

    /// "Not today": takes the card away for that day.
    public static func decline(day: String, store: WhoopStore, now: Int) async throws {
        guard let row = try await store.raceRecord(.recordCall, id: day), var call: RecordCall = RaceLibrary.read(row) else { return }
        call.declined = true
        try await RaceLibrary.write(.recordCall, id: day, call, store: store, now: now)
    }

    /// Fills in what became of the open calls. `today` is a calendar day in `timeZone`, as the sessions' days are.
    @discardableResult
    public static func settle(_ calls: [RecordCall], store: WhoopStore, today: String, timeZone: TimeZone, now: Int) async -> [RecordCall] {
        var out = calls
        for (n, call) in calls.enumerated() where call.outcome == nil {
            guard let from = WallClock.moment(day: call.day, minute: 0, timeZone: timeZone),
                  let to = WallClock.moment(day: WallClock.shift(call.day, by: 1), minute: 0, timeZone: timeZone) else { continue }
            var runs: [Double] = [], sets: [RecordDay.LoggedSet] = []
            if case .run(let meters, _) = call.goal {
                let sessions = (try? await RouteDigests.sessions(store: store, tracks: false, families: [.running], from: from, timeZone: timeZone)) ?? []
                runs = sessions.filter { $0.startTs < to }.compactMap { s in s.marks.first { $0.distanceM == meters }?.seconds }
            } else {
                sets = lifts(await LoggedReps.read(store, from: from, to: to - 1), timeZone: timeZone)
            }
            guard let (outcome, result) = RecordDay.outcome(call, runs: runs, sets: sets, today: today) else { continue }
            // A route may arrive a day late from a watch; "nobody tried" is only said after that.
            if outcome == .notTried, let d = StudioDay.days(from: call.day, to: today), d < 3 { continue }
            out[n].outcome = outcome
            out[n].result = result
            try? await RaceLibrary.write(.recordCall, id: call.id, out[n], store: store, now: now)
        }
        return out
    }

    /// Logged sets as the rules read them, under the id their history is joined under.
    public static func lifts(_ sets: [LoggedReps], timeZone: TimeZone) -> [RecordDay.LoggedSet] {
        sets.map { .init(exerciseId: $0.shownId, day: WallClock.reading($0.startTs, timeZone: timeZone).day, weightKg: $0.weightKg, reps: $0.reps, left: $0.left) }
    }
}
