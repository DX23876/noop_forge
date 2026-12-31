// i18n: data (catalogue phrases; English and German stand in docs/fork/handoff/core-sharing-and-voice-strings.md until the catalogue has them)
import Foundation
import StrandAnalytics
import StrandTraining
import WhoopStore

// Figure.swift: a small figure on Today that says at most one sentence a day, and often none.
//
// It exists only after the wearer said yes: `Figure.person` is the one switch. What it may talk about is the list of facts below and nothing
// else, so it cannot speak about weight, food, the sober counter, medication or the cycle: it never learns of them. It never says what
// somebody did not do. While the app holds celebrations back (an illness, a warning sign) and during a pause it only rests and says nothing.
// What it does is in `FigureScene.swift`, how each of the three talks in `FigureVoice.swift`.
//
// Its sentence is one voice of the conversation ledger like any other: the dial "How much should Forge say?", a pause of the voices and the
// day's budget hold it, and what another card already said today it does not say again.
//
// Analysis migration required: no. The ledger keeps which sentence was said on which day.

public enum Figure {
    /// How it is drawn. A word, no picture.
    public enum Pose: String, Codable, CaseIterable, Sendable {
        case calm, resting, sleepy, ready, proud, waving
        /// The clip that belongs to it once the figure stands beside the card. One a figure does not have is left out.
        public var gesture: String {
            switch self {
            case .calm, .waving: return "speak"
            case .sleepy: return "idle"
            case .ready: return "ready"
            case .proud: return "record"
            case .resting: return "rest"
            }
        }
    }

    /// What it wears and holds at a moment of the day. Without one it stands there as it always does, in the picture of its pose. An outfit
    /// is a still picture: the clips show the usual clothes, so who wears one appears and goes without a walk.
    public enum Outfit: String, Codable, CaseIterable, Sendable { case morning, training, after, rest, night }

    /// Who stands there. The names are names and are never translated; the raw value is stored, so never change one.
    public enum Person: String, Codable, CaseIterable, Sendable {
        case svea, grist, marv
        public var name: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }

        /// The still pictures for a pose or an outfit, as both apps carry them: one after another from day to day, and by a tap.
        public func stills(_ pose: Pose, _ outfit: Outfit? = nil) -> [String] {
            let me = "figure_\(rawValue)"
            if let outfit { return ["\(me)_\(outfit.rawValue)", "\(me)_\(outfit.rawValue)2"] }
            switch (self, pose) {
            case (.grist, .resting): return ["figure_grist_rest"]
            case (.svea, .ready), (.marv, .ready): return ["\(me)_action"]
            case (_, .proud), (_, .waving), (_, .sleepy): return ["\(me)_\(pose.rawValue)"]
            case (_, .calm): return [me, "\(me)_calm", "\(me)_calm2"]
            default: return [me]
            }
        }
        /// - Parameter turn: `Figure.turn(on:)`, and one more for every tap.
        public func still(_ pose: Pose, _ outfit: Outfit? = nil, turn: Int = 0) -> String {
            let all = stills(pose, outfit)
            return all[turn % all.count]
        }

