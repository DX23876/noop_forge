import Foundation
import StrandTraining
import WhoopStore

/// What the ready programmes remember: the wearer's movement checks and the weekdays they keep for a programme. Documents in
/// the database (`RaceRecordKind.movementCheck`, `.movementWeek`), so they are part of a backup and both phones read the same.
///
/// Analysis migration required: no. The wearer's own input.
public struct MovementBook: Equatable, Sendable {
    /// The oldest first.
    public var checks: [MovementCheck]
    public var week: MovementWeek

    public init(checks: [MovementCheck] = [], week: MovementWeek = MovementWeek()) {
        self.checks = checks.sorted { $0.day < $1.day }
        self.week = week
    }

    static let weekId = "week"

    /// Nil when the store could not be read, so a page can say so instead of showing an empty book.
    public static func read(_ store: WhoopStore) async -> MovementBook? {
        do {
            let checks = try await store.raceRecords(.movementCheck).compactMap { RaceLibrary.read($0) as MovementCheck? }
            let row = try await store.raceRecord(.movementWeek, id: weekId)
            return MovementBook(checks: checks, week: row.flatMap { RaceLibrary.read($0) } ?? MovementWeek())
        } catch { return nil }
    }

    /// Keeps a check under its day; a second one of a day takes the first one's place. One without a finished test is none.
    @discardableResult
    public static func keep(_ check: MovementCheck, store: WhoopStore, now: Int = Int(Date().timeIntervalSince1970)) async throws -> Bool {
        guard !check.results.isEmpty, StudioDay.weekday(check.day) != nil else { return false }
        try await RaceLibrary.write(.movementCheck, id: check.day, check, store: store, now: now)
        return true
    }

    public static func delete(day: String, store: WhoopStore) async throws {
        try await store.deleteRaceRecord(.movementCheck, id: day)
    }

    /// Keeps a programme on `weekdays`; none lets it go. A read that failed throws before anything is written.
    public static func keep(programme id: String, on weekdays: Set<TrainingWeekday>, store: WhoopStore,
                            now: Int = Int(Date().timeIntervalSince1970)) async throws {
        try await change(store, now: now) { $0.set(id, weekdays) }
    }

    /// A programme that was played: its row for the day goes from the Training tab.
    public static func finished(_ session: StudioSession, on day: String, store: WhoopStore, now: Int = Int(Date().timeIntervalSince1970)) async throws {
        guard let p = MovementProgrammes.named(session) else { return }
        try await change(store, now: now) { $0.finish(p.id, on: day) }
    }

    private static func change(_ store: WhoopStore, now: Int, _ edit: (inout MovementWeek) -> Void) async throws {
        let row = try await store.raceRecord(.movementWeek, id: weekId)
        var week: MovementWeek = row.flatMap { RaceLibrary.read($0) } ?? MovementWeek()
        edit(&week)
        try await RaceLibrary.write(.movementWeek, id: weekId, week, store: store, now: now)
    }
}
