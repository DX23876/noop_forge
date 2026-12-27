import Foundation
import StrandAnalytics
import WhoopStore

// SessionSpan+Edit.swift: the edit form of a workout, when it moved the start or the end.
//
// The form knows nothing of the original. Saved as it is, an edit of the times would write the shorter workout over the full one, and an edit
// of a shortened workout would lose the way back. So the times go through `set`, and only what the wearer changed besides them is saved on top.
//
// Analysis migration required: no. As for `SessionSpan`.

extension SessionSpan {
    public struct Edit: Encodable, Equatable, Sendable {
        /// Already written. The phone moves its files and has the days scored again, as after `set`.
        public var change: Change
        /// Still to be saved, in place of `over`: the row in force with what the wearer corrected. nil when the times were all.
        public var save: WorkoutRow?
        /// The row in force now.
        public var over: WorkoutRow?
        /// `over` is an import that came back. It stays: `save` is then a row of the wearer's own beside it, and the list shows the two as one.
        public var overIsImport: Bool
    }

    /// nil: the times stand as they were, or this is no workout whose original has to be kept. The phone then saves the edit as ever.
    /// - Parameters:
    ///   - edited: the row the form built.
    ///   - old: the row the form was opened with.
    public static func edit(_ edited: WorkoutRow, of old: WorkoutRow, profile: UserProfile, reader: StoreReader, dismissed: [String] = [], now: Int) async throws -> Edit? {
        let s: Subject
        do { s = try await subject(startTs: old.startTs, sport: old.sport, source: old.source, reader: reader, dismissed: dismissed) } catch Refusal.notFound { return nil }
        guard s.refusal == nil else { return nil }
        let was = state(s)
        // The form's copy of an import starts a second later than the import.
        let from = abs(edited.startTs - was.startTs) <= 1 ? was.startTs : edited.startTs, to = abs(edited.endTs - was.endTs) <= 1 ? was.endTs : edited.endTs
        guard from != was.startTs || to != was.endTs, to - from >= minSeconds else { return nil }

        if from >= was.originalStartTs, to <= was.originalEndTs {
            let change = try await set(startTs: old.startTs, sport: old.sport, source: old.source, from: from, to: to, profile: profile, reader: reader, dismissed: dismissed, now: now)
            let over = try await stored(change, store: reader.store)
            let save = over.map { corrected($0, by: edited, of: old, from: $0.startTs, to: $0.endTs) }
            return Edit(change: change, save: save == over ? nil : save, over: over, overIsImport: false)
        }
        // Beyond what was recorded there is no original to keep. A shortened workout is made whole first, so that nothing is lost.
        guard was.isShortened else { return nil }
        let change = try await restore(startTs: old.startTs, sport: old.sport, source: old.source, reader: reader, dismissed: dismissed, now: now)
        let over = try await stored(change, store: reader.store), isImport = over.map { WorkoutSource.removableImport($0.source) != nil } ?? false
        return Edit(change: change, save: over.map { corrected($0, by: edited, of: old, from: from, to: to, source: isImport ? "manual" : $0.source) }, over: over, overIsImport: isImport)
    }

    private static func stored(_ c: Change, store: WhoopStore) async throws -> WorkoutRow? {
        await SessionMeasures.rows(store: store, from: c.startTs, to: c.startTs).first { $0.row.startTs == c.startTs && $0.row.sport == c.sport && $0.row.source == c.source }?.row
    }

    /// What differs between the form's row and the one it was opened with is the wearer's; everything else is the row's own.
    private static func corrected(_ row: WorkoutRow, by edited: WorkoutRow, of old: WorkoutRow, from: Int, to: Int, source: String? = nil) -> WorkoutRow {
        func whole(_ v: Double?) -> Double? { v.map { $0.rounded() } }
        // The form shows a distance with two decimals of a kilometre or a mile.
        let sameWay = (edited.distanceM ?? 0) == (old.distanceM ?? 0) || abs((edited.distanceM ?? 0) - (old.distanceM ?? 0)) < 10
        return WorkoutRow(startTs: from, endTs: to, sport: edited.sport == old.sport || edited.sport == WorkoutSource.editableSport(old.sport) ? row.sport : edited.sport, source: source ?? row.source,
                          durationS: from == row.startTs && to == row.endTs ? row.durationS : Double(to - from),
                          energyKcal: whole(edited.energyKcal) == whole(old.energyKcal) ? row.energyKcal : edited.energyKcal, avgHr: edited.avgHr == old.avgHr ? row.avgHr : edited.avgHr,
                          maxHr: row.maxHr, strain: row.strain, distanceM: sameWay ? row.distanceM : edited.distanceM, zonesJSON: row.zonesJSON, notes: row.notes, steps: row.steps)
    }
}
