import XCTest
import WhoopStore
@testable import StrandCore

final class SoberCounterTests: XCTestCase {
    private let berlin = TimeZone(identifier: "Europe/Berlin")!
    private let utc = TimeZone(identifier: "UTC")!

    private func ts(_ text: String, _ zone: TimeZone? = nil) -> Int {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = zone ?? berlin
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return Int(f.date(from: text)!.timeIntervalSince1970)
    }

    /// Applies a change the way the store does.
    private func apply(_ change: SoberCounter.Change, to record: SoberRecord? = nil) -> SoberRecord {
        var stretches = (record?.stretches ?? []).filter { s in
            !change.removingStretches.contains(s.id) && !change.stretches.contains { $0.id == s.id }
        }
        stretches += change.stretches
        var entries = (record?.entries ?? []).filter { e in
            !change.removingEntries.contains(e.id) && !change.entries.contains { $0.id == e.id }
        }
        entries += change.entries
        return SoberRecord(habit: change.habit, stretches: stretches, entries: entries)
    }

    private func started(_ start: SoberCounter.Start, at now: Int) throws -> SoberRecord {
        apply(try SoberCounter.start(start, existing: [], now: now).get())
    }

    private func refusal<T>(_ result: Result<T, SoberCounter.Refusal>) -> SoberCounter.Refusal? {
        if case .failure(let r) = result { return r }
        return nil
    }

    // MARK: Starting

    func testAlcoholOnlyStartsAfterTheWarningWasRead() throws {
        let now = ts("2026-12-01 12:00")
        XCTAssertEqual(refusal(SoberCounter.start(.init(kind: .alcohol), existing: [], now: now)), .noticeDue)
        XCTAssertNil(refusal(SoberCounter.start(.init(kind: .alcohol, noticeConfirmed: true), existing: [], now: now)))
        for kind in SoberKind.allCases where kind != .alcohol && kind != .custom {
            XCTAssertNil(SoberSafety.notice(beforeStarting: kind), kind.rawValue)
        }
    }

    /// The name can stand for a medicine or for alcohol, and no list of words would catch them all.
    func testEveryCounterWithANameOfItsOwnStartsAndResumesOnlyAfterTheNotice() throws {
        for name in ["Diazepam", "Beer", "Tilidin", "Chess"] {
            XCTAssertEqual(refusal(SoberCounter.start(.init(kind: .custom, customName: name), existing: [], now: 0)), .noticeDue, name)
        }
        let r = try started(.init(kind: .custom, customName: "Diazepam", noticeConfirmed: true), at: 0)
        let ended = apply(try SoberCounter.end(r, now: 86_400).get(), to: r)
        XCTAssertEqual(refusal(SoberCounter.resume(ended, existing: [ended.habit], stayedWithout: false, now: 86_400 * 9)), .noticeDue)
        XCTAssertNil(refusal(SoberCounter.resume(ended, existing: [ended.habit], stayedWithout: true, now: 86_400 * 9)), "nothing is stopped anew")
    }

    func testLessIsOfferedForCaffeineAndSugarOnly() {
        XCTAssertEqual(SoberKind.allCases.filter(\.allowsLess), [.caffeine, .sugar])
        for kind in SoberKind.allCases where !kind.allowsLess {
            let start = SoberCounter.Start(kind: kind, customName: "x", goal: .less, noticeConfirmed: true)
            XCTAssertEqual(refusal(SoberCounter.start(start, existing: [], now: 1_000)), .goalNotOffered, kind.rawValue)
        }
    }

    func testACustomHabitNeedsANameAndOneHabitCountsOnce() throws {
        XCTAssertEqual(refusal(SoberCounter.start(.init(kind: .custom, customName: "  "), existing: [], now: 1)), .nameMissing)
        let first = try SoberCounter.start(.init(kind: .custom, customName: " Gaming ", noticeConfirmed: true), existing: [], now: 1).get().habit
        XCTAssertEqual(first.customName, "Gaming")
        XCTAssertEqual(refusal(SoberCounter.start(.init(kind: .custom, customName: "gaming"), existing: [first], now: 2)), .alreadyThere)
        XCTAssertNil(refusal(SoberCounter.start(.init(kind: .custom, customName: "Nails", noticeConfirmed: true), existing: [first], now: 2)))
        XCTAssertEqual(refusal(SoberCounter.start(.init(kind: .sugar, since: 5), existing: [], now: 4)), .time)
    }

