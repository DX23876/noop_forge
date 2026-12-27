import Foundation
import WhoopStore

/// The wearer's medication list (round B, 2026-12-26): a plan and a tick list, nothing more. It gives no advice on
/// doses, checks no interactions and judges no missed one. Pure rules with the clock and the time zone passed in; the
/// store glue is at the end. The iPhone calls it directly, Android through `medications.*`.
///
/// A planned dose is a day and a time on the clock. That is what makes it hold on a trip: a dose taken at 08:00 in
/// Berlin is the day's 08:00 dose in New York too, so it is not asked for twice.
/// Analysis migration required: no.
public enum MedicationPlan {

    public enum Answer: String, CaseIterable, Codable, Sendable {
        case taken, skipped
    }

    /// What a row says beside an answer, on the day the plan was changed. Only `save` and `reopen` write them.
    enum Mark {
        /// Still open and still on the list, though its time had passed when the plan was changed.
        static let open = "open"
        /// A new time that stands for a dose answered at a time no longer on the plan.
        static let moved = "moved"
    }

    public enum DoseState: String, Codable, Sendable {
        case taken, skipped, open
    }

    /// One planned dose as a screen draws it.
    public struct Dose: Equatable, Codable, Sendable, Identifiable {
        public var id: String { "\(medicationId)|\(day)|\(minute)" }
        public let medicationId: String
        public let name: String
        public let day: String
        /// Minutes after midnight.
        public let minute: Int
        /// When it is due where the phone is now.
        public let at: Int
        public let state: DoseState
        /// Open and its time has come.
        public let isDue: Bool
        public let answeredTs: Int?
    }

    /// One reminder: every open dose due at the same moment.
    public struct Reminder: Equatable, Codable, Sendable {
        public let at: Int
        public let day: String
        public let minute: Int
        public let doses: [Dose]
    }

    // MARK: - What is planned

    /// The doses of one day, by time and then in the order of the list.
    ///
    /// Answers that are not on the plan (the times were changed after a dose was answered) are listed too. What a changed
    /// plan means for the day it was changed on stands in the marks `marks` made then: whoever took the 08:00 dose
    /// and moved it to 09:00 is not reminded again at 09:00, and whoever took 08:00 off the plan keeps the 20:00 one.
    public static func doses(on day: String, medications: [Medication], answers: [MedicationDose], now: Int,
                             timeZone: TimeZone) -> [Dose] {
        medications.enumerated().flatMap { order, m -> [(order: Int, dose: Dose)] in
            let rows = answers.filter { $0.medicationId == m.id && $0.day == day }
            let given = rows.filter { Answer(rawValue: $0.state) != nil }
            func dose(_ minute: Int, _ answer: MedicationDose?) -> Dose? {
                guard let at = WallClock.moment(day: day, minute: minute, timeZone: timeZone) else { return nil }
                let state = answer.flatMap { DoseState(rawValue: $0.state) } ?? .open
                return Dose(medicationId: m.id, name: m.name, day: day, minute: minute, at: at, state: state,
                            isDue: state == .open && at <= now, answeredTs: answer?.answeredTs)
            }
            let planned = isPlanned(m, on: day) ? m.times : []
            // A mark holds as long as there is an answer it stands for: taken back, the new time is asked for again.
            let offPlan = given.filter { !planned.contains($0.minute) }.count
            let covered = Set(rows.filter { $0.state == Mark.moved && planned.contains($0.minute) }.map(\.minute).sorted().prefix(offPlan))
            let kept = Set(rows.filter { $0.state == Mark.open }.map(\.minute))
            let open = planned.filter { minute in
                !given.contains { $0.minute == minute } && !covered.contains(minute)
                    && (day != m.planSince || minute >= m.planSinceMinute || kept.contains(minute))
            }
            return (given.compactMap { dose($0.minute, $0) } + open.compactMap { dose($0, nil) }).map { (order, $0) }
        }
        .sorted { ($0.dose.minute, $0.order) < ($1.dose.minute, $1.order) }
        .map(\.dose)
    }

    static func isPlanned(_ m: Medication, on day: String) -> Bool {
        guard let weekday = WallClock.weekday(day) else { return false }
        return day >= m.startDay && day >= m.planSince && (m.endDay.map { day <= $0 } ?? true) && m.weekdays.contains(weekday)
    }

    // MARK: - Reminders

    /// How far `reminders` looks ahead at most: a medication taken once a week still has its next one inside.
    public static let horizonDays = 14

