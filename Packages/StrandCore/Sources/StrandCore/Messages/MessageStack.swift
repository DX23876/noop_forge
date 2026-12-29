import Foundation

/// The order on Today's one message card, decided once for both phones ("Voice", owner 2026-12-26):
/// a warning first, then the newest on top; five cards at most, the least important makes room; one matter one card; each message only while it makes
/// sense, after that in the inbox; read, by a swipe or a tap, is read, and only a warning that got worse comes back.
///
/// The phone hands in what has something to say now and keeps the returned `State` as one JSON preference (`stateKey`).
///
/// Analysis migration required: no. Presentation only.
public enum MessageStack {
    /// The preference both phones keep the state under.
    public static let stateKey = "today.messages"
    public static let mostCards = 5

    /// One thing that has something to say now.
    public struct Candidate: Codable, Equatable, Sendable {
        /// The same for the same message all day; a daily one carries its day (`daily(_:day:)`).
        public var id: String
        public var kind: String
        /// Unix seconds it was written at, for one the inbox keeps; nil counts from when the card first saw it.
        public var at: Int?
        /// How bad a warning is; one set aside comes back when this rises.
        public var severity: Double
        /// Read or deleted in the inbox already.
        public var read: Bool
        /// The inbox calls it unread and new: what was read on an earlier day has changed since.
        public var fresh: Bool
        /// What a goal measures (`MessagePictures.harmless`) or the sport of a session, for its picture; nil when it is not
        /// known.
        public var subject: String?

        public init(id: String, kind: String, at: Int? = nil, severity: Double = 0, read: Bool = false, fresh: Bool = false,
                    subject: String? = nil) {
            self.id = id
            self.kind = kind
            self.at = at
            self.severity = severity
            self.read = read
            self.fresh = fresh
            self.subject = subject
        }
    }

    public static func daily(_ id: String, day: String) -> String { id + ":" + day }

    public struct Entry: Codable, Equatable, Sendable {
        /// Since when it is due: the order on the card.
        public var since: Int
        /// When it was read, swiped away or tapped.
        public var done: Int?
        /// It left for the inbox by itself.
        public var left: Bool?
        public var severity: Double
        public var picture: String?
        /// The group its picture came from: the same message in other words may need another one.
        public var group: String?
        /// What it was about, so the same matter is not brought up again on the day it was read.
        public var matter: String?
        /// A warning that got worse after it was read: what the inbox says about it being read no longer counts.
        public var back: Bool?
    }

    public struct State: Codable, Equatable, Sendable {
        public var entries: [String: Entry] = [:]
        /// The pictures shown lately and the day they last stood there, in days since 1970.
        public var pictures: [String: Int] = [:]
        /// The front card moved aside once to show that it can be swiped.
        public var nudged: Bool?

        public init() {}

        public static func decode(_ json: String?) -> State {
            json.flatMap { $0.data(using: .utf8) }.flatMap { try? JSONDecoder().decode(State.self, from: $0) } ?? State()
        }

        public func encoded() -> String {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            return (try? encoder.encode(self)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        }

        /// The card was swiped away, ticked off or opened, and with it every other message about the same matter.
        public mutating func markRead(_ ids: [String], now: Int) {
            for id in ids {
                entries[id]?.done = now
                entries[id]?.back = nil
            }
        }

        /// "Undo" after a swipe: back where it was.
        public mutating func markUnread(_ ids: [String]) {
            for id in ids { entries[id]?.done = nil }
        }
    }

    public struct Card: Codable, Equatable, Sendable {
        public var id: String
        public var kind: String
        public var speaker: MessageKinds.Speaker
        public var warning: Bool
        public var picture: String?
        public var since: Int
        /// Every message this card stands for: itself and the silent ones that say the same (never one that says something
        /// of its own, `MessageKinds.apart`). Reading the card reads these and no others.
        public var stands: [String]
        public var page: String?
    }

    public struct Result: Equatable, Sendable {
        public var cards: [Card]
        /// Messages whose time is over, or that a sixth pushed out: the phone puts them in the inbox, unread, without a
        /// number on the bell. Each is named once.
        public var toInbox: [String]
        public var state: State
    }

    /// The clock the windows are read on.
    public struct Clock: Sendable {
        public var now: Int
        public var calendar: Calendar
        /// Minutes after midnight; an hour before 12 is the night after the day.
        public var bedtimeMinute: Int
        /// When the wearer got up, minutes after midnight (`SleepWindowRead.wakeMinute`).
        public var wakeMinute: Int

        public init(now: Int, calendar: Calendar = .current, bedtimeMinute: Int = 23 * 60, wakeMinute: Int = 7 * 60) {
            self.now = now
            self.calendar = calendar
            self.bedtimeMinute = bedtimeMinute
            self.wakeMinute = wakeMinute
        }

        /// The local midnight the day of `t` starts at; before four at night it is still the day before.
        func dayStart(_ t: Int) -> Date {
            calendar.startOfDay(for: Date(timeIntervalSince1970: TimeInterval(t - 4 * 3_600)))
        }

