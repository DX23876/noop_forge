import Foundation
import WhoopStore

/// An answer the coach wrote, taken back exactly (forge rounds 2026-12-17, package D item 1): the coach's journal entry
/// carries a receipt with "Undo", and undo removes what that write added and puts back what it replaced, nothing else.
/// `JournalBook.answer` replaces the wearer's earlier answer for the behaviour on that day, so the write is captured
/// as the difference of the day's own entries before and after it. Analysis migration required: no.
extension JournalBook {
    /// What one write changed on a day.
    public struct WriteChange: Codable, Equatable, Sendable {
        /// The entries the write added (ids).
        public let added: [String]
        /// The wearer's entries it replaced, as they were.
        public let replaced: [JournalEvent]

        public init(added: [String], replaced: [JournalEvent]) {
            self.added = added; self.replaced = replaced
        }

        public var isEmpty: Bool { added.isEmpty && replaced.isEmpty }
    }

    /// The wearer's own entries of a day, the part a write by name can change.
    public static func ownEvents(store: WhoopStore, day: String) async -> [JournalEvent] {
        ((try? await store.journalEvents(from: day, to: day)) ?? []).filter { $0.source == JournalEvent.Source.manual }
    }

    /// The change between the day's own entries before and after a write. An entry kept under its id but rewritten
    /// counts as added and replaced, so undo restores it as it was.
    public static func change(before: [JournalEvent], after: [JournalEvent]) -> WriteChange {
        let old = Dictionary(before.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let new = Dictionary(after.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let added = after.filter { old[$0.id] != $0 }.map(\.id)
        let replaced = before.filter { new[$0.id] != $0 }
        return WriteChange(added: added.sorted(), replaced: replaced.sorted { $0.id < $1.id })
    }

    /// Takes a write back: what it added goes, what it replaced comes back, the mood series following both.
    public static func undo(_ change: WriteChange, store: WhoopStore) async throws {
        try await remove(store: store, eventIds: change.added)
        guard !change.replaced.isEmpty else { return }
        try await store.upsertJournalEvents(change.replaced)
        for event in change.replaced where event.behaviourId == "mood" {
            try await mirrorMood(store: store, day: event.day, id: "mood", scale: event.answer ? event.scale : nil)
        }
    }
}
