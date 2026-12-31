import Foundation
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopStore

/// How much is good, how much it was, and whether the wearer copes with it: one reading for Training Load, Today, the
/// morning advice, the alert and the coach on both phones.
struct TrainingLoadScale: Sendable, Equatable {
    struct Lane: Sendable, Equatable {
        let reading: LoadScaleReading
        /// Beyond this nothing more is asked for: the good amount, the goal's figure or the wearer's own goal.
        let target: LoadMark
        /// The one mark shown now: the next step, or the target.
        let mark: LoadMark
        /// A usual week, in minutes or working sets. Nil until four weeks are known.
        let usual: Int?
        /// The last weeks as the line runs, oldest first.
        let points: [LoadScalePoint]
        let inHardPhase: Bool
        let performance: PerformanceLevel.State
        /// The first days back after a reported break.
        let isFirstWeekBack: Bool
        /// Muscle groups or minutes aside: days of the last seven nobody measured.
        var unmeasuredDays: Int { AmountScale.windowDays - reading.measuredDays }
    }

    /// Nil under 18, where the guideline is another one.
    let strength: Lane?
    let cardio: Lane?
    let strain: StrainReading
    /// The wearer asked not to have the amount rated. The words and marks stay away, the check on how they cope stays.
    let unrated: Bool
    let feeling: WeekFeeling?
    /// Ask how the week has felt: only in a hard phase, once a week.
    let asksFeeling: Bool
    let cardioFocus: TrainingFocus
    let strengthFocus: TrainingFocus

    func lane(_ kind: TrainingLaneKind) -> Lane? { kind == .strength ? strength : cardio }
}

enum TrainingLoadScaleReader {
    struct Input: Sendable {
        let today: String
        let options: TrainingGuidanceReader.Options
        let minutes: ActiveMinutesCount
        /// The first day `minutes` were read from.
        let from: String
        let sessions: [UnifiedTrainingSession]
        let resolution: TrainingCardioLoadResolution
        let strength: ResolvedStrengthHistory
        let cardioSeries: TrainingLoadLanes.CardioSeries
        let history: TrainingLoadLanes.History
        let nights: RecoveryState
        let apple: [VO2maxReading]
        let cardioFocus: TrainingFocus
        let strengthFocus: TrainingFocus
        let offset: Int
    }

    /// Complete weeks the remembered step is moved over.
    static let stepWeeks = 8

    static func build(_ input: Input, book: LoadBook) -> (scale: TrainingLoadScale, book: LoadBook) {
        let today = input.today, options = input.options
        let cardioDays = input.minutes.byDay.mapValues { LoadScaleDay(amount: $0.total) }
        let strengthDays = TrainingGuidanceReader.strengthAmounts(sessions: input.sessions, strengthWorkouts: input.strength.workouts,
                                                                  offset: input.offset)
            .mapValues { LoadScaleDay(amount: $0.sets, isStrengthDay: $0.isStrengthDay) }
        // The band knows the wearer from the first measured day on, the gym from the first session if that was earlier.
        let measured = options.pulseUnreliable ? nil : firstMeasured(input)
        let known = [measured, input.history.start.cardio, input.history.start.strength].compactMap { $0 }.min()
        let cardioFirst = options.pulseUnreliable ? known : measured, strengthFirst = known

        // Through yesterday until today holds something, so a morning never loses the day a week ago to an empty one.
        let cardioDay = (cardioDays[today]?.amount ?? 0) >= AmountScale.trainedMinutes ? today : WeeklyDigestEngine.addDays(today, -1)
        let strengthDay = strengthDays[today] != nil ? today : WeeklyDigestEngine.addDays(today, -1)
        var book = book

        let marks = performance(input, through: today), before = performance(input, through: WeeklyDigestEngine.addDays(today, -AmountScale.windowDays))
        func strainLane(_ kind: TrainingLaneKind, load: [String: Double], unknown: Set<String>, first: String?, days: [String: LoadScaleDay],
                        level: PerformanceLevel) -> StrainLane {
            let gaps = kind == .cardio ? input.minutes.unmeasured : []
            return StrainLane(load: load, unknown: unknown.union(input.history.pauseDays), firstDay: first,
                              isEnough: { AmountScale.isGood(lane: kind, days: days, unmeasured: gaps, through: $0) }, performance: level,
                              readThrough: kind == .strength ? strengthDay : cardioDay)
        }
        let strengthLoad = TrainingLoadLanes.strengthByDay(input.strength.workouts, tzOffsetSeconds: input.offset)
        let strengthLane = strainLane(.strength, load: strengthLoad, unknown: [], first: input.history.start.strength, days: strengthDays,
                                      level: marks.strength)
        let cardioLane = strainLane(.cardio, load: input.cardioSeries.byDay, unknown: input.cardioSeries.unknownDays,
                                    first: input.history.start.cardio, days: cardioDays, level: marks.cardio)
        let feeling = book.feeling(on: today)
        let strain = LoadStrain.read(strength: strengthLane, cardio: cardioLane, nights: input.nights, feeling: feeling,
                                     inDeficit: options.dietDirection == .lose, unwell: options.unwell || input.history.declaredAway,
                                     wasDownAWeekAgo: before.strength.state == .down || before.cardio.state == .down, through: today)

        func lane(_ kind: TrainingLaneKind, days: [String: LoadScaleDay], first: String?, day: String, strain: StrainLane) -> TrainingLoadScale.Lane? {
            let gaps = kind == .cardio ? input.minutes.unmeasured : []
            guard let reading = AmountScale.reading(lane: kind, days: days, unmeasured: gaps, firstDay: first,
                                                  reportedPause: input.history.declaredAway ? [day] : [], age: options.age, through: day)
            else { return nil }
            let weeks = completeWeeks(kind, days: days, gaps: gaps, input: input, first: first)
            let step = LoadBook.advanced(kind == .strength ? book.strength : book.cardio, lane: kind, weeks: weeks)
            if kind == .strength { book.strength = step } else { book.cardio = step }
            let goal = EnoughTarget.forFocus(kind == .strength ? input.strengthFocus : input.cardioFocus, age: options.age)
            let own = kind == .strength ? options.ownStrengthDays : options.ownWeeklyMinutes
            let target = AmountScale.target(lane: kind, goal: kind == .strength ? goal?.strengthDaysLow : goal?.minutesLow, ownGoal: own)
            return TrainingLoadScale.Lane(
                reading: reading, target: target, mark: AmountScale.mark(for: reading, target: target, step: step?.step, ownGoal: own),
                usual: AmountScale.usual(lane: kind, days: days, unmeasured: gaps.union(input.history.pauseDays), firstDay: first, through: day),
                points: AmountScale.course(lane: kind, days: days, unmeasured: gaps, firstDay: first, through: day),
                inHardPhase: strain.isInHardPhase(on: today), performance: strain.performance.state,
                isFirstWeekBack: input.history.comeback(today: today).lightWeek)
        }
        let strength = lane(.strength, days: strengthDays, first: strengthFirst, day: strengthDay, strain: strengthLane)
        let cardio = lane(.cardio, days: cardioDays, first: cardioFirst, day: cardioDay, strain: cardioLane)
        let hard = strengthLane.isInHardPhase(on: today) || cardioLane.isInHardPhase(on: today)
        return (TrainingLoadScale(strength: strength, cardio: cardio, strain: strain, unrated: book.unrated, feeling: feeling,
                                  asksFeeling: hard && book.answer(on: today) == nil && !options.unwell && !input.history.declaredAway,
                                  cardioFocus: input.cardioFocus, strengthFocus: input.strengthFocus), book)
    }

