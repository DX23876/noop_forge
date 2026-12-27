import Foundation
import StrandCore
import WhoopStore

/// The medication list on Android: every `medications.*` operation over the shared `MedicationPlan` and
/// `MedicationText`. A refusal answers `{"error": "<MedicationPlan.Refusal>", "text": "<why, in words>"}`. Args every operation takes: `now`
/// (unix seconds) and `timeZone` (IANA id).
enum CoreMedications {
    struct State: Encodable {
        var today: String
        var medications: [Medication]
        /// Today's doses by time.
        var doses: [MedicationPlan.Dose]
        var next: MedicationPlan.Reminder?
        var scopeText: String
        /// Beside today's doses while one of them is late (`MedicationText.late`).
        var lateText: String?
        /// Entries of the journal the list asks for today: the journal page leaves them out.
        var inJournal: [String]
    }
    struct Day: Encodable { var day: String; var doses: [MedicationPlan.Dose]; var lateText: String? }
    struct ReminderWire: Encodable {
        var reminder: MedicationPlan.Reminder
        /// The words for the notification, the widget and the lock screen. They never contain a name.
        var title: String
        var body: String
    }
    struct Saved: Encodable { var ok = true; var medication: Medication }
    struct Answered: Encodable { var ok = true; var answered: Int; var next: MedicationPlan.Reminder? }

    struct FoundWire: Encodable { var found: MedicationJournal.Found; var daysText: String; var noTimeText: String? }
    struct JournalWire: Encodable { var offer: Bool; var items: [FoundWire]; var title: String, text: String, takeText: String, noText: String }

