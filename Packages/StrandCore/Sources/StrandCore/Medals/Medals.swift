import Foundation
import StrandAnalytics
import StrandTraining
import WhoopStore

/// The training a medal or a quest is worked out from, already reduced to what the rules read.
public struct TrainingFacts: Equatable, Sendable {
    public struct Session: Equatable, Sendable {
        public let id: String
        /// The day it started on, on the clock of the place the caller passed.
        public let day: String
        public let startTs: Int
        public let sport: String
        public let kind: TrainingActivityKind
        public let minutes: Double
        public let distanceKm: Double?

        public init(id: String, day: String, startTs: Int, sport: String, kind: TrainingActivityKind, minutes: Double,
                    distanceKm: Double? = nil) {
            self.id = id; self.day = day; self.startTs = startTs; self.sport = sport; self.kind = kind
            self.minutes = minutes; self.distanceKm = distanceKm
        }
    }

    /// One exercise of one strength session: its heaviest working set and how many working sets it had.
    public struct Lift: Equatable, Sendable {
        public let workoutId: String
        public let day: String
        public let startTs: Int
        /// The exercise whatever app it was logged in (`ExerciseIdentity`), and its name as logged.
        public let exerciseKey: String
        public let title: String
        public let weightKg: Double?
        public let reps: Int?
        public let sets: Int
        /// Weight times repetitions over the working sets; nil without a set that has both.
        public let volumeKg: Double?

        public init(workoutId: String, day: String, startTs: Int, exerciseKey: String, title: String, weightKg: Double?,
                    reps: Int?, sets: Int, volumeKg: Double? = nil) {
            self.workoutId = workoutId; self.day = day; self.startTs = startTs; self.exerciseKey = exerciseKey
            self.title = title; self.weightKg = weightKg; self.reps = reps; self.sets = sets; self.volumeKg = volumeKg
        }
    }

    /// A goal the wearer closed as reached.
    public struct Goal: Equatable, Sendable {
        public let id: String
        public let title: String
        public let day: String
        public let target: Double?
        public let unit: String?

        public init(id: String, title: String, day: String, target: Double? = nil, unit: String? = nil) {
            self.id = id; self.title = title; self.day = day; self.target = target; self.unit = unit
        }
    }

    public var sessions: [Session]
    public var lifts: [Lift]
    public var goals: [Goal]

    public init(sessions: [Session] = [], lifts: [Lift] = [], goals: [Goal] = []) {
        self.sessions = sessions; self.lifts = lifts; self.goals = goals
    }

    /// The first day of the week `day` lies in. `firstWeekday` is 1 for Sunday to 7 for Saturday.
    static func weekStart(_ day: String, firstWeekday: Int) -> String {
        WallClock.weekday(day).map { WallClock.shift(day, by: -(($0 - firstWeekday + 7) % 7)) } ?? day
    }
}

/// Medals for records, reached goals and weeks of training (round B, 2026-12-26). Worked out from the stored training
/// every time and written down once with a date (`reconcile`), so deleting the workout behind one takes it back. No daily
/// streak, nothing random, no coins: every count is a total, so a rest day or a year off never costs anything.
public enum Medals {
    public enum Group: String, Codable, Sendable, CaseIterable { case records, goals, weeks }

    public enum Kind: String, Codable, Sendable, CaseIterable {
        /// A heavier working set than ever before in one exercise. `value` kilograms, with `reps`.
        case weight
        /// A longer distance than ever before in one sport. `value` kilometres.
        case distance
        /// Several records together. `value` how many.
        case recordCount
        /// Weeks with at least two days of training, and with at least two days of strength training. `value` weeks.
        case trainingWeeks, strengthWeeks
        /// A goal the wearer reached. `value` its target, `unit` the goal's own.
        case goal
    }

