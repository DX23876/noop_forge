// i18n: data (catalogue phrases; English and German stand in docs/fork/handoff/core-gaps-strings.md until the catalogue has them)
import Foundation
import WhoopStore

// MedicationJournal.swift: the medicines somebody already logs in the journal, and the medication list, as one thing.
//
// The journal is what "What works" reads. So a medicine taken into the list keeps its journal entry: a ticked dose writes the mark there, and
// taking the tick back takes the mark back. In return the quick log and the journal page leave it out, so nothing is asked for twice. What
// was logged before stays where it is; nothing is deleted.
//
// The time and the amount offered here are the ones the wearer logged. The app suggests neither.
//
// Analysis migration required: no. It writes the wearer's own journal entries.

public enum MedicationJournal {
    /// Which journal entry a medication of the list writes to, and the amount the wearer used to log with it.
    public struct Link: Codable, Equatable, Sendable {
        public var behaviourId: String
        public var amount: Double?, unit: String?
        public init(behaviourId: String, amount: Double? = nil, unit: String? = nil) { self.behaviourId = behaviourId; self.amount = amount; self.unit = unit }
    }

    /// A medicine of the journal that is not in the list yet.
    public struct Found: Codable, Equatable, Sendable, Identifiable {
        public var id: String { behaviourId }
        public var behaviourId: String, name: String
        /// Days it was logged on in the last three months.
        public var days: Int
        public var amount: Double?, unit: String?
        /// The amount written out, to fill the note of the new entry.
        public var amountText: String?
        /// When it was usually logged, minutes after midnight; nil when that varies or the journal holds no times.
        public var minute: Int?
    }

    static let lookBackDays = 90
    /// Logged at about the same time: this share of the entries lies within the reach of one of them.
    static let sameTimeShare = 0.6, sameTimeReach = 90, leastTimes = 3

    // MARK: Taking over

    static func found(entries: [JournalBook.Entry], events: [JournalEvent], covered: Set<String>, languageTag: String, timeZone: TimeZone) -> [Found] {
        let logged = Dictionary(grouping: events.filter(\.answer), by: \.behaviourId)
        return entries.filter { $0.category == JournalBehaviourCategory.medication.rawValue && !$0.archived && !$0.derived && !covered.contains($0.id) }.compactMap { e in
            guard let mine = logged[e.id], !mine.isEmpty else { return nil }
            let last = mine.filter { $0.amount != nil }.max { ($0.day, $0.createdTs) < ($1.day, $1.createdTs) }
            let unit = last.map { $0.unit ?? e.unit } ?? nil
            return Found(behaviourId: e.id, name: e.name, days: Set(mine.map(\.day)).count, amount: last?.amount, unit: unit,
                         amountText: last?.amount.map { QuickLog.text($0, unit: unit, languageTag: languageTag) },
                         minute: usual(mine.compactMap(\.ts).map { WallClock.reading($0, timeZone: timeZone).minute }))
        }
        .sorted { ($1.days, $0.name) < ($0.days, $1.name) }
    }

    /// The time most of them lie around, on the clock face, to five minutes.
    static func usual(_ minutes: [Int]) -> Int? {
        guard minutes.count >= leastTimes else { return nil }
        func apart(_ a: Int, _ b: Int) -> Int { let d = abs(a - b); return min(d, 1_440 - d) }
        let near = minutes.map { m in (m, minutes.filter { apart($0, m) <= sameTimeReach }.count, minutes.reduce(0) { $0 + apart($1, m) }) }
        guard let best = near.min(by: { ($1.1, $0.2, $0.0) < ($0.1, $1.2, $1.0) }), Double(best.1) >= sameTimeShare * Double(minutes.count) else { return nil }
        return Int((Double(best.0) / 5).rounded()) * 5 % 1_440
    }

