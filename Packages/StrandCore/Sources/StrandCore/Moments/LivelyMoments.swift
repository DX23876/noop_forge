// i18n: data
import Foundation
import WhoopStore

/// The lively moments of the memory coach plan (2026-12-12, package 7): the app speaking first, at the few moments
/// where it has something true to say. Two moments live here, both shown as Momentum cards on Today:
///
/// - **The morning talk.** Once the night is in: the night in one sentence and one real question ("How did you
///   sleep?") with three answers. The answer is the journal's own felt sleep scale (`sleep_quality_felt`), so the
///   patterns and effects read it like any other entry, and the card then says what happens with it.
/// - **Honouring a workout.** After a session of at least ten minutes, what makes this one special against the
///   wearer's own sessions: the farthest or longest of its kind, the hardest of the month, a heart that worked less
///   than in similar sessions, a third day in a row. When nothing is special the app stays silent. A felt answer
///   ("easy, right, hard") is kept per session.
///
/// The words live in the app layer (`LivelyMomentsText`); this file decides WHETHER there is a moment and which facts
/// it carries, and guards against saying the same thing twice within three weeks (`RepeatGuard`).
public enum LivelyMoments {
    /// A night that ended longer ago than this is no longer "last night" (the morning sheet's own window).
    public static let freshHours = 14.0
    /// How long after a session the app still honours it.
    public static let workoutWindowHours = 6.0
    /// Shorter sessions are not honoured.
    public static let minimumWorkoutMinutes = 10.0
    /// A difference to the usual night smaller than this is not worth a sentence.
    public static let usualDeltaMinutes = 20
    /// The journal scale the morning answer is stored under.
    public static let sleepScale = "sleep_quality_felt"

    // MARK: - The morning talk

    public struct Night: Equatable, Sendable {
        public let end: Date
        public let asleepMinutes: Double
        public init(end: Date, asleepMinutes: Double) {
            self.end = end
            self.asleepMinutes = asleepMinutes
        }
    }

    public struct Morning: Equatable, Sendable {
        /// The day the night ended on, the day the answer is stored under.
        public let day: String
        public let asleepMinutes: Int
        /// Minutes more (positive) or fewer than the wearer's usual night, nil when within `usualDeltaMinutes` or
        /// when there are too few nights to know the usual.
        public let usualDelta: Int?
        /// 1 poorly, 2 okay, 3 well, once answered.
        public let answer: Int?
        /// Yesterday's answer, the thread from the day before.
        public let yesterdayAnswer: Int?
    }

    /// The morning moment, or nil. `previousAsleep` are the asleep minutes of the nights before this one.
    public static func morning(latest: Night?, previousAsleep: [Double], answer: Int?, yesterdayAnswer: Int?,
                               now: Date, calendar: Calendar = .current) -> Morning? {
        guard let night = latest, night.asleepMinutes > 0 else { return nil }
        let age = now.timeIntervalSince(night.end)
        guard age >= 0, age <= freshHours * 3_600, calendar.isDate(night.end, inSameDayAs: now) else { return nil }
        var delta: Int?
        let usable = previousAsleep.filter { $0 > 0 }
        if usable.count >= 7 {
            let sorted = usable.sorted()
            let median = sorted.count % 2 == 1 ? sorted[sorted.count / 2]
                : (sorted[sorted.count / 2 - 1] + sorted[sorted.count / 2]) / 2
            let d = Int((night.asleepMinutes - median).rounded())
            if abs(d) >= usualDeltaMinutes { delta = d }
        }
        return Morning(day: dayKey(night.end, calendar: calendar), asleepMinutes: Int(night.asleepMinutes.rounded()),
                       usualDelta: delta, answer: answer, yesterdayAnswer: yesterdayAnswer)
    }

    /// The three answers on the felt sleep scale (1...5): poorly 2, okay 3, well 4.
    public static func scale(forAnswer answer: Int) -> Int? {
        switch answer {
        case 1: return 2
        case 2: return 3
        case 3: return 4
        default: return nil
        }
    }