    static func run(_ op: String, _ args: [String: Any], store: WhoopStore, reader: StoreReader) async -> String {
        let clock = CoreClock(args)
        let today = WallClock.reading(clock.now, timeZone: clock.timeZone).day
        func string(_ key: String) -> String? { args[key] as? String }
        func ints(_ key: String) -> [Int]? { (args[key] as? [NSNumber])?.map(\.intValue) }
        func days(from: String, to: String) async throws -> [Day] {
            let medications = try await store.medications()
            let answers = try await store.medicationDoses(from: from, to: to)
            var out: [Day] = []
            var day = to
            while day >= from {
                let doses = MedicationPlan.doses(on: day, medications: medications, answers: answers, now: clock.now, timeZone: clock.timeZone)
                out.append(Day(day: day, doses: doses, lateText: MedicationText.late(doses, now: clock.now).map(CorePhrase.text)))
                day = WallClock.shift(day, by: -1)
            }
            return out
        }
        func next() async throws -> MedicationPlan.Reminder? {
            try await MedicationPlan.reminders(store: store, now: clock.now, timeZone: clock.timeZone).first
        }
        do {
            switch op {
            case "medications.state":
                let now = try await days(from: today, to: today).first
                return CoreRead.json(State(today: today, medications: try await store.medications(), doses: now?.doses ?? [], next: try await next(),
                                           scopeText: CorePhrase.text(MedicationText.scope), lateText: now?.lateText,
                                           inJournal: try await MedicationJournal.covered(on: today, store: store).sorted()))
            case "medications.days":
                // Newest first; `to` defaults to today, `count` to 7 days, a year at most.
                let to = string("to") ?? today
                guard WallClock.weekday(to) != nil else { return #"{"error":"args"}"# }
                let count = min(366, max(1, (args["count"] as? NSNumber)?.intValue ?? 7))
                return CoreRead.json(try await days(from: WallClock.shift(to, by: 1 - count), to: WallClock.shift(to, by: 0)))
            case "medications.save":
                // With an `id` a key that is absent keeps what is stored, and one that is null clears it.
                let stored: Medication?
                if let id = string("id") {
                    stored = try await store.medication(id: id)
                    if stored == nil { throw MedicationPlan.Refusal.notFound }
                } else { stored = nil }
                func kept(_ key: String, _ old: String?) -> String? { args[key] == nil ? old : string(key) }
                guard let name = kept("name", stored?.name), let times = args["times"] == nil ? stored?.times : ints("times") else { return #"{"error":"args"}"# }
                let entry = MedicationPlan.Entry(name: name, note: kept("note", stored?.note), times: times,
                                                 weekdays: (args["weekdays"] == nil ? stored?.weekdays : ints("weekdays")) ?? Array(1...7), startDay: kept("startDay", stored?.startDay),
                                                 endDay: kept("endDay", stored?.endDay), remind: (args["remind"] == nil ? stored?.remind : (args["remind"] as? NSNumber)?.boolValue) ?? true)
                return CoreRead.json(Saved(medication: try await MedicationPlan.save(entry, id: stored?.id, store: store, now: clock.now, timeZone: clock.timeZone)))
            case "medications.journal":
                // Medicines logged in the journal and not in the list yet. `offer`: ask by itself; `offers.answer` with `medication.journal` ends that.
                typealias T = MedicationJournalText
                let o = try await MedicationJournal.toTake(reader: reader, languageTag: string("lang") ?? "en", now: clock.now, timeZone: clock.timeZone)
                return CoreRead.json(JournalWire(offer: o.offer, items: o.items.map {
                    FoundWire(found: $0, daysText: CorePhrase.text(T.days($0.days)), noTimeText: $0.minute == nil ? CorePhrase.text(T.noTime) : nil)
                }, title: CorePhrase.text(T.title), text: CorePhrase.text(T.text), takeText: CorePhrase.text(T.take), noText: CorePhrase.text(T.no)))
            case "medications.takeOver":
                // `behaviourId`, `amount`?, `unit`? as `medications.journal` gave them, and the arguments of `medications.save`.
                guard let behaviour = string("behaviourId"), let name = string("name"), let times = ints("times") else { return #"{"error":"args"}"# }
                let entry = MedicationPlan.Entry(name: name, note: string("note"), times: times, weekdays: ints("weekdays") ?? Array(1...7), startDay: string("startDay"),
                                                 endDay: string("endDay"), remind: (args["remind"] as? NSNumber)?.boolValue ?? true)
                let link = MedicationJournal.Link(behaviourId: behaviour, amount: (args["amount"] as? NSNumber)?.doubleValue, unit: string("unit"))
                return CoreRead.json(Saved(medication: try await MedicationJournal.take(link, as: entry, store: store, now: clock.now, timeZone: clock.timeZone)))
            case "medications.setOn":
                // The switch on the Extras page: off, nothing is reminded of and the journal asks for its medicines again.
                guard let on = (args["on"] as? NSNumber)?.boolValue else { return #"{"error":"args"}"# }
                try await MedicationPlan.setOn(on, store: store)
                return CoreRead.json(["ok": true])
            case "medications.delete":
                guard let id = string("id") else { return #"{"error":"args"}"# }
                return CoreRead.json(["ok": try await MedicationJournal.delete(id, store: store, now: clock.now)])
            case "medications.answer":
                // `doses`: one, or all of a reminder; `answer`: taken, skipped or open (takes an answer back).
                guard let doses = args["doses"] as? [[String: Any]], !doses.isEmpty, let word = string("answer"),
                      word == "open" || MedicationPlan.Answer(rawValue: word) != nil else { return #"{"error":"args"}"# }
                var ticks: [MedicationJournal.Tick] = []
                for d in doses {
                    guard let id = d["medicationId"] as? String, let day = d["day"] as? String,
                          let minute = (d["minute"] as? NSNumber)?.intValue else { return #"{"error":"args"}"# }
                    ticks.append(.init(medicationId: id, day: day, minute: minute))
                }
                let count = try await MedicationJournal.answer(MedicationPlan.Answer(rawValue: word), ticks, store: store, now: clock.now, timeZone: clock.timeZone)
                guard count > 0 else { throw MedicationPlan.Refusal.notPlanned }
                return CoreRead.json(Answered(answered: count, next: try await next()))
            case "medications.reminders":
                let ahead = min(MedicationPlan.horizonDays, max(0, (args["days"] as? NSNumber)?.intValue ?? MedicationPlan.horizonDays))
                let list = try await MedicationPlan.reminders(store: store, now: clock.now, timeZone: clock.timeZone, days: ahead)
                return CoreRead.json(list.map {
                    let words = MedicationText.reminder(count: $0.doses.count)
                    return ReminderWire(reminder: $0, title: CorePhrase.text(words.title), body: CorePhrase.text(words.body))
                })
            default:
                return #"{"error":"unknownOp"}"#
            }
        } catch let refusal as MedicationPlan.Refusal {
            return CoreRead.json(["error": refusal.rawValue, "text": CorePhrase.text(MedicationText.refusal(refusal))])
        } catch {
            return #"{"error":"write"}"#
        }
    }
}