    /// Every medicine of the journal that could be taken over. `offer`: ask by itself, which happens until the wearer answered once.
    public static func toTake(reader: StoreReader, languageTag: String, now: Int, timeZone: TimeZone) async throws -> (offer: Bool, items: [Found]) {
        let store = reader.store, today = WallClock.reading(now, timeZone: timeZone).day
        let links = try await links(store)
        let items = found(entries: await JournalBook.entries(reader: reader, today: today, languageTag: languageTag),
                          events: try await store.journalEvents(from: WallClock.shift(today, by: -lookBackDays), to: today),
                          covered: Set(links.values.map(\.behaviourId)), languageTag: languageTag, timeZone: timeZone)
        let answered = try await OfferAnswers.answer(.medicationJournal, store: store) != nil
        return (!items.isEmpty && !answered, items)
    }

    /// Puts one into the list with the times the wearer chose. Taken over already, it answers with the entry that is there.
    public static func take(_ link: Link, as e: MedicationPlan.Entry, store: WhoopStore, now: Int, timeZone: TimeZone) async throws -> Medication {
        if let old = try await links(store).first(where: { $0.value.behaviourId == link.behaviourId }), let m = try await store.medication(id: old.key) { return m }
        let m = try MedicationPlan.save(e, now: now, timeZone: timeZone).get()
        // The link first: one without its medication means nothing, a medication without its link would be asked for twice.
        try await RaceLibrary.write(.medicationLink, id: m.id, link, store: store, now: now)
        try await store.saveMedication(m)
        try await OfferAnswers.set(.yes, for: .medicationJournal, store: store, now: now)
        return m
    }

    /// The links of the medications that are still in the list, by medication.
    public static func links(_ store: WhoopStore) async throws -> [String: Link] {
        let there = Set(try await store.medications().map(\.id))
        var out: [String: Link] = [:]
        for r in try await store.raceRecords(.medicationLink) where there.contains(r.id) { if let l: Link = RaceLibrary.read(r) { out[r.id] = l } }
        return out
    }

    /// Every journal entry a medicine of the list writes to, whatever its dates: what the coach never gets.
    static func listed(_ store: WhoopStore) async -> Set<String> {
        // One small question for everybody without a medicine taken over.
        guard let rows = try? await store.raceRecords(.medicationLink), !rows.isEmpty else { return [] }
        guard let links = try? await links(store) else { return Set(rows.compactMap { (RaceLibrary.read($0) as Link?)?.behaviourId }) }
        return Set(links.values.map(\.behaviourId))
    }

    /// The journal entries the list asks for on `day`: leave them out of the quick log and the journal page. One whose medication has not
    /// begun or has ended is logged in the journal again, and so is every one while the plan is switched off.
    public static func covered(on day: String, store: WhoopStore) async throws -> Set<String> {
        let links = try await links(store)
        guard !links.isEmpty, await MedicationPlan.isOn(store: store) else { return [] }
        return Set(try await store.medications().filter { $0.startDay <= day && ($0.endDay.map { $0 >= day } ?? true) }.compactMap { links[$0.id]?.behaviourId })
    }

    // MARK: Ticks and marks

    /// Later than this after its time, a tick says that the dose was taken, not when.
    static let tickedAtOnceSeconds = 3_600

    static func eventId(_ medicationId: String, day: String, minute: Int) -> String { "medication:\(medicationId)|\(day)|\(minute)" }

    /// The journal entry of one taken dose.
    static func mark(_ dose: MedicationDose, _ link: Link, timeZone: TimeZone) -> JournalEvent? {
        guard let at = taken(dose, timeZone: timeZone) else { return nil }
        let id = eventId(dose.medicationId, day: dose.day, minute: dose.minute)
        return JournalEvent(id: id, behaviourId: link.behaviourId, day: at.day, ts: at.ts,
                            amount: link.amount, unit: link.amount == nil ? nil : link.unit, answer: true, source: JournalEvent.Source.medicationPlan, externalId: id,
                            prefillOrigin: .new, createdTs: dose.answeredTs, updatedTs: dose.answeredTs)
    }

    /// When a taken dose counts and on which day; nil for one that was not taken.
    static func taken(_ dose: MedicationDose, timeZone: TimeZone) -> (ts: Int, day: String)? {
        guard dose.state == MedicationPlan.Answer.taken.rawValue, let due = WallClock.moment(day: dose.day, minute: dose.minute, timeZone: timeZone) else { return nil }
        let ts = abs(dose.answeredTs - due) <= tickedAtOnceSeconds ? dose.answeredTs : due
        // The journal's day turns at four in the morning, and so does the food log's.
        let at = WallClock.reading(ts, timeZone: timeZone)
        return (ts, at.minute < LogicalDay.rolloverHour * 60 ? WallClock.shift(at.day, by: -1) : at.day)
    }

