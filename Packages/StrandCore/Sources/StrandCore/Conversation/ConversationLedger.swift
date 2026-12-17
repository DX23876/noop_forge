// i18n: data
import Foundation
import WhoopStore

/// The conversation ledger (plan "lebendig", 2026-12-17): the one place every voice of the app asks before it speaks
/// on its own. Before it, seven channels could speak on one morning, one message stood in five places, five day
/// budgets and four ways of putting something away knew nothing of each other. The ledger answers one question per
/// candidate, "may this be said now?", from what was already said and how the wearer reacted, and keeps the record.
///
/// The rules, in the order they are applied:
/// 1. Something already said keeps its place (showing the same card again is not saying it again); something the
///    wearer put away stays away.
/// 2. Urgent things (a health signal, a strap about to lose data) always pass; everything below follows the wearer.
/// 3. The wearer's dial and pause: `quiet` lets only urgent things through, `important` only important ones.
/// 4. A voice turned off is silent; a voice made rarer speaks at most once a week.
/// 5. Fatigue: a topic put away three times running without an answer rests a week, then again three weeks.
/// 6. One voice per moment: the morning, the time after a workout and the evening each belong to the first voice
///    that spoke in them; later voices of the same moment stay silent.
/// 7. One fact, one carrier: a fact already stated today by another voice is not stated again.
/// 8. A day budget across every channel for what is only nice to know.
///
/// Pure rules over plain values, so both platforms and the tests read the same answer. The store calls are in
/// `ConversationLedger.Book`.
public enum ConversationLedger {
    public enum Moment: String, Codable, Sendable, CaseIterable {
        case morning, day, afterWorkout, evening, event
        /// The moments one voice owns once it spoke.
        public var isOwned: Bool { self == .morning || self == .afterWorkout || self == .evening }
    }

    public enum Channel: String, Codable, Sendable {
        case card, push, cover, sheet, inbox, timeline
    }

    /// How much it matters, the existing message priorities (`AppMessage.Priority`) in one scale.
    public enum Priority: Int, Codable, Sendable, Comparable {
        case info = 0, progress = 1, important = 2, urgent = 3
        public static func < (a: Priority, b: Priority) -> Bool { a.rawValue < b.rawValue }
    }

    /// The Momentum plan's three sorts: a glance is done once seen, a task stays until done, news has more behind it.
    public enum Sort: String, Codable, Sendable { case glance, task, news }

    /// How much the app may say on its own, the wearer's one dial.
    public enum Level: String, Codable, Sendable, CaseIterable {
        /// Only what cannot wait (a health signal, data about to be lost).
        case quiet
        /// What matters: tasks, important news, the day's one advice.
        case important
        /// The full companion: moments, questions, discoveries.
        case companion
    }

    /// One thing a voice would like to say.
    public struct Candidate: Equatable, Sendable {
        public let id: String
        public let kind: String
        public let topic: String
        public let moment: Moment
        /// The key of the moment it belongs to: the day for the morning and evening, a session's start after a
        /// workout. Nil means the day.
        public let momentKey: String?
        public let channel: Channel
        public let priority: Priority
        public let sort: Sort
        public let factKey: String?

        public init(id: String, kind: String, topic: String, moment: Moment, momentKey: String? = nil,
                    channel: Channel, priority: Priority = .progress, sort: Sort = .glance, factKey: String? = nil) {
            self.id = id; self.kind = kind; self.topic = topic; self.moment = moment; self.momentKey = momentKey
            self.channel = channel; self.priority = priority; self.sort = sort; self.factKey = factKey
        }
    }

    /// Why a candidate stays silent, kept so a test, the log and "Why am I (not) seeing this?" can name it.
    public enum Silence: String, Equatable, Sendable {
        case putAway, paused, dial, voiceOff, rarer, resting, momentTaken, factSaid, budget
    }

    public enum Verdict: Equatable, Sendable {
        case speak
        case silent(Silence)
        public var speaks: Bool { self == .speak }
    }

    /// The wearer's standing choices, read from `conversationPreference`.
    public struct Preferences: Equatable, Sendable {
        public var level: Level
        /// Until when (epoch seconds) everything but urgent things rests.
        public var pausedUntil: Int?
        public var voicesOff: Set<String>
        public var voicesRarer: Set<String>

        public init(level: Level = .companion, pausedUntil: Int? = nil, voicesOff: Set<String> = [],
                    voicesRarer: Set<String> = []) {
            self.level = level; self.pausedUntil = pausedUntil; self.voicesOff = voicesOff
            self.voicesRarer = voicesRarer
        }

        public static let levelKey = "level"
        public static let pauseKey = "pausedUntil"
        public static func offKey(_ kind: String) -> String { "voice.off.\(kind)" }
        public static func rarerKey(_ kind: String) -> String { "voice.rarer.\(kind)" }

