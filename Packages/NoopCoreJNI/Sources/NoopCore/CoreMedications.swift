import Foundation
import StrandCore
import WhoopStore

/// The medication list on Android: every `medications.*` operation over the shared `MedicationPlan` and
/// `MedicationText`. A refusal answers `{"error": "<MedicationPlan.Refusal>"}`. Args every operation takes: `now`
/// (unix seconds) and `timeZone` (IANA id).
enum CoreMedications {
    struct State: Encodable {
        var today: String
        var medications: [Medication]
        /// Today's doses by time.
        var doses: [MedicationPlan.Dose]
        var next: MedicationPlan.Reminder?
        var scopeText: String
    }
    struct Day: Encodable { var day: String; var doses: [MedicationPlan.Dose] }
    struct ReminderWire: Encodable {
        var reminder: MedicationPlan.Reminder
        /// The words for the notification, the widget and the lock screen. They never contain a name.
        var title: String
        var body: String
    }
    struct Saved: Encodable { var ok = true; var medication: Medication }
    struct Answered: Encodable { var ok = true; var answered: Int; var next: MedicationPlan.Reminder? }

    static func run(_ op: String, _ args: [String: Any], store: WhoopStore) async -> String {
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
                out.append(Day(day: day, doses: MedicationPlan.doses(on: day, medications: medications, answers: answers,
                                                                    now: clock.now, timeZone: clock.timeZone)))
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
                return CoreRead.json(State(today: today, medications: try await store.medications(),
                                           doses: try await days(from: today, to: today).first?.doses ?? [], next: try await next(),
                                           scopeText: CorePhrase.text(MedicationText.scope)))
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
                    if stored == nil { return #"{"error":"notFound"}"# }
                } else { stored = nil }
                func kept(_ key: String, _ old: String?) -> String? { args[key] == nil ? old : string(key) }
                guard let name = kept("name", stored?.name), let times = args["times"] == nil ? stored?.times : ints("times") else { return #"{"error":"args"}"# }
                let entry = MedicationPlan.Entry(name: name, note: kept("note", stored?.note), times: times,
                                                 weekdays: (args["weekdays"] == nil ? stored?.weekdays : ints("weekdays")) ?? Array(1...7), startDay: kept("startDay", stored?.startDay),
                                                 endDay: kept("endDay", stored?.endDay), remind: (args["remind"] == nil ? stored?.remind : (args["remind"] as? NSNumber)?.boolValue) ?? true)
                return CoreRead.json(Saved(medication: try await MedicationPlan.save(entry, id: stored?.id, store: store, now: clock.now, timeZone: clock.timeZone)))
            case "medications.delete":
                guard let id = string("id") else { return #"{"error":"args"}"# }
                return CoreRead.json(["ok": try await store.deleteMedication(id: id)])
            case "medications.answer":
                // `doses`: one, or all of a reminder; `answer`: taken, skipped or open (takes an answer back).
                guard let doses = args["doses"] as? [[String: Any]], !doses.isEmpty, let word = string("answer"),
                      word == "open" || MedicationPlan.Answer(rawValue: word) != nil else { return #"{"error":"args"}"# }
                var answered: [MedicationDose] = []
                var count = 0
                for d in doses {
                    guard let id = d["medicationId"] as? String, let day = d["day"] as? String,
                          let minute = (d["minute"] as? NSNumber)?.intValue else { return #"{"error":"args"}"# }
                    guard let answer = MedicationPlan.Answer(rawValue: word) else {
                        try await MedicationPlan.reopen(medicationId: id, day: day, minute: minute, store: store, now: clock.now)
                        count += 1
                        continue
                    }
                    guard let medication = try await store.medication(id: id) else { continue }
                    if case .success(let dose) = MedicationPlan.answer(
                        answer, medication: medication, day: day, minute: minute,
                        answers: try await store.medicationDoses(from: day, to: day), now: clock.now, timeZone: clock.timeZone) {
                        answered.append(dose)
                        count += 1
                    }
                }
                guard count > 0 else { return CoreRead.json(["error": MedicationPlan.Refusal.notPlanned.rawValue]) }
                try await store.saveMedicationDoses(answered)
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
            return CoreRead.json(["error": refusal.rawValue])
        } catch {
            return #"{"error":"write"}"#
        }
    }
}
