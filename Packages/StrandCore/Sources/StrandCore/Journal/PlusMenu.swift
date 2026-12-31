import Foundation
import WhoopStore

/// The plus sheet's order, once for both phones: what is due comes first, then what most people log every day, larger
/// than the rest, and everything else under "More". Each entry stands once.
///
/// Due is only what the wearer's own habit or own setting says: a workout that runs, a fast that reached its length, a
/// medication they take on most days and have not logged today, a weigh-in at their usual distance or on a reminder
/// day, the journal on an evening they usually fill it in. Something they stopped doing is not due; the sheet does not nag.
///
/// Analysis migration required: no. It reads entries and orders a menu.
public enum PlusMenu {
    /// What the sheet can open. `mood` and `medication` are logged in the sheet itself and in the journal.
    public enum Entry: String, Codable, CaseIterable, Sendable {
        case startWorkout, food, drink, journal
        case addWorkout, counter, sleep, fasting, status, healthRecords, breathe, liveHeartRate
    }

    /// One part of the sheet. `quickLog` holds the mood faces and the medications, `frequent` the large entries, `counter`
    /// the repetitions in between, for somebody who counts them.
    public enum Block: String, Codable, CaseIterable, Sendable {
        case workout, quickLog, fast, weight, journal, frequent, water, counter
    }

    /// The large entries, always in the same places, so a hand finds them without reading.
    public static let frequent: [Entry] = [.startWorkout, .food, .drink, .journal]
    /// The rest, under "More".
    public static let more: [Entry] = Entry.allCases.filter { !frequent.contains($0) }

    public struct Medication: Equatable, Sendable {
        public let id: String
        public let name: String
        /// The days of the last seven before today on which it was logged.
        public let daysLogged: Int
        /// The usual minute of the day, nil when no entry carries a time.
        public let usualMinute: Int?
        public let loggedToday: Bool
        public init(id: String, name: String, daysLogged: Int, usualMinute: Int?, loggedToday: Bool) {
            self.id = id; self.name = name; self.daysLogged = daysLogged; self.usualMinute = usualMinute; self.loggedToday = loggedToday
        }
    }

    public struct Reminder: Equatable, Sendable {
        /// 1 = Sunday to 7 = Saturday; empty means every day.
        public let weekdays: Set<Int>
        public let minutes: Int
        public init(weekdays: Set<Int>, minutes: Int) { self.weekdays = weekdays; self.minutes = minutes }
    }

    public struct Facts: Sendable {
        public var workoutRunning = false
        /// The length of the running fast is reached.
        public var fastReached = false
        public var medications: [Medication] = []
        /// How many days ago the wearer stepped on the scale, one per day, newest first; 0 is today.
        public var weighInDaysAgo: [Int] = []
        public var weighInReminder: Reminder?
        /// The days of the last seven before today with a journal entry, and whether today has one.
        public var journalDays = 0
        public var journalToday = false
        public var tracksWater = false
        /// The quick counter has a target or was used in the last seven days.
        public var countsReps = false
        public var minuteOfDay = 0
        /// 1 = Sunday to 7 = Saturday.
        public var weekday = 1
        public init() {}
    }

    public struct Due: Codable, Equatable, Sendable {
        public let block: Block
        /// The medications that are due, by name; empty for the other blocks.
        public let names: [String]
        /// Days since the last weigh-in, nil for the other blocks and without one.
        public let daysSince: Int?
        public init(block: Block, names: [String] = [], daysSince: Int? = nil) {
            self.block = block; self.names = names; self.daysSince = daysSince
        }
    }

    public struct Menu: Codable, Equatable, Sendable {
        /// What is due, in the order it stands on the sheet.
        public let due: [Due]
        /// The parts below, without those that are due.
        public let blocks: [Block]
    }

    // MARK: - The rule

    /// A medication is due from an hour before its usual time, so it is there when the wearer reaches for it.
    static let medicationLead = 60
    /// Taken on most days: assumption, four of the last seven. One taken when needed never becomes due.
    static let usualDays = 4
    /// The journal is due in the evening.
    static let eveningMinute = 18 * 60

