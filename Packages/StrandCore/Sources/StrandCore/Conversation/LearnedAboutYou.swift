// i18n: data (ids, marks and stored keys; the words live in the app layer, `LearnedAboutYouText`)
import Foundation
import WhoopStore

/// What the app learned from the wearer's answers (plan "lebendig", step 3; owner decision 2026-12-17: every question
/// has a reader, and the wearer sees what the app learned from the answers, with "Not true" and "Forget" on each line).
///
/// This file decides WHICH lines exist and what they carry, read only from what is stored in the shared database, so
/// the iPhone, the Mac and Android list the same things. It describes; it never claims a cause. The sources here:
///
/// - the felt sleep answers against the measured nights (`LivelyMoments.feltSleep`);
/// - how the wearer said workouts felt (`moment.feel.<start>` cursors);
/// - the answers to detected activities (`activitySuggestionAnswer`);
/// - the wearer's answer to a hidden pattern, "I knew" or "New to me" (`hidden.reaction.<id>` cursors);
/// - suggestions the wearer called "not for me" (while they rest) or kept as a habit (`patternExperiment`).
///
/// Two more sources live in app files that both platforms compile (`Strand/AI`, linked into the Android core): the
/// plan adaptations of `CoachRecommendationAdaptation` and the coach's memory facts. Their lines are made by
/// `LearnedAboutYouText` with the ids `plan.*` and `memory.*`; their marks use the same keys as these.
///
/// A mark is `conversationPreference` `learned.<id>` = `notTrue` or `forgotten`. A marked line is not listed again.
/// Where the source has an undo of its own that loses nothing, marking runs it and unmarking restores it (a pattern
/// answer is cleared and set back). Everything else is honoured by its reader through `mark(of:store:)`.
///
/// Analysis migration required: no. Presentation and wearer marks; no derived value changes meaning.
public enum LearnedAboutYou {
    public enum Source: String, Codable, Sendable, CaseIterable {
        case plan, activity, sleep, workouts, patterns, suggestions, memory
    }

    /// What the wearer may say about a line.
    public enum Action: String, Codable, Sendable, CaseIterable {
        case notTrue, forget

        public var mark: Mark { self == .notTrue ? .notTrue : .forgotten }
    }

    /// What the wearer said, as stored.
    public enum Mark: String, Codable, Sendable {
        case notTrue, forgotten
    }

    // MARK: - Marks

    public static let keyPrefix = "learned."
    public static func key(_ id: String) -> String { keyPrefix + id }

    /// The marks among the stored preferences, by line id.
    public static func marks(_ preferences: [String: String]) -> [String: Mark] {
        var out: [String: Mark] = [:]
        for (key, value) in preferences where key.hasPrefix(keyPrefix) {
            if let mark = Mark(rawValue: value) { out[String(key.dropFirst(keyPrefix.count))] = mark }
        }
        return out
    }

    public static func marks(store: WhoopStore) async -> [String: Mark] {
        marks((try? await store.conversationPreferences()) ?? [:])
    }

    /// The mark on one line, for a reader that has to honour it (an adaptation, a hint, an offer).
    public static func mark(of id: String, store: WhoopStore) async -> Mark? {
        await marks(store: store)[id]
    }

    /// Marks a line (`nil` takes the mark back, the five-second undo). Where the source has a lossless undo of its
    /// own it runs here too, and taking the mark back restores the source.
    public static func setMark(_ mark: Mark?, id: String, store: WhoopStore) async throws {
        try await store.setConversationPreference(key(id), mark?.rawValue)
        if let (patternId, reaction) = patternReaction(fromId: id), mark != .notTrue {
            // "Forget" clears the answer, so the find is asked about again; undo sets it back. "Not true" is about
            // the find itself, so the answer stays and the readers of the find honour the mark.
            let cursor = HiddenPatternsPass.reactionCursor(patternId)
            if mark == .forgotten {
                try await store.removeCursor(cursor, ifEqualTo: reaction.rawValue)
            } else if try await store.cursor(cursor) == nil {
                try await store.setCursor(cursor, reaction.rawValue)
            }
        }
    }

    // MARK: - Lines

