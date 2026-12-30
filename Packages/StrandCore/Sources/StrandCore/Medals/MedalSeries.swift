import Foundation
import StrandAnalytics
import StrandTraining
import WhoopStore

// MedalSeries.swift: the medals that grow. Each series counts one thing over the whole history (workouts, kilometres, nights) and has a
// medal at every step; the look moves through five stages while the count goes on.
//
// Every count is a total. No daily streak, nothing that a rest day, an illness or a year off takes away, and nothing for extreme load,
// short nights or a low Charge. Rarity is never given as a share of other people: the app knows nobody else.
//
// The steps already reached stay as their own dated medals, so a series has a history. They stand in the `medal` table beside the
// records and weeks of `Medals`, under ids that begin with "series.".
//
// Analysis migration required: no. Read from stored values only.

/// One day as the series read it.
public struct MedalDay: Equatable, Sendable {
    public let day: String
    public let sleepMin: Double?
    public let charge: Double?
    public let steps: Int?

    public init(day: String, sleepMin: Double? = nil, charge: Double? = nil, steps: Int? = nil) {
        self.day = day; self.sleepMin = sleepMin; self.charge = charge; self.steps = steps
    }
}

public enum MedalSeries: String, Codable, CaseIterable, Sendable {
    // Strength
    case strengthWorkouts, workingSets, liftedWeight, exercises, bestLifts, lightWeight, gainz, strengthWeeks
    // Endurance
    case runs, runDistance, runs5, runs10, runsHalf, runsMarathon, rides, rideDistance, swimDistance, hikes, climb, enduranceHours, longSessions, farthest
    // Everyday
    case workouts, activeDays, activeWeeks, steps, bestStepDay, stepDays, walks, walkDistance, sports, mobility, weekends
    // Sleep
    case nights, fullNights, fullWeeks, fullMonths
    // Recovery
    case chargedDays, restTaken, restWeeks, comebacks
    // Nutrition: what was written down and how varied it was, never how little was eaten
    case foodDays, foodWeeks, fullFoodDays, differentFoods, variedWeeks, plannedMeals
    // Goals and what stands on its own
    case goals, weekGoals, balancedWeeks, allRoundWeeks, trainingYears, allSeasons, newYear, yearEnd, midsummer, leapDay, fridayThirteenth, halloween,
         valentines

    public enum Area: String, Codable, CaseIterable, Sendable { case strength, endurance, everyday, sleep, recovery, nutrition, goals, special }
    /// What the number of a medal is in. A screen writes it in the wearer's own units.
    public enum Unit: String, Codable, Sendable { case count, kilograms, kilometres, metres, hours }

    public var area: Area {
        switch self {
        case .strengthWorkouts, .workingSets, .liftedWeight, .exercises, .bestLifts, .lightWeight, .gainz, .strengthWeeks: return .strength
        case .runs, .runDistance, .runs5, .runs10, .runsHalf, .runsMarathon, .rides, .rideDistance, .swimDistance, .hikes, .climb, .enduranceHours,
             .longSessions, .farthest:
            return .endurance
        case .workouts, .activeDays, .activeWeeks, .steps, .bestStepDay, .stepDays, .walks, .walkDistance, .sports, .mobility, .weekends: return .everyday
        case .nights, .fullNights, .fullWeeks, .fullMonths: return .sleep
        case .chargedDays, .restTaken, .restWeeks, .comebacks: return .recovery
        case .foodDays, .foodWeeks, .fullFoodDays, .differentFoods, .variedWeeks, .plannedMeals: return .nutrition
        case .goals, .weekGoals: return .goals
        case .balancedWeeks, .allRoundWeeks, .trainingYears, .allSeasons, .newYear, .yearEnd, .midsummer, .leapDay, .fridayThirteenth, .halloween,
             .valentines:
            return .special
        }
    }

    /// A workout can bring it, so the closing page of one may announce it. Nights, food and steps are told elsewhere.
    public var comesFromTraining: Bool {
        switch self {
        case .steps, .bestStepDay, .stepDays, .chargedDays, .restTaken, .restWeeks, .balancedWeeks, .goals: return false
        default: return area != .sleep && area != .nutrition
        }
    }