    /// What a screen needs of one medal.
    public struct Medal: Equatable, Codable, Sendable, Identifiable {
        /// "record.weight.<exercise>", "record.distance.<sport>", "records.10", "weeks.training.25",
        /// "weeks.strength.10", "goal.<goal id>".
        public let id: String
        public let group: Group
        public let kind: Kind
        /// The exercise, the sport as stored or the goal's title; nil for counts.
        public let subject: String?
        public let value: Double?
        /// "kg", "km", "records", "weeks" or the goal's unit.
        public let unit: String?
        public let reps: Int?
        /// The best before the latest rise, for a record.
        public let before: Double?
        /// How often this record rose so far.
        public let times: Int?
        /// The day the medal is dated to, and what earned it. The record itself may have risen since: `latestDay`.
        public var earnedDay: String
        public var evidenceId: String
        public let latestDay: String?
        /// Awarded and not shown yet.
        public var isNew: Bool = false
    }

    /// The next count that has a medal, without a date and without a deadline.
    public struct Ahead: Equatable, Codable, Sendable {
        public let id: String
        public let group: Group
        public let kind: Kind
        public let have: Int
        public let need: Int
    }

    /// A medal with everything that can stand for it. While one of these exists the awarded date holds.
    struct Earned: Equatable {
        var medal: Medal
        /// Evidence id and day, oldest first; the first one dates the medal.
        let evidence: [(id: String, day: String)]
        static func == (a: Earned, b: Earned) -> Bool { a.medal == b.medal && a.evidence.map(\.id) == b.evidence.map(\.id) }
    }

    /// Earlier sessions with an exercise or a sport before a best counts as a record: the first ones only find the level.
    public static let sessionsBeforeRecord = 3
    /// The same plate stored by two sources differs by what they round: 45.359 and 45.36 kg are both 100 lb. The smallest
    /// real step (half a pound on 300 kg) is over it.
    static let weightMargin = 1.0005
    /// A distance has to be this much longer, since a watch or phone measures the same loop a little differently each time.
    static let distanceMargin = 1.01
    /// Days with training that make a week of training, and with strength training a week of strength training (the
    /// WHO asks for two days).
    public static let daysPerWeek = 2
    static let shortestSessionMinutes = 10.0
    public static let recordCounts = [5, 10, 25, 50, 100, 250]
    public static let weekCounts = [1, 4, 10, 25, 52, 104, 156, 208, 260, 520]
    /// A medal dated further back than this is awarded without a word: the first look at years of history, or an import.
    static let announceDays = 7

    // MARK: - What is earned

    /// One rise of a record: a workout that beat everything before it.
    public struct Rise: Equatable, Sendable {
        /// The medal it belongs to, "record.weight.<exercise>" or "record.distance.<sport>".
        public let id: String
        public let kind: Kind
        public let workoutId: String
        public let day: String
        public let startTs: Int
        /// The exercise or the sport as stored.
        public let title: String
        public let value: Double
        public let unit: String
        public let reps: Int?
        public let before: Double
    }