    /// One thing the app learned, before it is worded.
    public enum Fact: Equatable, Sendable {
        /// How the wearer said they slept against the measured nights. `stands` once both sides have enough nights;
        /// before that the line only says how far it is.
        case feltSleep(LivelyMoments.FeltSleep)
        /// How many sessions the wearer called easy, about right and hard.
        case workoutFeel(easy: Int, right: Int, hard: Int)
        /// Detected activities the wearer confirmed as a sport or a walk; `hints` once enough exist for "like before".
        case activityConfirmed(count: Int, hints: Bool)
        /// Detected stretches the wearer called everyday movement or housework, which saved no workout.
        case activityNotTraining(count: Int)
        /// The wearer's answer to a hidden pattern.
        case patternReaction(HiddenPatternRow, HiddenPatternsPass.Reaction)
        /// A suggestion the wearer said does not suit them, resting until `until` (a day key).
        case suggestionDeclined(PatternExperimentRow, until: String)
        /// A suggestion the wearer kept as a habit after trying it.
        case suggestionKept(PatternExperimentRow)
    }

    public struct Item: Equatable, Sendable {
        /// Stable across reads, so a mark finds its line again: `sleep.felt`, `patterns.<id>.knew`, ...
        public let id: String
        public let source: Source
        public let fact: Fact
        public let actions: [Action]

        public init(id: String, source: Source, fact: Fact, actions: [Action] = Action.allCases) {
            self.id = id; self.source = source; self.fact = fact; self.actions = actions
        }
    }

    /// What the lines are made from, as read from the store.
    public struct Inputs: Equatable, Sendable {
        public var feltSleep: LivelyMoments.FeltSleep?
        /// The stored feel answers (1 easy, 2 right, 3 hard), one per session.
        public var feels: [Int]
        public var activityAnswers: [ActivitySuggestionAnswer]
        public var patterns: [HiddenPatternRow]
        public var reactions: [String: HiddenPatternsPass.Reaction]
        public var experiments: [PatternExperimentRow]
        /// The logical day the lines are read on.
        public var today: String

        public init(feltSleep: LivelyMoments.FeltSleep? = nil, feels: [Int] = [],
                    activityAnswers: [ActivitySuggestionAnswer] = [], patterns: [HiddenPatternRow] = [],
                    reactions: [String: HiddenPatternsPass.Reaction] = [:], experiments: [PatternExperimentRow] = [],
                    today: String) {
            self.feltSleep = feltSleep; self.feels = feels; self.activityAnswers = activityAnswers
            self.patterns = patterns; self.reactions = reactions; self.experiments = experiments; self.today = today
        }
    }

    /// How far back the answers to detected activities and the workout feels are read.
    public static let historyDays = ActivityLikeBefore.historyDays

    /// Every line the inputs hold, in the page's order, marks not applied.
    public static func items(_ i: Inputs) -> [Item] {
        var out: [Item] = []

        // How you slept against the measured nights.
        if let felt = i.feltSleep, felt.answered > 0 {
            let stands = felt.poorMinutes != nil && felt.restedMinutes != nil
            // Until it stands it is a promise, not something learned: nothing to call untrue or forget yet.
            out.append(Item(id: "sleep.felt", source: .sleep, fact: .feltSleep(felt),
                            actions: stands ? Action.allCases : []))
        }

        // How workouts felt.
        let easy = i.feels.filter { $0 == 1 }.count, right = i.feels.filter { $0 == 2 }.count
        let hard = i.feels.filter { $0 == 3 }.count
        if easy + right + hard > 0 {
            out.append(Item(id: "workouts.feel", source: .workouts, fact: .workoutFeel(easy: easy, right: right, hard: hard)))
        }

        // Detected activities.
        let confirmed = i.activityAnswers.filter { $0.answer == .sport || $0.answer == .walk }.count
        if confirmed > 0 {
            out.append(Item(id: "activity.confirmed", source: .activity,
                            fact: .activityConfirmed(count: confirmed, hints: confirmed >= ActivityLikeBefore.minimumExamples)))
        }
        let everyday = i.activityAnswers.filter { $0.answer == .everyday || $0.answer == .housework }.count
        if everyday > 0 {
            out.append(Item(id: "activity.notTraining", source: .activity, fact: .activityNotTraining(count: everyday)))
        }

        // Hidden patterns the wearer answered, the strongest first.
        let answered = i.patterns.compactMap { p in i.reactions[p.id].map { (p, $0) } }
            .sorted { (-abs($0.0.standardized), $0.0.id) < (-abs($1.0.standardized), $1.0.id) }
        for (p, reaction) in answered {
            out.append(Item(id: patternId(p.id, reaction), source: .patterns, fact: .patternReaction(p, reaction)))
        }

        // Suggestions: "not for me" while it rests, and the ones kept as a habit.
        for e in i.experiments {
            switch PatternSuggestions.State(rawValue: e.state) {
            case .notForMe?:
                let decided = e.decidedDay ?? e.offeredDay
                let until = ConversationLedger.day(decided, minus: -PatternSuggestions.notForMeDays)
                guard i.today < until else { continue }
                out.append(Item(id: "suggestions.\(e.id).notForMe", source: .suggestions,
                                fact: .suggestionDeclined(e, until: until)))
            case .kept?:
                out.append(Item(id: "suggestions.\(e.id).kept", source: .suggestions, fact: .suggestionKept(e)))
            default:
                continue
            }
        }
        return out
    }