    /// A surprise: no page names it before the first one is earned.
    public var isHidden: Bool { [.midsummer, .leapDay, .fridayThirteenth, .halloween, .valentines].contains(self) }

    public var unit: Unit {
        switch self {
        case .liftedWeight: return .kilograms
        case .runDistance, .rideDistance, .swimDistance, .walkDistance: return .kilometres
        case .climb: return .metres
        case .enduranceHours: return .hours
        default: return .count
        }
    }

    /// Where a medal stands, rising. The first is within reach of the first weeks, the last one takes years. Steps may be added at the
    /// end in a later release, never moved: the id of a medal holds its step.
    public var marks: [Int] {
        switch self {
        case .strengthWorkouts: return [1, 5, 10, 25, 50, 100, 250, 500, 750, 1_000]
        case .workingSets: return [50, 250, 500, 1_000, 2_500, 5_000, 10_000, 25_000]
        case .liftedWeight: return [1_000, 10_000, 50_000, 100_000, 250_000, 500_000, 1_000_000, 2_500_000, 5_000_000]
        case .exercises: return [5, 10, 25, 50, 75, 100]
        case .bestLifts: return [1, 5, 10, 25, 50, 100, 250, 500]
        case .lightWeight: return [1, 5, 10, 25, 50, 100, 250, 500]
        case .gainz: return Medals.weekCounts
        case .strengthWeeks: return Medals.weekCounts
        case .runs: return [1, 5, 10, 25, 50, 100, 250, 500, 1_000]
        case .runDistance: return [10, 50, 100, 250, 500, 1_000, 2_500, 5_000, 10_000]
        case .runs5: return [1, 10, 25, 50, 100, 250]
        case .runs10: return [1, 5, 10, 25, 50, 100]
        case .runsHalf: return [1, 3, 5, 10, 25]
        case .runsMarathon: return [1, 2, 3, 5, 10]
        case .rides: return [1, 5, 10, 25, 50, 100, 250, 500, 1_000]
        case .rideDistance: return [25, 100, 250, 500, 1_000, 2_500, 5_000, 10_000, 25_000]
        case .swimDistance: return [1, 5, 10, 25, 50, 100, 250]
        case .hikes: return [1, 5, 10, 25, 50, 100]
        case .climb: return [100, 500, 1_000, 2_500, 5_000, 8_849, 25_000, 50_000, 100_000]
        case .enduranceHours: return [5, 25, 50, 100, 250, 500, 1_000]
        case .longSessions: return [1, 5, 10, 25, 50, 100, 250]
        case .farthest: return [1, 5, 10, 25, 50, 100]
        case .activeWeeks: return Medals.weekCounts
        case .activeDays: return [7, 30, 100, 250, 500, 1_000, 2_000]
        case .workouts: return [1, 10, 25, 50, 100, 250, 500, 1_000, 2_500]
        case .bestStepDay: return [10_000, 15_000, 20_000, 25_000, 30_000, 40_000]
        case .weekGoals: return [1, 5, 10, 25, 52, 100, 250]
        case .steps: return [100_000, 250_000, 500_000, 1_000_000, 2_500_000, 5_000_000, 10_000_000, 25_000_000]
        case .stepDays: return [7, 30, 100, 250, 500, 1_000, 2_000]
        case .walks: return [1, 5, 10, 25, 50, 100, 250, 500, 1_000]
        case .walkDistance: return [10, 50, 100, 250, 500, 1_000, 2_500]
        case .sports: return [2, 3, 5, 8, 12, 20]
        case .mobility: return [1, 5, 10, 25, 50, 100, 250]
        case .weekends: return [1, 4, 10, 25, 52, 104, 260]
        case .nights: return [7, 30, 90, 180, 365, 730, 1_095, 1_825]
        case .fullNights: return [7, 30, 90, 180, 365, 730, 1_095]
        case .fullWeeks: return [1, 4, 10, 25, 52, 104]
        case .fullMonths: return [1, 3, 6, 12, 24, 36]
        case .chargedDays: return [7, 30, 100, 250, 500, 1_000]
        case .restTaken: return [1, 5, 10, 25, 50, 100]
        case .restWeeks: return [1, 4, 10, 25, 52, 104]
        case .comebacks: return [1, 3, 5]
        case .foodDays: return [7, 30, 100, 250, 500, 1_000]
        case .foodWeeks: return [1, 4, 10, 25, 52, 104]
        case .variedWeeks: return [1, 4, 10, 25, 52]
        case .fullFoodDays: return [1, 7, 30, 100, 250, 500]
        case .differentFoods: return [10, 25, 50, 100, 250, 500]
        case .plannedMeals: return [1, 10, 25, 50, 100, 250, 500]
        case .goals: return [1, 3, 5, 10, 25, 50]
        case .balancedWeeks: return [1, 4, 10, 25, 52, 104]
        case .allRoundWeeks: return [1, 4, 10, 25, 52]
        case .newYear: return [1, 2, 3, 5, 10]
        case .trainingYears: return [1, 2, 3, 5, 10]
        case .allSeasons: return [1, 2, 3, 5, 10]
        case .yearEnd: return [1, 2, 3, 5, 10]
        case .midsummer: return [1, 2, 3, 5, 10]
        case .fridayThirteenth: return [1, 2, 3, 5, 10]
        case .halloween, .valentines: return [1, 2, 3, 5, 10]
        case .leapDay: return [1, 2, 3]
        }
    }