    /// The reminders after `now`, soonest first: open doses of medications that remind, one reminder per moment. The
    /// first one is the next due. Moments are absolute, so the phone sets the list again whenever its time zone, the
    /// list or an answer changes.
    public static func reminders(medications: [Medication], answers: [MedicationDose], now: Int, timeZone: TimeZone,
                                 days: Int = horizonDays) -> [Reminder] {
        let reminding = medications.filter(\.remind)
        guard !reminding.isEmpty else { return [] }
        let today = WallClock.reading(now, timeZone: timeZone).day
        let ahead = (0...max(0, days)).flatMap {
            doses(on: WallClock.shift(today, by: $0), medications: reminding, answers: answers, now: now, timeZone: timeZone)
        }
        let open = ahead.filter { $0.state == .open && $0.at > now }
        return Dictionary(grouping: open, by: \.at).sorted { $0.key < $1.key }.map { at, doses in
            Reminder(at: at, day: doses[0].day, minute: doses[0].minute, doses: doses)
        }
    }

    public static func next(medications: [Medication], answers: [MedicationDose], now: Int, timeZone: TimeZone) -> Reminder? {
        reminders(medications: medications, answers: answers, now: now, timeZone: timeZone).first
    }

    // MARK: - What the wearer does

    public enum Refusal: String, Error, Codable, Sendable {
        case nameMissing, timesMissing, weekdaysMissing
        /// The end lies before the start, or one of them is not a day.
        case dates
        /// Nothing is planned at that time, or its day has not come yet.
        case notPlanned
        case notFound
    }

    /// What the wearer enters.
    public struct Entry: Equatable, Codable, Sendable {
        public var name: String
        public var note: String?
        public var times: [Int]
        public var weekdays: [Int]
        /// Nil starts today.
        public var startDay: String?
        public var endDay: String?
        public var remind: Bool

        public init(name: String, note: String? = nil, times: [Int], weekdays: [Int] = Array(1...7), startDay: String? = nil,
                    endDay: String? = nil, remind: Bool = true) {
            self.name = name
            self.note = note
            self.times = times
            self.weekdays = weekdays
            self.startDay = startDay
            self.endDay = endDay
            self.remind = remind
        }
    }

    /// A new medication, or `existing` with its changes. Changed times or weekdays apply from today: the days before
    /// keep what was answered and show nothing as missed under a plan that did not exist then.
    public static func save(_ e: Entry, existing: Medication? = nil, now: Int, timeZone: TimeZone) -> Result<Medication, Refusal> {
        func trimmed(_ text: String?) -> String? {
            let t = text?.trimmingCharacters(in: .whitespacesAndNewlines)
            return t?.isEmpty == false ? t : nil
        }
        guard let name = trimmed(e.name) else { return .failure(.nameMissing) }
        let times = Set(e.times.filter { (0..<1440).contains($0) }).sorted()
        guard !times.isEmpty else { return .failure(.timesMissing) }
        let weekdays = Set(e.weekdays.filter { (1...7).contains($0) }).sorted()
        guard !weekdays.isEmpty else { return .failure(.weekdaysMissing) }
        let today = WallClock.reading(now, timeZone: timeZone).day
        // One spelling of a day: rows are compared as text.
        func normal(_ day: String) -> String? { WallClock.number(day).map { _ in WallClock.shift(day, by: 0) } }
        guard let start = normal(e.startDay ?? existing?.startDay ?? today) else { return .failure(.dates) }
        var end: String?
        if let wanted = e.endDay {
            guard let day = normal(wanted), day >= start else { return .failure(.dates) }
            end = day
        }
        // An unchanged plan goes on applying from where it did; a new or changed one from now, or from its start.
        let from = WallClock.reading(now, timeZone: timeZone)
        let kept = existing.flatMap { $0.times == times && $0.weekdays == weekdays && $0.planSince <= today ? $0 : nil }
        let planSince = max(start, kept?.planSince ?? today)
        let minute = kept?.planSince == planSince ? kept?.planSinceMinute ?? 0 : (planSince == today ? from.minute : 0)
        return .success(Medication(
            id: existing?.id ?? UUID().uuidString, name: name, note: trimmed(e.note), times: times, weekdays: weekdays,
            startDay: start, endDay: end,
            planSince: planSince, planSinceMinute: minute, remind: e.remind, createdTs: existing?.createdTs ?? now))
    }

    /// How far a time can be moved and still be the same dose. ASSUMPTION: from 08:00 to 09:30 it is, from the morning to
    /// the evening the wearer is asked again and can answer; a reminder too many is better than a dose that vanishes.
    static let sameDoseMinutes = 180