        public init(stored: [String: String]) {
            self.init()
            level = stored[Self.levelKey].flatMap(Level.init(rawValue:)) ?? .companion
            pausedUntil = stored[Self.pauseKey].flatMap(Int.init)
            for (key, value) in stored where value == "1" {
                if key.hasPrefix("voice.off.") { voicesOff.insert(String(key.dropFirst("voice.off.".count))) }
                if key.hasPrefix("voice.rarer.") { voicesRarer.insert(String(key.dropFirst("voice.rarer.".count))) }
            }
        }
    }

    /// What may be only nice to know per day, across every channel.
    public static func dayBudget(_ level: Level) -> Int {
        switch level {
        case .quiet: return 0
        case .important: return 2
        case .companion: return 5
        }
    }
    /// Put away this many times running without an answer, a topic rests.
    public static let fatigueRun = 3
    public static let firstRestDays = 7
    public static let secondRestDays = 21
    /// A voice the wearer made rarer speaks at most once in this many days.
    public static let rarerDays = 7
    /// How far back the rules read.
    public static let windowDays = 60

    /// May `c` be said now?
    public static func admit(_ c: Candidate, entries all: [ConversationEntryRow], preferences p: Preferences,
                             today: String, now: Int) -> Verdict {
        // The wearer's ratings (`ConversationFeedback`) are kept in the same book but were never said: they take no
        // moment, spend no budget and are no answer to a topic's run.
        let entries = all.filter { $0.kind != ConversationFeedback.kind }
        // 1. Already said: it keeps its place, unless put away.
        if let said = entries.first(where: { $0.id == c.id }) {
            return said.dismissedAt == nil ? .speak : .silent(.putAway)
        }
        // 2. Urgent passes.
        if c.priority == .urgent { return .speak }
        // 3. Dial and pause.
        if let until = p.pausedUntil, until > now { return .silent(.paused) }
        switch p.level {
        case .quiet: return .silent(.dial)
        case .important where c.priority < .important && c.sort != .task: return .silent(.dial)
        default: break
        }
        // 4. Voice off or rarer.
        if p.voicesOff.contains(c.kind) { return .silent(.voiceOff) }
        if p.voicesRarer.contains(c.kind),
           let last = entries.filter({ $0.kind == c.kind }).map(\.day).max(),
           dayGap(from: last, to: today).map({ $0 < rarerDays }) ?? false {
            return .silent(.rarer)
        }
        // 5. Fatigue per topic.
        if resting(topic: c.topic, entries: entries, today: today) { return .silent(.resting) }
        // 6. One voice per owned moment.
        // Something kept for later (the inbox, the timeline) never takes a moment and is never kept out of one. Inside
        // the app one voice holds the moment; outside it (a notification) one voice too, and none once the wearer has
        // already heard the app's voice inside: an opened morning needs no push.
        let surface = Self.surface(c.channel)
        if c.moment.isOwned, let surface {
            let key = c.momentKey ?? today
            let owner = entries.first { e in
                guard e.moment == c.moment.rawValue, e.kind != c.kind, e.dismissedAt == nil, momentKey(of: e) == key,
                      let theirs = Self.surface(Channel(rawValue: e.channel) ?? .inbox) else { return false }
                return theirs == surface || (surface == .outside && theirs == .inside)
            }
            if owner != nil && c.priority < .important { return .silent(.momentTaken) }
        }
        // 7. One fact, one carrier.
        if let fact = c.factKey, entries.contains(where: { $0.factKey == fact && $0.kind != c.kind && $0.day == today }) {
            return .silent(.factSaid)
        }
        // 8. Day budget for what is only nice to know.
        if surface != nil && c.priority < .important && c.sort != .task {
            let spoken = entries.filter {
                $0.day == today && $0.channel != Channel.inbox.rawValue && $0.channel != Channel.timeline.rawValue
            }.count
            if spoken >= dayBudget(p.level) { return .silent(.budget) }
        }
        return .speak
    }

    enum Surface { case inside, outside }

    /// Where a channel speaks: inside the open app (a card, a cover, a sheet) or outside it (a notification). The inbox
    /// and the timeline only keep things for later and never take a moment: nil.
    static func surface(_ channel: Channel) -> Surface? {
        switch channel {
        case .card, .cover, .sheet: return .inside
        case .push: return .outside
        case .inbox, .timeline: return nil
        }
    }

    /// The moment key a stored entry was said under: after a workout the session start after the last dot of its id,
    /// otherwise its day.
    static func momentKey(of e: ConversationEntryRow) -> String {
        guard e.moment == Moment.afterWorkout.rawValue, let dot = e.id.lastIndex(of: ".") else { return e.day }
        return String(e.id[e.id.index(after: dot)...])
    }

    /// Whether a topic rests: its last `fatigueRun` entries before today were all put away unanswered, and the last of
    /// them is closer than the rest period (a week, three weeks once it rested before).
    public static func resting(topic: String, entries: [ConversationEntryRow], today: String) -> Bool {
        let past = entries.filter { $0.topic == topic && $0.day < today }.sorted { $0.saidAt < $1.saidAt }
        guard past.count >= fatigueRun else { return false }
        let run = past.suffix(fatigueRun)
        guard run.allSatisfy({ $0.dismissedAt != nil && $0.answeredAt == nil && $0.actedAt == nil }),
              let last = run.last, let gap = dayGap(from: last.day, to: today) else { return false }
        // It rested before when the run before this one was put away too.
        let earlier = past.dropLast(fatigueRun).suffix(fatigueRun)
        let restedBefore = earlier.count == fatigueRun
            && earlier.allSatisfy { $0.dismissedAt != nil && $0.answeredAt == nil && $0.actedAt == nil }
        return gap < (restedBefore ? secondRestDays : firstRestDays)
    }

