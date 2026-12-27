import Foundation

// The single drinks of a day (#798), shared with Android through the core.
// Analysis migration required: no.

/// One logged drink: a stable id, the amount (ml) and the wall-clock time it was logged. Local-only;
/// persisted as a JSON array per local day. `Codable`/`Equatable` so the list round-trips through
/// UserDefaults and is unit-testable.
struct HydrationEntry: Identifiable, Equatable, Codable {
    let id: UUID
    var amountMl: Int
    var loggedAt: Date

    init(id: UUID = UUID(), amountMl: Int, loggedAt: Date = Date()) {
        self.id = id
        self.amountMl = amountMl
        self.loggedAt = loggedAt
    }
}

/// Pure list operations over the per-day entries (#798). Kept free of persistence/UI so the add / delete /
/// edit / total math is unit-testable in isolation. The day's water moves by `change`, so deleting or editing an
/// entry never touches water that has no entry. Both phones keep their list with these.
enum HydrationEntries {
    /// Append a new entry. A non-positive amount is rejected (returns the list unchanged) so a stray 0/negative
    /// can never enter the list, matching `logHydration`'s no-op-on-non-positive contract.
    /// `id` is the entry's own id when it has one (a drink from the watch carries its write id); an id
    /// already in the list adds nothing, so one drink never shows as two rows.
    static func adding(_ entries: [HydrationEntry], amountMl: Int, at date: Date = Date(),
                       id: UUID = UUID()) -> [HydrationEntry] {
        guard amountMl > 0, !entries.contains(where: { $0.id == id }) else { return entries }
        return entries + [HydrationEntry(id: id, amountMl: amountMl, loggedAt: date)]
    }

    /// Remove the entry with `id` (a no-op if absent).
    static func removing(_ entries: [HydrationEntry], id: UUID) -> [HydrationEntry] {
        entries.filter { $0.id != id }
    }

    /// Set an existing entry's amount. A non-positive amount removes the entry (an edit to 0 is a delete),
    /// keeping the list free of zero rows. Unknown ids are ignored.
    static func updating(_ entries: [HydrationEntry], id: UUID, amountMl: Int) -> [HydrationEntry] {
        guard amountMl > 0 else { return removing(entries, id: id) }
        return entries.map { $0.id == id ? HydrationEntry(id: $0.id, amountMl: amountMl, loggedAt: $0.loggedAt) : $0 }
    }

    /// How far the day's water moves when the list goes from `old` to `new`. The day moves by this and is not set to
    /// the new sum: a day can hold water whose single drinks are unknown (logged on another device, or before the
    /// list existed), and correcting one drink must not take that away.
    static func change(from old: [HydrationEntry], to new: [HydrationEntry]) -> Double { total(new) - total(old) }

    /// A stored day, oldest drink first.
    static func decoded(_ data: Data) -> [HydrationEntry] {
        ((try? JSONDecoder().decode([HydrationEntry].self, from: data)) ?? []).sorted { $0.loggedAt < $1.loggedAt }
    }

    /// The day total (ml) = sum of the entry amounts, each clamped ≥ 0. Always non-negative.
    static func total(_ entries: [HydrationEntry]) -> Double {
        entries.reduce(0) { $0 + Double(max(0, $1.amountMl)) }
    }
}
