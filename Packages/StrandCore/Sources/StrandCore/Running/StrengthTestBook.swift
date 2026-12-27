import Foundation
import StrandTraining
import WhoopStore

// StrengthTestBook.swift: keeps the wearer's test week for strength. There is one at a time; an ended one goes, the sets done
// in it stay as ordinary workouts.
//
// Analysis migration required: no. The wearer's input.

public enum StrengthTestBook {
    public enum Failure: Error { case planNotSaved }
    private static let id = "current"

    /// The week, nil when there is none. A read that failed is an error and not "none".
    public static func current(_ store: WhoopStore) async throws -> StrengthTestWeek? {
        try await store.raceRecords(.strengthTest).first { $0.id == id }.flatMap { RaceLibrary.read($0) }
    }

    /// The mark on a plan day the test takes the place of.
    static let holdReason = "strengthTest"

    /// The strength sessions of the followed Studio plan on the days of the test give way to it: nobody is asked for both.
    public static func hold(_ week: StrengthTestWeek, store: WhoopStore, today: String, now: Int) async throws {
        let days = Set(week.days.map(\.day).filter { $0 >= today })
        try await mark(store: store, today: today, now: now) { row in
            guard days.contains(row.day), row.family == .strength, row.status.isOpen else { return false }
            row.status = .skipped; row.skipReason = holdReason
            return true
        }
    }

    /// Whether the followed Studio plan still asks for strength on `day`.
    public static func planAsks(_ store: WhoopStore, day: String) async -> Bool {
        guard let plan = try? await store.activeStudioPlan()?.plan else { return false }
        return ((try? await store.plannedDays(from: day, to: day, source: .studio)) ?? []).contains {
            StudioMaterialize.belongs($0, to: plan.id) && $0.family == .strength && $0.status.isOpen
        }
    }

    private static func mark(store: WhoopStore, today: String, now: Int, _ change: (inout PlannedDay) -> Bool) async throws {
        guard let plan = try await store.activeStudioPlan()?.plan else { return }
        let rows = try await store.plannedDays(from: today, to: StudioDay.add(today, 14), source: .studio).filter { StudioMaterialize.belongs($0, to: plan.id) }
        let changed = rows.compactMap { old -> PlannedDay? in var row = old; guard change(&row) else { return nil }; row.updatedAt = now; return row }
        if !changed.isEmpty { try await store.upsertPlannedDays(changed) }
    }

    public static func save(_ week: StrengthTestWeek, store: WhoopStore, now: Int) async throws {
        try await RaceLibrary.write(.strengthTest, id: id, week, store: store, now: now)
    }

    /// Puts the week away and gives the plan its coming days back.
    public static func end(_ store: WhoopStore, today: String, now: Int) async throws {
        let trained = Set(try await current(store)?.records.filter { !$0.sets.isEmpty }.map(\.day) ?? [])
        try await mark(store: store, today: today, now: now) { row in
            guard row.status == .skipped, row.skipReason == holdReason, !trained.contains(row.day) else { return false }
            row.status = .planned; row.skipReason = nil
            return true
        }
        try await store.deleteRaceRecord(.strengthTest, id: id)
    }
}
