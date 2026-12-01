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

    func lift(_ back: Int, e1rm: Double, volume: Double = 1000, hour: Int = 9) -> ExercisePerformancePoint {
        let ts = 1_764_547_200 - back * 86_400 + hour * 3600   // 2026-12-01 00:00 UTC
        return .init(day: day(back), startTs: ts, workoutId: "w\(back)", bestE1RMKg: e1rm, heaviestSetKg: nil,
                     workingSetCount: 3, totalReps: 15, volumeLoadKg: volume, meanRpe: 7, rpeSetCount: 3)
    }

    func testCaffeineOnTheSessionDayIsPairedWithThatSessionsStrength() {
        let points = [12, 8, 4, 0].map { lift($0, e1rm: $0 == 0 ? 105 : 100) }
        let journal = [(day: day(0), question: "Coffee before training", notes: String?.none)]
        let caffeine = WhatWorksFeed.pairs(days: [], journal: journal, lifts: [points])
            .first { $0.id == "caffeine.strength" }!
        XCTAssertEqual(caffeine.factorDays, [today])
        XCTAssertEqual(caffeine.sessions.map(\.day), [today])
    }

    func testLateTrainingIsPairedWithThatNightsSleepAgainstItsMonth() {
        var days: [WhatWorksFeed.Day] = []
        for back in (-1..<40).reversed() { days.append(.init(day: day(back), recovery: nil, sleepMinutes: back == -1 ? 400 : 460)) }
        let points = [lift(10, e1rm: 100, hour: 8), lift(0, e1rm: 100, hour: 21)]
        let pair = WhatWorksFeed.pairs(days: days, journal: [], lifts: [points]).first { $0.id == "lateTraining.sleep" }!
        XCTAssertEqual(pair.factorDays, [today])
        XCTAssertEqual(pair.sessions.first { $0.day == today }!.value, -60, accuracy: 0.001)
        XCTAssertEqual(pair.sessions.first { $0.day == day(10) }!.value, 0, accuracy: 0.001)
    }

    func testALighterWeeksSessionsAreLeftOut() {
        // Weekly sessions of 1000 kg volume, then one week at 300.
        let points = stride(from: 35, through: 0, by: -7).map { lift($0, e1rm: 100, volume: $0 == 0 ? 300 : 1000) }
        let strength = WhatWorksFeed.pairs(days: [], journal: [], lifts: [points]).first { $0.id == "caffeine.strength" }!
        XCTAssertFalse(strength.sessions.contains { $0.day == today })
        XCTAssertTrue(strength.sessions.contains { $0.day == day(7) })
    }

    func testTheShownDifferenceIsShrunkTowardsNoEffect() {
        let f = WhatWorks.Finding(id: "x", stage: .firstImpression, difference: -10, low: -20, high: 0,
                                  sessionsWith: 8, sessionsWithout: 20)
        let s = WhatWorksFeed.shrunk(f)
        XCTAssertEqual(s.difference!, -5, accuracy: 0.001)
        XCTAssertEqual(s.stage, .firstImpression)
    }
}

extension WhatWorksFeedTests {
    func testWeeksStartOnMonday() {
        XCTAssertEqual(WhatWorksFeed.week("1970-01-05"), 0)
        XCTAssertEqual(WhatWorksFeed.week("1970-01-11"), 0)
        XCTAssertEqual(WhatWorksFeed.week("1970-01-12"), 1)
        XCTAssertEqual(WhatWorksFeed.week("2026-11-30"), WhatWorksFeed.week("2026-12-06"))   // Monday to Sunday
        XCTAssertEqual(WhatWorksFeed.week("2026-12-07"), WhatWorksFeed.week("2026-12-06") + 1)
    }
}