    /// The five looks, spread over the steps: the first step has the first, the last step the last.
    public func stage(_ mark: Int) -> Int {
        guard let i = marks.firstIndex(of: mark), marks.count > 1 else { return 1 }
        return 1 + Int((Double(i) * 4 / Double(marks.count - 1)).rounded())
    }

    /// How hard a medal is to earn. Fixed by what it asks for, never a share of other people: the app knows nobody else.
    public enum Rarity: Int, CaseIterable, Sendable { case common = 1, uncommon, rare, epic, legendary }

    /// It grows with the look, and what is hard from the first one on starts higher: a first marathon is no first workout.
    public func rarity(_ mark: Int) -> Rarity {
        let start: Int
        switch self {
        case .gainz, .lightWeight, .runs10, .bestStepDay, .fullMonths, .goals, .midsummer, .newYear, .yearEnd, .halloween, .valentines, .fridayThirteenth:
            start = 1
        case .runsHalf, .trainingYears, .allSeasons: start = 2
        case .runsMarathon: start = 3
        case .leapDay: start = 4
        // Being away is nothing to collect.
        case .comebacks: return .common
        default: start = 0
        }
        return Rarity(rawValue: min(stage(mark) + start, Rarity.allCases.count)) ?? .common
    }

    public func medalId(_ mark: Int) -> String { "\(Self.idPrefix)\(rawValue).\(mark)" }

    // MARK: What counts

    static let idPrefix = "series."
    static let fullNightMin = 420.0
    static let nightsPerFullWeek = 5
    static let nightsPerFullMonth = 20
    static let strengthDaysPerWeek = 2, activeDaysPerWeek = 2, restDaysPerWeek = 2
    static let foodDaysPerWeek = 5, foodsPerVariedWeek = 20
    static let longSessionMinutes = 60.0
    static let trainingDaysPerYear = 100
    static let stepDay = 8_000
    /// The band "primed" begins here and "low" ends here (`ChargeBand`).
    static let chargedFrom = 70.0, lowBelow = 50.0
    static let awayDays = 14
    static let gainzDaysPerWeek = 4
    /// Three digits on the bar. A hair under 100 kg, since 220 lb is.
    static let heavySetKg = 99.7
    /// A watch measures the same course a little short now and then.
    static let distanceSlack = 0.99

    /// One thing that counts: what it is known by, the day it is dated to and how much it adds.
    struct Point: Equatable { let id: String; let day: String; var amount = 1.0 }
}

/// What the series read of the food diary and the meal plan.
public struct MedalFood: Equatable, Sendable {
    /// One food on one day, known by its catalogue id or its name.
    public struct Eaten: Equatable, Sendable {
        public let day: String
        public let food: String
        public init(day: String, food: String) { self.day = day; self.food = food }
    }
    /// A planned meal that was eaten.
    public struct Planned: Equatable, Sendable {
        public let id: String
        public let day: String
        public init(id: String, day: String) { self.id = id; self.day = day }
    }

