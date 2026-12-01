import XCTest
@testable import StrandAnalytics

final class WhatWorksFeedTests: XCTestCase {

    let today = "2026-12-01"
    func day(_ back: Int) -> String { WeeklyDigestEngine.addDays(today, -back) }

    func testJournalCausesMatchWholeWordsAndKeys() {
        XCTAssertEqual(JournalCauseMatch.present(in: [(question: "Had an alcoholic drink?", notes: nil)]), [.alcohol])
        XCTAssertEqual(JournalCauseMatch.present(in: [(question: "Still tired", notes: nil)]), [])
        XCTAssertEqual(JournalCauseMatch.present(in: [(question: "Getrunken", notes: "noop.cause.alcohol")]), [.alcohol])
    }

    func testAlcoholTheEveningBeforeLowersTheMorningAgainstItsOwnMonth() {
        // 120 mornings: Charge 60, except 20 lower the morning after each alcohol evening.
        var days: [WhatWorksFeed.Day] = []
        var journal: [(day: String, question: String, notes: String?)] = []
        for back in (0..<120).reversed() {
            let evening = back % 4 == 1
            if evening { journal.append((day: day(back), question: "Alcohol", notes: nil)) }
            let after = (back + 1) % 4 == 1
            days.append(.init(day: day(back), recovery: after ? 40 + Double(back % 3) : 60 + Double(back % 5),
                              sleepMinutes: 450))
        }
        let pairs = WhatWorksFeed.pairs(days: days, journal: journal, lifts: [])
        let alcohol = pairs.first { $0.id == "alcohol.recovery" }!
        XCTAssertGreaterThan(alcohol.factorDays.count, 20)
        let found = WhatWorks.evaluate([alcohol], today: today)[0]
        XCTAssertEqual(found.stage, .clear)
        XCTAssertLessThan(found.difference!, -15)
    }

    func testUnwellDaysAreLeftOut() {
        var days: [WhatWorksFeed.Day] = []
        for back in (0..<40).reversed() { days.append(.init(day: day(back), recovery: 50, sleepMinutes: 450)) }
        let journal = [(day: day(3), question: "Felt sick", notes: String?.none)]
        let pair = WhatWorksFeed.pairs(days: days, journal: journal, lifts: [])[0]
        XCTAssertFalse(pair.sessions.contains { $0.day == day(3) || $0.day == day(2) })
        XCTAssertTrue(pair.sessions.contains { $0.day == day(4) })
    }

    func testStrengthIsAgainstTheLiftsOwnCourseWithoutTheSession() {
        // Squat every fourth day at 100 kg; one session at 110 after three short nights.
        var points: [ExercisePerformancePoint] = []
        var days: [WhatWorksFeed.Day] = []
        for back in (0..<30).reversed() {
            days.append(.init(day: day(back), recovery: 50, sleepMinutes: back <= 2 ? 360 : 480))
            if back % 4 == 0 {
                points.append(.init(day: day(back), startTs: 0, workoutId: "w\(back)", bestE1RMKg: back == 0 ? 110 : 100,
                                    heaviestSetKg: nil, workingSetCount: 3, totalReps: 15, volumeLoadKg: 0,
                                    meanRpe: back == 0 ? 9 : 7, rpeSetCount: 3))
            }
        }
        let pairs = WhatWorksFeed.pairs(days: days, journal: [], lifts: [points])
        let strength = pairs.first { $0.id == "sleepDebt.strength" }!
        let last = strength.sessions.first { $0.day == today }!
        XCTAssertEqual(last.value, 10, accuracy: 0.001)
        XCTAssertEqual(strength.factorDays, [today])
        let effort = pairs.first { $0.id == "sleep.effort" }!
        XCTAssertEqual(effort.sessions.first { $0.day == today }!.value, -2, accuracy: 0.001)
        // The first sessions have no course yet and sit on neither side.
        XCTAssertFalse(strength.sessions.contains { $0.day == day(28) })
    }
}
