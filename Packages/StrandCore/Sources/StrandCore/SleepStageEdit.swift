import Foundation
import StrandAnalytics
import WhoopStore

/// Setting the stages of a night by hand, and giving it back to the measured ones: one implementation for both phones.
///
/// The wearer hands in every stretch they set, always the whole list, so saving twice is saving once and an empty list is
/// "Back to measured". What was measured stays beside it in the row (`SleepStageCorrection`), and the row counts as one
/// the wearer corrected (`userEdited`), which is what keeps every import, sync and rebuild away from it.
public enum SleepStageEdit {
    public typealias Stretch = SleepStageCorrection.Stretch

    /// What the stage editor draws: the night as measured and what the wearer has set in it.
    public struct Picture: Equatable, Sendable {
        public var start: Int, end: Int
        public var measured: [Stretch], strokes: [Stretch]
    }

    /// The night as a list of stretches with the minutes of each stage.
    public struct Painted: Equatable, Sendable {
        public var stages: [Stretch], strokes: [Stretch]
        public var wake = 0.0, light = 0.0, deep = 0.0, rem = 0.0
    }

    // MARK: Drawing

    /// Nil for a night without times for its stages. The gap between two blocks of a split night is awake, as every page
    /// shows it.
    public static func picture(_ group: [CachedSleepSession]) -> Picture? {
        let rows = group.map(Row.init).sorted { $0.start < $1.start }
        guard let first = rows.first, rows.contains(where: { $0.segments != nil }) else { return nil }
        var measured: [Stretch] = [], strokes: [Stretch] = []
        var reached = first.start
        for row in rows {
            if row.start > reached { measured.append(Stretch(start: reached, end: row.start, stage: "wake")) }
            measured.append(contentsOf: row.segments ?? [])
            strokes.append(contentsOf: row.correction?.stretches ?? [])
            reached = max(reached, row.end)
        }
        let night = SleepStageCorrection.overlay([], with: measured)
        guard let from = night.first?.start, let to = night.last?.end else { return nil }
        return Picture(start: from, end: to, measured: night, strokes: SleepStageCorrection.painted(strokes))
    }

    /// `strokes` laid over the measured night, in the order they were made.
    public static func paint(measured: [Stretch], strokes: [Stretch]) -> Painted {
        let kept = SleepStageCorrection.painted(strokes)
        var out = Painted(stages: SleepStageCorrection.overlay(measured, with: kept), strokes: kept)
        for one in out.stages {
            let minutes = Double(one.end - one.start) / 60
            switch one.stage {
            case "light": out.light += minutes
            case "deep": out.deep += minutes
            case "rem": out.rem += minutes
            default: out.wake += minutes
            }
        }
        return out
    }

    // MARK: Writing

    /// A stored row with its window and measured stages as they were before any stage was set by hand.
    private struct Row {
        let session: CachedSleepSession
        let correction: SleepStageCorrection?
        let before: SleepStageCorrection.Before
        let start: Int, end: Int
        let measuredJSON: String?
        let segments: [Stretch]?

        init(_ session: CachedSleepSession) {
            let correction = SleepStageCorrection(json: session.stageCorrection)
            let before = correction?.before
                ?? .init(startTsAdjusted: session.startTsAdjusted, endTs: session.endTs, edited: session.userEdited)
            let start = before.startTsAdjusted ?? session.startTs
            let json = correction?.measured ?? session.stagesJSON
            let timed = SleepStageCorrection.segments(json) != nil
            // A block that was stretched over the gap behind it goes back to its own length first.
            let own = timed ? SleepWindowReclip.reclip(stagesJSON: json, sessionStart: session.effectiveStartTs,
                                                       oldEnd: session.endTs, newStart: start, newEnd: before.endTs) : nil
            self.session = session
            self.correction = correction
            self.before = before
            self.start = start
            self.end = before.endTs
            self.measuredJSON = own
            self.segments = SleepStageCorrection.segments(own)
        }
    }

