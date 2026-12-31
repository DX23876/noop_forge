import XCTest
@testable import StrandCore
import WhoopStore

final class PlusMenuTests: XCTestCase {
    private func facts(_ change: (inout PlusMenu.Facts) -> Void) -> PlusMenu.Facts {
        var f = PlusMenu.Facts()
        f.minuteOfDay = 9 * 60
        change(&f)
        return f
    }
    private func due(_ change: (inout PlusMenu.Facts) -> Void) -> [PlusMenu.Block] { PlusMenu.menu(facts(change)).due.map(\.block) }

    func testEveryEntryStandsOnceAndTheFrequentOnesLead() {
        XCTAssertEqual(Set(PlusMenu.frequent + PlusMenu.more), Set(PlusMenu.Entry.allCases))
        XCTAssertEqual(PlusMenu.frequent.count + PlusMenu.more.count, PlusMenu.Entry.allCases.count)
        let plain = PlusMenu.menu(facts { _ in })
        XCTAssertEqual(plain.due, [])
        XCTAssertEqual(plain.blocks, [.frequent, .weight, .quickLog])
        XCTAssertEqual(PlusMenu.menu(facts { $0.tracksWater = true }).blocks, [.frequent, .weight, .water, .quickLog])
        XCTAssertEqual(PlusMenu.menu(facts { $0.countsReps = true; $0.tracksWater = true }).blocks, [.frequent, .weight, .counter, .water, .quickLog])
    }

    func testWhatIsDueComesFirstAndIsNotRepeatedBelow() {
        let menu = PlusMenu.menu(facts {
            $0.workoutRunning = true
            $0.fastReached = true
            $0.weighInDaysAgo = [7, 14, 21]
            $0.medications = [.init(id: "m", name: "Vitamin D", daysLogged: 6, usualMinute: 8 * 60, loggedToday: false)]
        })
        XCTAssertEqual(menu.due.map(\.block), [.workout, .quickLog, .fast, .weight])
        XCTAssertEqual(menu.due[1].names, ["Vitamin D"])
        XCTAssertEqual(menu.due[3].daysSince, 7)
        XCTAssertEqual(menu.blocks, [.frequent])
    }

    func testTheWeighInFollowsTheWearersOwnDistance() {
        XCTAssertEqual(due { $0.weighInDaysAgo = [7, 14, 21, 28] }, [.weight], "weekly, and a week has passed")
        XCTAssertEqual(due { $0.weighInDaysAgo = [3, 10, 17, 24] }, [], "weekly, three days ago")
        XCTAssertEqual(due { $0.weighInDaysAgo = [1, 2, 3, 4] }, [.weight], "daily, not today yet")
        XCTAssertEqual(due { $0.weighInDaysAgo = [0, 1, 2, 3] }, [], "done today")
        XCTAssertEqual(due { $0.weighInDaysAgo = [2, 3] }, [], "two weigh-ins are no habit")
        XCTAssertEqual(due { $0.weighInDaysAgo = [15, 16, 17, 18] }, [], "given up, so it is not asked for")
        XCTAssertEqual(due { $0.weighInDaysAgo = [8, 9, 16, 23] }, [.weight], "one early weigh-in does not make it daily")
    }

    func testAReminderDayIsDueFromItsTime() {
        XCTAssertEqual(due { $0.weekday = 2; $0.weighInReminder = .init(weekdays: [2], minutes: 7 * 60) }, [.weight])
        XCTAssertEqual(due { $0.weekday = 3; $0.weighInReminder = .init(weekdays: [2], minutes: 7 * 60) }, [])
        XCTAssertEqual(due { $0.weighInReminder = .init(weekdays: [], minutes: 10 * 60) }, [], "not before its time")
        XCTAssertEqual(due { $0.weighInDaysAgo = [0]; $0.weighInReminder = .init(weekdays: [], minutes: 7 * 60) }, [])
    }

    func testAMedicationIsDueWhenItIsUsuallyTaken() {
        func one(_ days: Int, _ minute: Int?, _ today: Bool) -> [PlusMenu.Block] {
            due { $0.medications = [.init(id: "m", name: "M", daysLogged: days, usualMinute: minute, loggedToday: today)] }
        }
        XCTAssertEqual(one(6, 8 * 60, false), [.quickLog])
        XCTAssertEqual(one(6, 10 * 60, false), [.quickLog], "from an hour before")
        XCTAssertEqual(one(6, 20 * 60, false), [], "in the evening")
        XCTAssertEqual(one(6, 8 * 60, true), [])
        XCTAssertEqual(one(2, 8 * 60, false), [], "taken when needed")
        XCTAssertEqual(one(7, nil, false), [.quickLog])
    }

    func testTheJournalIsDueInTheEveningOfSomeoneWhoFillsItIn() {
        XCTAssertEqual(due { $0.journalDays = 6 }, [])
        XCTAssertEqual(due { $0.journalDays = 6; $0.minuteOfDay = 20 * 60 }, [.journal])
        XCTAssertEqual(due { $0.journalDays = 6; $0.minuteOfDay = 20 * 60; $0.journalToday = true }, [])
        XCTAssertEqual(due { $0.journalDays = 2; $0.minuteOfDay = 20 * 60 }, [])
    }

    func testTheFactsComeFromTheStore() async throws {
        let store = try await WhoopStore.inMemory()
        let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 20, minute: 30))!
        for back in 1...5 {
            _ = try await QuickLog.log(store: store, id: QuickLog.mood, token: "\(back)", scale: 3, at: now.addingTimeInterval(-Double(back) * 86_400))
        }
        try await store.saveFastingWindow(.init(startTs: Int(now.timeIntervalSince1970) - 17 * 3_600, targetMinutes: 16 * 60, createdTs: 0))
        let board = await QuickLog.board(reader: StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: []),
                                         languageTag: "en", water: .init(ml: 250, name: "Water", detail: "250 ml", total: { "\(Int($0)) ml" }), now: now)
        let facts = await PlusMenu.facts(store: store, board: board, weighInDaysKeys: ["2026-11-30", "2026-11-23", "2026-11-16", "2026-11-16"], now: now)
        XCTAssertEqual(facts.weighInDaysAgo, [7, 14, 21])
        XCTAssertEqual(facts.journalDays, 5)
        XCTAssertTrue(facts.fastReached)
        XCTAssertTrue(facts.tracksWater)
        XCTAssertEqual(PlusMenu.menu(facts).due.map(\.block), [.fast, .weight, .journal])
    }
}