    public var eaten: [Eaten]
    /// The days the wearer marked as completely logged.
    public var fullDays: Set<String>
    public var planned: [Planned]

    public init(eaten: [Eaten] = [], fullDays: Set<String> = [], planned: [Planned] = []) {
        self.eaten = eaten; self.fullDays = fullDays; self.planned = planned
    }

    public init(entries: [FoodLogEntry], fullDays: Set<String>, plan: [MealPlanRow]) {
        self.init(eaten: entries.map { Eaten(day: $0.day, food: $0.foodId ?? $0.name.lowercased()) }, fullDays: fullDays,
                  planned: plan.filter { !$0.entryIds.isEmpty }.map { Planned(id: $0.id, day: $0.day) })
    }
}

/// Everything the series are worked out from.
public struct MedalFacts: Equatable, Sendable {
    public var training: TrainingFacts
    public var days: [MedalDay]
    /// Metres climbed, by the id of the session.
    public var climbM: [String: Double]
    public var food: MedalFood
    /// Every weekly goal reached, one entry per goal and week, dated to the week's last day.
    public var weekGoals: [TrainingFacts.Goal]

    public init(training: TrainingFacts = TrainingFacts(), days: [MedalDay] = [], climbM: [String: Double] = [:], food: MedalFood = MedalFood(),
                weekGoals: [TrainingFacts.Goal] = []) {
        self.training = training; self.days = days; self.climbM = climbM; self.food = food; self.weekGoals = weekGoals
    }
}

