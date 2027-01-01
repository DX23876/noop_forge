import XCTest
import StrandAnalytics
import WhoopStore
@testable import StrandCore

/// Stages set by hand: what the wearer said stands over whatever is measured, and the measured night comes back whole.
final class SleepStageEditTests: XCTestCase {
    private typealias Stretch = SleepStageEdit.Stretch
    private let imported = "my-whoop"
    private let computed = "my-whoop-noop"
    private var owners: [String] { [computed, imported] }
    private let bed = 1_700_000_000
    private let hour = 3_600

    private func at(_ hours: Double) -> Int { bed + Int(hours * 3_600) }

    private func stages(_ list: [(Double, Double, String)]) -> String {
        SleepStageCorrection.encode(list.map { Stretch(start: at($0.0), end: at($0.1), stage: $0.2) }) ?? ""
    }

    private func night(_ from: Double = 0, _ to: Double = 8, _ list: [(Double, Double, String)]? = nil) -> CachedSleepSession {
        CachedSleepSession(startTs: at(from), endTs: at(to), efficiency: 0.9, restingHr: 52, avgHrv: 60,
                           stagesJSON: stages(list ?? [(from, from + 1, "light"), (from + 1, from + 2, "deep"), (from + 2, to, "light")]))
    }

    private func rows(_ store: WhoopStore, _ lane: String) async throws -> [CachedSleepSession] {
        try await store.sleepSessions(deviceId: lane, from: bed - hour, to: at(24), limit: 20)
    }

    private func save(_ store: WhoopStore, _ lane: String, _ strokes: [Stretch]) async throws {
        let result = await SleepStageEdit.save(store: store, ownerIds: owners, group: try await rows(store, lane), stretches: strokes)
        if case .failure(let why) = result { XCTFail("refused: \(why)") }
    }

    func testAStrokeLiesOverTheMeasuredStagesAndTheRestStays() {
        let measured = [Stretch(start: 0, end: 100, stage: "light"), Stretch(start: 100, end: 200, stage: "deep")]
        let painted = SleepStageEdit.paint(measured: measured, strokes: [Stretch(start: 60, end: 140, stage: "awake")])
        XCTAssertEqual(painted.stages, [Stretch(start: 0, end: 60, stage: "light"), Stretch(start: 60, end: 140, stage: "wake"),
                                        Stretch(start: 140, end: 200, stage: "deep")])
        // The later stroke wins, and an unknown stage is no stroke.
        let twice = SleepStageCorrection.painted([Stretch(start: 0, end: 50, stage: "rem"), Stretch(start: 20, end: 30, stage: "deep"),
                                                  Stretch(start: 0, end: 50, stage: "dream")])
        XCTAssertEqual(twice.map(\.stage), ["rem", "deep", "rem"])
    }

    func testTheCorrectionSurvivesItsStoredForm() throws {
        let before = SleepStageCorrection.Before(startTsAdjusted: nil, endTs: 200, edited: false)
        let one = try XCTUnwrap(SleepStageCorrection(stretches: [Stretch(start: 5, end: 9, stage: "rem")], measured: stages([(0, 1, "light")]), before: before))
        XCTAssertEqual(SleepStageCorrection(json: one.json), one)
        XCTAssertNil(SleepStageCorrection(stretches: [], measured: "[]", before: before))
        XCTAssertNil(SleepStageCorrection(json: "{}"))
    }

    /// The rebuild and every import come through the upsert: neither may touch what the wearer said.
    func testNoLaterPassReplacesACorrectionAndTheMeasuredNightComesBack() async throws {
        let store = try await WhoopStore.inMemory()
        _ = try await store.upsertSleepSessions([night()], deviceId: computed)
        let measured = try await rows(store, computed)[0]
        try await save(store, computed, [Stretch(start: at(3), end: at(4), stage: "wake")])

        let corrected = try await rows(store, computed)[0]
        XCTAssertTrue(corrected.userEdited)
        XCTAssertNotNil(corrected.stageCorrection)
        XCTAssertEqual(corrected.startTs, measured.startTs)
        XCTAssertEqual(corrected.endTs, measured.endTs)
        XCTAssertEqual(SleepNight.asleepMinutes(corrected.stagesJSON, effectiveStartTs: bed), 420, accuracy: 0.01)

        _ = try await store.upsertSleepSessions([night(0, 9)], deviceId: computed)
        _ = try await store.deleteSupersededDetectedSleep(deviceId: computed, keeping: [night(0.1, 9)])
        let after = try await rows(store, computed)
        XCTAssertEqual(after.map(\.stagesJSON), [corrected.stagesJSON])
        XCTAssertEqual(after.map(\.stageCorrection), [corrected.stageCorrection])

        try await save(store, computed, [])
        let back = try await rows(store, computed)[0]
        XCTAssertFalse(back.userEdited, "a night only its stages were set of is the detector's again")
        XCTAssertNil(back.stageCorrection)
        XCTAssertEqual(SleepStageCorrection.segments(back.stagesJSON), SleepStageCorrection.segments(measured.stagesJSON))
    }