    // MARK: Counting

    func testDaysAreCalendarDaysAcrossTheClockChange() throws {
        // Berlin turned the clock back on 2026-10-25: 24 hours after 12:00 it reads 11:00, and that is no whole day.
        let start = ts("2026-10-24 12:00")
        let r = try started(.init(kind: .sugar, since: start), at: start)
        XCTAssertEqual(SoberCounter.status(r, now: start + 86_400, timeZone: berlin).days, 0)
        XCTAssertEqual(SoberCounter.status(r, now: ts("2026-10-25 12:00"), timeZone: berlin).days, 1)
        // Forward on 2027-03-28: 23 hours are the whole day.
        let spring = ts("2027-03-27 12:00")
        let s = try started(.init(kind: .sugar, since: spring), at: spring)
        XCTAssertEqual(SoberCounter.status(s, now: spring + 23 * 3600, timeZone: berlin).days, 1)
        XCTAssertEqual(SoberCounter.status(s, now: spring + 23 * 3600, timeZone: utc).days, 0)
    }

    func testARelapseKeepsEverythingBeforeItAndCanBeTakenBack() throws {
        let start = ts("2026-01-01 08:00"), slip = ts("2026-02-10 22:00"), now = ts("2026-02-15 22:00")
        let r = try started(.init(kind: .nicotine, since: start), at: start)
        let after = apply(try SoberCounter.relapse(r, at: slip, now: now, tzOffsetSeconds: 3600, trigger: "stress").get(), to: r)
        let s = SoberCounter.status(after, now: now, timeZone: berlin)
        XCTAssertEqual(s.state, .counting)
        XCTAssertEqual(s.days, 5)
        XCTAssertEqual(s.longestDays, 40)
        XCTAssertEqual(s.totalDays, 45)
        XCTAssertEqual(s.relapses, 1)
        XCTAssertFalse(s.isLongestNow)
        XCTAssertTrue(s.canUndoRelapse)
        // The 30 days stay reached with their date, and the next goal is the running stretch's own.
        let thirty = try XCTUnwrap(s.milestones.first { $0.id == "days.30" })
        XCTAssertTrue(thirty.reached)
        XCTAssertFalse(thirty.inThisStretch)
        XCTAssertEqual(thirty.at, ts("2026-01-31 08:00"))
        XCTAssertEqual(s.next?.id, "days.7")
        XCTAssertEqual(SoberText.afterRelapse(s).english,
                       "Noted. Your 45 days without it stay yours, and the counter goes on from here.")

        let undone = apply(try XCTUnwrap(SoberCounter.undoRelapse(after)), to: after)
        XCTAssertEqual(undone, r)
    }

    func testARelapseOnTheFirstDayDoesNotSpeakOfZeroDays() throws {
        let start = ts("2026-01-01 08:00"), slip = ts("2026-01-01 12:00"), now = ts("2026-01-01 12:05")
        let r = try started(.init(kind: .nicotine, since: start), at: start)
        let after = apply(try SoberCounter.relapse(r, at: slip, now: now, tzOffsetSeconds: 3600).get(), to: r)
        let s = SoberCounter.status(after, now: now, timeZone: berlin)
        XCTAssertEqual(s.totalDays, 0)
        XCTAssertEqual(SoberText.afterRelapse(s).english, "Noted. The counter goes on from here.")
    }

    func testARelapseHasToLieInTheRunningStretch() throws {
        let r = try started(.init(kind: .sugar), at: 1_000)
        XCTAssertEqual(refusal(SoberCounter.relapse(r, at: 1_000, now: 5_000, tzOffsetSeconds: 0)), .time)
        XCTAssertEqual(refusal(SoberCounter.relapse(r, at: 6_000, now: 5_000, tzOffsetSeconds: 0)), .time)
        let paused = apply(try SoberCounter.pause(r, now: 4_000).get(), to: r)
        XCTAssertEqual(refusal(SoberCounter.relapse(paused, at: 4_500, now: 5_000, tzOffsetSeconds: 0)), .state)
    }