    /// Every rise of every record, oldest first.
    public static func rises(_ facts: TrainingFacts) -> [Rise] {
        var out: [Rise] = []

        struct Point { let id: String, day: String, ts: Int, title: String, value: Double, reps: Int? }
        func record(_ points: [Point], id: String, kind: Kind, unit: String, margin: Double) {
            var best = 0.0, seen = Set<String>()
            for p in points.sorted(by: { ($0.ts, $0.id) < ($1.ts, $1.id) }) where p.value > 0 {
                if seen.count >= sessionsBeforeRecord, !seen.contains(p.id), p.value > best * margin {
                    out.append(Rise(id: id, kind: kind, workoutId: p.id, day: p.day, startTs: p.ts, title: p.title, value: p.value,
                                    unit: unit, reps: p.reps, before: best))
                }
                seen.insert(p.id)
                best = max(best, p.value)
            }
        }
        // One point per exercise and workout: an exercise can stand in a workout twice.
        for (key, lifts) in Dictionary(grouping: facts.lifts, by: \.exerciseKey) {
            let points = Dictionary(grouping: lifts.filter { ($0.weightKg ?? 0) > 0 }, by: \.workoutId).values.compactMap { same in
                same.max { ($0.weightKg ?? 0, $0.reps ?? 0) < ($1.weightKg ?? 0, $1.reps ?? 0) }.map {
                    Point(id: $0.workoutId, day: $0.day, ts: $0.startTs, title: $0.title, value: $0.weightKg ?? 0, reps: $0.reps)
                }
            }
            record(points, id: "record.weight.\(key)", kind: .weight, unit: "kg", margin: weightMargin)
        }
        for (key, sessions) in Dictionary(grouping: facts.sessions.filter { $0.kind == .endurance }, by: { sportKey($0.sport) }) {
            record(sessions.compactMap { s in
                s.distanceKm.map { Point(id: s.id, day: s.day, ts: s.startTs, title: s.sport, value: $0, reps: nil) }
            }, id: "record.distance.\(key)", kind: .distance, unit: "km", margin: distanceMargin)
        }
        // The key as the counts of records have always sorted it, so equal moments keep their order.
        func key(_ r: Rise) -> (Int, String) { (r.startTs, "\(r.id)@\(r.workoutId)") }
        return out.sorted { key($0) < key($1) }
    }

    static func earned(_ facts: TrainingFacts) -> [Earned] {
        let rises = rises(facts)
        var out: [Earned] = Dictionary(grouping: rises, by: \.id).values.map { up in
            let first = up[0], last = up[up.count - 1]
            return Earned(medal: Medal(id: first.id, group: .records, kind: first.kind, subject: last.title, value: last.value,
                                       unit: last.unit, reps: last.reps, before: last.before, times: up.count,
                                       earnedDay: first.day, evidenceId: first.workoutId, latestDay: last.day),
                          evidence: up.map { ($0.workoutId, $0.day) })
        }
        out += counted(rises.map { ("\($0.id)@\($0.workoutId)", $0.day) }, steps: recordCounts, prefix: "records", group: .records,
                       kind: .recordCount, unit: "records")

        for (prefix, kind, days) in weekSeries(facts) {
            out += counted(trainingWeeks(days), steps: weekCounts, prefix: prefix, group: .weeks, kind: kind, unit: "weeks")
        }
        for g in facts.goals {
            out.append(Earned(medal: Medal(id: "goal.\(g.id)", group: .goals, kind: .goal, subject: g.title, value: g.target,
                                           unit: g.unit, reps: nil, before: nil, times: nil, earnedDay: g.day,
                                           evidenceId: g.id, latestDay: nil), evidence: [(g.id, g.day)]))
        }
        return out.sorted { ($1.medal.earnedDay, $0.medal.id) < ($0.medal.earnedDay, $1.medal.id) }
    }

    /// The next count of each series.
    public static func ahead(_ facts: TrainingFacts) -> [Ahead] {
        weekSeries(facts).compactMap { prefix, kind, days in
            let have = trainingWeeks(days).count
            return weekCounts.first { $0 > have }.map {
                Ahead(id: "\(prefix).\($0)", group: .weeks, kind: kind, have: have, need: $0)
            }
        }
    }

    private static func weekSeries(_ facts: TrainingFacts) -> [(String, Kind, Set<String>)] {
        [("weeks.training", .trainingWeeks, trainingDays(facts)), ("weeks.strength", .strengthWeeks, trainingDays(facts, strengthOnly: true))]
    }

    /// The days with training of at least ten minutes, or with a strength session logged set by set, whether or not that
    /// also stands among the sessions.
    public static func trainingDays(_ facts: TrainingFacts, strengthOnly: Bool = false) -> Set<String> {
        Set(facts.sessions.filter { $0.minutes >= shortestSessionMinutes && (!strengthOnly || $0.kind == .strength) }.map(\.day)
            + facts.lifts.filter { $0.sets > 0 }.map(\.day))
    }