    /// The lines still to show: none the wearer marked.
    public static func visible(_ items: [Item], marks: [String: Mark]) -> [Item] {
        items.filter { marks[$0.id] == nil }
    }

    /// The lines as they stand now, read from the store, without the ones the wearer marked.
    public static func read(reader: StoreReader, now: Date = Date(), dismissedDetectedSpans: [String] = []) async -> [Item] {
        visible(items(await inputs(reader: reader, now: now, dismissedDetectedSpans: dismissedDetectedSpans)),
                marks: await marks(store: reader.store))
    }

    /// The inputs read from the store.
    public static func inputs(reader: StoreReader, now: Date = Date(), dismissedDetectedSpans: [String] = []) async -> Inputs {
        let store = reader.store
        let nowTs = Int(now.timeIntervalSince1970)
        let from = nowTs - historyDays * 86_400
        let felt = await LivelyMoments.feltSleep(reader: reader, now: now)

        // One feel per session as Training lists them; the cursor is keyed by the session's start.
        let sessions = await TrainingSessionResolver.read(reader: reader, from: from, to: nowTs + 3_600,
                                                          dismissedDetectedSpans: dismissedDetectedSpans).countableRows
        var feels: [Int] = []
        var seen = Set<Int>()
        for s in sessions where seen.insert(s.startTs).inserted {
            if let feel = try? await store.cursor(LivelyMoments.feelCursor(s.startTs)), (1...3).contains(feel) {
                feels.append(feel)
            }
        }

        let answers = (try? await store.activitySuggestionAnswers(from: from, to: nowTs + 86_400)) ?? []
        let patterns = (try? await store.hiddenPatterns()) ?? []
        let reactions = await HiddenPatternsPass.reactions(store: store, ids: patterns.map(\.id))
        let experiments = (try? await store.patternExperiments()) ?? []
        return Inputs(feltSleep: felt, feels: feels, activityAnswers: answers, patterns: patterns, reactions: reactions,
                      experiments: experiments, today: StoreReader.localDayKey(now))
    }

    // MARK: - Ids

    static func patternId(_ id: String, _ reaction: HiddenPatternsPass.Reaction) -> String {
        "patterns.\(id).\(reaction == .knew ? "knew" : "new")"
    }

    /// The pattern and the answer a `patterns.<id>.<knew|new>` line stands for.
    static func patternReaction(fromId id: String) -> (String, HiddenPatternsPass.Reaction)? {
        guard id.hasPrefix("patterns."), let dot = id.lastIndex(of: ".") else { return nil }
        let start = id.index(id.startIndex, offsetBy: "patterns.".count)
        guard start < dot else { return nil }
        let reaction: HiddenPatternsPass.Reaction
        switch id[id.index(after: dot)...] {
        case "knew": reaction = .knew
        case "new": reaction = .new
        default: return nil
        }
        return (String(id[start..<dot]), reaction)
    }
}