    func testAPauseStopsTheClockAndTheAnswerDecidesHowItGoesOn() throws {
        let day = 86_400
        let r = try started(.init(kind: .cannabis), at: 0)
        let paused = apply(try SoberCounter.pause(r, now: 10 * day).get(), to: r)
        let p = SoberCounter.status(paused, now: 20 * day, timeZone: utc)
        XCTAssertEqual(p.state, .paused)
        XCTAssertEqual(p.days, 10)
        XCTAssertEqual(p.relapses, 0)
        XCTAssertEqual(refusal(SoberCounter.pause(paused, now: 20 * day)), .state)

        let stayed = apply(try SoberCounter.resume(paused, existing: [paused.habit], stayedWithout: true, now: 20 * day).get(), to: paused)
        XCTAssertEqual(SoberCounter.status(stayed, now: 20 * day, timeZone: utc).days, 20)
        let not = apply(try SoberCounter.resume(paused, existing: [paused.habit], stayedWithout: false, now: 20 * day).get(), to: paused)
        let n = SoberCounter.status(not, now: 21 * day, timeZone: utc)
        XCTAssertEqual(n.days, 1)
        XCTAssertEqual(n.longestDays, 10)
        XCTAssertEqual(n.relapses, 0, "a pause is no relapse")
        XCTAssertFalse(n.canUndoRelapse)
    }

    func testAnEndedCounterStaysReadableAndAlcoholWarnsAgainBeforeANewStart() throws {
        let r = try started(.init(kind: .alcohol, noticeConfirmed: true), at: 0)
        let ended = apply(try SoberCounter.end(r, now: 86_400 * 3).get(), to: r)
        let s = SoberCounter.status(ended, now: 86_400 * 9, timeZone: utc)
        XCTAssertEqual(s.state, .ended)
        XCTAssertEqual(s.days, 3)
        XCTAssertEqual(refusal(SoberCounter.end(ended, now: 1)), .state)
        XCTAssertEqual(refusal(SoberCounter.resume(ended, existing: [ended.habit], stayedWithout: false, now: 86_400 * 9)), .noticeDue)
        let again = apply(try SoberCounter.resume(ended, existing: [ended.habit], stayedWithout: false, noticeConfirmed: true, now: 86_400 * 9).get(), to: ended)
        XCTAssertEqual(SoberCounter.status(again, now: 86_400 * 9, timeZone: utc).state, .counting)
    }

    func testCorrectingTheStartNeverTurnsDaysOfUseIntoDaysWithout() throws {
        let r = try started(.init(kind: .sugar), at: 1_000)
        XCTAssertEqual(try SoberCounter.setSince(r, since: 200, now: 2_000).get().stretches.first?.startTs, 200)
        let after = apply(try SoberCounter.relapse(r, at: 5_000, now: 9_000, tzOffsetSeconds: 0).get(), to: r)
        // A later start: the relapse stays where it was, and what lies between belongs to no stretch.
        let later = apply(try SoberCounter.setSince(after, since: 6_000, now: 9_000).get(), to: after)
        XCTAssertEqual(later.stretches.map(\.startTs), [1_000, 6_000])
        XCTAssertEqual(later.stretches[0].endTs, 5_000)
        XCTAssertEqual(later.entries.map(\.ts), [5_000])
        XCTAssertEqual(SoberCounter.status(later, now: 9_000, timeZone: utc).totalSeconds, 7_000)
        XCTAssertEqual(apply(try XCTUnwrap(SoberCounter.undoRelapse(later)), to: later), r)
        // An earlier one: the relapse was earlier.
        let earlier = apply(try SoberCounter.setSince(after, since: 4_000, now: 9_000).get(), to: after)
        XCTAssertEqual(earlier.stretches[0].endTs, 4_000)
        XCTAssertEqual(earlier.stretches[1].startTs, 4_000)
        XCTAssertEqual(earlier.entries.map(\.ts), [4_000])
        XCTAssertEqual(refusal(SoberCounter.setSince(after, since: 1_000, now: 9_000)), .time)
        XCTAssertEqual(refusal(SoberCounter.setSince(after, since: 9_001, now: 9_000)), .time)
    }

