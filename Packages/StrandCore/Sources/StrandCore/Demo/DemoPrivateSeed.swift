// i18n: data (demo rows only; no text a screen shows comes from here)
import Foundation
import WhoopStore

/// The private pages of the demo account: a counter that holds after one relapse, with urges enough for the look back, a second
/// one for "less", and three medicines whose last week has a taken, a skipped and an open dose. The journal holds one more, for the offer to take
/// it over. All made up, the same on both
/// phones and for every run on the same day.
///
/// Analysis migration required: no. Demo inputs only.
enum DemoPrivateSeed {
    static func write(store: WhoopStore, now: Date, calendar: Calendar) async {
        for change in counters(now: now, calendar: calendar) { try? await SoberCounter.write(change, store: store) }
        for (medication, doses) in medicines(now: now, calendar: calendar) { try? await store.saveMedication(medication, doses: doses) }
        try? await store.upsertJournalEvents(journalMedicine(now: now, calendar: calendar))
    }

    /// A medicine logged in the journal on nine evenings at about the same time.
    static func journalMedicine(now: Date, calendar: Calendar) -> [JournalEvent] {
        let today = StoreReader.localDayKey(now)
        return [2, 3, 5, 6, 8, 9, 11, 12, 14].map { back in
            let ts = moment(back, 22, back % 4 * 5, now, calendar), day = WallClock.shift(today, by: -back)
            return JournalEvent(id: "demo-sleep-medication-\(day)", behaviourId: "sleep_medication", day: day, ts: ts, answer: true,
                                source: JournalEvent.Source.manual, prefillOrigin: .new, createdTs: ts, updatedTs: ts)
        }
    }

    private static func moment(_ back: Int, _ hour: Int, _ minute: Int, _ now: Date, _ calendar: Calendar) -> Int {
        let day = calendar.date(byAdding: .day, value: -back, to: now) ?? now
        return Int((calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day).timeIntervalSince1970)
    }

    static func counters(now: Date, calendar: Calendar) -> [SoberCounter.Change] {
        let tz = calendar.timeZone.secondsFromGMT(for: now)
        func at(_ back: Int, _ hour: Int, _ minute: Int = 0) -> Int { moment(back, hour, minute, now, calendar) }
        let none = "demo-sober-alcohol", less = "demo-sober-caffeine"
        let slip = at(40, 21, 30)
        var alcohol = SoberCounter.Change(habit: SoberHabit(id: none, kind: SoberKind.alcohol.rawValue, moneyPerWeek: 25, minutesPerWeek: 240, createdTs: at(62, 9)))
        alcohol.stretches = [SoberStretch(id: "\(none)-1", habitId: none, startTs: at(62, 9), endTs: slip, endedBy: "relapse"),
                             SoberStretch(id: "\(none)-2", habitId: none, startTs: slip)]
        let urges: [(back: Int, hour: Int, strength: Int, trigger: SoberTrigger, helped: SoberHelp?)] = [
            (58, 21, 4, .stress, .walk), (51, 20, 3, .company, .water), (44, 22, 4, .stress, .talked), (36, 21, 4, .stress, .walk),
            (29, 20, 3, .company, .water), (21, 21, 2, .tired, .walk), (12, 22, 3, .stress, .breathing), (4, 21, 2, .company, .walk), (1, 20, 2, .stress, nil)]
        alcohol.entries = urges.enumerated().map { i, u in
            SoberEntry(id: "\(none)-urge-\(i)", habitId: none, kind: SoberEntryKind.urge.rawValue, ts: at(u.back, u.hour, 10 + i * 4), tzOffsetSeconds: tz,
                       strength: u.strength, trigger: u.trigger.rawValue, helped: u.helped?.rawValue)
        } + [SoberEntry(id: "\(none)-slip", habitId: none, kind: SoberEntryKind.relapse.rawValue, ts: slip, tzOffsetSeconds: tz, trigger: SoberTrigger.celebration.rawValue)]

        var caffeine = SoberCounter.Change(habit: SoberHabit(id: less, kind: SoberKind.caffeine.rawValue, goal: SoberGoal.less.rawValue, usualPerWeek: 28, limitPerWeek: 14,
                                                            createdTs: at(20, 8)))
        caffeine.stretches = [SoberStretch(id: "\(less)-1", habitId: less, startTs: at(20, 8))]
        caffeine.entries = (0..<19).flatMap { back in
            [8, 14].filter { back > 0 || at(0, $0, 15) <= Int(now.timeIntervalSince1970) }.map { hour in
                SoberEntry(id: "\(less)-\(back)-\(hour)", habitId: less, kind: SoberEntryKind.use.rawValue, ts: at(back, hour, 15), tzOffsetSeconds: tz, amount: 1)
            }
        }
        return [alcohol, caffeine]
    }

    static func medicines(now: Date, calendar: Calendar) -> [(Medication, [MedicationDose])] {
        let today = StoreReader.localDayKey(now)
        let start = WallClock.shift(today, by: -30)
        func medicine(_ id: String, _ name: String, _ note: String?, _ times: [Int], _ weekdays: [Int] = Array(1...7)) -> Medication {
            Medication(id: "demo-medication-\(id)", name: name, note: note, times: times, weekdays: weekdays, startDay: start, createdTs: moment(30, 9, 0, now, calendar))
        }
        let morning = medicine("1", "Levothyroxine", "Before breakfast", [7 * 60])
        let twice = medicine("2", "Metformin", nil, [8 * 60, 20 * 60])
        let weekly = medicine("3", "Vitamin D", nil, [9 * 60], [1])
        func ticks(_ m: Medication, leaving: Set<String> = [], skipping: Set<String> = []) -> [MedicationDose] {
            (1...29).flatMap { back -> [MedicationDose] in
                let day = WallClock.shift(today, by: -back)
                guard WallClock.weekday(day).map(m.weekdays.contains) == true else { return [] }
                return m.times.filter { !leaving.contains("\(back)|\($0)") }.map { minute in
                    MedicationDose(medicationId: m.id, day: day, minute: minute, state: (skipping.contains("\(back)|\(minute)") ? MedicationPlan.Answer.skipped : .taken).rawValue,
                                   answeredTs: moment(back, minute / 60, minute % 60 + 5, now, calendar))
                }
            }
        }
        var first = ticks(morning)
        // The morning of today is ticked, the rest of the day is open.
        if Int(now.timeIntervalSince1970) >= moment(0, 7, 6, now, calendar) {
            first.append(MedicationDose(medicationId: morning.id, day: today, minute: 7 * 60, state: MedicationPlan.Answer.taken.rawValue, answeredTs: moment(0, 7, 6, now, calendar)))
        }
        return [(morning, first), (twice, ticks(twice, leaving: ["2|1200"], skipping: ["4|480"])), (weekly, ticks(weekly))]
    }
}
