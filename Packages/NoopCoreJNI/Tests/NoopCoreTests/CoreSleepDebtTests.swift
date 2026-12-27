import XCTest
import StrandAnalytics
import StrandCore
import WhoopStore
@testable import NoopCore

/// The sleep-debt ledger on Android (parity plan 2.3) words its card as `SleepDebtLedgerCard` does.
final class CoreSleepDebtTests: XCTestCase {
    /// Momentum names the debt the Sleep tab's ledger shows (photo review 2026-12-27: 5 h 50 min beside 1 h 1 min).
    func testMomentumNamesTheLedgersDebt() throws {
        let nights = (0..<14).map { (day: String(format: "2026-10-%02d", $0 + 1), totalSleepMin: Optional(420.0)) }
        let ledger = SleepDebt.ledger(series: nights, needHours: 8)
        let debt = try XCTUnwrap(SleepDebtRead.debtMin(.init(series: nights, needHours: 8)))
        XCTAssertEqual(debt, ledger.magnitudeMin)
        XCTAssertNil(SleepDebtRead.debtMin(.init(series: [], needHours: 8)))
        var inputs = MomentumBuilder.Inputs()
        inputs.sleepDebtMin = debt
        inputs.hourOfDay = 9
        let said = try XCTUnwrap(MomentumBuilder.candidates(inputs).first { $0.kind == .sleepCatchUp })
        XCTAssertTrue(said.detail.contains(CoreSleepDebt.output(ledger).headline), said.detail)
    }

    func testAnEmptyStoreHasNoNightsAndADebtReadsAsOne() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let empty = await CoreSleepDebt.read(reader: reader)
        XCTAssertEqual(empty.nightCount, 0)

        let short = (0..<14).map { (day: String(format: "2026-10-%02d", $0 + 1), totalSleepMin: Optional(360.0)) }
        let debt = CoreSleepDebt.output(SleepDebt.ledger(series: short, needHours: 8))
        XCTAssertTrue(debt.isDebt)
        XCTAssertEqual(debt.tag, "sleep debt")
        XCTAssertTrue(debt.headline.contains(" h"))
        XCTAssertTrue(debt.balanceText.hasPrefix("−"))
        XCTAssertEqual(debt.needText, "8 h")
        XCTAssertEqual(debt.deltas.count, 14)
        XCTAssertEqual(CoreSleepDebt.duration(45), "45 min")
    }
}