    func testAnEndedCounterDoesNotRunBesideANewerOneForTheSameHabit() throws {
        let old = try started(.init(kind: .alcohol, noticeConfirmed: true), at: 0)
        let ended = apply(try SoberCounter.end(old, now: 100).get(), to: old)
        let newer = try SoberCounter.start(.init(kind: .alcohol, noticeConfirmed: true), existing: [ended.habit], now: 200).get().habit
        for stayed in [true, false] {
            XCTAssertEqual(refusal(SoberCounter.resume(ended, existing: [ended.habit, newer], stayedWithout: stayed, noticeConfirmed: true, now: 300)), .alreadyThere)
        }
    }

    func testLessWithoutAUsualWeekSavesNoFigure() throws {
        let r = try started(.init(kind: .caffeine, goal: .less, moneyPerWeek: 20, limitPerWeek: 5), at: 0)
        XCTAssertNil(SoberCounter.status(r, now: 30 * 86_400, timeZone: utc).saved)
    }

    func testMoneyAndTimeAreOnlyThereWhenEntered() throws {
        let week = 7 * 86_400
        let plain = try started(.init(kind: .nicotine), at: 0)
        XCTAssertNil(SoberCounter.status(plain, now: week, timeZone: utc).saved)
        let r = try started(.init(kind: .nicotine, moneyPerWeek: 35, currency: "EUR", minutesPerWeek: 70), at: 0)
        let saved = try XCTUnwrap(SoberCounter.status(r, now: 2 * week, timeZone: utc).saved)
        XCTAssertEqual(try XCTUnwrap(saved.money), 70, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(saved.minutes), 140, accuracy: 0.001)
        XCTAssertEqual(saved.currency, "EUR")
        let changed = try SoberCounter.edit(r, customName: nil, moneyPerWeek: nil, currency: nil, minutesPerWeek: -3,
                                            usualPerWeek: 5, limitPerWeek: 5).get().habit
        XCTAssertNil(changed.moneyPerWeek)
        XCTAssertNil(changed.minutesPerWeek)
        XCTAssertNil(changed.limitPerWeek, "a limit belongs to less only")
    }

    // MARK: Less instead of none

    func testLessCountsWholeWeeksWithinTheLimitInTotal() throws {
        // Started on a Wednesday: the first week it judges begins on Monday the 7th.
        let r0 = try started(.init(kind: .caffeine, goal: .less, moneyPerWeek: 20, usualPerWeek: 10, limitPerWeek: 5),
                             at: ts("2026-12-02 09:00"))
        var r = r0
        let now = ts("2026-12-30 12:00")
        for (day, amount) in [("2026-12-03 09:00", 9.0), ("2026-12-08 09:00", 3), ("2026-12-13 23:30", 2),
                              ("2026-12-15 09:00", 8), ("2026-12-29 09:00", 1.5)] {
            r = apply(try SoberCounter.use(r, at: ts(day), now: now, tzOffsetSeconds: 3600, amount: amount).get(), to: r)
        }
        let s = SoberCounter.status(r, now: now, timeZone: berlin)
        let less = try XCTUnwrap(s.less)
        XCTAssertEqual(less.weekStart, "2026-12-28")
        XCTAssertEqual(less.used, 1.5)
        XCTAssertEqual(less.left, 3.5)
        XCTAssertEqual(less.weeksCounted, 3)
        XCTAssertEqual(less.weeksWithin, 2, "the week above the limit costs only itself")
        XCTAssertEqual(try XCTUnwrap(s.saved?.money), 20 * (0.5 + 0.2 + 1), accuracy: 0.001)
        XCTAssertEqual(s.milestones.first?.id, "weeks.1")
        XCTAssertEqual(s.milestones.first?.reached, true)
        XCTAssertEqual(s.next?.id, "weeks.4")
        XCTAssertEqual(refusal(SoberCounter.relapse(r, at: now, now: now, tzOffsetSeconds: 0)), .goalNotOffered)
        XCTAssertEqual(refusal(SoberCounter.use(try started(.init(kind: .caffeine), at: 0), at: 1, now: 2, tzOffsetSeconds: 0)),
                       .goalNotOffered)
    }

    // MARK: Urges

