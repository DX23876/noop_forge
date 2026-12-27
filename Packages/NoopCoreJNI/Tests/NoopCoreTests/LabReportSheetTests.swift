import XCTest
import StrandImport
import WhoopStore
@testable import NoopCore

/// The review of a lab report (`LabReportSheet`): what may be ticked from the start, that nothing is stored before the yes, and that
/// a report read twice is one result.
final class LabReportSheetTests: XCTestCase {
    private func sheet(_ store: WhoopStore) async -> LabReportSheet.Sheet { await sheet(LabReportSheet.demoText, store) }
    private func sheet(_ text: String, _ store: WhoopStore) async -> LabReportSheet.Sheet {
        await LabReportSheet.read(LabReport.read(text), store: store, deviceId: "test")
    }
    private func receipt(_ saved: LabReportSheet.Saved, line: UInt = #line) throws -> LabReportSheet.Receipt {
        guard case .stored(let receipt) = saved else { XCTFail("\(saved)", line: line); throw XCTSkip("not stored") }
        return receipt
    }
    private func ticked(_ sheet: LabReportSheet.Sheet) -> Set<String> { Set(sheet.values.filter(\.takes).map(\.id)) }

    func testOnlyClearValuesAreTickedAndReadingStoresNothing() async throws {
        let store = try await WhoopStore.inMemory(), read = await sheet(store)
        XCTAssertEqual(read.day, "2026-11-12")
        XCTAssertTrue(read.clear.allSatisfy { $0.takes && $0.doubts.isEmpty })
        XCTAssertTrue(read.clear.contains { $0.finding.markerKey == "ferritin" && $0.line.contains("55") })
        let glucose = try XCTUnwrap(read.check.first { $0.finding.markerKey == "fasting_glucose" })
        XCTAssertFalse(glucose.takes)
        XCTAssertEqual(glucose.doubts, [LabReportSheet.doubt(.fasting)])
        XCTAssertFalse(read.left.isEmpty)
        XCTAssertTrue(read.left.allSatisfy { !$0.line.isEmpty && !$0.reason.isEmpty })
        let stored = try await store.labMarkers(deviceId: "test", markerKey: "ferritin")
        XCTAssertTrue(stored.isEmpty)
    }

    func testTheSameReportTwiceIsOneResult() async throws {
        let store = try await WhoopStore.inMemory(), first = await sheet(store)
        let done = try receipt(await LabReportSheet.save(first, ticked: ticked(first), store: store, deviceId: "test"))
        XCTAssertEqual(done.saved.count, first.clear.count)
        let again = await sheet(store)
        XCTAssertTrue(again.clear.allSatisfy { !$0.takes && $0.note != nil })
        let back = await LabReportSheet.undo(done, store: store)
        XCTAssertTrue(back)
        let stored = try await store.labMarkers(deviceId: "test", markerKey: "ferritin")
        XCTAssertTrue(stored.isEmpty)
    }

    /// Taking back a value that replaced another one brings the other one back.
    func testUndoBringsBackWhatWasReplaced() async throws {
        let store = try await WhoopStore.inMemory()
        let one = await sheet("Blood sample taken 12.11.2026\nFerritin 55 µg/l 30 - 400", store)
        _ = try receipt(await LabReportSheet.save(one, ticked: ["0"], store: store, deviceId: "test"))
        let two = await sheet("Blood sample taken 12.11.2026\nFerritin 65 µg/l 30 - 400", store)
        XCTAssertNotNil(two.values.first?.note)
        XCTAssertEqual(two.values.first?.takes, false)
        let done = try receipt(await LabReportSheet.save(two, ticked: ["0"], store: store, deviceId: "test"))
        var values = try await store.labMarkers(deviceId: "test", markerKey: "ferritin").map(\.value)
        XCTAssertEqual(values, [65])
        _ = await LabReportSheet.undo(done, store: store)
        values = try await store.labMarkers(deviceId: "test", markerKey: "ferritin").map(\.value)
        XCTAssertEqual(values, [55])
    }

    func testWithoutADayNothingIsStored() async throws {
        let store = try await WhoopStore.inMemory(), read = await sheet("Ferritin 55 µg/l 30 - 400", store)
        XCTAssertNil(read.day)
        guard case .refused = await LabReportSheet.save(read, ticked: ["0"], store: store, deviceId: "test") else { return XCTFail("stored without a day") }
        let dated = await LabReportSheet.on("2026-11-12", read, store: store, deviceId: "test")
        let done = try receipt(await LabReportSheet.save(dated, ticked: ["0"], store: store, deviceId: "test"))
        XCTAssertEqual(done.saved.map(\.day), ["2026-11-12"])
    }

    func testACorrectedNumberCountsAndAnImpossibleOneDoesNot() async throws {
        let store = try await WhoopStore.inMemory(), read = await sheet("Blood sample taken 12.11.2026\nFerritin 55 µg/l 30 - 400", store)
        let value = try XCTUnwrap(read.values.first)
        XCTAssertNil(LabReportSheet.corrected(value, typed: "abc"))
        XCTAssertNil(LabReportSheet.corrected(value, typed: "99999999"))
        let fixed = try XCTUnwrap(LabReportSheet.corrected(value, typed: "56,5"))
        XCTAssertEqual(fixed.finding.value, 56.5)
        XCTAssertTrue(fixed.takes)
        // Whether it was taken fasting is not answered by the number.
        let other = await sheet("Glucose 92 mg/dl 70 - 99", store)
        let glucose = try XCTUnwrap(other.values.first)
        XCTAssertEqual(LabReportSheet.corrected(glucose, typed: "5.2")?.doubts, [LabReportSheet.doubt(.fasting)])
    }

    func testEmptyPagesAndTooManyPagesAreSaid() async throws {
        let store = try await WhoopStore.inMemory()
        let empty = await sheet("", store)
        XCTAssertNotNil(empty.problem)
        XCTAssertTrue(empty.values.isEmpty)
        let long = await LabReportSheet.read(LabReport.read(LabReportSheet.demoText), pages: LabReportSheet.maxPages + 1, store: store, deviceId: "test")
        XCTAssertEqual(long.notes.count, 1)
    }
}
