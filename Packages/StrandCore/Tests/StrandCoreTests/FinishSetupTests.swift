import XCTest
@testable import StrandCore

final class FinishSetupTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suite = "FinishSetupTests"

    override func setUp() {
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    private let all = Set(FinishSetup.Item.allCases)

    func testSomeoneSetUpBeforeNeverSeesTheList() {
        XCTAssertTrue(FinishSetup.rows(offered: all, done: [], defaults).isEmpty)
        // Marking a point done from its own page does not start it either.
        FinishSetup.markDone(.appearance, defaults)
        XCTAssertTrue(FinishSetup.rows(offered: all, done: [], defaults).isEmpty)
        XCTAssertNil(FinishSetup.progress([]))
    }

    func testCountsWhatIsDoneAndLeavesOutWhatWasPutAside() {
        FinishSetup.start(defaults)
        var rows = FinishSetup.rows(offered: all, done: [.backup, .alarm], defaults)
        XCTAssertEqual(rows.map(\.item), [.backup, .importData, .alarm, .appearance, .coachMemory])
        XCTAssertEqual(FinishSetup.progress(rows)?.done, 2)
        XCTAssertEqual(FinishSetup.progress(rows)?.of, 5)
        FinishSetup.decline(.coachMemory, defaults)
        rows = FinishSetup.rows(offered: all, done: [], defaults)
        XCTAssertEqual(rows.last?.status, .declined)
        // Done stays done although this phone no longer reports it.
        XCTAssertEqual(FinishSetup.progress(rows)?.done, 2)
        XCTAssertEqual(FinishSetup.progress(rows)?.of, 4)
        FinishSetup.undoDecline(.coachMemory, defaults)
        XCTAssertEqual(FinishSetup.rows(offered: all, done: [], defaults).last?.status, .open)
    }

    func testTheCoachesPointIsLeftOutWhileTheCoachIsOff() {
        XCTAssertEqual(FinishSetup.offered(coachOn: true), all)
        FinishSetup.start(defaults)
        let rows = FinishSetup.rows(offered: FinishSetup.offered(coachOn: false), done: [], defaults)
        XCTAssertEqual(rows.map(\.item), [.backup, .importData, .alarm, .appearance])
    }

    func testTheLineEndsOnceNothingIsOpen() {
        FinishSetup.start(defaults)
        FinishSetup.markDone(.appearance, defaults)
        FinishSetup.decline(.backup, defaults)
        XCTAssertNil(FinishSetup.progress(FinishSetup.rows(offered: [.backup, .appearance], done: [], defaults)))
        // A point this phone does not offer never holds the line.
        XCTAssertNotNil(FinishSetup.progress(FinishSetup.rows(offered: all, done: [], defaults)))
    }

    func testOnlyTheBackupAsksFirst() {
        XCTAssertEqual(all.filter(FinishSetup.asksBeforeDeclining), [.backup])
    }

    func testMovedNotesComeOnceAndOnlyToPeopleWhoUsedTheAppBefore() {
        XCTAssertNil(MovedNotes.take(.settings, defaults))
        MovedNotes.begin(usedBefore: true, defaults)
        // The setup's end or a later start cannot change the answer.
        MovedNotes.begin(usedBefore: false, defaults)
        XCTAssertEqual(MovedNotes.take(.settings, defaults), .data)
        XCTAssertEqual(MovedNotes.take(.settings, defaults), .strap)
        XCTAssertNil(MovedNotes.take(.settings, defaults))
        XCTAssertEqual(MovedNotes.take(.today, defaults), .settings)
        XCTAssertEqual(MovedNotes.take(.health, defaults), .history)
        XCTAssertNil(MovedNotes.take(.health, defaults))
    }

    func testANewWearerIsToldNothingMoved() {
        MovedNotes.begin(usedBefore: false, defaults)
        MovedNotes.begin(usedBefore: true, defaults)
        XCTAssertNil(MovedNotes.take(.today, defaults))
    }
}
