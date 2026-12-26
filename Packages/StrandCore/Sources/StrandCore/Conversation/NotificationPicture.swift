// i18n: data (catalogue phrases; English and German stand in docs/fork/handoff/core-sharing-and-voice-strings.md until the catalogue has them)
import Foundation
import StrandAnalytics
import StrandTraining
import WhoopStore

// NotificationPicture.swift: what a small picture beside a notification holds, as plain drawing data for both phones.
//
// Two pictures. The night, beside the voice that speaks about the night in the morning (`NotificationVoice.morningReport` or the letter).
// The week, beside the weekly review (`WeekRecapRule`). A picture never makes a notification of its own: whether anything is sent, and
// when, stays with the voices and the ledger. One picture a morning at most; on the first day of the week the week has it.
//
// A picture is seen on a locked screen, by others too. It holds sleep, and training as minutes and kinds of sport, nothing else: no pulse
// and no clock time, no place, no weight, nothing about the cycle, the sober counter, medication or an illness. With the app's privacy
// lock on there is no picture.
//
// Analysis migration required: no. Computed when read; the store keeps only the day a picture was last shown.

public enum NotificationPicture {
    /// Why there is no picture. The words of the notification go out without it.
    public enum Nothing: String, Codable, CaseIterable, Error, Sendable {
        case privacyLock
        /// This voice is not about the night.
        case otherVoice
        /// This morning had its picture.
        case alreadyShown
        /// The week has the picture today.
        case weekToday
        /// No night that ended today.
        case noNight
        /// So short that it was a nap, or most of the night is missing.
        case tooShort
        /// Hours are known and phases are not: there is nothing to draw that the words do not say.
        case noPhases
        /// The weekly review itself has nothing to say, or is not due today.
        case noReview
    }

    // MARK: The night

    public enum Phase: String, Codable, CaseIterable, Sendable {
        case awake, rem, light, deep
        /// The row it is drawn in, 0 on top.
        public var row: Int { Self.allCases.firstIndex(of: self)! }
        init?(stage: String) { self.init(rawValue: stage == "wake" ? "awake" : stage) }
    }

    /// One stretch, as shares of the time in bed (0 to 1). Where nothing was recorded there is no stretch.
    public struct Piece: Codable, Equatable, Sendable {
        public var phase: Phase, from: Double, to: Double
    }

    public struct Night: Codable, Equatable, Sendable {
        public var day: String
        public var pieces: [Piece]
        public var asleepMinutes: Int
        /// The wearer's usual night, for a mark beside the length; nil while there are too few.
        public var usualMinutes: Int?
    }

    static let leastAsleepMinutes = 120.0
    /// A stretch narrower than this is a hairline nobody sees at the size of a stamp.
    static let leastShare = 1.0 / 150

    public static func night(_ main: SleepNight.Main?, day: String, usualMinutes: Double?) -> Result<Night, Nothing> {
        guard let main, main.wake > main.onset else { return .failure(.noNight) }
        guard main.minutes.asleep >= leastAsleepMinutes else { return .failure(.tooShort) }
        let span = Double(main.wake - main.onset)
        var pieces: [Piece] = []
        for i in main.intervals.sorted(by: { ($0.start, $0.end) < ($1.start, $1.end) }) {
            guard let phase = Phase(stage: i.stage) else { continue }
            let from = max(i.start / span, pieces.last?.to ?? 0, 0), to = min(1, i.end / span)
            guard to > from else { continue }
            if let last = pieces.last, from - last.to < leastShare, last.phase == phase || to - from < leastShare { pieces[pieces.count - 1].to = to } else {
                pieces.append(Piece(phase: phase, from: from, to: to))
            }
        }
        // One hairline at the very start is left over at most.
        pieces.removeAll { $0.to - $0.from < leastShare }
        guard Set(pieces.map(\.phase)).subtracting([.awake]).count > 1 else { return .failure(.noPhases) }
        return .success(Night(day: day, pieces: pieces, asleepMinutes: Int(main.minutes.asleep.rounded()), usualMinutes: usualMinutes.map { Int($0.rounded()) }))
    }

