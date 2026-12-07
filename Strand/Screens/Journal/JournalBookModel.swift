import Foundation
import StrandCore
import WhoopStore
import StrandAnalytics

/// The journal page's state on Apple (journal plan 2026-12-07, section G). Every rule lives in the core
/// (`JournalBook`, `JournalInsights`, `JournalCleanup`); this holds what the screen shows and runs the writes.
///
/// Analysis migration required: no. Inputs only.
@MainActor
final class JournalBookModel: ObservableObject {
    /// How many days back the page can be filled in (the core's `canEdit` says the same for each page).
    static let daysBack = 3

    @Published private(set) var page: JournalBook.DayPage?
    /// Each yes of the shown day one by one, so two magnesiums at two times stay two.
    @Published private(set) var intakes: [String: [JournalBook.Intake]] = [:]
    @Published private(set) var stacks: [JournalStack] = []
    @Published private(set) var hints: [JournalInsights.Hint] = []
    @Published private(set) var progress: [JournalInsights.Progress] = []
    @Published private(set) var unsorted: [JournalBook.Unsorted] = []
    /// Every wording each entry was asked as, by entry id.
    @Published private(set) var askedAs: [String: [JournalBook.AskedAs]] = [:]
    /// What to add, at most two, kept for the week they were made in.
    @Published private(set) var suggestions: [JournalSuggestions.Suggestion] = []
    /// The asked entries, least difference first, for "too many questions".
    @Published private(set) var leastDifference: [String] = []
    @Published private(set) var busy = false
    /// The stored effects the cards show: the last 90 days, or all days when those hold nothing to show.
    @Published private(set) var effects: [BehaviourEffectRow] = []
    /// The last seven days in a few figures, for the weekly look on Sundays.
    @Published private(set) var week: JournalInsights.WeekSummary?
    /// Counts the writes, so a screen that derives something from the journal knows when to catch up.
    @Published private(set) var revision = 0

    private(set) var day = ""
    private var repo: Repository?

