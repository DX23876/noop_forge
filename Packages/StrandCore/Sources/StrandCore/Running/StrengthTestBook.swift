import Foundation
import StrandTraining
import WhoopStore

// StrengthTestBook.swift: keeps the wearer's test week for strength. There is one at a time; an ended one goes, the sets done
// in it stay as ordinary workouts.
//
// Analysis migration required: no. The wearer's input.

public enum StrengthTestBook {
    private static let id = "current"

    public static func current(_ store: WhoopStore) async -> StrengthTestWeek? {
        ((try? await store.raceRecords(.strengthTest)) ?? []).first { $0.id == id }.flatMap { RaceLibrary.read($0) }
    }

    public static func save(_ week: StrengthTestWeek, store: WhoopStore, now: Int) async throws {
        try await RaceLibrary.write(.strengthTest, id: id, week, store: store, now: now)
    }

    public static func end(_ store: WhoopStore) async throws { try await store.deleteRaceRecord(.strengthTest, id: id) }
}
