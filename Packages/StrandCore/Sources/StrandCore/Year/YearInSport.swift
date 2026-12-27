import Foundation
import StrandAnalytics
import StrandTraining
import WhoopStore

// YearInSport.swift: a calendar year of training as chapters a page can draw as pictures, for both phones.
//
// Nothing here has a rule of its own for a number. Each one comes from the function another page already shows it with:
//
//   time, strongest month   `YearReview.training`, the year letter
//   distance                the rows `CardioSession` counts, as the cardio page
//   climb                   `WorkoutElevationRow.resolve`, as the workout page
//   days, weeks             `Medals.trainingDays`, `Medals.weeksOfTraining`
//   exercise                `TrainingHistory.trainedTemplates`, the training history
//   best times              `BestTimes.boards` over `RouteDigests.sessions`, the page of best times
//   records, medals         `Medals.rises`, `Medals.reconcile`
//   resting heart rate, HRV `YearReview.monthMeans`, the year letter
//
// The sessions are the fused ones Training shows (`TrainingSessionResolver`), so a run a strap and a watch both recorded and
// a file imported beside them are one. Read on demand, nothing stored. Analysis migration required: no.

public struct YearInSport: Codable, Equatable, Sendable {

    public enum Kind: String, Codable, CaseIterable, Sendable {
        case time, distance, climb, days, weeks, strongestMonth, sport, exercise, partOfDay, bestTimes, records
        case restingHeartRate, hrv, medals
        /// Left out of a shared picture unless the wearer switched it on.
        public var isHealth: Bool { self == .restingHeartRate || self == .hrv }
    }

    /// What a number counts. The page writes it in the wearer's units.
    public enum Unit: String, Codable, Sendable {
        case minutes, seconds, kilometers, meters, kilograms, beatsPerMinute, milliseconds, days, weeks, sessions, count
    }

    /// What a chapter or a row is about, untranslated.
    public struct Name: Codable, Equatable, Hashable, Sendable {
        public enum Kind: String, Codable, Sendable { case sport, exercise, partOfDay, goal }
        public var kind: Kind
        /// The sport as stored, the exercise's title, "morning", "afternoon", "evening" or "night", or the goal's title. Nil in a
        /// shared year for a word the wearer wrote: it could name a place or a person.
        public var text: String?
        /// The catalogue id of an exercise, when it has one.
        public var id: String?
        public init(_ kind: Kind, _ text: String?, id: String? = nil) { self.kind = kind; self.text = text; self.id = id }
    }

    /// One row under a chapter: a sport, a part of the day, a best time, a record or a medal.
    public struct Item: Codable, Equatable, Sendable {
        public var name: Name?
        public var value: Double?
        public var unit: Unit?
        /// Best times: the distance. Records: nil.
        public var distanceM: Double?
        public var reps: Int?
        /// Records: the best before the year's first rise. Best times: the best of the year before, over the same days.
        public var before: Double?
        /// How many sessions it stands for, or how often a record rose in the year.
        public var times: Int?
        public var day: String?
        /// Best times: still the best of all years today.
        public var isBestEver: Bool?
        public var medalKind: Medals.Kind?
        /// The session or the medal, to open it. Never in a shared year.
        public var id: String?

        public init(name: Name? = nil, value: Double? = nil, unit: Unit? = nil, distanceM: Double? = nil, reps: Int? = nil,
                    before: Double? = nil, times: Int? = nil, day: String? = nil, isBestEver: Bool? = nil,
                    medalKind: Medals.Kind? = nil, id: String? = nil) {
            self.name = name; self.value = value; self.unit = unit; self.distanceM = distanceM; self.reps = reps; self.before = before
            self.times = times; self.day = day; self.isBestEver = isBestEver; self.medalKind = medalKind; self.id = id
        }
    }