    func testAnUrgeIsKeptAndWhatHelpedCanBeAddedLater() throws {
        let r = try started(.init(kind: .sugar), at: 0)
        let one = apply(try SoberCounter.urge(r, at: 50, now: 100, tzOffsetSeconds: 7200, strength: 9, trigger: " boredom ").get(), to: r)
        let entry = try XCTUnwrap(one.entries.first)
        XCTAssertEqual(entry.strength, 5)
        XCTAssertEqual(entry.trigger, "boredom")
        let two = apply(try SoberCounter.urge(one, id: entry.id, at: 50, now: 200, tzOffsetSeconds: 0, strength: 3,
                                              trigger: "boredom", helped: "walk").get(), to: one)
        XCTAssertEqual(two.entries.count, 1)
        XCTAssertEqual(two.entries[0].helped, "walk")
        XCTAssertEqual(two.entries[0].tzOffsetSeconds, 7200, "the clock of the moment stays")
        XCTAssertEqual(refusal(SoberCounter.urge(one, id: "no", at: 1, now: 2, tzOffsetSeconds: 0, strength: 1)), .notFound)
        XCTAssertEqual(refusal(SoberCounter.urge(one, at: 3, now: 2, tzOffsetSeconds: 0, strength: 1)), .time)
        XCTAssertTrue(apply(try SoberCounter.removeEntry(two, id: entry.id).get(), to: two).entries.isEmpty)
    }

    // MARK: Look back

    private func urge(_ hour: Int, day: Int, offset: Int = 0, trigger: String? = nil) -> SoberEntry {
        SoberEntry(habitId: "h", kind: "urge", ts: day * 86_400 + hour * 3600 - offset, tzOffsetSeconds: offset, strength: 3,
                   trigger: trigger)
    }

    func testHoursAndTriggersRepeatOnlyWithEnoughEntries() {
        let few = SoberLookBack.patterns((0..<4).map { urge(20, day: $0, trigger: "stress") })
        XCTAssertEqual(few.missing, 1)
        XCTAssertNil(few.fromHour)
        XCTAssertTrue(few.triggers.isEmpty)

        // The hour is the wearer's own clock, also on the trip.
        let entries = [urge(20, day: 1, trigger: "stress"), urge(21, day: 2, trigger: "stress"), urge(22, day: 3, offset: 9 * 3600, trigger: "Stress"),
                       urge(20, day: 4, trigger: "Mum called"), urge(9, day: 5, trigger: "coffee")]
        let p = SoberLookBack.patterns(entries)
        XCTAssertEqual(p.fromHour, 20)
        XCTAssertEqual(p.toHour, 23)
        XCTAssertEqual(p.inWindow, 4)
        XCTAssertEqual(p.triggers, [.init(name: "stress", count: 3)])

        let spread = SoberLookBack.patterns((0..<8).map { urge($0 * 3, day: $0) })
        XCTAssertNil(spread.fromHour)
        let night = SoberLookBack.patterns([23, 0, 0, 23, 1].enumerated().map { urge($1, day: $0) })
        XCTAssertEqual(night.fromHour, 23)
        XCTAssertEqual(night.toHour, 2)
    }

    private func night(_ day: String, hr: Double?, sleep: Double? = 420, hrv: Double? = 60) -> SoberLookBack.Night {
        .init(day: day, sleepMinutes: sleep, restingHr: hr, hrv: hrv)
    }

    func testNightsAreComparedOnlyWithEnoughOnBothSides() throws {
        let r = try started(.init(kind: .alcohol, since: ts("2026-06-01 18:00"), noticeConfirmed: true), at: ts("2026-07-20 12:00"))
        var nights: [SoberLookBack.Night] = []
        for i in 0..<20 { nights.append(night(SoberLookBack.shift("2026-06-01", by: -i), hr: 60 + Double(i % 3), hrv: 50 + Double(i % 4))) }
        for i in 1...13 { nights.append(night(SoberLookBack.shift("2026-06-01", by: i), hr: 54 + Double(i % 3), hrv: 50 + Double(i % 4))) }
        let few = SoberLookBack.nights(r, nights: nights, timeZone: berlin)
        XCTAssertEqual(few.map(\.change), [.tooFew, .tooFew, .tooFew])
        XCTAssertNil(few[1].before)
        XCTAssertEqual(few[1].nightsAfter, 13)

        for i in 14...20 { nights.append(night(SoberLookBack.shift("2026-06-01", by: i), hr: 54 + Double(i % 3), hrv: 50 + Double(i % 4))) }
        let enough = SoberLookBack.nights(r, nights: nights, timeZone: berlin)
        XCTAssertEqual(enough.map(\.change), [.same, .lower, .same])
        XCTAssertEqual(try XCTUnwrap(enough[1].after), 55, accuracy: 0.3)
        XCTAssertEqual(SoberText.comparison(enough[1]).english,
                       "A lower resting heart rate followed: 61 bpm before, 55 bpm after.")
    }