    /// Give the night `group` the stages in `stretches` over its measured ones; none gives it back to them.
    ///
    /// The rows are read again by their keys, so a page that is a moment old writes the night as it is stored now. A
    /// stretch of sleep over the gap between two blocks belongs to the block before it, which then reaches to the next.
    public static func save(store: WhoopStore, ownerIds: [String], group: [CachedSleepSession],
                            stretches: [Stretch]) async -> Result<SleepNightEdit.EditSuccess, SleepNightEdit.Failure> {
        guard !group.isEmpty else { return .failure(.noBlocks) }
        let replaced = await store.databaseFileWasReplaced()
        guard !replaced else { return .failure(.storeReplaced) }
        let stored = await SleepNightEdit.rows(store: store, ownerIds: ownerIds, keys: group.map(SleepNightEdit.BlockKey.init))
        // A block the store no longer holds is no longer part of the night, as in a correction of the times.
        guard !stored.isEmpty, stored.allSatisfy({ $0.deviceId != nil }) else {
            return .failure(.ownerUnresolved)
        }
        let strokes = SleepStageCorrection.painted(stretches)
        let plan = Self.plan(stored, strokes: strokes)
        if !strokes.isEmpty {
            guard !plan.writes.isEmpty else { return .failure(.noStages) }
            guard plan.asleepMinutes > 0 else { return .failure(.allAwake) }
        }
        do {
            try await store.applySleepStages(plan.writes)
        } catch let error as SleepGroupEditError {
            switch error {
            case .storeFileReplaced: return .failure(.storeReplaced)
            case .rowMissing: return .failure(.ownerUnresolved)
            case .duplicateTarget: return .failure(.writeFailed)
            }
        } catch {
            return .failure(.writeFailed)
        }
        let ends = stored.map(\.endTs) + plan.writes.map(\.endTs)
        return .success(SleepNightEdit.EditSuccess(retired: [], affectedWakeDays: Set(ends.map(StoreReader.sleepEndDayKey)),
                                                   requiresLocalRescore: plan.writes.contains { $0.deviceId.hasSuffix("-noop") },
                                                   edited: plan.writes.count))
    }

    /// The rows to write and how much sleep the night has afterwards.
    static func plan(_ stored: [CachedSleepSession],
                     strokes: [Stretch]) -> (writes: [WhoopStore.SleepStageMutation], asleepMinutes: Double) {
        let rows = stored.map(Row.init).sorted { $0.start < $1.start }
        var writes: [WhoopStore.SleepStageMutation] = []
        var asleep = 0.0
        for (index, row) in rows.enumerated() {
            guard let deviceId = row.session.deviceId, let own = row.measuredJSON, let segments = row.segments else {
                asleep += SleepNight.asleepMinutes(row.session.stagesJSON, effectiveStartTs: row.session.effectiveStartTs)
                continue
            }
            var end = row.end, measured = own
            if index + 1 < rows.count, rows[index + 1].start > row.end {
                let next = rows[index + 1].start
                let sleptThrough = strokes.contains { $0.stage != "wake" && $0.start < next && $0.end > row.end }
                if sleptThrough, let longer = SleepWindowReclip.reclip(stagesJSON: own, sessionStart: row.start, oldEnd: row.end,
                                                                       newStart: row.start, newEnd: next) {
                    end = next
                    measured = longer
                }
            }
            let mine = SleepStageCorrection.clipped(strokes, start: row.start, end: end)
            if let correction = SleepStageCorrection(stretches: mine, measured: measured, before: row.before),
               let stages = correction.applied, let json = correction.json {
                asleep += SleepStageCorrection.asleepMinutes(SleepStageCorrection.segments(stages) ?? [])
                writes.append(.init(deviceId: deviceId, detectedStartTs: row.session.startTs,
                                    startTsAdjusted: row.before.startTsAdjusted, endTs: end, userEdited: true,
                                    stagesJSON: stages, stageCorrection: json))
            } else {
                asleep += SleepStageCorrection.asleepMinutes(segments)
                guard row.correction != nil else { continue }
                writes.append(.init(deviceId: deviceId, detectedStartTs: row.session.startTs,
                                    startTsAdjusted: row.before.startTsAdjusted, endTs: row.end, userEdited: row.before.edited,
                                    stagesJSON: own, stageCorrection: nil))
            }
        }
        return (writes, asleep)
    }

    /// The stages set by hand after the wearer corrected the bed or wake time from `[from, to]` to `[newStart, newEnd]`:
    /// what lies inside the new window stays, over the measured stages of that window (`staged` where the raw readings
    /// were staged again). From then on the corrected times are the row's own, so "Back to measured" keeps them.
    static func moved(_ correction: SleepStageCorrection, from: Int, to: Int, newStart: Int, newEnd: Int,
                      staged: String?) -> (stagesJSON: String, correction: String?) {
        let measured = staged ?? SleepWindowReclip.reclip(stagesJSON: correction.measured, sessionStart: from, oldEnd: to,
                                                          newStart: newStart, newEnd: newEnd) ?? correction.measured
        let kept = SleepStageCorrection.clipped(correction.stretches, start: newStart, end: newEnd)
        guard let next = SleepStageCorrection(stretches: kept, measured: measured,
                                              before: .init(startTsAdjusted: newStart, endTs: newEnd, edited: true)),
              let stages = next.applied, let json = next.json else { return (measured, nil) }
        return (stages, json)
    }
}