    public struct Chapter: Codable, Equatable, Sendable, Identifiable {
        public var kind: Kind
        /// The one big number.
        public var value: Double
        public var unit: Unit
        /// The same number of the year before, only where both years can be compared (`Rules`).
        public var before: Double?
        /// The favourite sport, exercise or part of the day.
        public var name: Name?
        /// The strongest month, 1 to 12.
        public var month: Int?
        /// One value a month, January first. Nil: still to come, before the first training on record, or too few readings.
        public var months: [Double?]?
        /// Sessions by the hour they began, 0 to 23. Never in a shared year.
        public var hours: [Int]?
        /// The days with training, or the Mondays of the weeks of training.
        public var dates: [String]?
        /// How many sessions the number rests on, and of how many. For heart rate and HRV: days with a reading.
        public var basis: Int?
        public var basisOf: Int?
        public var items: [Item]
        public var id: Kind { kind }

        init(_ kind: Kind, _ value: Double, _ unit: Unit, before: Double? = nil, name: Name? = nil, month: Int? = nil,
             months: [Double?]? = nil, hours: [Int]? = nil, dates: [String]? = nil, basis: Int? = nil, basisOf: Int? = nil, items: [Item] = []) {
            self.kind = kind; self.value = value; self.unit = unit; self.before = before; self.name = name; self.month = month
            self.months = months; self.hours = hours; self.dates = dates; self.basis = basis; self.basisOf = basisOf; self.items = items
        }
    }

    public var year: Int
    /// The last day counted: 31 December, or today in the running year.
    public var through: String
    public var isRunning: Bool
    /// In the order to show them. Empty: not enough training in this year.
    public var chapters: [Chapter]
    /// The years there is a page for, newest first.
    public var years: [Int]
    /// Pairs in this year that may be one session and wait for the wearer's answer in Training. Each counts twice until then.
    public var undecided: Int
    /// Sessions of the year, whether they are enough for a page (`Rules.sessions`) or not.
    public var sessions = 0
    public var isForSharing = false

    // MARK: How much is enough

    /// Assumptions, chosen so that no chapter stands on a handful of sessions.
    public enum Rules {
        /// Sessions a year needs for a page, and for time, days, favourite sport and part of the day.
        public static let sessions = 10
        /// Sessions with a distance or a climb, and sessions with the favourite exercise.
        public static let measured = 5
        /// Metres of climb in a year below which the ground was flat.
        public static let climbM = 100.0
        public static let weeks = 4
        /// Months with training before one of them is the strongest, and months with enough readings for a curve.
        public static let months = 3
        /// The year before is compared only when training was on record from its first weeks on.
        public static let startDays = 31
        /// Climb and distance are compared only when about the same share of the sessions measured them.
        public static let shareGap = 0.2
    }
}

extension YearInSport {

    /// Everything a year is made from, read once. Going from year to year builds the pages from the same source.
    public struct Source: Sendable {
        public let today: String
        public let now: Int
        let timeZone: TimeZone
        let facts: TrainingFacts
        let logs: AthleteModelPass.StrengthLogs
        /// The distance and climb of the sessions the cardio page counts, by session.
        let cardio: [Cardio]
        let routes: [RouteDigests.Session]
        let medals: [Medals.Medal]
        /// The days of the pairs that wait for an answer.
        let undecided: [String]
        /// The first day with training on record.
        let first: String?
        /// The year the page opens with (`YearInSport.opening`).
        public var openingYear: Int { YearInSport.opening(years: YearInSport.years(self), today: today) }
    }

    /// What the way to the page says before the page is read.
    public struct Entry: Codable, Equatable, Sendable {
        /// The year the page opens with.
        public var year: Int
        public var sessions: Int
        public var isRunning: Bool
        /// December and January, when people look back: the way in is a picture then, and a row for the rest of the year.
        public var isSeason: Bool
    }

    /// In January the year that just ended, else the running year, and while that has too little the newest one with a page.
    /// Without any, the running year, which then says what is missing.
    static func opening(years: [Int], today: String) -> Int {
        let running = Int(today.prefix(4)) ?? 0
        if today.dropFirst(5).prefix(2) == "01", years.contains(running - 1) { return running - 1 }
        return years.contains(running) ? running : years.first ?? running
    }