    func testNewReadingsGoUnderTheCorrection() async throws {
        let store = try await WhoopStore.inMemory()
        _ = try await store.upsertSleepSessions([night()], deviceId: computed)
        try await save(store, computed, [Stretch(start: at(3), end: at(4), stage: "wake")])
        let row = try await rows(store, computed)[0]
        let better = stages([(0, 5, "light"), (5, 8, "rem")])
        let write = try XCTUnwrap(EditedSleepHeal.refreshed(row, measured: better))
        XCTAssertEqual(write.stagesJSON, stages([(0, 3, "light"), (3, 4, "wake"), (4, 5, "light"), (5, 8, "rem")]))
        // Saved with another correction in between: the heal's answer is out of date and must not land.
        try await save(store, computed, [Stretch(start: at(1), end: at(2), stage: "rem")])
        let landed = try await store.updateSleepStages(deviceId: computed, detectedStartTs: bed, stagesJSON: write.stagesJSON,
                                                       correction: (was: row.stageCorrection, now: write.correction))
        XCTAssertEqual(landed, 0)
        let current = try await rows(store, computed)[0]
        let again = try XCTUnwrap(EditedSleepHeal.refreshed(current, measured: better))
        let second = try await store.updateSleepStages(deviceId: computed, detectedStartTs: bed, stagesJSON: again.stagesJSON,
                                                       correction: (was: current.stageCorrection, now: again.correction))
        XCTAssertEqual(second, 1)
        let healed = try await rows(store, computed)[0]
        XCTAssertNil(EditedSleepHeal.refreshed(healed, measured: better), "the same staging again changes nothing")
    }

    func testCorrectingTheTimesAfterwardsKeepsTheStagesInsideThem() async throws {
        let store = try await WhoopStore.inMemory()
        _ = try await store.upsertSleepSessions([night()], deviceId: computed)
        try await save(store, computed, [Stretch(start: at(0), end: at(0.5), stage: "wake"), Stretch(start: at(6), end: at(8), stage: "rem")])
        let group = try await rows(store, computed)
        let result = await SleepNightEdit.editTimes(store: store, ownerIds: owners, group: group, newStartTs: at(1), newEndTs: at(7), now: at(10))
        guard case .success = result else { return XCTFail("\(result)") }
        let row = try await rows(store, computed)[0]
        let kept = try XCTUnwrap(SleepStageCorrection(json: row.stageCorrection))
        XCTAssertEqual(kept.stretches, [Stretch(start: at(6), end: at(7), stage: "rem")])
        XCTAssertEqual(SleepStageCorrection.segments(row.stagesJSON)?.last, Stretch(start: at(6), end: at(7), stage: "rem"))

        try await save(store, computed, [])
        let back = try await rows(store, computed)[0]
        XCTAssertTrue(back.userEdited, "the corrected times are the wearer's and stay")
        XCTAssertEqual(back.effectiveStartTs, at(1))
        XCTAssertEqual(back.endTs, at(7))
        XCTAssertNil(back.stageCorrection)
    }

    /// A night in two blocks: each keeps its own part, and sleep set over the gap closes it until it is given back.
    func testASplitNight() async throws {
        let store = try await WhoopStore.inMemory()
        _ = try await store.upsertSleepSessions([night(0, 3), night(3.5, 8)], deviceId: computed)
        let stored = try await rows(store, computed)
        let picture = try XCTUnwrap(SleepStageEdit.picture(stored))
        XCTAssertTrue(picture.measured.contains(Stretch(start: at(3), end: at(3.5), stage: "wake")))

        try await save(store, computed, [Stretch(start: at(2.5), end: at(4), stage: "light")])
        var both = try await rows(store, computed)
        XCTAssertEqual(both.map(\.endTs), [at(3.5), at(8)])
        XCTAssertEqual(both.map(\.userEdited), [true, true])
        let again = try XCTUnwrap(SleepStageEdit.picture(both))
        XCTAssertEqual(again.measured, picture.measured, "the measured night still has its gap")
        XCTAssertEqual(again.strokes, [Stretch(start: at(2.5), end: at(4), stage: "light")])

        try await save(store, computed, [])
        both = try await rows(store, computed)
        XCTAssertEqual(both.map(\.endTs), [at(3), at(8)])
        XCTAssertEqual(both.map(\.userEdited), [false, false])
    }

    func testARefusalWritesNothing() async throws {
        let store = try await WhoopStore.inMemory()
        _ = try await store.upsertSleepSessions([night()], deviceId: imported)
        let group = try await rows(store, imported)
        let awake = await SleepStageEdit.save(store: store, ownerIds: owners, group: group, stretches: [Stretch(start: bed, end: at(8), stage: "wake")])
        guard case .failure(.allAwake) = awake else { return XCTFail("\(awake)") }
        let after = try await rows(store, imported)
        XCTAssertEqual(after, group)

        let totals = CachedSleepSession(startTs: at(12), endTs: at(13), efficiency: nil, restingHr: nil, avgHrv: nil,
                                        stagesJSON: #"{"awake":5,"light":40,"deep":10,"rem":5}"#)
        _ = try await store.upsertSleepSessions([totals], deviceId: imported)
        let untimed = try await rows(store, imported).filter { $0.startTs == at(12) }
        XCTAssertNil(SleepStageEdit.picture(untimed))
        let refused = await SleepStageEdit.save(store: store, ownerIds: owners, group: untimed, stretches: [Stretch(start: at(12), end: at(12.5), stage: "deep")])
        guard case .failure(.noStages) = refused else { return XCTFail("\(refused)") }
    }

    /// Deleted and put back: the correction comes back with the night.
    func testUndoingADeletionBringsTheCorrectionBack() async throws {
        let store = try await WhoopStore.inMemory()
        _ = try await store.upsertSleepSessions([night()], deviceId: computed)
        try await save(store, computed, [Stretch(start: at(3), end: at(4), stage: "rem")])
        let row = try await rows(store, computed)[0]
        let gone = await SleepNightEdit.deleteNight(store: store, ownerIds: owners, detectedStartTs: bed)
        _ = await SleepNightEdit.restore(store: store, rows: [try XCTUnwrap(gone)])
        let back = try await rows(store, computed)
        XCTAssertEqual(back, [row])
    }
}