    /// One dose and what to say about it; nil takes the answer back.
    public struct Tick: Equatable, Sendable {
        public var medicationId: String, day: String, minute: Int
        public init(medicationId: String, day: String, minute: Int) { self.medicationId = medicationId; self.day = day; self.minute = minute }
    }

    /// Answers doses and keeps the journal beside them. The one way to answer: both phones, the notification and the widget go through it.
    /// - Returns: how many were answered; what is not planned is left out.
    public static func answer(_ word: MedicationPlan.Answer?, _ ticks: [Tick], store: WhoopStore, now: Int, timeZone: TimeZone) async throws -> Int {
        let links = try await links(store)
        let products = (try? await store.supplements()) ?? []
        var intakes: [SupplementIntake] = [], untaken: [String] = []
        var rows: [MedicationDose] = [], count = 0, marks: [JournalEvent] = [], gone: [String] = []
        for t in ticks {
            if let word {
                guard let m = try await store.medication(id: t.medicationId), case .success(let dose) = MedicationPlan.answer(
                    word, medication: m, day: t.day, minute: t.minute, answers: try await store.medicationDoses(from: t.day, to: t.day), now: now, timeZone: timeZone) else { continue }
                rows.append(dose)
                // The same thing kept as a supplement: its nutrients count with this tick, and the Nutrition page asks for nothing.
                let id = eventId(t.medicationId, day: t.day, minute: t.minute)
                if let at = taken(dose, timeZone: timeZone),
                   let intake = await FoodSupplements.intake(ticked: id, medication: m, day: at.day, at: at.ts, products: products, store: store) {
                    intakes.append(intake)
                } else { untaken.append(id) }
                if let mark = links[t.medicationId].flatMap({ mark(dose, $0, timeZone: timeZone) }) { marks.append(mark) } else { gone.append(eventId(t.medicationId, day: t.day, minute: t.minute)) }
            } else {
                try await MedicationPlan.reopen(medicationId: t.medicationId, day: t.day, minute: t.minute, store: store, now: now)
                gone.append(eventId(t.medicationId, day: t.day, minute: t.minute))
                untaken.append(eventId(t.medicationId, day: t.day, minute: t.minute))
            }
            count += 1
        }
        try await store.saveMedicationDoses(rows)
        try await store.upsertJournalEvents(marks)
        try await store.deleteJournalEvents(ids: gone)
        try await store.deleteSupplementIntakes(ids: untaken)
        for intake in intakes { try await store.saveSupplementIntake(intake) }
        return count
    }

    /// Deletes a medication with its answers. The marks stay in the journal as entries of the wearer, to be edited and deleted there.
    public static func delete(_ id: String, store: WhoopStore, now: Int) async throws -> Bool {
        if let link = try await links(store)[id] {
            let marks = try await store.journalEvents(from: "0000-01-01", to: "9999-12-31", behaviourId: link.behaviourId).filter { $0.id.hasPrefix("medication:\(id)|") }
            try await store.upsertJournalEvents(marks.map { var e = $0; e.source = JournalEvent.Source.manual; e.updatedTs = now; return e })
        }
        try await store.deleteRaceRecord(.medicationLink, id: id)
        return try await store.deleteMedication(id: id)
    }
}

/// The words of taking over.
public enum MedicationJournalText {
    public static let title = CatalogPhrase("medication.journal.title", "Already in your journal")
    public static let text = CatalogPhrase("medication.journal.text", "You log these in your journal. In your list they get a time and a reminder, and a tick there also counts in the journal. What you logged so far stays.")
    public static let take = CatalogPhrase("medication.journal.take", "Add to my list")
    public static let no = CatalogPhrase("medication.journal.no", "No, thanks")
    public static func days(_ n: Int) -> CatalogPhrase { CatalogPhrase("medication.journal.days", "Logged on %lld days in the last three months", [.int(n)]) }
    public static let noTime = CatalogPhrase("medication.journal.noTime", "Choose the time yourself")
}