    public static func menu(_ facts: Facts) -> Menu {
        var due: [Due] = []
        if facts.workoutRunning { due.append(Due(block: .workout)) }
        let medications = facts.medications.filter { isDue($0, minute: facts.minuteOfDay) }
        if !medications.isEmpty { due.append(Due(block: .quickLog, names: medications.map(\.name))) }
        if facts.fastReached { due.append(Due(block: .fast)) }
        if weighInIsDue(facts) { due.append(Due(block: .weight, daysSince: facts.weighInDaysAgo.first)) }
        if !facts.journalToday, facts.journalDays >= usualDays, facts.minuteOfDay >= eveningMinute { due.append(Due(block: .journal)) }
        let shown = Set(due.map(\.block))
        let rest: [Block] = [.frequent, .weight] + (facts.countsReps ? [.counter] : []) + (facts.tracksWater ? [.water] : []) + [.quickLog]
        return Menu(due: due, blocks: rest.filter { !shown.contains($0) })
    }

    static func isDue(_ medication: Medication, minute: Int) -> Bool {
        guard !medication.loggedToday, medication.daysLogged >= usualDays else { return false }
        return minute >= (medication.usualMinute ?? 0) - medicationLead
    }

    static func weighInIsDue(_ facts: Facts) -> Bool {
        let days = facts.weighInDaysAgo
        if days.first == 0 { return false }
        if let reminder = facts.weighInReminder, facts.minuteOfDay >= reminder.minutes,
           reminder.weekdays.isEmpty || reminder.weekdays.contains(facts.weekday) { return true }
        // A habit needs three weigh-ins. Its distance is the middle one, so one missed week does not stretch it.
        guard days.count >= 3, let last = days.first else { return false }
        let gaps = zip(days.dropFirst(), days).map { $0 - $1 }.sorted()
        let usual = max(1, gaps[gaps.count / 2])
        // Long after the usual distance the wearer has stopped, and a menu does not ask them why.
        return last >= usual && last <= max(usual * 3, 14)
    }

    // MARK: - Reading

    /// How far back the weigh-ins count as today's habit.
    public static let weighInDays = 42

    /// The facts the store holds. The phone adds the running workout and its weigh-in reminder.
    public static func facts(store: WhoopStore, board: QuickLog.Board, weighInDaysKeys: [String], now: Date = Date(),
                             calendar: Calendar = .current) async -> Facts {
        let day = LogicalDay.key(now)
        var facts = Facts()
        facts.minuteOfDay = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        facts.weekday = calendar.component(.weekday, from: now)
        facts.tracksWater = board.items.contains { $0.id == QuickLog.water }
        facts.countsReps = await RepCounterBook.inUse(store, today: day)
        if let fast = try? await store.runningFast() {
            facts.fastReached = FastingTimer.status(fast, now: Int(now.timeIntervalSince1970)).targetReached
        }
        let events = ((try? await store.journalEvents(from: LogicalDay.key(now.addingTimeInterval(-7 * 86_400)), to: day)) ?? [])
            .filter { $0.source == JournalEvent.Source.manual && $0.answer }
        let before = events.filter { $0.day != day }
        facts.journalDays = Set(before.map(\.day)).count
        facts.journalToday = events.contains { $0.day == day }
        facts.medications = board.items.filter { $0.medication && $0.active }.map { item in
            let mine = before.filter { $0.behaviourId == item.id }
            let minutes = mine.compactMap(\.ts).map { ts -> Int in
                let at = Date(timeIntervalSince1970: TimeInterval(ts))
                return calendar.component(.hour, from: at) * 60 + calendar.component(.minute, from: at)
            }.sorted()
            return Medication(id: item.id, name: item.name, daysLogged: Set(mine.map(\.day)).count,
                              usualMinute: minutes.isEmpty ? nil : minutes[minutes.count / 2], loggedToday: item.logged)
        }
        let today = calendar.startOfDay(for: now)
        facts.weighInDaysAgo = Set(weighInDaysKeys).compactMap { key -> Int? in
            let parts = key.split(separator: "-").compactMap { Int($0) }
            guard parts.count == 3, let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])),
                  let ago = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: today).day,
                  (0...weighInDays).contains(ago) else { return nil }
            return ago
        }.sorted()
        return facts
    }
}