    var entries: [String: JournalBook.Entry] {
        Dictionary((page?.entries ?? []).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    /// Today's journal day (after midnight before sleep is still the evening).
    static var today: String { Repository.logicalDayKey(Date()) }

    func load(repo: Repository, day: String) async {
        self.repo = repo
        self.day = day
        guard let store = await repo.storeHandle() else { return }
        let reader = repo.storeReader(store)
        let today = Self.today
        let page = await JournalBook.dayPage(reader: reader, day: day, today: today, languageTag: JournalLanguage.tag)
        self.page = page
        intakes = (try? await JournalBook.intakes(store: store, day: day)) ?? [:]
        stacks = (try? await store.journalStacks()) ?? []
        hints = await JournalBook.hints(reader: reader, page: page, today: today)
        let all = (try? await store.behaviourEffects(window: "all")) ?? []
        let recent = (try? await store.behaviourEffects(window: "90")) ?? []
        effects = recent.contains(where: \.shown) ? recent : all
        progress = JournalInsights.progress(all)
        let observations = await JournalObservations.read(reader: reader, from: "2000-01-01", to: today)
        unsorted = JournalBook.unsorted(observations)
        askedAs = JournalBook.askedAs(observations, resolver: JournalWordingResolver.latest)
        week = JournalInsights.week(to: today, observations: observations, effects: all)
        leastDifference = JournalInsights.leastDifferenceFirst(page.groups.flatMap(\.rows).map(\.id), rows: all)
        suggestions = Self.storedSuggestions().filter { s in
            // A suggestion the wearer answered in the meantime (here or in the catalogue) is gone.
            page.entries.first { $0.id == s.behaviourId }.map { !$0.active } ?? false
        }
    }

    func reload() async {
        guard let repo else { return }
        await load(repo: repo, day: day)
    }

    /// Runs one write against the store, then re-reads the page.
    func write(_ body: (WhoopStore) async throws -> Void) async {
        guard let repo, let store = await repo.storeHandle() else { return }
        busy = true
        try? await body(store)
        repo.journalWritten(day: day)
        revision += 1
        await reload()
        busy = false
    }

    // MARK: - Writes

    func answer(_ id: String, yes: Bool, amount: Double? = nil, unit: String? = nil, minute: Int? = nil,
                duration: Double? = nil, scale: Int? = nil, origin: JournalEvent.Origin = .new) async {
        let day = day
        await write { try await JournalBook.answer(store: $0, day: day, id: id, answer: yes, amount: amount, unit: unit,
                                                   minuteOfDay: minute, durationMinutes: duration, scale: scale,
                                                   origin: origin) }
    }

    /// Another intake on the same day, at `minute` (now when today).
    func addIntake(_ id: String, amount: Double?, unit: String?, minute: Int?, duration: Double? = nil) async {
        let day = day
        await write { try await JournalBook.add(store: $0, day: day, id: id, amount: amount, unit: unit, minuteOfDay: minute,
                                                durationMinutes: duration) }
    }

    func updateIntake(_ id: String, amount: Double?, unit: String?, minute: Int?, duration: Double?) async {
        await write { try await JournalBook.updateIntake(store: $0, id: id, amount: amount, unit: unit, minuteOfDay: minute,
                                                         durationMinutes: duration) }
    }

    func removeIntake(_ id: String) async {
        await write { try await JournalBook.removeIntake(store: $0, id: id) }
    }

    func clear(_ id: String) async {
        let day = day
        await write { try await JournalBook.clear(store: $0, day: day, named: id) }
    }

    func confirmAll() async {
        guard let page else { return }
        await write { _ = try await JournalBook.confirmSuggestions(store: $0, page: page) }
    }

    func restNo() async {
        guard let page else { return }
        await write { _ = try await JournalBook.restNo(store: $0, page: page) }
    }

    func apply(_ stack: JournalStack) async {
        let day = day
        let minute = day == Self.today ? Self.minuteNow() : nil
        await write { try await JournalBook.apply(stack: stack, store: $0, day: day, minuteOfDay: minute) }
    }

    func save(_ stack: JournalStack) async { await write { try await $0.upsertJournalStack(stack) } }
    func deleteStack(_ id: String) async { await write { try await $0.deleteJournalStack(id: id) } }

    func setActive(_ id: String, _ on: Bool) async {
        await write { try await JournalBook.updateSetting(store: $0, id: id) { $0.active = on } }
    }

    func setSection(_ id: String, mostlySame: Bool) async {
        await write { try await JournalBook.updateSetting(store: $0, id: id) {
            $0.section = mostlySame ? JournalSection.mostlySame.rawValue : JournalSection.daily.rawValue
        } }
    }

    func setCoachPrivate(_ id: String, _ on: Bool) async {
        await write { try await JournalBook.updateSetting(store: $0, id: id) { $0.coachPrivate = on } }
    }

    func setAutoMissingIsNo(_ id: String, _ on: Bool) async {
        await write { try await JournalBook.updateSetting(store: $0, id: id) { $0.autoMissingIsNo = on } }
    }

    @discardableResult
    func create(_ own: JournalBook.OwnEntry) async -> String? {
        var id: String?
        await write { id = try await JournalBook.create(store: $0, own: own, languageTag: JournalLanguage.tag) }
        return id
    }

    func decide(_ wording: String, behaviourId: String?, qualifier: String? = nil) async {
        await write { try await JournalBook.decide(store: $0, wording: wording, behaviourId: behaviourId, qualifier: qualifier) }
    }

    func apply(_ suggestions: [JournalCleanup.Suggestion]) async {
        await write { try await JournalCleanup.apply(store: $0, suggestions: suggestions, languageTag: JournalLanguage.tag) }
    }

    /// Sorts several wordings the same way: all left out (nil) or all under one entry.
    func decide(_ wordings: [String], behaviourId: String?, qualifier: String? = nil) async {
        await write { try await JournalBook.decide(store: $0, wordings: wordings, behaviourId: behaviourId, qualifier: qualifier) }
    }

    /// Several wordings as one new own entry.
    func create(_ own: JournalBook.OwnEntry, fromWordings wordings: [String]) async {
        await write { _ = try await JournalBook.create(store: $0, own: own, fromWordings: wordings, languageTag: JournalLanguage.tag) }
    }

    /// Sends a wording back to the tidy-up.
    func release(_ wording: String) async {
        await write { try await JournalBook.release(store: $0, wording: wording) }
    }

    func merge(_ id: String, into survivor: String) async {
        await write { try await JournalBook.merge(store: $0, id, into: survivor) }
    }

    func split(_ id: String) async {
        await write { try await JournalBook.split(store: $0, id) }
    }

    /// The "New in the catalogue" hint was seen; it does not come back.
    func catalogueSeen() async {
        await write { try await JournalBook.catalogueSeen(store: $0) }
    }

    // MARK: - Suggestions

    private static let suggestionsKey = "journal.suggestions.current"

    static func storedSuggestions() -> [JournalSuggestions.Suggestion] {
        guard let data = UserDefaults.standard.data(forKey: suggestionsKey) else { return [] }
        return (try? JSONDecoder().decode([JournalSuggestions.Suggestion].self, from: data)) ?? []
    }

    /// Makes this week's suggestions when a new set is due: with `ask` (the coach's cheap model) from its reply,
    /// otherwise computed. Kept until the next set, so the same two show all week.
    func refreshSuggestions(ask: ((String, String) async -> String?)?, goals: [String], chatMessages: [String]) async {
        guard let repo, let store = await repo.storeHandle() else { return }
        guard JournalSuggestions.due(lastTs: await JournalSuggestions.lastSetTs(store: store), now: Date()) else { return }
        let reader = repo.storeReader(store)
        let mentioned = JournalSuggestions.mentioned(in: chatMessages)
        let context = await JournalSuggestions.context(reader: reader, today: Self.today, languageTag: JournalLanguage.tag,
                                                       mentioned: ask == nil ? [] : mentioned)
        var made: [JournalSuggestions.Suggestion]
        if let ask {
            let names = mentioned.sorted().compactMap { JournalBehaviourNames.name($0, languageTag: "en") }
            let user = JournalSuggestions.prompt(context: context, goals: goals, chatMentions: names,
                                                 languageTag: JournalLanguage.tag)
            // A failed call is no reason to wait a week: nothing is stored and the next opening tries again.
            guard let reply = await ask(JournalSuggestions.system, user) else { return }
            made = JournalSuggestions.parse(reply, context: context)
        } else {
            made = JournalSuggestions.computed(candidates: context.candidates, unexplained: context.unexplained.count,
                                               dailyQuestionCount: context.dailyQuestionCount,
                                               leastDifference: context.leastDifference)
        }
        UserDefaults.standard.set(try? JSONEncoder().encode(made), forKey: Self.suggestionsKey)
        try? await JournalSuggestions.markSet(store: store)
        suggestions = made
    }

    func accept(_ suggestion: JournalSuggestions.Suggestion) async {
        dropSuggestion(suggestion.behaviourId)
        await write { try await JournalSuggestions.accept(store: $0, suggestion) }
    }

    func decline(_ suggestion: JournalSuggestions.Suggestion) async {
        dropSuggestion(suggestion.behaviourId)
        await write { try await JournalSuggestions.decline(store: $0, behaviourId: suggestion.behaviourId) }
    }

    private func dropSuggestion(_ id: String) {
        let rest = Self.storedSuggestions().filter { $0.behaviourId != id }
        UserDefaults.standard.set(try? JSONEncoder().encode(rest), forKey: Self.suggestionsKey)
        suggestions.removeAll { $0.behaviourId == id }
    }

    /// One entry's days over the last `days` days, for its history.
    func history(_ id: String, days: Int = 56) async -> [JournalObservation] {
        guard let repo, let store = await repo.storeHandle() else { return [] }
        let today = Self.today
        return await JournalObservations.read(reader: repo.storeReader(store), from: WeeklyDigestEngine.addDays(today, -(days - 1)),
                                              to: today).filter { $0.behaviourId == id }
    }

    // MARK: - Helpers

    static func minuteNow(_ date: Date = Date()) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    static func day(offset: Int) -> String { WeeklyDigestEngine.addDays(today, -offset) }
}