    /// A stored felt sleep scale back to the three answers.
    public static func answer(forScale scale: Int) -> Int {
        scale <= 2 ? 1 : scale == 3 ? 2 : 3
    }

    // MARK: - Honouring a workout

    public struct Session: Equatable, Sendable {
        public let start: Int
        public let end: Int
        public let sport: String
        public let strain: Double?
        public let distanceM: Double?
        public let avgHr: Int?
        public var minutes: Double { Double(end - start) / 60 }
        public init(start: Int, end: Int, sport: String, strain: Double? = nil, distanceM: Double? = nil,
                    avgHr: Int? = nil) {
            self.start = start
            self.end = end
            self.sport = sport
            self.strain = strain
            self.distanceM = distanceM
            self.avgHr = avgHr
        }
    }

    /// What makes a session special, in the order the app prefers to say it.
    public enum Highlight: Equatable, Sendable {
        /// The farthest session of its kind in 90 days, against `previous` earlier ones.
        case farthest(previous: Int, km: Double)
        /// The longest session of its kind in 90 days.
        case longest(previous: Int)
        /// The highest effort of all sessions in 30 days.
        case hardest(previous: Int)
        /// The heart averaged `bpm` beats lower than in `similar` sessions of the same kind and length.
        case calmer(bpm: Int, similar: Int)
        /// The `days`-th day in a row with a session.
        case daysInRow(Int)
    }

    public struct Workout: Equatable, Sendable {
        public let start: Int
        public let sport: String
        public let minutes: Int
        public let highlight: Highlight
        /// 1 easy, 2 right, 3 hard, once answered.
        public let feel: Int?
        public init(start: Int, sport: String, minutes: Int, highlight: Highlight, feel: Int?) {
            self.start = start
            self.sport = sport
            self.minutes = minutes
            self.highlight = highlight
            self.feel = feel
        }
    }

    /// The latest session, when it ended in the last `workoutWindowHours` and something about it is special; nil
    /// otherwise, so the app says nothing rather than a compliment it cannot back.
    public static func workout(sessions: [Session], feel: (Int) -> Int?, now: Date,
                               calendar: Calendar = .current) -> Workout? {
        let nowTs = Int(now.timeIntervalSince1970)
        guard let latest = sessions.filter({ $0.end <= nowTs }).max(by: { $0.end < $1.end }),
              Double(nowTs - latest.end) <= workoutWindowHours * 3_600,
              latest.minutes >= minimumWorkoutMinutes,
              let highlight = highlight(of: latest, among: sessions, calendar: calendar) else { return nil }
        return Workout(start: latest.start, sport: latest.sport, minutes: Int(latest.minutes.rounded()),
                       highlight: highlight, feel: feel(latest.start))
    }

    static func highlight(of s: Session, among all: [Session], calendar: Calendar) -> Highlight? {
        let before = all.filter { $0.end < s.end && $0.start != s.start }
        let sameKind = before.filter { $0.sport == s.sport && s.start - $0.start <= 90 * 86_400 }
        if let km = s.distanceM.map({ $0 / 1_000 }), km >= 1 {
            let distances = sameKind.compactMap(\.distanceM)
            if distances.count >= 3, distances.allSatisfy({ $0 < s.distanceM! }) {
                return .farthest(previous: distances.count, km: km)
            }
        }
        if sameKind.count >= 3, sameKind.allSatisfy({ $0.minutes < s.minutes }) {
            return .longest(previous: sameKind.count)
        }
        if let strain = s.strain {
            let month = before.filter { s.start - $0.start <= 30 * 86_400 }.compactMap(\.strain)
            if month.count >= 5, month.allSatisfy({ $0 < strain }) { return .hardest(previous: month.count) }
        }
        if let hr = s.avgHr {
            let similar = sameKind.filter { abs($0.minutes - s.minutes) <= 0.15 * s.minutes }.compactMap(\.avgHr)
            if similar.count >= 3 {
                let mean = Double(similar.reduce(0, +)) / Double(similar.count)
                let lower = Int((mean - Double(hr)).rounded())
                if lower >= 3 { return .calmer(bpm: lower, similar: similar.count) }
            }
        }
        let days = Set((before + [s]).map { dayKey(Date(timeIntervalSince1970: TimeInterval($0.end)), calendar: calendar) })
        var run = 0
        var cursor = Date(timeIntervalSince1970: TimeInterval(s.end))
        while days.contains(dayKey(cursor, calendar: calendar)) {
            run += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previous
        }
        return run >= 3 ? .daysInRow(run) : nil
    }

