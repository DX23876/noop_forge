#if os(iOS)
import Foundation
import StrandCore
import WhoopStore

/// The cards of "Type anything" on this phone: what was read, what the wearer added, what was stored and how it is taken
/// back. The reading, the questions and the words are the core's (`QuickLineSheet`); this only hands each kind to the
/// function that stores it here.
///
/// Analysis migration required: no.
@MainActor
final class ForgeQuickLineModel: ObservableObject {
    enum Phase { case open, busy, stored(Undo?), failed }

    /// How one stored card is taken back; nil when it stood there already.
    enum Undo {
        case core(QuickLineSheet.Receipt)
        case water(UUID, day: String)
        case caffeine(UUID)
        case weight(String)
        case food([String])
        case workout(WorkoutRow)
    }

    struct Entry: Identifiable {
        /// Also the token that keeps a second tap from storing twice.
        let id = UUID()
        var item: QuickLineSheet.Item
        var card: QuickLineSheet.Card
        var phase = Phase.open
        var refusal: String?
        /// Another food was chosen for the word, which is worth remembering once it is logged.
        var swapped = false
    }

    @Published private(set) var entries: [Entry] = []
    @Published private(set) var leftover: [String] = []
    @Published private(set) var reading = false
    /// A line was read and nothing in it was anything.
    @Published private(set) var nothing = false
    let words = QuickLineSheet.Words()

    static var units: QuickLineSheet.Units {
        .init(body: UnitPrefs.bodySystem, distance: UnitPrefs.resolveDistance(system: UnitPrefs.bodySystem, override: UserDefaults.standard.string(forKey: UnitPrefs.distanceSystemKey) ?? ""))
    }

    /// `at`: the moment for whatever says no time itself (the day page's tap on an empty hour). `language`: of the words,
    /// where the app wrote them and not the wearer.
    func read(_ text: String, repo: Repository, at: Date? = nil, language: String? = nil) async {
        let line = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty else { return clear() }
        reading = true
        defer { reading = false }
        let store = await repo.storeHandle()
        let read = await QuickLineSheet.read(line, store: store, language: language ?? JournalLanguage.tag, units: Self.units)
        // What was logged keeps its line, so its undo does not go with the next thing that is typed.
        entries = entries.filter { if case .stored = $0.phase { true } else { false } } + zip(read.items, read.cards).map { Entry(item: $0, card: $1) }
        if let at {
            for entry in entries where entry.item.guessedTime { fill(entry.id, field: QuickLineSheet.timeField, value: String(Int(at.timeIntervalSince1970))) }
        }
        leftover = read.leftover
        nothing = read.items.isEmpty && read.leftover.isEmpty
    }

    func clear() {
        entries.removeAll { if case .stored = $0.phase { false } else { true } }
        leftover = []; nothing = false
    }

    func leaveOut(_ id: UUID) { entries.removeAll { $0.id == id } }