    // MARK: The week

    public struct WeekDay: Codable, Equatable, Sendable {
        public var day: String
        /// nil when the night is not known: leave the place empty, never a bar of zero.
        public var asleepMinutes: Int?
        public var trainingMinutes: Int
        /// The kinds of sport of the day, the longest first. None is a rest day: draw it as one, not as a hole.
        public var families: [PlannedDay.Family]
        /// Heights from 0 to 1, against the longest of the week and never less than eight hours or one hour.
        public var asleepShare: Double?, trainingShare: Double
    }

    public struct Week: Codable, Equatable, Sendable {
        public var weekStart: String
        public var days: [WeekDay]
        public var sessions: Int, trainingMinutes: Int
        /// The average the review itself says, so that picture and words agree.
        public var asleepMinutes: Int?
    }

    public struct Session: Equatable, Sendable {
        public var day: String, minutes: Double, family: PlannedDay.Family
        public init(day: String, minutes: Double, family: PlannedDay.Family) { self.day = day; self.minutes = minutes; self.family = family }
    }

    public static func week(_ finding: WeekRecapRule.Finding?, nights: [WeekRecapRule.Day], sessions: [Session]) -> Result<Week, Nothing> {
        guard let finding else { return .failure(.noReview) }
        let keys = (0..<7).map { StudioDay.add(finding.weekStart, $0) }
        let mine = sessions.filter { keys.contains($0.day) }
        var days = keys.map { key -> WeekDay in
            var minutes: [PlannedDay.Family: Double] = [:]
            for s in mine where s.day == key { minutes[s.family, default: 0] += s.minutes }
            let order = minutes.sorted { ($0.value, $1.key.rawValue) > ($1.value, $0.key.rawValue) }
            return WeekDay(day: key, asleepMinutes: nights.first { $0.day == key }?.sleepMin.flatMap { $0 > 0 ? Int($0.rounded()) : nil },
                           trainingMinutes: Int(minutes.values.reduce(0, +).rounded()), families: order.map(\.key), asleepShare: nil, trainingShare: 0)
        }
        let longNight = Double(max(480, days.compactMap(\.asleepMinutes).max() ?? 0)), longDay = Double(max(60, days.map(\.trainingMinutes).max() ?? 0))
        for i in days.indices {
            days[i].asleepShare = days[i].asleepMinutes.map { Double($0) / longNight }
            days[i].trainingShare = Double(days[i].trainingMinutes) / longDay
        }
        return .success(Week(weekStart: finding.weekStart, days: days, sessions: mine.count, trainingMinutes: Int(mine.reduce(0) { $0 + $1.minutes }.rounded()),
                             asleepMinutes: finding.numbers["sleepMin"].map { Int($0) }))
    }

    // MARK: Reading

    /// The day a picture was last shown, as a number of days (`cursors`).
    static let shownCursor = "notification.picture.day"

