#if os(iOS)
import Foundation
import SwiftUI
import StrandCore
import WhoopStore

/// What the medication page and the plus show and the one way they write. What is planned, due or answered is the core's
/// (`MedicationPlan`, `MedicationJournal`); this reads the store and keeps what is on screen.
///
/// Analysis migration required: no.
@MainActor
final class MedicationPageModel: ObservableObject {
    enum State { case loading, failed, ready }
    struct Day: Identifiable, Equatable {
        let day: String
        let doses: [MedicationPlan.Dose]
        var id: String { day }
    }
    enum Outcome: Equatable {
        case done, refused(MedicationPlan.Refusal), failed

        var text: String? {
            switch self {
            case .done: return nil
            case .refused(let why): return MedicationText.refusal(why).words
            case .failed: return String(localized: "This could not be saved. Your entry is still here, try again.")
            }
        }
    }

    @Published private(set) var state = State.loading
    @Published private(set) var medications: [Medication] = []
    /// The last seven days, today last.
    @Published private(set) var days: [Day] = []
    @Published private(set) var next: MedicationPlan.Reminder?
    /// Medicines of the journal that are not in the list.
    @Published private(set) var found: [MedicationJournal.Found] = []
    /// A reminder is wanted and the phone does not let it through.
    @Published private(set) var silent = false

    var today: Day? { days.last }
    nonisolated static var now: Int { Int(Date().timeIntervalSince1970) }

    func read(_ repo: Repository) async {
        let now = Self.now, zone = TimeZone.current
        let today = WallClock.reading(now, timeZone: zone).day
        guard let store = await repo.storeHandle(), let list = try? await store.medications(),
              let answers = try? await store.medicationDoses(from: WallClock.shift(today, by: -6), to: today) else {
            // What was read before stays on the page.
            if days.isEmpty { state = .failed }
            return
        }
        medications = list
        days = (0...6).reversed().map { back in
            let day = WallClock.shift(today, by: -back)
            return Day(day: day, doses: MedicationPlan.doses(on: day, medications: list, answers: answers, now: now, timeZone: zone))
        }
        next = (try? await MedicationPlan.reminders(store: store, now: now, timeZone: zone))?.first
        state = .ready
        if list.contains(where: \.remind) { silent = await !MedicationReminder.allowed(asking: false) } else { silent = false }
    }

    /// The journal's medicines are only looked for on the page, not in the plus.
    func readJournal(_ repo: Repository) async {
        guard let store = await repo.storeHandle() else { return }
        found = (try? await MedicationJournal.toTake(reader: repo.storeReader(store), languageTag: Repository.journalLanguageTag,
                                                     now: Self.now, timeZone: .current))?.items ?? []
    }

    /// Nil takes the answer back.
    func answer(_ word: MedicationPlan.Answer?, _ doses: [MedicationPlan.Dose], _ repo: Repository) async -> Outcome {
        await write(repo) { store in
            let count = try await MedicationJournal.answer(word, doses.map { .init(medicationId: $0.medicationId, day: $0.day, minute: $0.minute) },
                                                           store: store, now: Self.now, timeZone: .current)
            if count == 0 { throw MedicationPlan.Refusal.notPlanned }
        }
    }

    func save(_ entry: MedicationPlan.Entry, id: String?, _ repo: Repository) async -> Outcome {
        let outcome = await write(repo) { _ = try await MedicationPlan.save(entry, id: id, store: $0, now: Self.now, timeZone: .current) }
        if outcome == .done, entry.remind { await askForReminders(repo) }
        return outcome
    }

    func delete(_ id: String, _ repo: Repository) async -> Outcome {
        let outcome = await write(repo) { store in
            guard try await MedicationJournal.delete(id, store: store, now: Self.now) else { throw MedicationPlan.Refusal.notFound }
        }
        await readJournal(repo)
        return outcome
    }

    func takeOver(_ chosen: [(found: MedicationJournal.Found, minute: Int)], _ repo: Repository) async -> Outcome {
        let outcome = await write(repo) { store in
            for one in chosen {
                _ = try await MedicationJournal.take(.init(behaviourId: one.found.behaviourId, amount: one.found.amount, unit: one.found.unit),
                                                     as: .init(name: one.found.name, note: one.found.amountText, times: [one.minute]),
                                                     store: store, now: Self.now, timeZone: .current)
            }
        }
        if outcome == .done { await askForReminders(repo) }
        await readJournal(repo)
        return outcome
    }

    /// The system's question, once, when there is something to remind of.
    private func askForReminders(_ repo: Repository) async {
        silent = await !MedicationReminder.allowed(asking: true)
    }

    private func write(_ repo: Repository, _ work: (WhoopStore) async throws -> Void) async -> Outcome {
        guard let store = await repo.storeHandle() else { return .failed }
        do { try await work(store) } catch let why as MedicationPlan.Refusal { return .refused(why) } catch { return .failed }
        await MedicationReminder.refresh(store: store)
        await read(repo)
        return .done
    }
}

/// Days and times of the list as this phone writes them.
enum MedicationFormat {
    static let hideNamesKey = "medication.hideNames"

    private static var calendar: Calendar {
        var c = Calendar.current
        c.locale = AppLanguage.activeLocale
        return c
    }

    static func date(_ minute: Int) -> Date {
        Calendar.current.date(bySettingHour: minute / 60 % 24, minute: minute % 60, second: 0, of: Date()) ?? Date()
    }
    static func minute(_ date: Date) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }
    static func time(_ minute: Int) -> String { AppClock.hourMinuteFormatter().string(from: date(minute)) }
    static func date(day: String) -> Date {
        WallClock.moment(day: day, minute: 12 * 60, timeZone: .current).map { Date(timeIntervalSince1970: TimeInterval($0)) } ?? Date()
    }

    /// 1 Sunday to 7 Saturday, in the order of the wearer's week.
    static var week: [Int] { (0..<7).map { (TrainingPreferences.firstWeekday - 1 + $0) % 7 + 1 } }
    static func short(_ weekday: Int) -> String { calendar.shortStandaloneWeekdaySymbols[weekday - 1] }
    static func long(_ weekday: Int) -> String { calendar.standaloneWeekdaySymbols[weekday - 1] }

    static func dayTitle(_ day: String, today: String?) -> String {
        if day == today { return String(localized: "Today") }
        return WallClock.weekday(day).map(long) ?? day
    }

    /// "Every day, 08:00, 20:00" or "Mon, Thu, 08:00".
    static func plan(_ m: Medication) -> String {
        let days = m.weekdays.count == 7 ? [String(localized: "Every day")] : week.filter(m.weekdays.contains).map(short)
        return (days + m.times.map(time)).joined(separator: ", ")
    }

    /// "20:00, taken at 20:05": a late answer given on another day only says that it was.
    static func line(_ d: MedicationPlan.Dose) -> String {
        let at = time(d.minute)
        switch d.state {
        case .skipped: return String(localized: "\(at), skipped")
        case .open: return d.isDue ? String(localized: "\(at), open") : at
        case .taken:
            let given = d.answeredTs.map { WallClock.reading($0, timeZone: .current) }
            guard let given, given.day == d.day else { return String(localized: "\(at), taken") }
            return String(localized: "\(at), taken at \(time(given.minute))")
        }
    }
}
#endif