    /// What changing `old` to `new` means for the doses of today, as rows to keep with the answers: doses that were due
    /// and open stay on the list, and a new time near an answered one that left the plan is not asked for again.
    /// `answers`: the rows of today.
    static func marks(from old: Medication, to new: Medication, answers: [MedicationDose], now: Int, timeZone: TimeZone) -> [MedicationDose] {
        let clock = WallClock.reading(now, timeZone: timeZone), day = clock.day
        guard (new.planSince, new.planSinceMinute) != (old.planSince, old.planSinceMinute), new.planSince == day, isPlanned(new, on: day) else { return [] }
        let rows = answers.filter { $0.medicationId == old.id && $0.day == day }
        func mark(_ minute: Int, _ state: String) -> MedicationDose { MedicationDose(medicationId: new.id, day: day, minute: minute, state: state, answeredTs: now) }
        let listed = doses(on: day, medications: [old], answers: rows, now: now, timeZone: timeZone)
        let stillOpen = listed.filter { $0.state == .open && $0.minute < new.planSinceMinute && new.times.contains($0.minute) }.map { mark($0.minute, Mark.open) }
        // Answered doses whose time is gone, without the ones a mark already stands for, each with the nearest new time.
        let covered = rows.filter { $0.state == Mark.moved && new.times.contains($0.minute) }.count
        var added = new.times.filter { m in m >= new.planSinceMinute && !old.times.contains(m) && !rows.contains { $0.minute == m && Answer(rawValue: $0.state) != nil } }
        var moved: [MedicationDose] = []
        for gone in listed.filter({ $0.state != .open && !new.times.contains($0.minute) }).dropFirst(covered) {
            guard let near = added.min(by: { abs($0 - gone.minute) < abs($1 - gone.minute) }), abs(near - gone.minute) <= sameDoseMinutes else { continue }
            added.removeAll { $0 == near }
            moved.append(mark(near, Mark.moved))
        }
        return stillOpen + moved
    }

    /// The answer to one dose, checked against what is listed for its day. Doses of today and of earlier days can be
    /// answered, in advance on the day itself too.
    public static func answer(_ answer: Answer, medication: Medication, day: String, minute: Int, answers: [MedicationDose],
                              now: Int, timeZone: TimeZone) -> Result<MedicationDose, Refusal> {
        guard day <= WallClock.reading(now, timeZone: timeZone).day,
              doses(on: day, medications: [medication], answers: answers, now: now, timeZone: timeZone)
                .contains(where: { $0.minute == minute }) else { return .failure(.notPlanned) }
        return .success(MedicationDose(medicationId: medication.id, day: day, minute: minute, state: answer.rawValue, answeredTs: now))
    }

    // MARK: - Store

    /// Writes a new medication or the changes to one, with what they mean for the doses of today. The one way to save:
    /// both phones go through it.
    public static func save(_ e: Entry, id: String? = nil, store: WhoopStore, now: Int, timeZone: TimeZone) async throws -> Medication {
        var existing: Medication?
        if let id {
            existing = try await store.medication(id: id)
            if existing == nil { throw Refusal.notFound }
        }
        let m = try save(e, existing: existing, now: now, timeZone: timeZone).get()
        var rows: [MedicationDose] = []
        if let existing {
            let today = WallClock.reading(now, timeZone: timeZone).day
            rows = marks(from: existing, to: m, answers: try await store.medicationDoses(from: today, to: today), now: now, timeZone: timeZone)
        }
        try await store.saveMedication(m, doses: rows)
        return m
    }

    /// Takes an answer back. A dose of the plan is open again, also when its time lay before the last change.
    public static func reopen(medicationId: String, day: String, minute: Int, store: WhoopStore, now: Int) async throws {
        if let m = try await store.medication(id: medicationId), isPlanned(m, on: day), m.times.contains(minute) {
            try await store.saveMedicationDoses([MedicationDose(medicationId: m.id, day: day, minute: minute, state: Mark.open, answeredTs: now)])
        } else {
            try await store.deleteMedicationDose(medicationId: medicationId, day: day, minute: minute)
        }
    }

    /// The answers around `now` that reminders and the lists of the last `days` days need.
    public static func answers(store: WhoopStore, now: Int, timeZone: TimeZone, days: Int = 1) async throws -> [MedicationDose] {
        let today = WallClock.reading(now, timeZone: timeZone).day
        return try await store.medicationDoses(from: WallClock.shift(today, by: -max(1, days)),
                                               to: WallClock.shift(today, by: horizonDays))
    }

    /// The cursor of the plan's switch: 0 while the wearer has it off.
    static let onCursor = "medications.on"

    /// Whether the wearer has the plan on. A phone that never said so counts as on: the list is only filled while it is.
    public static func isOn(store: WhoopStore) async -> Bool { (try? await store.cursor(onCursor)) != 0 }

    /// Tells the core what the switch says. Off, nothing is reminded of and the journal asks for its medicines again;
    /// the list and its answers stay.
    public static func setOn(_ on: Bool, store: WhoopStore) async throws {
        guard await isOn(store: store) != on else { return }
        try await store.setCursor(onCursor, on ? 1 : 0)
    }

    /// The reminders from the store: the ONE list both phones set.
    public static func reminders(store: WhoopStore, now: Int, timeZone: TimeZone, days: Int = horizonDays) async throws -> [Reminder] {
        guard await isOn(store: store) else { return [] }
        return reminders(medications: try await store.medications(),
                  answers: try await answers(store: store, now: now, timeZone: timeZone), now: now, timeZone: timeZone, days: days)
    }
}
