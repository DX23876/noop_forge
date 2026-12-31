import Foundation
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopProtocol
import WhoopStore

/// The active minutes of each day, the one count "enough?" and the Training Load scale share.
struct ActiveMinutesCount: Sendable, Equatable {
    struct Day: Sendable, Equatable {
        /// Read from a pulse, everyday minutes included.
        var measured = 0
        var everyday = 0
        /// Counted by duration and rating, where the pulse cannot speak.
        var rated = 0
        var total: Int { measured + rated }
    }

    var byDay: [String: Day] = [:]
    /// Days nobody measured and nothing was entered for. They are not zero.
    var unmeasured: Set<String> = []
}

/// What a day held in the gym: the working sets, and the minutes of sessions that carry no sets.
struct StrengthDayAmount: Sendable, Equatable {
    var sets = 0
    var minutesWithoutSets = 0
    var isStrengthDay: Bool { AmountScale.isStrengthDay(sets: sets, minutesWithoutSets: minutesWithoutSets) }
}

extension TrainingGuidanceReader {
    /// Each day from `from` through `today`. The strap's minutes come from the daily pass; the pulse of a strength
    /// session is taken out again, because lifting raises it without being endurance work and has its own scale. A
    /// session the pulse cannot speak for adds its rated minutes (Q8, Q21), one measured by another device its own
    /// trace. Every session is counted exactly once.
    static func activeMinutes(reader: StoreReader, from: String, options: Options, today: String,
                              sessions: [UnifiedTrainingSession], resolution: TrainingCardioLoadResolution,
                              ratings: [SessionRPEEntry], strengthWorkouts: [HevyWorkout], offset: Int,
                              days: [DailyMetric]) async -> ActiveMinutesCount {
        let stored = await reader.storedActiveMinutesByDay(fromDay: from, toDay: today)
        let restingValues = days.suffix(14).compactMap(\.restingHr).sorted()
        let resting = restingValues.isEmpty ? StrainScorer.defaultRestingHR : Double(restingValues[restingValues.count / 2])
        // The resting rate the daily pass counted each day's minutes against, so what is taken out is what went in.
        let restingByDay = await reader.storedEffortRestingHRByDay(fromDay: from, toDay: today)

        let ratingByStart = Dictionary(ratings.map { ($0.startTs, $0.rpe) }, uniquingKeysWith: { a, _ in a })
        let ratingById = Dictionary(ratings.compactMap { r in r.sessionId.map { ($0, r.rpe) } },
                                    uniquingKeysWith: { a, _ in a })
        // Minutes counted by a rating, minutes of a session measured by another trace than the strap's, and strap
        // minutes inside a swim that the rating replaces: each session's minutes are counted exactly once.
        var ratedByDay: [String: Int] = [:]
        var traceByDay: [String: Int] = [:]
        var replacedByDay: [String: Int] = [:]
        for s in sessions where s.kind != .strength && !resolution.duplicateSessionIds.contains(s.id) {
            let day = AnalyticsEngine.dayString(s.row.startTs, offsetSec: offset)
            guard day >= from, day <= today, s.row.endTs > s.row.startTs else { continue }
            let span = s.row.startTs..<s.row.endTs
            let load = resolution.loads[s.id]
            // A session the pricing budget left for later has its heart rate; it is measured, not unrated.
            let measured = load != nil || resolution.deferredSessionIds.contains(s.id)
            let swim = SessionRatingPolicy.family(forSport: s.row.sport) == .swimming
            if options.pulseUnreliable || !measured || swim {
                let minutes = max(0, (s.row.endTs - s.row.startTs) / 60)
                let rating = ratingById[s.id] ?? ratingByStart[s.row.startTs]
                let rated = ActiveMinutes.ratedMinutes(durationMinutes: minutes, rating: rating)
                ratedByDay[day, default: 0] += rated.moderate + 2 * rated.vigorous
                if swim && !options.pulseUnreliable {
                    replacedByDay[day, default: 0] += await strapMinutes(reader: reader, span: span, outside: [],
                                                                         resting: restingByDay[day] ?? resting,
                                                                         maxHR: options.maxHR)
                }
                continue
            }
            // Measured by another trace (an Apple Watch workout) while the strap was off: the daily pass, which reads
            // the strap alone, has none of these minutes, so they are counted from the session's own trace.
            guard let load, load.source != .noopBand else { continue }
            traceByDay[day, default: 0] += await otherDeviceMinutes(reader: reader, span: span, covered: load.coveredMinutes,
                                                                    resting: resting, maxHR: options.maxHR)
        }

        // Lifting: the strap's minutes inside strength sessions, except where a cardio session ran at the same time.
        // An "Other" beside a gym session is most likely the watch's record of that same session, and protects nothing.
        let cardioSpans = sessions.filter { [.endurance, .conditioning, .multisport].contains($0.kind) && $0.row.endTs > $0.row.startTs }
            .map { $0.row.startTs..<$0.row.endTs }
        for span in strengthSpans(sessions: sessions, strengthWorkouts: strengthWorkouts) {
            let day = AnalyticsEngine.dayString(span.lowerBound, offsetSec: offset)
            guard let entry = stored[day], day >= from, entry.sessionModerate + entry.sessionVigorous > 0 else { continue }
            replacedByDay[day, default: 0] += await strapMinutes(reader: reader, span: span,
                                                                 outside: cardioSpans.filter { $0.overlaps(span) },
                                                                 resting: restingByDay[day] ?? resting, maxHR: options.maxHR)
        }
        await SpanMinutes.shared.save()

        var out = ActiveMinutesCount()
        let entered = Set(ratedByDay.keys).union(traceByDay.keys)
        var cursor = from
        while cursor <= today {
            let minutes = stored[cursor] ?? ActiveMinutesDay()
            var day = ActiveMinutesCount.Day()
            if !options.pulseUnreliable {
                let inSessions = max(0, minutes.sessionModerate + 2 * minutes.sessionVigorous - (replacedByDay[cursor] ?? 0))
                day.everyday = minutes.everydayModerate + 2 * minutes.everydayVigorous
                day.measured = day.everyday + inSessions + (traceByDay[cursor] ?? 0)
                // Today is still running, and a day with an entry was not empty.
                if stored[cursor] == nil, !entered.contains(cursor), cursor < today { out.unmeasured.insert(cursor) }
            }
            day.rated = ratedByDay[cursor] ?? 0
            if day != ActiveMinutesCount.Day() { out.byDay[cursor] = day }
            cursor = WeeklyDigestEngine.addDays(cursor, 1)
        }
        return out
    }