    /// Where a session's felt answer is kept: a store cursor per session start.
    public static func feelCursor(_ start: Int) -> String { "moment.feel.\(start)" }

    // MARK: - Reading

    public struct Facts: Equatable, Sendable {
        public let morning: Morning?
        public let workout: Workout?
    }

    /// Both moments as they stand now, read from the store.
    public static func read(reader: StoreReader, now: Date = Date(), calendar: Calendar = .current) async -> Facts {
        let store = reader.store
        let nowTs = Int(now.timeIntervalSince1970)
        let today = dayKey(now, calendar: calendar)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now).map { dayKey($0, calendar: calendar) } ?? today

        // The morning: the latest night's end, its asleep minutes from the wake day's row, the 14 nights before.
        let from = StoreReader.localDayKey(now.addingTimeInterval(-16 * 86_400))
        let to = StoreReader.localDayKey(now.addingTimeInterval(86_400))
        let days = StoreReader.mergeDaily(imported: await reader.unionDailyMetrics(from: from, to: to),
                                          computed: await reader.unionComputedDailyMetrics(from: from, to: to))
        let asleep = Dictionary(days.compactMap { d in d.totalSleepMin.map { (d.day, $0) } }, uniquingKeysWith: { a, _ in a })
        let sessions = await reader.allSleepSessions(from: nowTs - 2 * 86_400, to: nowTs + 3_600)
        let last = sessions.filter { $0.endTs - $0.effectiveStartTs >= 3 * 3_600 && $0.endTs <= nowTs }.max { $0.endTs < $1.endTs }
        let night = last.flatMap { s -> Night? in
            let end = Date(timeIntervalSince1970: TimeInterval(s.endTs))
            return asleep[dayKey(end, calendar: calendar)].map { Night(end: end, asleepMinutes: $0) }
        }
        let wakeDay = night.map { dayKey($0.end, calendar: calendar) }
        let previous = days.filter { d in wakeDay.map { d.day < $0 } ?? false }.suffix(14).compactMap(\.totalSleepMin)
        let morning = morning(latest: night, previousAsleep: Array(previous),
                              answer: await sleepAnswer(store: store, day: today),
                              yesterdayAnswer: await sleepAnswer(store: store, day: yesterday),
                              now: now, calendar: calendar)