    /// The Mondays of the weeks of training, each with the day that completed it, oldest first.
    public static func weeksOfTraining(_ facts: TrainingFacts) -> [(monday: String, day: String)] {
        trainingWeeks(trainingDays(facts)).map { (String($0.id.dropFirst("week.".count)), $0.day) }
    }

    /// The weeks with enough days, oldest first, each known by its Monday and dated to the day that completed it. Always
    /// Monday to Sunday, so changing the week start in the settings takes no medal back.
    private static func trainingWeeks(_ days: Set<String>) -> [(id: String, day: String)] {
        Dictionary(grouping: days) { TrainingFacts.weekStart($0, firstWeekday: 2) }
            .compactMap { monday, days in days.count >= daysPerWeek ? ("week.\(monday)", days.sorted()[daysPerWeek - 1]) : nil }
            .sorted { $0.1 < $1.1 }
    }

    private static func counted(_ things: [(id: String, day: String)], steps: [Int], prefix: String, group: Group, kind: Kind,
                                unit: String) -> [Earned] {
        steps.filter { $0 <= things.count }.map { n in
            let last = Array(things[(n - 1)...])
            return Earned(medal: Medal(id: "\(prefix).\(n)", group: group, kind: kind, subject: nil, value: Double(n), unit: unit,
                                       reps: nil, before: nil, times: nil, earnedDay: last[0].day, evidenceId: last[0].id,
                                       latestDay: nil), evidence: last)
        }
    }