    /// Each day's working sets, and the minutes of strength sessions nobody wrote sets down for.
    static func strengthAmounts(sessions: [UnifiedTrainingSession], strengthWorkouts: [HevyWorkout],
                                offset: Int) -> [String: StrengthDayAmount] {
        var out: [String: StrengthDayAmount] = [:]
        var withSets: [Range<Int>] = []
        for workout in strengthWorkouts {
            let sets = workout.exercises.reduce(0) { $0 + $1.workingSets.count }
            guard sets > 0 else { continue }
            out[AnalyticsEngine.dayString(workout.startTs, offsetSec: offset), default: StrengthDayAmount()].sets += sets
            withSets.append(workout.startTs..<max(workout.startTs + 1, workout.endTs))
        }
        for span in strengthSpans(sessions: sessions, strengthWorkouts: strengthWorkouts)
        where !withSets.contains(where: { $0.overlaps(span) }) {
            out[AnalyticsEngine.dayString(span.lowerBound, offsetSec: offset), default: StrengthDayAmount()]
                .minutesWithoutSets += span.count / 60
        }
        return out
    }

    /// The time spent lifting, overlapping records of one session joined.
    static func strengthSpans(sessions: [UnifiedTrainingSession], strengthWorkouts: [HevyWorkout]) -> [Range<Int>] {
        let all = (sessions.filter { $0.kind == .strength }.map { ($0.row.startTs, $0.row.endTs) }
            + strengthWorkouts.map { ($0.startTs, $0.endTs) }).filter { $0.1 > $0.0 }.sorted { $0 < $1 }
        var out: [Range<Int>] = []
        for (start, end) in all {
            if let last = out.last, start < last.upperBound {
                out[out.count - 1] = last.lowerBound..<max(last.upperBound, end)
            } else {
                out.append(start..<end)
            }
        }
        return out
    }