        func at(_ minute: Int, dayOf t: Int) -> Int {
            // By the clock on the wall, so a change to summer time moves nothing.
            let start = dayStart(t)
            let day = calendar.date(byAdding: .day, value: minute / 1_440, to: start) ?? start
            let m = minute % 1_440
            let date = calendar.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: day)
                ?? day.addingTimeInterval(TimeInterval(m * 60))
            return Int(date.timeIntervalSince1970)
        }

        func bedtime(dayOf t: Int) -> Int { at(bedtimeMinute < 12 * 60 ? bedtimeMinute + 1_440 : bedtimeMinute, dayOf: t) }
    }

    /// From when until when a message that came at `at` makes sense; no end while whoever raised it raises it.
    static func span(_ window: MessageKinds.Window, at: Int, clock: Clock) -> (from: Int, until: Int?) {
        switch window {
        case .always: return (at, nil)
        case .hours(let h): return (at, at + h * 3_600)
        case .days(let d): return (at, at + d * 86_400)
        case .until(let hour): return (at, clock.at(hour * 60, dayOf: at))
        case .morning(let h): return (at, clock.at(max(12 * 60, clock.wakeMinute + h * 60), dayOf: at))
        case .between(let a, let b): return (max(at, clock.at(a * 60, dayOf: at)), clock.at(b * 60, dayOf: at))
        case .evening(let from): return (max(at, clock.at(from * 60, dayOf: at)), clock.bedtime(dayOf: at))
        case .aroundBedtime(let before, let after):
            let bed = clock.bedtime(dayOf: at)
            return (max(at, bed - before * 3_600), bed + after * 3_600)
        case .untilBeforeBedtime(let h): return (at, clock.bedtime(dayOf: at) - h * 3_600)
        case .inboxOnly: return (at, at)
        }
    }

    /// The hour a window opens on the day of `at`, whenever the message itself came; the start of the day for one that has none.
    static func opens(_ window: MessageKinds.Window, at: Int, clock: Clock) -> Int {
        span(window, at: Int(clock.dayStart(at).timeIntervalSince1970) + 4 * 3_600, clock: clock).from
    }

