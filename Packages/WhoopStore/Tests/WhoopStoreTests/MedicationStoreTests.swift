import XCTest
import GRDB
@testable import WhoopStore

/// The rows of the medication list (migration v135).
final class MedicationStoreTests: XCTestCase {
    func testAMedicationAndItsAnswersAreKeptThroughAnEditAndGoTogether() async throws {
        let store = try await WhoopStore.inMemory()
        var m = Medication(id: "m", name: "A", note: "n", times: [480, 1200], weekdays: [1, 7], startDay: "2026-01-01",
                           endDay: "2026-02-01", planSince: "2026-01-05", planSinceMinute: 30, remind: false, createdTs: 5)
        try await store.saveMedication(m)
        let dose = MedicationDose(medicationId: "m", day: "2026-01-04", minute: 480, state: "taken", answeredTs: 9)
        try await store.saveMedicationDoses([dose, MedicationDose(medicationId: "m", day: "2026-01-06", minute: 480, state: "skipped", answeredTs: 9)])
        m.name = "B"
        try await store.saveMedication(m)
        let read = try await store.medications()
        XCTAssertEqual(read, [m])
        let doses = try await store.medicationDoses(from: "2026-01-01", to: "2026-01-05")
        XCTAssertEqual(doses, [dose])
        try await store.deleteMedicationDose(medicationId: "m", day: "2026-01-04", minute: 480)
        let gone = try await store.deleteMedication(id: "m")
        XCTAssertTrue(gone)
        let left = try await store.medicationDoses(from: "0000-01-01", to: "9999-12-31")
        XCTAssertTrue(left.isEmpty)
    }
}