extension MedalSeries {
    /// The points of every series, oldest first. `today` is still running: what only a finished day or week can say leaves it out.
    static func points(_ facts: MedalFacts, today: String) -> [MedalSeries: [Point]] {
        let long = facts.training.sessions.filter { $0.minutes >= Medals.shortestSessionMinutes }.sorted { ($0.startTs, $0.id) < ($1.startTs, $1.id) }
        let lifts = facts.training.lifts.filter { $0.sets > 0 }.sorted { ($0.startTs, $0.workoutId, $0.exerciseKey) < ($1.startTs, $1.workoutId, $1.exerciseKey) }
        let days = facts.days.sorted { $0.day < $1.day }
        let family = Dictionary(long.map { ($0.id, AthleteModelPass.family(sport: $0.sport, kind: $0.kind)) }, uniquingKeysWith: { a, _ in a })
        func of(_ f: PlannedDay.Family) -> [TrainingFacts.Session] { long.filter { family[$0.id] == f } }
        func each(_ s: [TrainingFacts.Session]) -> [Point] { s.map { Point(id: $0.id, day: $0.day) } }
        func far(_ s: [TrainingFacts.Session]) -> [Point] {
            s.compactMap { r in r.distanceKm.flatMap { $0 > 0 ? Point(id: r.id, day: r.day, amount: $0) : nil } }
        }
        func firsts<T>(_ things: [T], _ key: (T) -> String, _ day: (T) -> String) -> [Point] {
            var seen = Set<String>()
            return things.compactMap { seen.insert(key($0)).inserted ? Point(id: key($0), day: day($0)) : nil }
        }
        func dayPoints(_ keep: (MedalDay) -> Bool) -> [Point] { days.filter(keep).map { Point(id: $0.day, day: $0.day) } }

        let runs = of(.running), longest = far(runs)
        func atLeast(_ km: Double) -> [Point] { longest.filter { $0.amount >= km * distanceSlack }.map { Point(id: $0.id, day: $0.day) } }
        let training = Medals.trainingDays(facts.training).sorted()

        // Strength workouts are counted by day and set log where one is there: the same hour can stand among the sessions too.
        let logged = Set(lifts.map(\.day))
        let strength = (firsts(lifts, \.workoutId, \.day) + each(long.filter { $0.kind == .strength && !logged.contains($0.day) }))
            .sorted { ($0.day, $0.id) < ($1.day, $1.id) }

        var out: [MedalSeries: [Point]] = [:]
        out[.strengthWorkouts] = strength
        out[.workingSets] = lifts.map { Point(id: "\($0.workoutId).\($0.exerciseKey)", day: $0.day, amount: Double($0.sets)) }
        out[.liftedWeight] = lifts.compactMap { l in l.volumeKg.flatMap { $0 > 0 ? Point(id: "\(l.workoutId).\(l.exerciseKey)", day: l.day, amount: $0) : nil } }
        out[.exercises] = firsts(lifts, \.exerciseKey, \.day)
        // A heavier working set than ever before in one exercise. The first time only sets the mark to beat.
        var heaviest: [String: Double] = [:]
        out[.bestLifts] = lifts.compactMap { l in
            guard let kg = l.weightKg, kg > 0 else { return nil }
            let before = heaviest[l.exerciseKey]
            heaviest[l.exerciseKey] = max(before ?? 0, kg)
            return before.map { kg > $0 + 1e-6 } == true ? Point(id: "\(l.workoutId).\(l.exerciseKey)", day: l.day) : nil
        }
        out[.lightWeight] = firsts(lifts.filter { ($0.weightKg ?? 0) >= heavySetKg }, \.workoutId, \.day)
        out[.runs] = each(runs)
        out[.runDistance] = longest
        out[.runs5] = atLeast(5)
        out[.runs10] = atLeast(10)
        out[.runsHalf] = atLeast(21.0975)
        out[.runsMarathon] = atLeast(42.195)
        out[.rides] = each(of(.cycling))
        out[.rideDistance] = far(of(.cycling))
        out[.swimDistance] = far(of(.swimming))
        out[.hikes] = each(of(.hiking))
        out[.climb] = long.compactMap { s in facts.climbM[s.id].flatMap { $0 > 0 ? Point(id: s.id, day: s.day, amount: $0) : nil } }
        out[.enduranceHours] = long.filter { $0.kind == .endurance }.map { Point(id: $0.id, day: $0.day, amount: $0.minutes / 60) }
        out[.longSessions] = each(long.filter { $0.kind == .endurance && $0.minutes >= longSessionMinutes })
        // Farther than ever before in one sport, by the rule of the records (`Medals.rises`).
        out[.farthest] = Medals.rises(facts.training).filter { $0.kind == .distance }.map { Point(id: "\($0.id)@\($0.workoutId)", day: $0.day) }
        out[.workouts] = (each(long.filter { $0.kind != .strength }) + strength).sorted { ($0.day, $0.id) < ($1.day, $1.id) }
        out[.activeDays] = training.map { Point(id: $0, day: $0) }
        out[.steps] = days.compactMap { d in d.steps.flatMap { $0 > 0 ? Point(id: d.day, day: d.day, amount: Double($0)) : nil } }
        // The best day so far: each new best adds what it is above the one before, so the sum is the best day itself.
        var mostSteps = 0
        out[.bestStepDay] = days.compactMap { d in
            guard let steps = d.steps, steps > mostSteps else { return nil }
            defer { mostSteps = steps }
            return Point(id: d.day, day: d.day, amount: Double(steps - mostSteps))
        }
        out[.stepDays] = dayPoints { ($0.steps ?? 0) >= stepDay }
        out[.walks] = each(of(.walking))
        out[.walkDistance] = far(of(.walking))
        out[.sports] = firsts(long, { Medals.sportKey($0.sport) }, \.day)
        out[.mobility] = each(of(.mobility))
        out[.nights] = dayPoints { ($0.sleepMin ?? 0) > 0 }
        out[.fullNights] = dayPoints { ($0.sleepMin ?? 0) >= fullNightMin }
        out[.chargedDays] = dayPoints { ($0.charge ?? 0) >= chargedFrom }
        let trained = Set(training)
        out[.restTaken] = dayPoints { d in d.day < today && (d.charge.map { $0 < lowBelow } ?? false) && !trained.contains(d.day) }
        out[.comebacks] = zip(training, training.dropFirst()).compactMap { before, day in
            WallClock.shift(before, by: awayDays) < day ? Point(id: day, day: day) : nil
        }
        out[.goals] = facts.training.goals.sorted { ($0.day, $0.id) < ($1.day, $1.id) }.map { Point(id: $0.id, day: $0.day) }
        out[.weekGoals] = facts.weekGoals.sorted { ($0.day, $0.id) < ($1.day, $1.id) }.map { Point(id: $0.id, day: $0.day) }
        let eaten = facts.food.eaten.sorted { ($0.day, $0.food) < ($1.day, $1.food) }
        out[.foodDays] = firsts(eaten, \.day, \.day)
        out[.fullFoodDays] = facts.food.fullDays.sorted().map { Point(id: $0, day: $0) }
        out[.differentFoods] = firsts(eaten, \.food, \.day)
        out[.plannedMeals] = facts.food.planned.sorted { ($0.day, $0.id) < ($1.day, $1.id) }.map { Point(id: $0.id, day: $0.day) }
        func onDay(_ suffix: String) -> [Point] { training.filter { $0.hasSuffix(suffix) }.map { Point(id: $0, day: $0) } }
        out[.newYear] = onDay("-01-01")
        out[.midsummer] = onDay("-06-21")
        out[.leapDay] = onDay("-02-29")
        out[.yearEnd] = onDay("-12-31")
        out[.halloween] = onDay("-10-31")
        out[.valentines] = onDay("-02-14")
        // A year counts on the first training day of the last month it still lacked, so in December.
        out[.allSeasons] = Dictionary(grouping: training) { String($0.prefix(4)) }.compactMap { year, d in
            Set(d.map { $0.prefix(7) }).count == 12 ? d.first { $0.hasPrefix("\(year)-12") }.map { Point(id: year, day: $0) } : nil
        }.sorted { $0.day < $1.day }

        // Weeks, always Monday to Sunday, as the weeks of training.
        func monday(_ day: String) -> String { TrainingFacts.weekStart(day, firstWeekday: 2) }
        out[.fridayThirteenth] = onDay("-13").filter { WallClock.shift(monday($0.day), by: 4) == $0.day }
        let full = Dictionary(grouping: (out[.fullNights] ?? []).map(\.day), by: monday)
        out[.fullWeeks] = full.compactMap { week, d in d.count >= nightsPerFullWeek ? Point(id: week, day: d.sorted()[nightsPerFullWeek - 1]) : nil }
            .sorted { $0.day < $1.day }
        /// A stretch counts on the day that completes it: the `need`th of its days.
        func stretches(_ days: [String], need: Int, by key: (String) -> String) -> [Point] {
            Dictionary(grouping: Set(days), by: key).compactMap { k, d in d.count >= need ? Point(id: k, day: d.sorted()[need - 1]) : nil }
                .sorted { $0.day < $1.day }
        }
        out[.fullMonths] = stretches((out[.fullNights] ?? []).map(\.day), need: nightsPerFullMonth) { String($0.prefix(7)) }
        out[.strengthWeeks] = stretches(strength.map(\.day), need: strengthDaysPerWeek, by: monday)
        out[.gainz] = stretches(strength.map(\.day), need: gainzDaysPerWeek, by: monday)
        out[.weekends] = stretches(training.filter { $0 >= WallClock.shift(monday($0), by: 5) }, need: 1, by: monday)
        out[.activeWeeks] = stretches(training, need: activeDaysPerWeek, by: monday)
        out[.foodWeeks] = stretches(eaten.map(\.day), need: foodDaysPerWeek, by: monday)
        out[.trainingYears] = stretches(training, need: trainingDaysPerYear) { String($0.prefix(4)) }
        out[.variedWeeks] = Dictionary(grouping: eaten, by: { monday($0.day) }).compactMap { week, e in
            // `eaten` is in order, so the day the last food needed came in is the day the week counts.
            let new = firsts(e, \.food, \.day)
            return new.count >= foodsPerVariedWeek ? Point(id: week, day: new[foodsPerVariedWeek - 1].day) : nil
        }.sorted { $0.day < $1.day }
        let active = Dictionary(grouping: training, by: monday)
        let recorded = Dictionary(grouping: days.map(\.day), by: monday)
        out[.restWeeks] = active.compactMap { week, d in
            // Rest beside training, on days the app knows of: a week with the strap in a drawer is no rest.
            let last = WallClock.shift(week, by: 6), rested = Set(recorded[week] ?? []).subtracting(trained)
            return last < today && d.count >= restDaysPerWeek && rested.count >= restDaysPerWeek ? Point(id: week, day: last) : nil
        }.sorted { $0.day < $1.day }
        out[.balancedWeeks] = active.compactMap { week, d in
            let last = WallClock.shift(week, by: 6)
            return last < today && (3...5).contains(d.count) && (full[week]?.count ?? 0) >= nightsPerFullWeek ? Point(id: week, day: last) : nil
        }.sorted { $0.day < $1.day }
        let kinds: [(String, String)] = strength.map { ("strength", $0.day) }
            + long.filter { $0.kind == .endurance }.map { ("endurance", $0.day) } + (out[.mobility] ?? []).map { ("mobility", $0.day) }
        out[.allRoundWeeks] = Dictionary(grouping: kinds, by: { monday($0.1) }).compactMap { week, k in
            // The day the third kind came in.
            let first = Dictionary(grouping: k, by: \.0).compactMapValues { $0.map(\.1).min() }
            return first.count == 3 ? first.values.max().map { Point(id: week, day: $0) } : nil
        }.sorted { $0.day < $1.day }
        return out
    }

