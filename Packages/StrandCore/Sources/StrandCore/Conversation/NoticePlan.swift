import Foundation

/// Which planned notifications the phone is given, and when the app's own suggestions come.
///
/// iOS keeps at most 64 planned notifications for one app and drops the rest without a word. Every reminder planned on
/// its own, so somebody who has nearly all of them switched on could pass that number, and the one dropped might have
/// been a medicine. Now every planned notification is a wish handed to one place (`NoticeDesk` on Apple), and this
/// decides which wishes get one of the places: the alarm and the medicines always, then what the wearer set up, then
/// what the app suggests by itself, and within each of these the nearest first. A wish without a place waits and is
/// asked about again whenever a wish changes, the app opens or a background refresh runs.
///
/// The app's own suggestions also keep a distance from each other and wait for the end of the quiet hours. How many of
/// them a day may bring is not decided here: that is the one budget of `ConversationLedger`, asked before a suggestion
/// is ever handed over. Nothing the wearer set to a time is moved.
///
/// Android has no such limit and gives no places away; it asks only for the distance and the quiet hours
/// (`notices.place`). Pure over plain values. Analysis migration required: no.
public enum NoticePlan {
    /// What iOS keeps for one app.
    public static let systemLimit = 64
    /// Left free, for what the system counts differently for a moment (a notification replaced by its successor).
    public static let margin = 4
    /// How many are planned at most.
    public static let places = systemLimit - margin
    /// The distance between two suggestions of the app, in seconds.
    public static let suggestionGap = 20 * 60
    /// Something the wearer set that comes within this time and has no place is told to them.
    public static let tellWithin = 24 * 3_600

    // MARK: - Kinds

    public enum Tier: Int, Comparable, Sendable {
        /// Always has its place.
        case reserved = 0
        /// Set up by the wearer.
        case wearer = 1
        /// Said by the app on its own.
        case suggestion = 2
        public static func < (a: Tier, b: Tier) -> Bool { a.rawValue < b.rawValue }
    }

    public enum Kind: String, CaseIterable, Codable, Sendable {
        /// The smart alarm's reserve and the note that it rang.
        case alarm
        case medication
        /// A rest or a set running now, and the warnings during a workout.
        case timer
        /// A health sign or a strap about to lose data (`ConversationLedger` lets these through as well).
        case urgent
        case dayPlan, bedtime, journal, training, food, weight, cycle, coachCheckIn
        /// "Remind me later", pressed on a notification.
        case snooze
        /// Bound to its time: said about this very moment (a stress check-in, "time to move", rating a session just
        /// ended) or planned by a week's plan that keeps the quiet hours itself. Later it would no longer hold, or the
        /// next look at its source would take it back, so it is never moved; the others keep their distance from it.
        case moment
        /// Everything else the app says by itself.
        case suggestion

        public var tier: Tier {
            switch self {
            case .alarm, .medication, .timer, .urgent: return .reserved
            case .dayPlan, .bedtime, .journal, .training, .food, .weight, .cycle, .coachCheckIn, .snooze: return .wearer
            case .moment, .suggestion: return .suggestion
            }
        }

        /// The kind of a notification from its identifier. The identifiers were there before this plan and stay, so a
        /// notification an older version planned is sorted as well. An app message's identifier is its kind.
        public init(id: String) {
            self = NoticePlan.known.first { id.hasPrefix($0.prefix) }?.kind ?? .suggestion
        }
    }

    /// Longer beginnings before the shorter ones they contain.
    static let known: [(prefix: String, kind: Kind)] = [
        ("smart-alarm-wake", .alarm),
        ("medication-", .medication),
        ("training-rest-", .timer),
        ("noop-live-workout-warning", .timer),
        ("battery-critical", .urgent),
        ("battery-bedtime", .urgent),
        ("night-missing", .urgent),
        ("strap-locked", .urgent),
        ("illness", .urgent),
        ("dayplan-", .dayPlan),
        ("wind-down-nudge", .bedtime),
        ("journal-daily", .journal),
        ("studio-remind:", .training),
        ("plan-reminder-", .training),
        ("food-morning", .food),
        ("food-evening", .food),
        ("body-measurement-weekly", .weight),
        ("body-weigh-in-daily", .weight),
        ("cycle-fertile-", .cycle),
        ("coach-checkin-snoozed", .snooze),
        ("goal-snoozed-", .snooze),
        ("coach-checkin", .coachCheckIn),
        ("stress-check-in", .moment),
        ("inactivity-nudge", .moment),
        ("session-rpe-reminder-", .moment),
        ("goals.notify.", .moment),
    ]

    // MARK: - Wishes