    /// The moderate-equivalent minutes the daily pass counted inside `span`, without those inside `outside`.
    /// Read from the strap's samples, which stay the same once a session is over, so they are read once.
    static func strapMinutes(reader: StoreReader, span: Range<Int>, outside: [Range<Int>], resting: Double,
                             maxHR: Double) async -> Int {
        let key = "\(strapIds(reader).joined(separator: ","))|\(span)|\(outside)|\(Int(resting))|\(Int(maxHR))"
        return await SpanMinutes.shared.minutes(key, end: span.upperBound, store: ObjectIdentifier(reader.store), settledAfterDays: 14) {
            let strap = await strapSamples(reader: reader, span: span)
            let m = ActiveMinutes.day(hr: strap.filter { s in !outside.contains { $0.contains(s.ts) } }, steps: [],
                                      sessions: [span], restingHR: resting, maxHR: maxHR)
            return (m.equivalentMinutes, !strap.isEmpty)
        }
    }

    /// The minutes of a session another device measured, from its own trace. None where the strap measured it too.
    static func otherDeviceMinutes(reader: StoreReader, span: Range<Int>, covered: Int, resting: Double, maxHR: Double) async -> Int {
        let key = "trace|\(strapIds(reader).joined(separator: ","))|\(span)|\(covered)|\(Int(resting))|\(Int(maxHR))"
        // A strap that lay in a drawer hands its history over for up to two weeks, and then this session is the strap's.
        return await SpanMinutes.shared.minutes(key, end: span.upperBound, store: ObjectIdentifier(reader.store), settledAfterDays: 14) {
            let strap = await strapSamples(reader: reader, span: span)
            guard strap.count < (span.count / 4) else { return (0, true) }
            let trace = await reader.hrSamples(from: span.lowerBound, to: span.upperBound, limit: Int.max)
            guard !trace.isEmpty else { return (0, false) }
            let m = ActiveMinutes.day(hr: trace, steps: [], sessions: [span], restingHR: resting, maxHR: maxHR)
            guard m.equivalentMinutes == 0, maxHR > resting + 10 else { return (m.equivalentMinutes, true) }
            // A sparse trace (a sample every few seconds is not enough per minute): its average speaks for it.
            let average = Double(trace.map(\.bpm).reduce(0, +)) / Double(trace.count)
            let share = (average - resting) / (maxHR - resting)
            if share >= ActiveMinutes.vigorousReserve { return (2 * covered, true) }
            return (share >= ActiveMinutes.moderateReserve ? covered : 0, true)
        }
    }
}

/// The minutes inside finished sessions, kept between launches: reading them anew means loading every heartbeat of
/// months of training. A value is only ever a shortcut and is worked out again when it is missing.
actor SpanMinutes {
    static let shared = SpanMinutes()
    /// With the recipe's version: a changed count of the active minutes must not be paired with sums of the one before.
    static let key = "training.spanMinutes.\(AnalysisRecipe.currentVersion)", limit = 600
    /// An answer that may still change: a span without samples, or one whose samples can still arrive.
    private struct Passing { let value: Int; let store: ObjectIdentifier; let until: Date }
    private static let passingSeconds = 600.0
    private var passing: [String: Passing] = [:]
    private var values: [String: Int]?
    private var changed = false

    /// The minutes for `key`, worked out once. What was read from samples long since complete is kept; the rest of a
    /// session older than two days answers for ten minutes, so a page opened again does not ask for every session anew.
    func minutes(_ key: String, end: Int, store: ObjectIdentifier, settledAfterDays: Int,
                 _ work: @Sendable () async -> (value: Int, read: Bool)) async -> Int {
        let now = Date(), age = Int(now.timeIntervalSince1970) - end
        if let known = load()[key] { return known }
        if let entry = passing[key], entry.store == store, entry.until > now { return entry.value }
        let (value, read) = await work()
        if read, age > settledAfterDays * 86_400 {
            passing[key] = nil
            keep(value, key)
        } else if age > 2 * 86_400 {
            if passing.count >= Self.limit { passing.removeAll() }
            passing[key] = Passing(value: value, store: store, until: now.addingTimeInterval(Self.passingSeconds))
        }
        return value
    }

    /// For a test, which must not be answered from what an earlier run left on this machine.
    func forget() {
        UserDefaults.standard.removeObject(forKey: Self.key)
        values = nil
        passing = [:]
        changed = false
    }

    private func load() -> [String: Int] {
        if let values { return values }
        let read = UserDefaults.standard.dictionary(forKey: Self.key) as? [String: Int] ?? [:]
        values = read
        return read
    }

    private func keep(_ value: Int, _ key: String) {
        var all = load()
        if all.count >= Self.limit { all.removeAll() }
        all[key] = value
        values = all
        changed = true
    }

    func save() {
        guard changed, let values else { return }
        UserDefaults.standard.set(values, forKey: Self.key)
        changed = false
    }
}