    static func sportKey(_ sport: String) -> String {
        sport.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    // MARK: - Awarding

    public struct Change: Equatable, Sendable {
        /// Every medal as it stands now, newest first.
        public var medals: [Medal]
        /// Rows to write and ids to take out. Nothing tells the wearer about the latter.
        public var write: [MedalRow]
        public var remove: [String]
    }

    /// Puts what is earned beside what was awarded. A medal keeps its date while what earned it is still there, also
    /// when an import adds older training. When that is gone but the medal still stands on something else, it is dated to that,
    /// without being announced again. With `quiet` (`TrainingSafety.Constraints.noCelebrations`) nothing is new.
    public static func reconcile(_ facts: TrainingFacts, awarded: [MedalRow], today: String, now: Int, quiet: Bool) -> Change {
        let stored = Dictionary(awarded.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var change = Change(medals: [], write: [], remove: [])
        for item in earned(facts) {
            var medal = item.medal
            let row = settled(id: medal.id, group: medal.group.rawValue, evidence: item.evidence, stored: stored[medal.id], today: today,
                          now: now, quiet: quiet)
            if row != stored[medal.id] { change.write.append(row) }
            (medal.earnedDay, medal.evidenceId, medal.isNew) = (row.earnedDay, row.evidenceId, row.seenTs == nil)
            change.medals.append(medal)
        }
        let standing = Set(change.medals.map(\.id))
        // The growing series keep their own medals in the same table (`MedalSeries`).
        change.remove = awarded.map(\.id).filter { !standing.contains($0) && !$0.hasPrefix(MedalSeries.idPrefix) }
        change.medals.sort { ($1.earnedDay, $0.id) < ($0.earnedDay, $1.id) }
        return change
    }

    /// The row of one medal that is earned: the awarded one while its evidence is still there, dated to the next evidence when it is
    /// not, or a new one. `evidence` oldest first, never empty.
    static func settled(id: String, group: String, evidence: [(id: String, day: String)], stored: MedalRow?, today: String, now: Int,
                    quiet: Bool) -> MedalRow {
        let first = evidence[0]
        guard var row = stored else {
            return MedalRow(id: id, groupName: group, earnedDay: first.day, evidenceId: first.id, awardedTs: now,
                            seenTs: quiet || first.day < WallClock.shift(today, by: -announceDays) ? now : nil)
        }
        if !evidence.contains(where: { $0.id == row.evidenceId }) { (row.earnedDay, row.evidenceId) = (first.day, first.id) }
        if quiet, row.seenTs == nil { row.seenTs = now }
        return row
    }

    /// Works the medals out, writes what changed and returns them. `goals` come from the goal store of the app; a throw
    /// means the training could not be read, and then nothing is taken back.
    public static func sync(reader: StoreReader, goals: [TrainingFacts.Goal], dismissedDetectedSpans: [String], now: Int,
                            timeZone: TimeZone, quiet: Bool) async throws -> (medals: [Medal], ahead: [Ahead]) {
        let store = reader.store
        var facts = try await TrainingFacts.read(reader: reader, from: now - TrainingHistoryWindow.allDays * 86_400, now: now,
                                                 timeZone: timeZone, dismissedDetectedSpans: dismissedDetectedSpans)
        facts.goals = goals
        let today = WallClock.reading(now, timeZone: timeZone).day
        let change = reconcile(facts, awarded: try await store.medals(), today: today, now: now, quiet: quiet)
        try await store.saveMedals(change.write, removing: change.remove)
        return (change.medals, ahead(facts))
    }
}

extension TrainingFacts {
    /// The fused sessions and the strength logs from `from` until `now`. Throws when the store cannot be read, because an
    /// empty answer would look like deleted training.
    public static func read(reader: StoreReader, from: Int, now: Int, timeZone: TimeZone,
                            dismissedDetectedSpans: [String]) async throws -> TrainingFacts {
        _ = try await reader.store.strengthWorkouts(from: from, to: now, limit: 1)
        _ = try await reader.store.nativeWorkouts(from: from, to: now, limit: 1)
        let sessions = await TrainingSessionResolver.read(reader: reader, from: from, to: now,
                                                          dismissedDetectedSpans: dismissedDetectedSpans).sessions
        return make(sessions, await AthleteModelPass.strengthLogs(store: reader.store, from: from, to: now), timeZone: timeZone)
    }

    static func make(_ sessions: [UnifiedTrainingSession], _ logs: AthleteModelPass.StrengthLogs, timeZone: TimeZone) -> TrainingFacts {
        func day(_ ts: Int) -> String { WallClock.reading(ts, timeZone: timeZone).day }
        return TrainingFacts(
            sessions: sessions.map { s in
                Session(id: s.id, day: day(s.row.startTs), startTs: s.row.startTs, sport: s.row.sport, kind: s.kind,
                        minutes: (s.row.durationS ?? Double(s.row.endTs - s.row.startTs)) / 60,
                        distanceKm: s.row.distanceM.map { $0 / 1000 })
            },
            lifts: logs.workouts.flatMap { w in
                w.exercises.compactMap { e -> Lift? in
                    let sets = e.workingSets
                    guard !sets.isEmpty else { return nil }
                    let template = e.templateId.flatMap { logs.templates[$0] }
                    let source = TrainingRecordSource(rawValue: w.source.rawValue) ?? .imported
                    let weighed = sets.filter { ($0.weightKg ?? 0) > 0 && ($0.reps ?? 0) > 0 }
                    let best = weighed
                        .max { ($0.weightKg ?? 0, $0.reps ?? 0) < ($1.weightKg ?? 0, $1.reps ?? 0) }
                    return Lift(workoutId: w.id, day: day(w.startTs), startTs: w.startTs,
                                exerciseKey: AthleteModelPass.identity(e, source: source, template: template, logs: logs).key,
                                title: template?.title ?? e.title, weightKg: best?.weightKg, reps: best?.reps, sets: sets.count,
                                volumeKg: weighed.isEmpty ? nil : weighed.reduce(0) { $0 + ($1.weightKg ?? 0) * Double($1.reps ?? 0) })
                }
            })
    }
}