    /// The way to the page, or nil while neither this year nor the last one has enough sessions. Reads these two years and
    /// nothing else, because it stands on a tab.
    public static func entry(reader: StoreReader, dismissedDetectedSpans: [String], now: Int, timeZone: TimeZone) async throws -> Entry? {
        let today = WallClock.reading(now, timeZone: timeZone).day, running = Int(today.prefix(4)) ?? 0
        guard let from = WallClock.moment(day: "\(key(running - 1))-01-01", minute: 0, timeZone: timeZone) else { return nil }
        let facts = try await TrainingFacts.read(reader: reader, from: from, now: now, timeZone: timeZone, dismissedDetectedSpans: dismissedDetectedSpans)
        return entry(facts, today: today)
    }

    static func entry(_ facts: TrainingFacts, today: String) -> Entry? {
        let counts = Dictionary(grouping: facts.sessions.filter { $0.minutes > 0 && $0.day <= today }) { Int($0.day.prefix(4)) ?? 0 }.mapValues(\.count)
        let years = counts.filter { $0.value >= Rules.sessions }.keys.sorted(by: >)
        guard !years.isEmpty else { return nil }
        let year = opening(years: years, today: today)
        return Entry(year: year, sessions: counts[year] ?? 0, isRunning: year == Int(today.prefix(4)),
                     isSeason: ["12", "01"].contains(today.dropFirst(5).prefix(2)))
    }

    struct Cardio: Sendable { let day: String; let distanceM: Double?; let climbM: Double? }

    /// Reads the training of twenty years at most. `goals` are the ones closed as reached, from the goal store of the app. Throws when
    /// the store cannot be read, since an empty year would look like a year without training. Best times come from
    /// `routeDigest`: call `RouteDigests.refresh` first, as the page of best times does.
    public static func source(reader: StoreReader, goals: [TrainingFacts.Goal], dismissedDetectedSpans: [String], now: Int,
                              timeZone: TimeZone) async throws -> Source {
        let store = reader.store, from = now - TrainingHistoryWindow.allDays * 86_400
        _ = try await store.strengthWorkouts(from: from, to: now, limit: 1)
        _ = try await store.nativeWorkouts(from: from, to: now, limit: 1)
        let fusion = await TrainingSessionResolver.read(reader: reader, from: from, to: now, dismissedDetectedSpans: dismissedDetectedSpans)
        let logs = await AthleteModelPass.strengthLogs(store: store, from: from, to: now)
        var facts = TrainingFacts.make(fusion.sessions, logs, timeZone: timeZone)
        facts.goals = goals
        let heights = Dictionary(grouping: try await store.workoutElevations(from: from, to: now), by: { $0.key.startTs })
            .mapValues { Dictionary(uniqueKeysWithValues: $0.map { ($0.key, $0.value) }) }
        func day(_ ts: Int) -> String { WallClock.reading(ts, timeZone: timeZone).day }
        let cardio = fusion.sessions.filter { CardioModality.of(sport: $0.row.sport).isCardio }.map { s in
            Cardio(day: day(s.row.startTs), distanceM: s.row.distanceM.flatMap { $0 > 0 ? $0 : nil },
                   climbM: heights[s.row.startTs].flatMap {
                       WorkoutElevationRow.resolve(startTs: s.row.startTs, sport: s.row.sport, rowSource: s.row.source, in: $0)?.ascentM
                   })
        }
        let routes = try await RouteDigests.sessions(store: store, tracks: false, families: [.running, .cycling], timeZone: timeZone)
        let today = day(now)
        // The dates the medal page shows. Nothing is written and nothing is announced from here.
        let medals = Medals.reconcile(facts, awarded: try await store.medals(), today: today, now: now, quiet: true).medals
        return Source(today: today, now: now, timeZone: timeZone, facts: facts, logs: logs, cardio: cardio, routes: routes, medals: medals,
                      undecided: fusion.ambiguous.compactMap { $0.first.map { day($0.row.startTs) } },
                      first: facts.sessions.map(\.day).min())
    }