    func testNightsAfterARelapseAndInAPauseAreLeftOut() throws {
        let r = try started(.init(kind: .alcohol, since: ts("2026-06-01 18:00"), noticeConfirmed: true), at: ts("2026-06-01 18:00"))
        let slipped = apply(try SoberCounter.relapse(r, at: ts("2026-06-05 01:30"), now: ts("2026-06-30 12:00"), tzOffsetSeconds: 7200).get(), to: r)
        let paused = apply(try SoberCounter.pause(slipped, now: ts("2026-06-10 12:00")).get(), to: slipped)
        let nights = (1...20).map { night(SoberLookBack.shift("2026-06-01", by: $0), hr: 50) }
        // Days 2 to 4 count; the relapse at 01:30 on the 5th belongs to the evening of the 4th, so the night that ends on
        // the 5th is out; 6 to 10 count; the pause begins on the 10th.
        XCTAssertEqual(SoberLookBack.nights(paused, nights: nights, timeZone: berlin)[1].nightsAfter, 8)
    }

    // MARK: Words

    func testWithThePrivacyLockNoWordOutsideNamesTheHabit() throws {
        let secrets = ["alcohol", "nicotine", "cannabis", "caffeine", "sugar", "gaming", "less", "without", "limit", "drink"]
        for kind in SoberKind.allCases {
            for goal in SoberGoal.allCases where goal == .none || kind.allowsLess {
                let start = SoberCounter.Start(kind: kind, customName: "Gaming", goal: goal, limitPerWeek: goal == .less ? 3 : nil,
                                               noticeConfirmed: true)
                let r = try started(start, at: 0)
                let paused = apply(try SoberCounter.pause(r, now: 86_400).get(), to: r)
                let ended = apply(try SoberCounter.end(r, now: 86_400).get(), to: r)
                for record in [r, paused, ended] {
                    let s = SoberCounter.status(record, now: 40 * 86_400, timeZone: utc)
                    for reached in [nil] + s.milestones.map(Optional.some) {
                        let words = SoberText.outside(s, reached: reached, privacyLock: true)
                        let text = (words.title.english + " " + words.body.english + words.title.id + words.body.id).lowercased()
                        for secret in secrets { XCTAssertFalse(text.contains(secret), "\(kind) \(text)") }
                    }
                }
            }
        }
        let open = SoberCounter.status(try started(.init(kind: .custom, customName: "Gaming", noticeConfirmed: true), at: 0), now: 86_400 * 3, timeZone: utc)
        XCTAssertEqual(SoberText.outside(open, privacyLock: false).title.english, "Without: Gaming")
        XCTAssertEqual(SoberText.outside(open, privacyLock: false).body.english, "3 days")
    }

    func testTheCardOnTodayKeepsTheLock() throws {
        let day = 86_400
        let none = try started(.init(kind: .alcohol, noticeConfirmed: true), at: 0)
        let less = try started(.init(kind: .caffeine, goal: .less, limitPerWeek: 7, noticeConfirmed: true), at: 0)
        let ended = apply(try SoberCounter.end(none, now: day).get(), to: none)
        func status(_ r: SoberRecord) -> SoberCounter.Status { SoberCounter.status(r, now: 12 * day, timeZone: utc) }

        let open = SoberText.tile([status(none), status(less)], privacyLock: false)
        XCTAssertNil(open.title)
        XCTAssertEqual(open.rows.map(\.figure.english), ["12 days", "0 of 7 this week"])
        XCTAssertNil(open.note)

        let locked = SoberText.tile([status(none), status(less)], privacyLock: true)
        XCTAssertEqual(locked.title?.english, "Your counter")
        XCTAssertEqual(locked.rows.map(\.figure.english), ["12 days"])
        XCTAssertTrue(locked.rows.allSatisfy { $0.name == nil })
        XCTAssertEqual(SoberText.tile([status(less)], privacyLock: true).note?.id, "sober.tile.open")
        XCTAssertEqual(SoberText.tile([status(ended)], privacyLock: false).note?.id, "sober.tile.empty")
        XCTAssertEqual(SoberText.tile([], privacyLock: true).note?.id, "sober.tile.empty")
    }