    /// Asked right before the voice posts.
    /// - Parameter weekNotifies: the weekly review goes out as a notification (`WeekRecapRule.notifyKey`).
    public static func morning(for voice: NotificationVoice, reader: StoreReader, now: Int, calendar: Calendar, privacyLock: Bool, weekNotifies: Bool) async throws -> Result<Night, Nothing> {
        if privacyLock { return .failure(.privacyLock) }
        guard voice.profile.moment == .morning, voice.profile.topic == "night" else { return .failure(.otherVoice) }
        let today = WallClock.reading(now, timeZone: calendar.timeZone).day
        if try await shown(on: today, store: reader.store) { return .failure(.alreadyShown) }
        if weekNotifies, await finding(reader: reader, today: today, firstWeekday: calendar.firstWeekday).0 != nil { return .failure(.weekToday) }
        let offset = calendar.timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: TimeInterval(now)))
        let habitual = await reader.habitualMidsleepSec(from: now - 4_000 * 86_400, to: now + 86_400, offsetSec: offset)
        let blocks = await reader.allSleepSessions(from: now - 2 * 86_400, to: now + 3_600).filter { $0.endTs <= now }
        let main = SleepNight.days(blocks, calendar: calendar).compactMap { SleepNight.main($0, offsetSec: offset, habitualMidsleepSec: habitual) }
            .filter { WallClock.reading($0.wake, timeZone: calendar.timeZone).day == today }.max { $0.wake < $1.wake }
        let rows = await reader.dailyRows(from: StudioDay.add(today, -(NightSummaryFacts.typicalNights + 30)), to: today)
        return night(main, day: today, usualMinutes: NightSummaryFacts.typicalAsleepMin(rows))
    }

    public static func week(reader: StoreReader, now: Int, calendar: Calendar, privacyLock: Bool, dismissedDetectedSpans: [String]) async throws -> Result<Week, Nothing> {
        if privacyLock { return .failure(.privacyLock) }
        let today = WallClock.reading(now, timeZone: calendar.timeZone).day
        if try await shown(on: today, store: reader.store) { return .failure(.alreadyShown) }
        let (found, nights) = await finding(reader: reader, today: today, firstWeekday: calendar.firstWeekday)
        guard let found else { return .failure(.noReview) }
        let rows = await TrainingSessionResolver.read(reader: reader, from: now - 9 * 86_400, to: now, dismissedDetectedSpans: dismissedDetectedSpans).countableRows
        return week(found, nights: nights, sessions: rows.map {
            Session(day: WallClock.reading($0.startTs, timeZone: calendar.timeZone).day, minutes: ($0.durationS ?? Double($0.endTs - $0.startTs)) / 60, family: SessionMeasures.family($0))
        })
    }

    /// The phone showed the picture it was given.
    public static func markShown(store: WhoopStore, now: Int, timeZone: TimeZone) async throws {
        if let n = number(WallClock.reading(now, timeZone: timeZone).day) { try await store.setCursor(shownCursor, n) }
    }

    private static func number(_ day: String) -> Int? { StudioDay.days(from: "1970-01-01", to: day) }

    private static func shown(on day: String, store: WhoopStore) async throws -> Bool { try await store.cursor(shownCursor) == number(day) }

    private static func finding(reader: StoreReader, today: String, firstWeekday: Int) async -> (WeekRecapRule.Finding?, [WeekRecapRule.Day]) {
        let from = StudioDay.add(today, -15)
        let days = StoreReader.mergeDaily(imported: await reader.unionDailyMetrics(from: from, to: today), computed: await reader.unionComputedDailyMetrics(from: from, to: today))
            .map { WeekRecapRule.Day(day: $0.day, sleepMin: $0.totalSleepMin, charge: $0.recovery, steps: $0.steps.map(Double.init)) }
        return (WeekRecapRule.evaluate(days, today: today, firstWeekday: firstWeekday), days)
    }
}

/// What a screen reader says for the pictures, and the words when the privacy lock is on.
public enum NotificationPictureText {
    public static let lockedNight = CatalogPhrase("picture.locked.night", "Your night is ready in the app")
    public static let lockedWeek = CatalogPhrase("picture.locked.week", "Your week is ready in the app")
    public static func night(_ n: NotificationPicture.Night) -> CatalogPhrase {
        CatalogPhrase("picture.night", "Your night in phases: %lld h %lld min of sleep", [.int(n.asleepMinutes / 60), .int(n.asleepMinutes % 60)])
    }
    public static func week(_ w: NotificationPicture.Week) -> CatalogPhrase {
        CatalogPhrase("picture.week", "Your week, day by day: sleep, and %lld min of training", [.int(w.trainingMinutes)])
    }
}