    /// When a notification comes. A time on the clock stays that time after a flight or a clock change.
    public enum When: Equatable, Sendable {
        /// One instant, epoch seconds.
        case at(Int)
        case wall(year: Int, month: Int, day: Int, hour: Int, minute: Int)
        case daily(hour: Int, minute: Int)
        /// `weekday` as `Calendar` counts it, 1 for Sunday.
        case weekly(weekday: Int, hour: Int, minute: Int)

        /// The next time it comes after `now` (epoch seconds), nil when it never comes again.
        public func next(after now: Int, calendar: Calendar) -> Int? {
            let from = Date(timeIntervalSince1970: TimeInterval(now))
            let date: Date?
            switch self {
            case .at(let instant):
                return instant > now ? instant : nil
            case .wall(let year, let month, let day, let hour, let minute):
                date = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))
            case .daily(let hour, let minute):
                date = calendar.nextDate(after: from, matching: DateComponents(hour: hour, minute: minute, second: 0),
                                         matchingPolicy: .nextTime)
            case .weekly(let weekday, let hour, let minute):
                date = calendar.nextDate(after: from,
                                         matching: DateComponents(hour: hour, minute: minute, second: 0, weekday: weekday),
                                         matchingPolicy: .nextTime)
            }
            guard let date, date > from else { return nil }
            return Int(date.timeIntervalSince1970)
        }
    }

    public struct Wish: Equatable, Sendable {
        public let id: String
        public let kind: Kind
        public let when: When

        public init(id: String, when: When) {
            self.id = id
            self.kind = Kind(id: id)
            self.when = when
        }
    }

    // MARK: - Places

    public struct Outcome: Equatable, Sendable {
        /// These have a place, the most important first.
        public let register: [String]
        /// These wait, the next in line first.
        public let wait: [String]
        /// These never come again.
        public let gone: [String]
    }

    /// Who gets one of the `places`.
    public static func plan(_ wishes: [Wish], now: Int, calendar: Calendar = .current,
                            places: Int = NoticePlan.places) -> Outcome {
        var due: [(wish: Wish, at: Int)] = []
        var gone: [String] = []
        for wish in wishes {
            if let at = wish.when.next(after: now, calendar: calendar) {
                due.append((wish: wish, at: at))
            } else {
                gone.append(wish.id)
            }
        }
        due.sort { a, b in
            let first = a.wish.kind.tier, second = b.wish.kind.tier
            if first != second { return first < second }
            if a.at != b.at { return a.at < b.at }
            return a.wish.id < b.wish.id
        }
        let ids = due.map { $0.wish.id }
        let count = max(0, places)
        return Outcome(register: Array(ids.prefix(count)), wait: Array(ids.dropFirst(count)), gone: gone.sorted())
    }

    /// The kinds the wearer must be told about: among the `waiting` wishes, what they set up themselves and what would
    /// come within a day.
    public static func toTell(waiting: [Wish], now: Int, calendar: Calendar = .current) -> [Kind] {
        var kinds: Set<Kind> = []
        for wish in waiting where wish.kind.tier < .suggestion {
            guard let at = wish.when.next(after: now, calendar: calendar), at - now <= tellWithin else { continue }
            kinds.insert(wish.kind)
        }
        return kinds.sorted { $0.rawValue < $1.rawValue }
    }

    // MARK: - Distance between suggestions

    public struct Placing: Equatable, Sendable {
        /// When it comes, epoch seconds.
        public let at: Int
        /// Every suggestion's time to keep for the next question, by identifier.
        public let placed: [String: Int]
    }

    /// When the notification `id`, wanted for `at`, comes. `placed` holds the times of the other suggestions, planned or
    /// just said; `quietEnd` answers when the quiet hours around an instant end, nil outside them. Only a suggestion is
    /// ever moved, and only to later.
    public static func place(_ id: String, at: Int, now: Int, placed: [String: Int],
                             quietEnd: (Int) -> Int?) -> Placing {
        let kind = Kind(id: id)
        var kept = placed.filter { $0.value > now - suggestionGap }
        guard kind.tier == .suggestion else { return Placing(at: at, placed: kept) }
        kept[id] = nil
        var time = at
        if kind != .moment {
            let others = Array(kept.values)
            // Each turn moves it later, past the quiet hours or past one other suggestion, so it ends.
            while true {
                if let end = quietEnd(time), end > time {
                    time = end
                } else if let near = others.filter({ abs($0 - time) < suggestionGap }).max() {
                    time = near + suggestionGap
                } else {
                    break
                }
            }
        }
        kept[id] = time
        return Placing(at: time, placed: kept)
    }
}