    static func firstMeasured(_ input: Input) -> String? {
        var day = input.from
        while day <= input.today {
            // Today counts as measured while it runs, which says nothing about the band.
            if !input.minutes.unmeasured.contains(day), day < input.today || input.minutes.byDay[day] != nil { return day }
            day = WeeklyDigestEngine.addDays(day, 1)
        }
        return nil
    }

    static func completeWeeks(_ kind: TrainingLaneKind, days: [String: LoadScaleDay], gaps: Set<String>, input: Input,
                              first: String?) -> [LoadBook.Week] {
        let running = TrainingGuidanceReader.weekStart(input.today, firstWeekday: input.options.firstWeekday)
        return (1...stepWeeks).reversed().compactMap { back in
            let start = WeeklyDigestEngine.addDays(running, -7 * back)
            guard let first, first <= start else { return nil }
            let keys = (0..<7).map { WeeklyDigestEngine.addDays(start, $0) }
            // Judged once and for all: a week whose last day the strap has not handed over yet waits up to two days.
            if gaps.contains(keys[6]), WeeklyDigestEngine.addDays(keys[6], 2) >= input.today { return nil }
            let amount = keys.reduce(0) { sum, key in
                guard let day = days[key] else { return sum }
                return sum + (kind == .strength ? (day.isStrengthDay ? 1 : 0) : day.amount)
            }
            let known = keys.filter { !gaps.contains($0) }.count >= AmountScale.minimumMeasuredDays
            return LoadBook.Week(start: start, amount: amount, counts: known && input.history.declaredDays.isDisjoint(with: keys))
        }
    }

    /// Both lanes' performance against the wearer's own level: the estimated maximum of every lift, and the heartbeats
    /// per kilometre in the main sport. A pulse that needs more beats while Apple's cardio fitness rises is no fall.
    static func performance(_ input: Input, through day: String) -> (strength: PerformanceLevel, cardio: PerformanceLevel) {
        let workouts = input.strength.workouts.sorted { $0.startTs < $1.startTs }
        let ids = Set(workouts.flatMap { $0.exercises.compactMap(\.templateId) }).sorted()
        let lifts = ids.map { id in
            StrengthSession.exerciseHistory(templateId: id, workouts: workouts, templates: input.strength.templates, tzOffsetSeconds: input.offset)
                .compactMap { point in point.bestE1RMKg.map { PerformanceMark(day: point.day, value: $0) } }
                .filter { $0.day <= day }
        }
        let runs = CardioSession.sessions(input.sessions.filter { !input.resolution.duplicateSessionIds.contains($0.id) }.map(\.row),
                                          tzOffsetSeconds: input.offset).filter { $0.day <= day }
        let evidence = CardioEvidence.reading(apple: input.apple.filter { $0.day <= day }, sessions: runs, through: day)
        var cardio = PerformanceLevel.unknown
        if let sport = evidence.efficiency?.sport {
            cardio = PerformanceLevel.read(runs.reversed().filter { $0.sport.lowercased() == sport.lowercased() }.compactMap { run in
                run.beatsPerKm.map { PerformanceMark(day: run.day, value: $0) }
            }, higherIsBetter: false, through: day)
        }
        if cardio.state == .down, evidence.source == .appleVO2max, evidence.evidence == .rising {
            cardio = PerformanceLevel(state: .held, since: nil, dropPercent: nil)
        }
        return (PerformanceLevel.strength(lifts, through: day), cardio)
    }
}