    /// The year with its heart values, which are read for this year and the one before only.
    public static func read(_ source: Source, year: Int, reader: StoreReader) async -> YearInSport {
        build(source, year: year, days: await YearReviewRead.days(reader: reader, year: year, today: source.today))
    }

    // MARK: Building

    /// The part of a year that is counted.
    struct Span { let year: Int, from: String, through: String
        func holds(_ day: String) -> Bool { day >= from && day <= through }
    }

    /// `days` are the daily rows of the year and the one before (`YearReviewRead.days`).
    public static func build(_ s: Source, year: Int, days: [YearReview.Day]) -> YearInSport {
        let running = Int(s.today.prefix(4)) == year
        let span = Span(year: year, from: "\(key(year))-01-01", through: running ? s.today : "\(key(year))-12-31")
        // A running year is compared with the same days of the year before.
        let old = Span(year: year - 1, from: "\(key(year - 1))-01-01", through: key(year - 1) + String(span.through.dropFirst(4)))
        let comparable = s.first.map { $0 < WallClock.shift(old.from, by: Rules.startDays) } ?? false
        var out = YearInSport(year: year, through: span.through, isRunning: running, chapters: [], years: years(s),
                              undecided: s.undecided.filter(span.holds).count)
        let now = training(s, span)
        out.sessions = now.sessions
        guard now.sessions >= Rules.sessions, span.from <= s.today else { return out }
        let before = comparable ? training(s, old) : nil
        let oldYear = before.flatMap { $0.sessions >= Rules.sessions ? $0 : nil }
        /// Twelve values for a curve; months nothing can be said about stay empty.
        func months(_ value: (Int) -> Double) -> [Double?] {
            (1...12).map { m in
                let month = String(format: "%04d-%02d", year, m)
                return month >= String((s.first ?? span.from).prefix(7)) && month <= span.through.prefix(7) ? value(m) : nil
            }
        }
        func monthOf(_ day: String) -> Int { Int(day.dropFirst(5).prefix(2)) ?? 0 }

        out.chapters.append(Chapter(.time, now.minutes, .minutes, before: oldYear?.minutes, months: months { now.months[$0]?.minutes ?? 0 }, basis: now.sessions))
        for (kind, unit, floor, reading) in [(Kind.distance, Unit.kilometers, 0.0, { (c: Cardio) in c.distanceM.map { $0 / 1_000 } }),
                                             (.climb, .meters, Rules.climbM, { $0.climbM })] {
            func total(_ span: Span) -> (sum: Double, count: Int, of: Int, byMonth: [Int: Double])? {
                let all = s.cardio.filter { span.holds($0.day) }, found = all.compactMap { c in reading(c).map { (c.day, $0) } }
                let sum = found.reduce(0) { $0 + $1.1 }
                guard found.count >= Rules.measured, sum > floor else { return nil }
                return (sum, found.count, all.count, Dictionary(grouping: found) { monthOf($0.0) }.mapValues { $0.reduce(0) { $0 + $1.1 } })
            }
            guard let mine = total(span) else { continue }
            let last = comparable ? total(old) : nil
            let alike = last.map { abs(Double($0.count) / Double($0.of) - Double(mine.count) / Double(mine.of)) <= Rules.shareGap } ?? false
            out.chapters.append(Chapter(kind, mine.sum, unit, before: alike ? last?.sum : nil, months: months { mine.byMonth[$0] ?? 0 },
                                        basis: mine.count, basisOf: mine.of))
        }

        let trained = Medals.trainingDays(s.facts)
        func trainedDays(_ span: Span) -> [String] { trained.filter(span.holds).sorted() }
        let mine = trainedDays(span)
        if mine.count >= Rules.sessions {
            let last = trainedDays(old).count
            out.chapters.append(Chapter(.days, Double(mine.count), .days, before: comparable && last >= Rules.sessions ? Double(last) : nil,
                                        months: months { m in Double(mine.filter { monthOf($0) == m }.count) }, dates: mine))
        }
        // A week belongs to the year of the day that completed it, so every week is in exactly one year, as its medal is.
        let weeks = Medals.weeksOfTraining(s.facts)
        func weeksIn(_ span: Span) -> [String] { weeks.filter { span.holds($0.day) }.map(\.monday) }
        let mondays = weeksIn(span)
        if mondays.count >= Rules.weeks {
            let last = weeksIn(old).count
            out.chapters.append(Chapter(.weeks, Double(mondays.count), .weeks, before: comparable && last >= Rules.weeks ? Double(last) : nil, dates: mondays))
        }
        let ranked = now.months.sorted { ($0.value.minutes, $1.key) > ($1.value.minutes, $0.key) }
        if ranked.count >= Rules.months, ranked[0].value.minutes > ranked[1].value.minutes {
            out.chapters.append(Chapter(.strongestMonth, ranked[0].value.minutes, .minutes, month: ranked[0].key, months: months { now.months[$0]?.minutes ?? 0 },
                                        basis: ranked[0].value.sessions))
        }

        let sessions = s.facts.sessions.filter { span.holds($0.day) && $0.minutes > 0 }
        let sports = Self.sports(sessions)
        if let top = sports.first, let count = top.times {
            out.chapters.append(Chapter(.sport, Double(count), .sessions, name: top.name, basis: count, basisOf: sessions.count, items: sports))
        }
        if let exercise = exercise(s, span) { out.chapters.append(exercise) }
        if let part = partOfDay(sessions, timeZone: s.timeZone) { out.chapters.append(part) }
        if let best = bestTimes(s, span, comparable ? old : nil) { out.chapters.append(best) }
        if let records = records(s, span) { out.chapters.append(records) }
        for (kind, unit, reading) in [(Kind.restingHeartRate, Unit.beatsPerMinute, { (d: YearReview.Day) in d.restingHR }), (.hrv, .milliseconds, { $0.hrv })] {
            func year(_ span: Span) -> (months: [YearReview.MonthValue], mean: Double, days: Int)? {
                let inside = days.filter { span.holds($0.day) }, means = YearReview.monthMeans(inside, reading)
                guard means.count >= Rules.months, let mean = YearReview.mean(inside.compactMap(reading)) else { return nil }
                return (means, mean.rounded(), inside.compactMap(reading).count)
            }
            guard let mine = year(span) else { continue }
            // Compared only when most months have readings in both years: a winter against a whole year says nothing.
            let last = year(old).flatMap { last -> Double? in
                let both = Set(mine.months.map(\.month)).intersection(last.months.map(\.month)).count
                return both >= Rules.months && both * 4 >= max(mine.months.count, last.months.count) * 3 ? last.mean : nil
            }
            out.chapters.append(Chapter(kind, mine.mean, unit, before: last, months: (1...12).map { m in mine.months.first { $0.month == m }?.value },
                                        basis: mine.days))
        }
        let medals = s.medals.filter { span.holds($0.earnedDay) }
        if !medals.isEmpty {
            out.chapters.append(Chapter(.medals, Double(medals.count), .count, items: medals.map { m in
                let isCount = [Medals.Kind.recordCount, .trainingWeeks, .strengthWeeks].contains(m.kind)
                // A record goes on rising after its medal and a goal's target is in the goal's own unit: neither number is this day's.
                return Item(name: m.subject.map { Name(m.kind == .distance ? .sport : (m.kind == .goal ? .goal : .exercise), $0) },
                            value: isCount ? m.value : nil, unit: isCount ? (m.kind == .recordCount ? .count : .weeks) : nil,
                            day: m.earnedDay, medalKind: m.kind, id: m.id)
            }))
        }
        return out
    }