    func testFactsHaveOfficialLinksSayCanAndNoTextPlansCuttingDownAlcohol() throws {
        let hosts = ["www.who.int", "www.cdc.gov", "www.nhs.uk", "pubmed.ncbi.nlm.nih.gov", "pmc.ncbi.nlm.nih.gov"]
        for f in SoberSafety.facts {
            XCTAssertTrue(f.text.key.contains(" can "), f.id)
            XCTAssertTrue(hosts.contains(try XCTUnwrap(URL(string: f.source.url)?.host)), f.id)
            XCTAssertTrue(f.source.url.hasPrefix("https://"))
        }
        XCTAssertEqual(Set(SoberSafety.facts.map(\.id)).count, SoberSafety.facts.count)
        let notice = try XCTUnwrap(SoberSafety.notice(beforeStarting: .alcohol))
        XCTAssertEqual(URL(string: notice.source.url)?.host, "www.nhs.uk")
        XCTAssertTrue(notice.body.map(\.key).joined().contains("every day"))
        // The page about one medicine does not say that withdrawal can be dangerous; the one about alcohol does.
        let own = try XCTUnwrap(SoberSafety.notice(beforeStarting: .custom))
        XCTAssertEqual(own.sources.map(\.url), ["https://www.nhs.uk/medicines/diazepam/", notice.source.url])
        XCTAssertEqual(Set(own.sources.map(\.name)).count, 2)
        for phrase in [notice.title] + notice.body {
            for word in ["step by step", "reduce by", "taper", "units"] { XCTAssertFalse(phrase.key.contains(word)) }
        }
        let fresh = SoberCounter.status(try started(.init(kind: .nicotine), at: 0), now: 86_400 * 2, timeZone: utc)
        XCTAssertFalse(SoberSafety.facts(for: fresh).contains { $0.id == "nicotine.year" }, "not promised ahead of its day")
    }

    /// What the head of the page says: hours on the first day, days after it, and the way with what is behind and ahead.
    func testTheHeadOfThePage() throws {
        let record = try started(.init(kind: .nicotine), at: 0)
        func status(_ now: Int) -> SoberCounter.Status { SoberCounter.status(record, now: now, timeZone: utc) }
        XCTAssertEqual(SoberText.counted(status(60)).english, "Just started")
        XCTAssertEqual(SoberText.counted(status(5 * 3_600)).english, "5 hours")
        XCTAssertEqual(SoberText.counted(status(8 * 86_400)).english, "8 days")
        let path = SoberCounter.path(status(8 * 86_400).milestones)
        XCTAssertEqual(path.count, 5)
        XCTAssertEqual(path.map { $0.reached && $0.inThisStretch }, [true, true, false, false, false])
        XCTAssertEqual(SoberCounter.path(status(60).milestones).count, 3, "nothing is behind on the first day")
        XCTAssertEqual(Set((1...5).map { SoberText.strength($0).id }).count, 5)
    }

    /// Nothing outside the counter itself reads its rows: not the body age, not a score, not a baseline.
    func testNoOtherAnalysisReadsTheCounter() throws {
        let packages = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let allowed = ["SoberStore.swift", "SoberCounter.swift", "SoberLookBack.swift", "SoberText.swift", "SoberSafety.swift",
                       "ReadableExport.swift", "Database.swift", "CoreSober.swift", "CoreCall.swift", "DemoPrivateSeed.swift"]
        for package in ["StrandAnalytics", "StrandCore", "WhoopStore", "NoopCoreJNI"] {
            let sources = packages.appendingPathComponent("\(package)/Sources")
            let files = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL } ?? []
            XCTAssertFalse(files.isEmpty, package)
            for file in files where file.pathExtension == "swift" && !allowed.contains(file.lastPathComponent) {
                guard let text = try? String(contentsOf: file, encoding: .utf8) else { continue }
                XCTAssertFalse(text.contains("soberHabit") || text.contains("soberStretch") || text.contains("soberEntr")
                               || text.contains("SoberCounter") || text.contains("SoberLookBack"), file.lastPathComponent)
            }
        }
    }
}
