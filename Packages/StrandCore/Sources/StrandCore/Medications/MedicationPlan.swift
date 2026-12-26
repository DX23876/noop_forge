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
    /// Answers that are not on the plan (the times were changed after a dose was answered) are listed too, and each
    /// stands for the first open dose of that day: whoever took the 08:00 dose and then moved it to 09:00 is not
    /// reminded again at 09:00.
    public static func doses(on day: String, medications: [Medication], answers: [MedicationDose], now: Int,
                             timeZone: TimeZone) -> [Dose] {
        medications.enumerated().flatMap { order, m -> [(order: Int, dose: Dose)] in
            let given = answers.filter { $0.medicationId == m.id && $0.day == day }
            func dose(_ minute: Int, _ answer: MedicationDose?) -> Dose? {
                guard let at = WallClock.moment(day: day, minute: minute, timeZone: timeZone) else { return nil }
                let state = answer.flatMap { DoseState(rawValue: $0.state) } ?? .open
                return Dose(medicationId: m.id, name: m.name, day: day, minute: minute, at: at, state: state,
                            isDue: state == .open && at <= now, answeredTs: answer?.answeredTs)
            }
            let planned = isPlanned(m, on: day) ? m.times : []
            var open = planned.filter { minute in !given.contains { $0.minute == minute } }
            open.removeFirst(min(open.count, given.filter { !planned.contains($0.minute) }.count))
            if day == m.planSince { open.removeAll { $0 < m.planSinceMinute } }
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

    /// The answers around `now` that reminders and the lists of the last `days` days need.
    public static func answers(store: WhoopStore, now: Int, timeZone: TimeZone, days: Int = 1) async throws -> [MedicationDose] {
        let today = WallClock.reading(now, timeZone: timeZone).day
        return try await store.medicationDoses(from: WallClock.shift(today, by: -max(1, days)),
                                               to: WallClock.shift(today, by: horizonDays))
    }

    /// The reminders from the store: the ONE list both phones set.
    public static func reminders(store: WhoopStore, now: Int, timeZone: TimeZone, days: Int = horizonDays) async throws -> [Reminder] {
        reminders(medications: try await store.medications(),
                  answers: try await answers(store: store, now: now, timeZone: timeZone), now: now, timeZone: timeZone, days: days)
    }
}