    private static func key(_ year: Int) -> String { String(format: "%04d", year) }

    private static func training(_ s: Source, _ span: Span) -> YearReview.Training {
        YearReview.training(s.facts.sessions.map { YearReview.Session(day: $0.day, minutes: $0.minutes) }, from: span.from, through: span.through)
    }

    static func years(_ s: Source) -> [Int] {
        Dictionary(grouping: s.facts.sessions.filter { $0.minutes > 0 && $0.day <= s.today }) { Int($0.day.prefix(4)) ?? 0 }
            .filter { $0.value.count >= Rules.sessions }.keys.sorted(by: >)
    }

    /// The sports by sessions, then by time, the order of the workout list's own summary.
    static func sports(_ sessions: [TrainingFacts.Session]) -> [Item] {
        Dictionary(grouping: sessions) { Medals.sportKey($0.sport) }.map { key, rows -> (key: String, item: Item) in
            // One sport can be stored in several spellings; the usual one names it.
            let names = Dictionary(grouping: rows, by: \.sport).mapValues(\.count)
            let name = names.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key ?? key
            return (key, Item(name: Name(.sport, name), value: rows.reduce(0) { $0 + $1.minutes }.rounded(), unit: .minutes, times: rows.count))
        }.sorted { a, b in
            (a.item.times ?? 0, a.item.value ?? 0, b.key) > (b.item.times ?? 0, b.item.value ?? 0, a.key)
        }.map(\.item)
    }