        /// The clips of the way in, one after another: the walk, the halt, then what belongs to the pose. After them stands the still.
        public func entering(_ pose: Pose, _ outfit: Outfit? = nil) -> [String] { outfit == nil ? ["walkL", "halt", pose.gesture] : [] }
        /// The clips of the way out. Nobody gets up from a seat for it: who sits goes without a walk.
        public func leaving(_ pose: Pose, _ outfit: Outfit? = nil) -> [String] { outfit != nil || still(pose).hasSuffix("_rest") ? [] : ["start", "walkR"] }
    }

    /// What it may talk about, the most important first.
    public enum Topic: String, Codable, CaseIterable, Sendable {
        case welcomeBack, race, medal, workout, shortNight, longNight, restDay, ready
        /// Days before the same topic comes up again.
        var restDays: Int {
            switch self {
            case .race: return 1
            case .medal, .workout: return 3
            case .welcomeBack, .shortNight, .longNight, .restDay: return 5
            case .ready: return 7
            }
        }
    }

    public struct Facts: Equatable, Sendable {
        /// The app celebrates nothing today, or the wearer is on a break.
        public var quiet = false
        /// Back from a pause since at most two days.
        public var back = false
        /// The easier days after a pause, an illness or an injury: nothing here may send anybody to a hard session or a race.
        public var easing = false
        /// Days to the race of the plan.
        public var raceIn: Int?
        /// A medal the wearer has not seen.
        public var newMedal = false
        /// Something special about a session that ended in the last hours.
        public var workout: LivelyMoments.Highlight?
        /// Minutes more or fewer than the usual night; nil when it was about as usual.
        public var nightDelta: Int?
        /// Today's advice of the app.
        public var stance: AdviceStance?
        /// The followed plan has training today.
        public var planned = false
        /// A session is done today: nothing sends anybody to the next one.
        public var trained = false
        /// The last hours before bed and the first half of the night (`lateHours`): what belongs to a day ahead is not said.
        public var late = false
        /// The first hours after getting up (`morningHours`).
        public var morning = false
        /// A session ended in the last hours (`afterHours`).
        public var justTrained = false
        /// Nothing hard comes any more today.
        var over: Bool { trained || late }
        public init() {}
    }

    public struct Said: Equatable, Sendable {
        public var day: String, sentence: String
        public init(day: String, sentence: String) { self.day = day; self.sentence = sentence }
        var topic: Topic? { Topic(rawValue: String(sentence.prefix { $0 != "." })) }
    }

    public struct Sentence: Equatable, Sendable {
        public var topic: Topic
        public var phrase: CatalogPhrase
        /// "shortNight.2": what the ledger keeps.
        public var id: String { String(phrase.id.dropFirst("figure.".count)) }
    }

    /// Some weeks before a sentence may come again.
    static let repeatDays = 42
    /// In seven days it speaks on this many at most. A figure that always has something to say is soon not heard.
    static let mostPerWeek = 4
    /// From this many hours before the usual bedtime on the day is over, as for the day's advice on the message card.
    static let lateHours = 3
    /// How long it wears its morning and its after-training things.
    static let morningHours = 2, afterHours = 3
    static let longNightMinutes = 45, shortNightMinutes = -60

    // MARK: The rule

    /// The pose follows from the facts, whether something is said or not.
    public static func pose(_ f: Facts) -> Pose {
        if f.quiet { return .resting }
        if f.back { return .waving }
        if f.newMedal || f.workout.flatMap(words) != nil { return .proud }
        if let r = f.raceIn, r == 1 || (r == 0 && !f.over), !f.easing { return .ready }
        if let n = f.nightDelta, n <= shortNightMinutes { return .sleepy }
        switch f.stance {
        case .rest: return .resting
        case .push where !f.easing && !f.over: return .ready
        default: return .calm
        }
    }

    /// What it wears now, nil for its usual clothes. An illness or a pause comes first, so nobody ill sees it warm up; the good news of
    /// a medal and a welcome keep their own picture.
    public static func outfit(_ f: Facts) -> Outfit? {
        if f.quiet { return f.late ? .night : .rest }
        if f.back || f.newMedal { return nil }
        if f.justTrained { return .after }
        if f.late { return .night }
        if f.morning { return .morning }
        if f.stance == .rest && !f.planned { return .rest }
        if !f.over, f.planned || (!f.easing && (f.raceIn == 0 || f.stance == .push)) { return .training }
        return nil
    }

    /// What is true today, in order.
    static func topics(_ f: Facts) -> [Topic] {
        guard !f.quiet else { return [] }
        return Topic.allCases.filter { t in
            switch t {
            case .welcomeBack: return f.back
            case .race: return !f.easing && !(f.raceIn == 0 && f.over) && f.raceIn.map { raceWords[$0] != nil } ?? false
            case .medal: return f.newMedal
            case .workout: return f.workout.flatMap(words) != nil
            // Beside the advice to push, "a short night" would be a second opinion.
            case .shortNight: return (f.nightDelta ?? 0) <= shortNightMinutes && f.stance != .push
            case .longNight: return (f.nightDelta ?? 0) >= longNightMinutes && f.stance != .rest
            // Only when the plan agrees: a figure never talks anybody out of a planned session.
            case .restDay: return f.stance == .rest && !f.planned && !f.trained
            case .ready: return f.stance == .push && !f.easing && !f.over
            }
        }
    }

    /// Today's sentence, or none, which is a normal answer.
    /// - Parameter taken: topics another card already speaks about today.
    /// - Parameter who: whose words come before the shared ones.
    public static func sentence(_ f: Facts, said: [Said], taken: Set<Topic> = [], today: String, by who: Person? = nil) -> Sentence? {
        func ago(_ s: Said) -> Int { StudioDay.days(from: s.day, to: today) ?? 0 }
        let past = said.filter { ago($0) > 0 }
        guard !said.contains(where: { $0.day == today }), Set(past.filter { ago($0) < 7 }.map(\.day)).count < mostPerWeek else { return nil }
        for t in topics(f) where !taken.contains(t) && !past.contains(where: { $0.topic == t && ago($0) < t.restDays }) {
            let used = Set(past.filter { ago($0) < repeatDays }.map(\.sentence))
            // The one not heard for the longest time; among new ones the order of the list.
            let free = phrases(t, f, by: who).map { Sentence(topic: t, phrase: $0) }.filter { !used.contains($0.id) }
            func last(_ s: Sentence) -> String { past.filter { $0.sentence == s.id }.map(\.day).max() ?? "" }
            if let best = free.enumerated().min(by: { (last($0.element), $0.offset) < (last($1.element), $1.offset) })?.element { return best }
        }
        return nil
    }

    // MARK: The words

    static let raceWords: [Int: CatalogPhrase] = [
        14: CatalogPhrase("figure.race.14", "Two weeks until your race."),
        7: CatalogPhrase("figure.race.7", "One week until your race."),
        3: CatalogPhrase("figure.race.3", "Three days until your race."),
        1: CatalogPhrase("figure.race.1", "Your race is tomorrow. Enjoy it."),
        0: CatalogPhrase("figure.race.0", "Today is your race. Have a good one."),
    ]

    /// Days in a row are not on the list: nobody should train so that a figure has something to say.
    static func words(_ h: LivelyMoments.Highlight) -> CatalogPhrase? {
        switch h {
        case .farthest: return CatalogPhrase("figure.workout.farthest", "That was the farthest you have gone in three months.")
        case .longest: return CatalogPhrase("figure.workout.longest", "That was your longest session of its kind in three months.")
        case .hardest: return CatalogPhrase("figure.workout.hardest", "That was the hardest session of the last month. Now you may sit down.")
        case .calmer: return CatalogPhrase("figure.workout.calmer", "Your heart stayed calmer than in similar sessions.")
        case .daysInRow: return nil
        }
    }

    static func phrases(_ t: Topic, _ f: Facts, by who: Person?) -> [CatalogPhrase] { (who?.phrases(t, f) ?? []) + phrases(t, f) }

    static func phrases(_ t: Topic, _ f: Facts) -> [CatalogPhrase] {
        switch t {
        case .race: return f.raceIn.flatMap { raceWords[$0] }.map { [$0] } ?? []
        case .workout: return f.workout.flatMap(words).map { [$0] } ?? []
        case .welcomeBack: return [
            CatalogPhrase("figure.welcomeBack.1", "Good to have you back."),
            CatalogPhrase("figure.welcomeBack.2", "There you are again. Start gently."),
            CatalogPhrase("figure.welcomeBack.3", "Welcome back. There is no hurry."),
        ]
        case .medal: return [
            CatalogPhrase("figure.medal.1", "There is a new medal for you."),
            CatalogPhrase("figure.medal.2", "A new medal came in. Have a look."),
            CatalogPhrase("figure.medal.3", "Your collection has grown by one medal."),
        ]
        // In the evening only the one that looks ahead is still true.
        case .shortNight where f.late: return [CatalogPhrase("figure.shortNight.2", "Short nights happen. Tonight is a new one.")]
        case .shortNight: return [
            CatalogPhrase("figure.shortNight.1", "That was a short night. Today may go more slowly."),
            CatalogPhrase("figure.shortNight.2", "Short nights happen. Tonight is a new one."),
            CatalogPhrase("figure.shortNight.3", "A short night. A quiet moment in the afternoon can help."),
        ]
        case .longNight: return [
            CatalogPhrase("figure.longNight.1", "You slept longer than usual. Lovely."),
            CatalogPhrase("figure.longNight.2", "A long night is behind you."),
            CatalogPhrase("figure.longNight.3", "So much sleep. I could get used to that."),
        ]
        case .restDay: return [
            CatalogPhrase("figure.restDay.1", "Today is for resting. That is part of training."),
            CatalogPhrase("figure.restDay.2", "Nothing has to happen today."),
            CatalogPhrase("figure.restDay.3", "A day for the sofa. I will join you."),
        ]
        case .ready: return [
            CatalogPhrase("figure.ready.1", "Today there is room for something hard."),
            CatalogPhrase("figure.ready.2", "Your body looks rested. If you want to push, today is a good day."),
            CatalogPhrase("figure.ready.3", "A good day for the session you like best."),
        ]
        }
    }

    public static let askTitle = CatalogPhrase("figure.ask.title", "Would you like some company?")
    public static let askText = CatalogPhrase("figure.ask.text", "A small figure on Today that says one sentence now and then. It is often silent. You can send it away at any time.")
    public static let askNo = CatalogPhrase("figure.ask.no", "No, thanks")

    // MARK: The store

    /// The wearer's answer (`conversationPreference`, part of a backup). nil: never asked.
    public enum Answer: String, Codable, Sendable { case yes, no }
    static let answerKey = "figure", personKey = "figure.person"
    public static let kind = "figure"

    public static func answer(_ store: WhoopStore) async throws -> Answer? { try await store.conversationPreferences()[answerKey].flatMap(Answer.init(rawValue:)) }
    public static func setAnswer(_ a: Answer?, store: WhoopStore) async throws { try await store.setConversationPreference(answerKey, a?.rawValue) }

    /// The one answer to "which figure, or none", for every page of both phones: who was chosen, or nil for nobody, which is how it starts and
    /// how it stays without an answer. Whatever shows a figure asks here, so off is off everywhere.
    public static func person(_ store: WhoopStore) async throws -> Person? {
        guard try await answer(store) == .yes else { return nil }
        return try await lastPerson(store)
    }

    /// Who comes back when it is turned on again: the last one chosen, else the first of the three.
    public static func lastPerson(_ store: WhoopStore) async throws -> Person {
        try await store.conversationPreferences()[personKey].flatMap(Person.init(rawValue:)) ?? Person.allCases[0]
    }

    /// The only place that keeps a choice (Settings, Extras, the offer on Today, the first start). nil is a no: nobody stands there, nobody asks
    /// again, and who it was is remembered.
    public static func choose(_ p: Person?, store: WhoopStore) async throws {
        if let p { try await store.setConversationPreference(personKey, p.rawValue) }
        try await setAnswer(p == nil ? .no : .yes, store: store)
    }

    /// Nights before the figure is offered: somebody in their first days has enough to read.
    static let offerNights = 7

    /// Whether Today may ask, which it does until there is an answer, and never before the first full week.
    public static func offerDue(reader: StoreReader, today: String) async throws -> Bool {
        guard try await answer(reader.store) == nil else { return false }
        let from = StudioDay.add(today, -30)
        let days = StoreReader.mergeDaily(imported: await reader.unionDailyMetrics(from: from, to: today), computed: await reader.unionComputedDailyMetrics(from: from, to: today))
        return days.filter { ($0.totalSleepMin ?? 0) > 0 }.count >= offerNights
    }

    public struct Shown: Equatable, Sendable {
        public var pose: Pose
        public var outfit: Outfit?
        public var sentence: CatalogPhrase?
        /// For the ledger: tapped or put away.
        public var entryId: String?
        /// The app celebrates nothing or the wearer is on a break: no remark under a message either.
        public var quiet = false
    }

    static func entryId(_ day: String, _ s: Sentence) -> String { "\(kind).\(day).\(s.id)" }
    static func said(_ e: ConversationEntryRow) -> Said? {
        let head = "\(kind).\(e.day)."
        return e.kind == kind && e.id.hasPrefix(head) ? Said(day: e.day, sentence: String(e.id.dropFirst(head.count))) : nil
    }

    /// What the app's one training advice says today (`TrainingGuidanceReader.Snapshot.forFigure`), which the caller has read already. Whether
    /// the figure keeps quiet is worked out here and nowhere else.
    public struct Advice: Equatable, Sendable {
        public var stance: AdviceStance?, reason: AdviceReason?
        /// `safety.noCelebrations`, `safety.stop`, `comeback.away`, `comeback.lightWeek`.
        public var noCelebrations: Bool, stop: Bool, away: Bool, lightWeek: Bool
        /// A session is done today (`AdviceState.done`).
        public var trained: Bool
        /// The plan has a session today, a routine of its week as well as a day of its own.
        public var planned: Bool
        public init(stance: AdviceStance?, reason: AdviceReason?, noCelebrations: Bool, stop: Bool, away: Bool, lightWeek: Bool,
                    trained: Bool = false, planned: Bool = false) {
            self.stance = stance; self.reason = reason; self.noCelebrations = noCelebrations; self.stop = stop; self.away = away; self.lightWeek = lightWeek
            self.trained = trained; self.planned = planned
        }
        /// An illness or an injury the wearer named, a raised illness signal, a warning sign, a break.
        var quiet: Bool { noCelebrations || stop || away || reason == .illness }
    }

    /// The facts as the store holds them. Throws when something cannot be read: a figure that does not know of a pause keeps quiet.
    public static func facts(reader: StoreReader, advice: Advice, now: Int, calendar: Calendar, dismissedDetectedSpans: [String]) async throws -> Facts {
        let store = reader.store, today = WallClock.reading(now, timeZone: calendar.timeZone).day
        var f = Facts()
        let pauses = try await PlanPauseBook.pauses(store)
        f.stance = advice.stance
        f.quiet = advice.quiet || pauses.contains { $0.covers(today) }
        f.easing = advice.lightWeek || pauses.contains { $0.rounds(on: today) > 0 }
        // Of every pause: a holiday planned for later does not take the welcome away.
        f.back = pauses.contains { p in p.back.flatMap { StudioDay.days(from: $0, to: today) }.map { (0...2).contains($0) } ?? false }
        if let plan = try await store.activeStudioPlan()?.plan, let goal = plan.goals.anchorEvent(today: today), goal.kind == .race {
            f.raceIn = goal.dueDay.flatMap { StudioDay.days(from: today, to: $0) }
        }
        let own = try await !store.plannedDays(from: today, to: today).isEmpty
        f.planned = own || advice.planned
        f.trained = advice.trained
        let usual = await SleepWindowRead.current(reader: reader, now: now, calendar: calendar)
        f.late = isLate(usual, now: now, calendar: calendar)
        f.morning = isMorning(wakeMinute: await SleepWindowRead.wakeMinute(reader: reader, usual: usual, now: now, calendar: calendar), now: now, calendar: calendar)
        f.newMedal = try await store.medals().contains { $0.seenTs == nil }
        let moments = await LivelyMoments.read(reader: reader, now: Date(timeIntervalSince1970: TimeInterval(now)), calendar: calendar, dismissedDetectedSpans: dismissedDetectedSpans)
        f.workout = moments.workout?.highlight
        f.justTrained = moments.lastWorkoutEnd.map { now - $0 < afterHours * 3_600 } ?? false
        f.nightDelta = moments.morning?.usualDelta
        return f
    }

    /// Whether the day is over for the wearer: `lateHours` before the usual bedtime until the middle of the usual night, so
    /// somebody who gets up early has the day before them.
    static func isLate(_ w: SleepWindow, now: Int, calendar: Calendar) -> Bool {
        let minute = minuteOfDay(now, calendar)
        let night = ((w.wakeMinute - w.bedtimeMinute) % 1_440 + 1_440) % 1_440
        return SleepWindow.window(contains: minute, start: w.bedtimeMinute - lateHours * 60, end: w.bedtimeMinute + night / 2)
    }

    static func isMorning(wakeMinute: Int, now: Int, calendar: Calendar) -> Bool {
        (0..<morningHours * 60).contains(minuteOfDay(now, calendar) - wakeMinute)
    }

    private static func minuteOfDay(_ now: Int, _ calendar: Calendar) -> Int {
        let c = calendar.dateComponents([.hour, .minute], from: Date(timeIntervalSince1970: TimeInterval(now)))
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    /// The figure as it stands now; nil without the wearer's yes. The sentence of a day stays the same until the day ends or it is put away.
    /// - Parameter poseOnly: the app already says something at this place, so only the pose is wanted. Nothing is kept as said, and the
    ///   sentence of the day is still free.
    public static func now(_ facts: Facts, store: WhoopStore, today: String, now: Int, poseOnly: Bool = false) async throws -> Shown? {
        guard try await answer(store) == .yes else { return nil }
        let pose = Self.pose(facts), outfit = Self.outfit(facts), who = try await person(store)
        if poseOnly || facts.quiet { return Shown(pose: pose, outfit: outfit, quiet: facts.quiet) }
        let entries = try await store.conversationEntries(fromDay: ConversationLedger.day(today, minus: ConversationLedger.windowDays))
        let past = entries.compactMap(said)
        let pick: Sentence
        if let mine = past.first(where: { $0.day == today }) {
            // Said already and still true: the same words again are no second sentence. One that is no longer true is not shown any more.
            guard let t = mine.topic, let p = phrases(t, facts, by: who).first(where: { $0.id == "figure." + mine.sentence }), topics(facts).contains(t) else { return Shown(pose: pose, outfit: outfit) }
            pick = Sentence(topic: t, phrase: p)
        } else {
            guard let s = sentence(facts, said: past, taken: taken(entries.filter { $0.day == today }), today: today, by: who) else { return Shown(pose: pose, outfit: outfit) }
            pick = s
        }
        let id = entryId(today, pick)
        let ask = ConversationLedger.Candidate(id: id, kind: kind, topic: kind, moment: .day, channel: .card, priority: .info, sort: .glance)
        guard await ConversationLedger.Book(store: store).ask(ask, today: today, now: now).speaks else { return Shown(pose: pose, outfit: outfit) }
        return Shown(pose: pose, outfit: outfit, sentence: pick.phrase, entryId: id)
    }

    /// The cards that tell the same facts.
    static func taken(_ today: [ConversationEntryRow]) -> Set<Topic> {
        var out = Set<Topic>()
        for e in today {
            if e.kind == MomentumKind.workoutMoment.rawValue { out.insert(.workout) }
            if e.kind == MomentumKind.morningTalk.rawValue || e.topic == "night" { out.formUnion([.shortNight, .longNight]) }
        }
        return out
    }
}