    // MARK: Reading

    public struct Medal: Equatable, Codable, Sendable, Identifiable {
        public let id: String
        public let series: MedalSeries
        public let mark: Int
        public let stage: Int
        public var earnedDay: String
        /// Awarded and not shown yet.
        public var isNew: Bool
        /// When it was written down, unix seconds.
        public var awardedTs = 0
    }

    /// One series as a page shows it.
    public struct Standing: Equatable, Codable, Sendable, Identifiable {
        public var id: String { series.rawValue }
        public let series: MedalSeries
        /// The total so far, in `series.unit`.
        public let have: Double
        /// The next step, nil after the last.
        public let next: Int?
        /// How far from the last step to the next, 0 to 1.
        public let share: Double
        /// Every step reached, the highest first.
        public let medals: [Medal]
    }

    public struct Change: Equatable, Sendable {
        /// Every series in the order of the catalogue, also those without a medal yet.
        public var standings: [Standing]
        public var write: [MedalRow]
        public var remove: [String]
    }

    /// Puts what is reached beside what was awarded, by the rules of `Medals.reconcile`. Of several steps reached at once only the
    /// highest is new: one look at the news, not four.
    public static func reconcile(_ facts: MedalFacts, awarded: [MedalRow], today: String, now: Int, quiet: Bool, units: Units = .metric) -> Change {
        let mine = awarded.filter { $0.id.hasPrefix(idPrefix) }
        let stored = Dictionary(mine.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let counted = points(facts, today: today)
        var change = Change(standings: [], write: [], remove: []), standing = Set<String>()
        for series in allCases {
            let p = counted[series] ?? []
            var sums: [Double] = [], total = 0.0
            for x in p { total += x.amount; sums.append(total) }
            var medals: [Medal] = [], newer = false
            for mark in series.marks.reversed() {
                // A sum of many decimals may end a hair under a round number.
                guard let at = sums.firstIndex(where: { $0 >= series.reach(mark, units) - 1e-6 }) else { continue }
                let id = series.medalId(mark)
                let row = Medals.settled(id: id, group: series.area.rawValue, evidence: p[at...].map { ($0.id, $0.day) }, stored: stored[id],
                                     today: today, now: now, quiet: quiet || newer)
                newer = newer || row.seenTs == nil
                if row != stored[id] { change.write.append(row) }
                standing.insert(id)
                medals.append(Medal(id: id, series: series, mark: mark, stage: series.stage(mark), earnedDay: row.earnedDay, isNew: row.seenTs == nil,
                                    awardedTs: row.awardedTs))
            }
            let next = series.marks.first { series.reach($0, units) > total + 1e-6 }, last = medals.first.map { series.reach($0.mark, units) } ?? 0
            change.standings.append(Standing(series: series, have: total, next: next,
                                             share: next.map { min(1, max(0, (total - last) / (series.reach($0, units) - last))) } ?? 1, medals: medals))
        }
        change.remove = mine.map(\.id).filter { !standing.contains($0) }
        return change
    }

    public enum ReadError: Error { case daysMissing }

    /// Works the series out, writes what changed and returns them with the single bests and reached goals (`Medals`) that stand behind
    /// them, from one read of the history. A throw means the history could not be read, and then nothing is
    /// taken back.
    public static func sync(reader: StoreReader, goals: [TrainingFacts.Goal], weekGoals: [TrainingFacts.Goal], dismissedDetectedSpans: [String], now: Int,
                            timeZone: TimeZone, quiet: Bool, units: Units) async throws -> (standings: [Standing], records: [Medals.Medal]) {
        let store = reader.store, from = now - TrainingHistoryWindow.allDays * 86_400
        var facts = try await read(reader: reader, goals: goals, dismissedDetectedSpans: dismissedDetectedSpans, from: from, now: now, timeZone: timeZone)
        facts.weekGoals = weekGoals
        let today = WallClock.reading(now, timeZone: timeZone).day
        let awarded = try await store.medals()
        let change = reconcile(facts, awarded: awarded, today: today, now: now, quiet: quiet, units: units)
        let records = Medals.reconcile(facts.training, awarded: awarded, today: today, now: now, quiet: quiet)
        try await store.saveMedals(change.write + records.write, removing: change.remove + records.remove)
        return (change.standings, records.medals)
    }

    /// The days with their measured steps: the strap's own count, else the phone's health data. A strap without a step counter has
    /// its steps there alone, and a day without the strap has only them.
    static func days(_ rows: [DailyMetric], charge: [String: Double], health: [AppleDaily]) -> [MedalDay] {
        let phone = Dictionary(health.compactMap { h in h.steps.map { (h.day, $0) } }, uniquingKeysWith: max)
        let known = Set(rows.map(\.day))
        return rows.map { r in
            let own = r.steps.flatMap { $0 > 0 ? $0 : nil }
            return MedalDay(day: r.day, sleepMin: r.totalSleepMin, charge: charge[r.day], steps: own ?? phone[r.day])
        } + phone.filter { !known.contains($0.key) }.map { MedalDay(day: $0.key, steps: $0.value) }
    }

    static func read(reader: StoreReader, goals: [TrainingFacts.Goal], dismissedDetectedSpans: [String], from: Int, now: Int,
                     timeZone: TimeZone) async throws -> MedalFacts {
        let store = reader.store
        _ = try await store.strengthWorkouts(from: from, to: now, limit: 1)
        _ = try await store.nativeWorkouts(from: from, to: now, limit: 1)
        let sessions = await TrainingSessionResolver.read(reader: reader, from: from, to: now, dismissedDetectedSpans: dismissedDetectedSpans).sessions
        var training = TrainingFacts.make(sessions, await AthleteModelPass.strengthLogs(store: store, from: from, to: now), timeZone: timeZone)
        training.goals = goals
        let heights = Dictionary(grouping: try await store.workoutElevations(from: from, to: now), by: { $0.key.startTs })
            .mapValues { Dictionary(uniqueKeysWithValues: $0.map { ($0.key, $0.value) }) }
        let climbs = sessions.compactMap { s in
            heights[s.row.startTs].flatMap {
                WorkoutElevationRow.resolve(startTs: s.row.startTs, sport: s.row.sport, rowSource: s.row.source, in: $0)?.ascentM
            }.map { (s.id, $0) }
        }
        let first = WallClock.reading(from, timeZone: timeZone).day, today = WallClock.reading(now, timeZone: timeZone).day
        let known = try await store.dailyMetricDaysBySource()
        let rows = await reader.dailyRows(from: first, to: today)
        // The read of the days does not throw; an empty answer beside stored days is a failed one.
        if rows.isEmpty, known.values.contains(where: { $0.contains { $0 >= first && $0 <= today } }) { throw ReadError.daysMissing }
        let charge = await SimilarDaysRead.resolvedCharge(reader: reader, from: first, to: today, rows: rows)
        let food = MedalFood(entries: try await store.foodLogEntries(from: first, to: today),
                             fullDays: try await store.foodCompleteDays(from: first, to: today),
                             plan: try await store.mealPlan(from: first, to: today))
        return MedalFacts(training: training,
                          days: days(rows, charge: charge, health: try await PhoneHealthReads.daily(store: store, from: first, to: today)),
                          climbM: Dictionary(climbs, uniquingKeysWith: { a, _ in a }), food: food)
    }
}