    private static func exercise(_ s: Source, _ span: Span) -> Chapter? {
        guard let midnight = WallClock.moment(day: span.from, minute: 0, timeZone: s.timeZone) else { return nil }
        let offset = s.timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: TimeInterval(midnight)))
        let all = TrainingHistory.trainedTemplates(workouts: s.logs.workouts, templates: s.logs.templates, from: span.from, through: span.through,
                                                   tzOffsetSeconds: offset)
        guard let top = all.first, top.sessions >= Rules.measured else { return nil }
        var titles: [String: String] = [:]
        for e in s.logs.workouts.flatMap(\.exercises) { if let id = e.templateId, titles[id] == nil { titles[id] = e.title } }
        func name(_ id: String) -> Name { Name(.exercise, s.logs.templates[id]?.title ?? titles[id] ?? id, id: id) }
        return Chapter(.exercise, Double(top.sessions), .sessions, name: name(top.id), basis: top.sessions,
                       items: all.prefix(5).map { Item(name: name($0.id), times: $0.sessions) })
    }

    /// Morning, afternoon and evening as the rhythm page names them; the rest is night. Nothing when two parts share the first place.
    static func partOfDay(_ sessions: [TrainingFacts.Session], timeZone: TimeZone) -> Chapter? {
        guard sessions.count >= Rules.sessions else { return nil }
        var hours = [Int](repeating: 0, count: 24)
        for s in sessions { hours[WallClock.reading(s.startTs, timeZone: timeZone).minute / 60] += 1 }
        let parts = RhythmAge.PartOfDay.allCases.map { p in (name: p.rawValue, count: p.hours.reduce(0) { $0 + hours[$1] }) }
        let all = parts + [(name: "night", count: sessions.count - parts.reduce(0) { $0 + $1.count })]
        guard let top = all.max(by: { $0.count < $1.count }), all.filter({ $0.count == top.count }).count == 1 else { return nil }
        return Chapter(.partOfDay, Double(top.count), .sessions, name: Name(.partOfDay, top.name), hours: hours, basis: top.count, basisOf: sessions.count,
                       items: all.filter { $0.count > 0 }.map { Item(name: Name(.partOfDay, $0.name), times: $0.count) })
    }

    private static func bestTimes(_ s: Source, _ span: Span, _ old: Span?) -> Chapter? {
        var items: [Item] = []
        for family in [PlannedDay.Family.running, .cycling] {
            let all = s.routes.filter { $0.family == family }.map(RouteBook.entry)
            let ever = BestTimes.boards(all, family: family)
            let last = old.map { old in BestTimes.boards(all.filter { old.holds($0.day) }, family: family) } ?? []
            for board in BestTimes.boards(all.filter { span.holds($0.day) }, family: family) {
                guard let best = board.places.first else { continue }
                func first(_ boards: [BestTimes.Board]) -> Double? { boards.first { $0.distanceM == board.distanceM }?.places.first?.seconds }
                items.append(Item(name: Name(.sport, family == .running ? "Running" : "Cycling"), value: best.seconds, unit: .seconds, distanceM: board.distanceM,
                                  before: first(last), times: board.sessions, day: best.day, isBestEver: first(ever) == best.seconds, id: best.sessionId))
            }
        }
        return items.isEmpty ? nil : Chapter(.bestTimes, Double(items.count), .count, items: items)
    }

    /// One row a record, as it stood at the end of the span, the newest first.
    private static func records(_ s: Source, _ span: Span) -> Chapter? {
        let items = Dictionary(grouping: Medals.rises(s.facts).filter { span.holds($0.day) }, by: \.id).values
            .sorted { ($0[$0.count - 1].startTs, $1[0].id) > ($1[$1.count - 1].startTs, $0[0].id) }
            .map { up -> Item in
                let last = up[up.count - 1]
                return Item(name: Name(last.kind == .distance ? .sport : .exercise, last.title), value: last.value,
                            unit: last.kind == .distance ? .kilometers : .kilograms, reps: last.reps, before: up[0].before, times: up.count,
                            day: last.day, medalKind: last.kind, id: last.workoutId)
            }
        return items.isEmpty ? nil : Chapter(.records, Double(items.count), .count, items: items)
    }

    // MARK: Sharing

    /// The version for a picture that leaves the app. No word the wearer wrote (a sport, an exercise or a goal can name a place or a
    /// person), nothing about when in the day, no ids, and no heart values unless `includeHealth`. Routes are not in a year at all: a picture with a
    /// map takes its lines from `WayBook.page(year:forSharing:)`, which hides the private places.
    public func forSharing(includeHealth: Bool = false) -> YearInSport {
        var out = self
        out.isForSharing = true
        out.undecided = 0
        out.years = []
        func safe(_ name: Name?) -> Name? {
            guard var n = name else { return nil }
            n.id = nil
            switch n.kind {
            case .partOfDay: break
            case .goal: n.text = nil
            case .sport: n.text = n.text.flatMap(Self.commonSport)
            case .exercise: if let t = n.text, !Self.isCatalogueExercise(t) { n.text = nil }
            }
            return n
        }
        out.chapters = chapters.filter { $0.kind != .partOfDay && (includeHealth || !$0.kind.isHealth) }.map { c in
            var c = c
            c.name = safe(c.name)
            c.hours = nil
            c.items = c.items.map { i in
                var i = i
                i.name = safe(i.name)
                i.id = nil
                return i
            }
            return c
        }
        return out
    }

    /// A sport of the app's own list as it is; any other name becomes the kind of sport it belongs to ("Morning run Seaside" is
    /// "Running"), or nil when it belongs to none.
    static func commonSport(_ sport: String) -> String? {
        if WorkoutSource.traceSportKey(sport) != "custom" { return sport }
        switch AthleteModelPass.family(sport: sport, kind: TrainingActivityClassifier.kind(forStoredName: sport)) {
        case .running: return "Running"
        case .walking: return "Walking"
        case .hiking: return "Hiking"
        case .cycling: return "Cycling"
        case .swimming: return "Swimming"
        case .rowing: return "Rowing"
        case .strength: return "Strength Training"
        case .hiit: return "HIIT"
        default: return nil
        }
    }

    /// Whether a title is one of the app's own exercises and not a name somebody typed.
    static func isCatalogueExercise(_ title: String) -> Bool {
        ExerciseAnatomyCatalog.resolve(title: title) != nil || catalogueTitles.contains(ExerciseIdentity.folded(title))
    }
    private static let catalogueTitles = Set(BundledExerciseCatalog.exercises.map { ExerciseIdentity.folded($0.title) })
}
