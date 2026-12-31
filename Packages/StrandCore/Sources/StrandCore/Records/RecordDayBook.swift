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
        _ = try await change(day, store: store, now: now) { $0.declined = true }
    }

    /// Changes a call as it is stored at this moment, and answers it as it stands then. nil when it is not there.
    private static func change(_ day: String, store: WhoopStore, now: Int, _ change: @Sendable (inout RecordCall) -> Void) async throws -> RecordCall? {
        let row = try await store.updateRaceRecord(.recordCall, id: day, now: now) { json -> String? in
            guard var call = try? JSONDecoder().decode(RecordCall.self, from: Data(json.utf8)) else { return nil }
            change(&call)
            return String(decoding: try JSONEncoder().encode(call), as: UTF8.self)
        }
        return row.flatMap { RaceLibrary.read($0) }
    }

    /// Fills in what became of the open calls. Only that is written: a "Not today" tapped while the sessions were read
    /// stays, and the answer holds it. `today` is a calendar day in `timeZone`, as the sessions' days are.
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
            let stored = try? await change(call.id, store: store, now: now) { c in
                c.outcome = outcome
                c.result = result
            }
            if let stored { out[n] = stored }
        }
        return out
    }

    /// Logged sets as the rules read them, under the id their history is joined under.
    public static func lifts(_ sets: [LoggedReps], timeZone: TimeZone) -> [RecordDay.LoggedSet] {
        sets.map { .init(exerciseId: $0.shownId, day: WallClock.reading($0.startTs, timeZone: timeZone).day, weightKg: $0.weightKg, reps: $0.reps, left: $0.left) }
    }
}