    /// True when the card took the answer.
    @discardableResult
    func fill(_ id: UUID, field: String, value: String) -> Bool {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return false }
        switch QuickLineSheet.fill(entries[index].item, field: field, value: value, units: Self.units, language: JournalLanguage.tag) {
        case .refused(let why): entries[index].refusal = why; return false
        case .item(let item):
            let refusal = entries[index].card.refusal
            entries[index].item = item
            entries[index].card = QuickLineSheet.card(item, units: Self.units, language: JournalLanguage.tag)
            // What only the store knew still stands.
            if entries[index].card.refusal == nil { entries[index].card.refusal = refusal }
            entries[index].refusal = nil
            if field == "other" || field == "food" { entries[index].swapped = true }
            return true
        }
    }

    // MARK: Storing

    func save(_ id: UUID, repo: Repository, profile: ProfileStore) async {
        guard let entry = entries.first(where: { $0.id == id }), entry.card.ready else { return }
        if case .busy = entry.phase { return }
        set(id, .busy)
        guard let outcome = await store(entry, repo: repo, profile: profile) else { return set(id, .failed) }
        switch outcome {
        case .undo(let undo): set(id, .stored(undo))
        case .refused(let why): set(id, .open); if let index = entries.firstIndex(where: { $0.id == id }) { entries[index].refusal = why }
        }
        await QuickLogWidgetBridge.refresh(repo: repo)
    }

    private enum Outcome { case undo(Undo?), refused(String) }

    private func store(_ entry: Entry, repo: Repository, profile: ProfileStore) async -> Outcome? {
        guard let store = await repo.storeHandle() else { return nil }
        let item = entry.item, at = item.at.map { Date(timeIntervalSince1970: TimeInterval($0)) } ?? Date()
        switch entry.card.route {
        case .water:
            guard let ml = item.entry.amount else { return nil }
            let day = HydrationRead.day(of: at)
            guard await repo.storeHydration(amountMl: Int(ml.rounded()), day: day, at: at, entryId: entry.id) else { return nil }
            return .undo(.water(entry.id, day: day))
        case .caffeine:
            guard let mg = QuickLineSheet.milligrams(item),
                  await QuickLogWidgetBridge.store(repo: repo, id: QuickLog.coffee, token: entry.id.uuidString, amount: mg, unit: QuickLineSheet.caffeineUnit, scale: nil, at: at) != nil
            else { return nil }
            return .undo(.caffeine(entry.id))
        case .weight:
            guard let kg = item.entry.amount, let row = await repo.logWeight(kg: kg, at: at, note: nil) else { return nil }
            await repo.reconcileProfileWeight(profile)
            return .undo(.weight(row.id))
        case .food:
            guard let line = item.line, let logged = await FoodCartLog.log([.init(item: line.item, grams: line.grams, portionLabel: line.portionLabel)],
                                                                            at: at, meal: nil, store: store) else { return nil }
            if entry.swapped { await FoodShelf.remember(store: store, word: line.word, foodId: logged.kept.first?.id ?? line.item.id, place: .meal) }
            FoodHealthSync.wrote(logged.entries, store: store)
            return .undo(.food(logged.entries.map(\.id)))
        case .quickFood:
            guard let kcal = item.entry.kcal else { return nil }
            let row = FoodLog.quickEntry(name: item.entry.name ?? item.entry.text, kcal: kcal, proteinG: nil, carbsG: nil, fatG: nil, at: at, meal: nil)
            guard await FoodLog.save(store: store, [row]) else { return nil }
            FoodHealthSync.wrote([row], store: store)
            return .undo(.food([row.id]))
        case .workout:
            guard let minutes = item.entry.minutes, let sport = item.entry.id ?? item.entry.name else { return nil }
            guard let row = WorkoutSource.buildManualRow(start: at, durationMin: Int(minutes.rounded()), sport: sport, avgHr: nil, energyKcal: nil,
                                                         distanceM: item.entry.km.map { $0 * 1_000 })
            else { return .refused(words.endsLater) }
            await repo.saveManualWorkout(row)
            return .undo(.workout(row))
        case .core:
            switch await QuickLineSheet.save(item, token: entry.id.uuidString, store: store, deviceId: repo.deviceId, units: Self.units, language: JournalLanguage.tag) {
            case .failed: return nil
            case .refused(let why): return .refused(why)
            case .stored(let receipt):
                await changed(receipt, repo: repo)
                return .undo(receipt.already ? nil : .core(receipt))
            }
        case nil: return nil
        }
    }

    /// The pages that show what the core just stored or took back.
    private func changed(_ receipt: QuickLineSheet.Receipt, repo: Repository) async {
        if receipt.change != nil || receipt.night != nil { repo.journalWritten(day: receipt.day, answersDay: false) }
        if !receipt.markers.isEmpty { await repo.refresh() }
        if receipt.started != nil || receipt.stopped != nil { await ForgeFastingModel.shared.load(repo: repo) }
        if receipt.period != nil { repo.noteCycleTrackingChanged() }
    }

    /// Takes one stored card back; it is then open again, as it was before the yes.
    func undo(_ id: UUID, repo: Repository, profile: ProfileStore) async {
        guard let index = entries.firstIndex(where: { $0.id == id }), case .stored(let undo?) = entries[index].phase, let store = await repo.storeHandle() else { return }
        var done = true
        switch undo {
        case .water(let drink, let day): await repo.deleteHydrationEntry(id: drink, day: day)
        case .caffeine(let intake): CaffeineLogStore.shared.remove(intake)
        case .weight(let row):
            done = await repo.deleteWeight(id: row)
            await repo.reconcileProfileWeight(profile)
        case .food(let ids):
            let removed = await FoodPot.delete(store: store, ids: ids)
            FoodHealthSync.removed(removed)
            done = !removed.isEmpty
        case .workout(let row): done = await repo.deleteWorkout(row)
        case .core(let receipt):
            done = await QuickLineSheet.undo(receipt, store: store)
            if done { await changed(receipt, repo: repo) }
        }
        await QuickLogWidgetBridge.refresh(repo: repo)
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        guard done else { entries[index].refusal = words.changed; return }
        // A new entry with a new token: the old one has been used.
        entries[index] = Entry(item: entries[index].item, card: entries[index].card)
    }

    private func set(_ id: UUID, _ phase: Phase) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[index].phase = phase
        entries[index].refusal = nil
    }
}
#endif