        // The workout: the sessions of the last 90 days.
        let rows = await reader.rawWorkoutRows(from: nowTs - 91 * 86_400, to: nowTs + 3_600, dismissedDetectedSpans: [])
        let workoutSessions = rows.map { Session(start: $0.startTs, end: $0.endTs, sport: $0.sport, strain: $0.strain,
                                                 distanceM: $0.distanceM, avgHr: $0.avgHr) }
        var feels: [Int: Int] = [:]
        if let latest = workoutSessions.max(by: { $0.end < $1.end }),
           let value = try? await store.cursor(feelCursor(latest.start)) {
            feels[latest.start] = value
        }
        let workout = workout(sessions: workoutSessions, feel: { feels[$0] }, now: now, calendar: calendar)
        return Facts(morning: morning, workout: workout)
    }

    /// The wearer's sleep answer for a day: the felt sleep scale, else the older morning rating (1...3).
    static func sleepAnswer(store: WhoopStore, day: String) async -> Int? {
        let events = (try? await store.journalEvents(from: day, to: day, behaviourId: sleepScale)) ?? []
        if let scale = events.filter({ $0.answer }).compactMap(\.scale).last { return answer(forScale: scale) }
        let rows = (try? await store.journalEntries(deviceId: "noop-journal", from: day, to: day)) ?? []
        if let value = rows.first(where: { $0.question == "How did you sleep?" })?.numericValue {
            return min(3, max(1, Int(value.rounded())))
        }
        return nil
    }

    // MARK: - Answering

    /// Stores the morning answer (1...3) as the felt sleep scale under the day the night ended.
    public static func answerMorning(store: WhoopStore, day: String, answer: Int) async throws {
        guard let scale = scale(forAnswer: answer) else { return }
        try await JournalBook.answer(store: store, day: day, id: sleepScale, answer: true, scale: scale)
    }

    /// Stores how a session felt (1 easy, 2 right, 3 hard).
    public static func answerWorkout(store: WhoopStore, start: Int, feel: Int) async throws {
        guard (1...3).contains(feel) else { return }
        try await store.setCursor(feelCursor(start), feel)
    }

    static func dayKey(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    // MARK: - Saying it only once

    /// Never the same thing twice within `days` (owner plan: repeat protection). The log keeps what each kind said on
    /// each day; a candidate that reads almost like something said on another day of the window is not said again,
    /// and the next wording is tried instead. Without a free wording the moment stays silent.
    public enum RepeatGuard {
        public static let days = 21
        /// Two texts at least this alike (shared words over all words) count as the same thing.
        public static let sameness = 0.8
        public static let defaultsKey = "moments.shown"

        public struct Shown: Codable, Equatable, Sendable {
            public let day: String
            public let kind: String
            public let text: String
            public init(day: String, kind: String, text: String) {
                self.day = day
                self.kind = kind
                self.text = text
            }
        }

        public static func similarity(_ a: String, _ b: String) -> Double {
            let wa = words(a), wb = words(b)
            guard !wa.isEmpty || !wb.isEmpty else { return 1 }
            return Double(wa.intersection(wb).count) / Double(wa.union(wb).count)
        }

        static func words(_ s: String) -> Set<String> {
            Set(s.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init))
        }

        /// The first wording not said by this kind on another day of the window, or nil.
        public static func choose(_ variants: [String], kind: String, log: [Shown], today: String) -> String? {
            let earlier = log.filter { $0.kind == kind && $0.day != today && within($0.day, of: today) }
            if let same = log.first(where: { $0.kind == kind && $0.day == today }), variants.contains(same.text) {
                return same.text
            }
            return variants.first { v in !earlier.contains { similarity($0.text, v) >= sameness } }
        }

        /// The log with today's text for this kind, older entries than the window dropped.
        public static func logging(_ text: String, kind: String, into log: [Shown], today: String) -> [Shown] {
            log.filter { within($0.day, of: today) && !($0.kind == kind && $0.day == today) }
                + [Shown(day: today, kind: kind, text: text)]
        }

        static func within(_ day: String, of today: String) -> Bool {
            guard let a = date(day), let b = date(today) else { return false }
            let gap = Int((b.timeIntervalSince(a) / 86_400).rounded())
            return gap >= 0 && gap < days
        }

        static func date(_ key: String) -> Date? {
            let p = key.split(separator: "-").compactMap { Int($0) }
            guard p.count == 3 else { return nil }
            var utc = Calendar(identifier: .gregorian)
            utc.timeZone = TimeZone(identifier: "UTC")!
            return utc.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
        }

        public static func load(_ defaults: UserDefaults = .standard) -> [Shown] {
            guard let data = defaults.data(forKey: defaultsKey) else { return [] }
            return (try? JSONDecoder().decode([Shown].self, from: data)) ?? []
        }

        public static func save(_ log: [Shown], _ defaults: UserDefaults = .standard) {
            defaults.set(try? JSONEncoder().encode(log), forKey: defaultsKey)
        }
    }
}