    /// The whole days from `a` to `b` (day keys), nil when either is not a day key.
    public static func dayGap(from a: String, to b: String) -> Int? {
        guard let da = utcDate(a), let db = utcDate(b) else { return nil }
        return Int((db.timeIntervalSince(da) / 86_400).rounded())
    }

    static func utcDate(_ key: String) -> Date? {
        let p = DayKeyNumbers.of(key)
        guard p.count == 3 else { return nil }
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        return utc.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }

    /// The day key `days` before `day`.
    public static func day(_ day: String, minus days: Int) -> String {
        guard let d = utcDate(day) else { return day }
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let back = utc.date(byAdding: .day, value: -days, to: d) ?? d
        let c = utc.dateComponents([.year, .month, .day], from: back)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}

// MARK: - The book: the rules over the store

extension ConversationLedger {
    /// The ledger over one store: read the window, ask, record. Every voice goes through `ask` and, when it speaks,
    /// the row is written at once, so the next voice of the same moment sees it.
    public struct Book: Sendable {
        public let store: WhoopStore
        public init(store: WhoopStore) { self.store = store }

        /// Asks for `c` and, when it may speak, records it as said. Returns the verdict.
        @discardableResult
        public func ask(_ c: Candidate, today: String, now: Int = Int(Date().timeIntervalSince1970)) async -> Verdict {
            let entries = (try? await store.conversationEntries(fromDay: ConversationLedger.day(today, minus: windowDays))) ?? []
            let prefs = Preferences(stored: (try? await store.conversationPreferences()) ?? [:])
            let verdict = admit(c, entries: entries, preferences: prefs, today: today, now: now)
            if verdict.speaks, !entries.contains(where: { $0.id == c.id }) {
                try? await store.recordConversation(ConversationEntryRow(
                    id: c.id, kind: c.kind, topic: c.topic, moment: c.moment.rawValue, channel: c.channel.rawValue,
                    day: today, factKey: c.factKey, saidAt: now))
            }
            return verdict
        }

        /// Asks without recording: for a voice that only wants to know whether it WOULD speak (a scheduler deciding
        /// whether to plan a notification).
        public func peek(_ c: Candidate, today: String, now: Int = Int(Date().timeIntervalSince1970)) async -> Verdict {
            let entries = (try? await store.conversationEntries(fromDay: ConversationLedger.day(today, minus: windowDays))) ?? []
            let prefs = Preferences(stored: (try? await store.conversationPreferences()) ?? [:])
            return admit(c, entries: entries, preferences: prefs, today: today, now: now)
        }

        public func seen(_ id: String, now: Int = Int(Date().timeIntervalSince1970)) async {
            try? await store.markConversation(id: id, seenAt: now)
        }

        public func answered(_ id: String, answer: String, now: Int = Int(Date().timeIntervalSince1970)) async {
            try? await store.markConversation(id: id, answeredAt: now, answer: answer)
        }

        public func acted(_ id: String, now: Int = Int(Date().timeIntervalSince1970)) async {
            try? await store.markConversation(id: id, actedAt: now)
        }

        public func putAway(_ id: String, now: Int = Int(Date().timeIntervalSince1970)) async {
            try? await store.markConversation(id: id, dismissedAt: now)
        }

        public func preferences() async -> Preferences {
            Preferences(stored: (try? await store.conversationPreferences()) ?? [:])
        }

        public func setLevel(_ level: Level) async {
            try? await store.setConversationPreference(Preferences.levelKey, level.rawValue)
        }

        /// Rests everything but urgent things until `until` (epoch seconds); nil ends a pause.
        public func pause(until: Int?) async {
            try? await store.setConversationPreference(Preferences.pauseKey, until.map(String.init))
        }

        public func setVoice(_ kind: String, off: Bool) async {
            try? await store.setConversationPreference(Preferences.offKey(kind), off ? "1" : nil)
        }

        public func setVoice(_ kind: String, rarer: Bool) async {
            try? await store.setConversationPreference(Preferences.rarerKey(kind), rarer ? "1" : nil)
        }

        /// The entries of the last `days` days, newest first, for the voices page.
        public func recent(days: Int, today: String) async -> [ConversationEntryRow] {
            ((try? await store.conversationEntries(fromDay: ConversationLedger.day(today, minus: days))) ?? [])
                .sorted { $0.saidAt > $1.saidAt }
        }

        /// Keeps the ledger to the window its rules read.
        public func prune(today: String) async {
            try? await store.pruneConversation(beforeDay: ConversationLedger.day(today, minus: windowDays))
        }
    }
}