    /// The cards to show now, front first.
    ///
    /// `holding` is the card the wearer is looking at: it stays in front while a finger or a screen reader is on it.
    /// `quiet` says that nobody touched it for a moment: then whatever belongs before it, a new message or a warning,
    /// comes to the front. `reading` says that a screen reader may be at the card: then only a warning does, everything
    /// else stands behind it until it is put away. A time that ran out never takes it away by itself while Today stays open.
    public static func resolve(_ candidates: [Candidate], state old: State, clock: Clock, day: String,
                               pictures: MessagePictures.Context, holding: String? = nil, quiet: Bool = false,
                               reading: Bool = false) -> Result {
        var state = old
        let now = clock.now
        var toInbox: [String] = []
        var seen = Set<String>()
        var open: [(candidate: Candidate, traits: MessageKinds.Traits, entry: Entry, order: Int)] = []
        let byID = Dictionary(candidates.map { ($0.id, $0.kind) }, uniquingKeysWith: { a, _ in a })
        let subjects = Dictionary(candidates.compactMap { c in c.subject.map { (c.id, $0) } }, uniquingKeysWith: { a, _ in a })
        let resting = candidates.contains { $0.kind == MessageKinds.safety }

        for (order, c) in candidates.enumerated() where seen.insert(c.id).inserted {
            let traits = MessageKinds.traits(c.kind)
            if resting, let matter = traits.matter, MessageKinds.trains.contains(matter) { continue }
            var entry = state.entries[c.id]
            // Read or gone on an earlier day and different since: news again.
            if c.fresh, let old = entry, let ended = old.done ?? (old.left == true ? old.since : nil),
               clock.dayStart(ended) < clock.dayStart(now) {
                entry = nil
                state.entries[c.id] = nil
            }
            // Not due yet: its day has not reached its hour, so it is not new either.
            let came = entry?.since ?? (c.fresh && old.entries[c.id] != nil ? now : min(c.at ?? now, now))
            let span = span(traits.window, at: came, clock: clock)
            if entry == nil, span.from > now { continue }
            if entry == nil { entry = Entry(since: span.from, severity: c.severity, matter: traits.matter) }
            guard var e = entry else { continue }
            if e.done == nil, traits.warning == 0, let matter = traits.matter, MessageKinds.oncePerDay.contains(matter),
               state.entries.values.contains(where: { $0.matter == matter && $0.done.map {
                   clock.dayStart($0) == clock.dayStart(now) && (!MessageKinds.oncePerHour.contains(matter) || $0 >= opens(traits.window, at: came, clock: clock))
               } ?? false }) {
                e.done = now
            }
            if e.done != nil || (c.read && e.back != true) {
                // Read is read. Only a warning that got worse speaks again.
                if traits.warning > 0, e.done != nil, c.severity > e.severity {
                    e.done = nil
                    e.left = nil
                    e.back = true
                    e.since = now
                } else {
                    if e.done == nil { e.done = now }
                    state.entries[c.id] = e
                    continue
                }
            }
            e.severity = max(e.severity, c.severity)
            state.entries[c.id] = e
            if let until = span.until, until <= now, c.id != holding {
                if e.left != true { toInbox.append(c.id) }
                state.entries[c.id]?.left = true
                continue
            }
            if e.left == true, c.id != holding { continue }
            // It was there when a worse one about the same thing was read, so it was said: it waits in the inbox, unread.
            if let matter = traits.matter, MessageKinds.apart.contains(matter), state.entries.contains(where: {
                $0.key != c.id && $0.value.matter == matter && $0.value.severity >= c.severity && ($0.value.done ?? .min) >= e.since
            }) {
                toInbox.append(c.id)
                state.entries[c.id]?.left = true
                continue
            }
            open.append((c, traits, e, order))
        }

        open.sort { a, b in
            if a.traits.warning != b.traits.warning { return a.traits.warning > b.traits.warning }
            if a.traits.warning > 0, a.candidate.severity != b.candidate.severity { return a.candidate.severity > b.candidate.severity }
            if a.entry.since != b.entry.since { return a.entry.since > b.entry.since }
            if a.traits.rank != b.traits.rank { return a.traits.rank < b.traits.rank }
            return a.order < b.order
        }
        // One matter, one card: the most telling one speaks (a warning, then the better rank), the others stay silent.
        var speaks: [String: Int] = [:]
        for (i, m) in open.enumerated() {
            guard let matter = m.traits.matter else { continue }
            guard let j = speaks[matter] else { speaks[matter] = i; continue }
            let other = open[j]
            let better = m.traits.warning != other.traits.warning ? m.traits.warning > other.traits.warning
                : m.traits.rank != other.traits.rank ? m.traits.rank < other.traits.rank : false
            if better { speaks[matter] = i }
        }
        var cards: [Card] = []
        for (i, m) in open.enumerated() {
            if let matter = m.traits.matter, speaks[matter] != i { continue }
            let stands = m.traits.matter.map(MessageKinds.apart.contains) ?? true ? [m.candidate.id]
                : [m.candidate.id] + open.filter { $0.traits.matter == m.traits.matter && $0.candidate.id != m.candidate.id }.map(\.candidate.id)
            cards.append(Card(id: m.candidate.id, kind: m.candidate.kind, speaker: m.traits.speaker, warning: m.traits.warning > 0,
                              picture: nil, since: m.entry.since, stands: stands, page: m.traits.page))
        }
        if !quiet || reading, let holding, let i = cards.firstIndex(where: { $0.id == holding || $0.stands.contains(holding) }) {
            let place = quiet ? cards.prefix { $0.warning }.count : 0
            if i > place { cards.insert(cards.remove(at: i), at: place) }
        }
        // A sixth makes the least important one leave: the last by its rank, of those the oldest. Never a warning, never
        // the advice of the day, never the one in front and never the newest, which nobody has seen yet.
        while cards.count > mostCards {
            let newest = cards.firstIndex { !$0.warning }
            let may = cards.indices.dropFirst().filter { i in
                i != newest && !cards[i].warning && MessageKinds.traits(cards[i].kind).matter != "advice"
            }
            guard let i = may.max(by: { a, b in
                let ranks = (MessageKinds.traits(cards[a].kind).rank, MessageKinds.traits(cards[b].kind).rank)
                if ranks.0 != ranks.1 { return ranks.0 < ranks.1 }
                if cards[a].since != cards[b].since { return cards[a].since > cards[b].since }
                return a < b
            }) else { break }
            let out = cards.remove(at: i)
            // One that would not come again waits for a place; the others are in the inbox, unread.
            for id in out.stands where !MessageKinds.traits(byID[id] ?? out.kind).waits {
                toInbox.append(id)
                state.entries[id]?.left = true
            }
        }

        // One picture per message and day, kept with it from then on.
        let today = Int(clock.dayStart(now).timeIntervalSince1970) / 86_400
        state.pictures = state.pictures.filter { today - $0.value <= MessagePictures.restDays && $0.value <= today + 1 }
        for i in cards.indices where !cards[i].warning {
            guard let group = MessageKinds.traits(cards[i].kind).picture else { continue }
            let id = cards[i].id
            if let kept = state.entries[id]?.picture, state.entries[id]?.group == group {
                cards[i].picture = pictures.available.contains(kept) ? kept : nil
            } else if let name = MessagePictures.pick(group: group, day: day, id: id, context: pictures,
                                                      recent: Set(state.pictures.keys), subject: subjects[id]) {
                cards[i].picture = name
                state.entries[id]?.picture = name
                state.entries[id]?.group = group
            }
            if let name = cards[i].picture { state.pictures[name] = today }
        }
        // What nobody has said for two weeks is forgotten.
        let ids = Set(candidates.map(\.id))
        state.entries = state.entries.filter { ids.contains($0.key) || $0.value.since > now - 14 * 86_400 }
        return Result(cards: cards, toInbox: toInbox, state: state)
    }
}
