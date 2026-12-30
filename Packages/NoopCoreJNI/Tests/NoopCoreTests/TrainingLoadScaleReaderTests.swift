import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopStore
import XCTest
@testable import NoopCore

/// The scale as the pages read it, for invented people over many weeks.
final class TrainingLoadScaleReaderTests: XCTestCase {
    private let today = "2026-12-27", from = "2026-07-20"

    /// `minutes` by weeks ago, spread over Tuesday, Thursday and Saturday; `sets` the same over `days` gym days.
    private func scale(minutes: (Int) -> Int, sets: (Int) -> Int = { _ in 0 }, gymDays: Int = 3, kg: (Int) -> Double = { _ in 100 },
                       unmeasured: Set<String> = [], book: LoadBook = LoadBook(), nights: RecoveryState = .holding, away: Bool = false,
                       options edit: (inout TrainingGuidanceReader.Options) -> Void = { _ in },
                       focus: TrainingFocus = .health) -> (scale: TrainingLoadScale, book: LoadBook) {
        var options = TrainingGuidanceReader.Options(maxHR: 190, sex: "male")
        options.age = 40
        edit(&options)
        var count = ActiveMinutesCount()
        count.unmeasured = unmeasured
        var workouts: [HevyWorkout] = [], load: [String: Double] = [:]
        for week in 0..<22 {
            for i in 0..<3 {
                let day = WeeklyDigestEngine.addDays(today, -(7 * week + 2 * i + 1))
                let share = minutes(week) / 3
                if share > 0, day >= from { count.byDay[day] = .init(measured: share); load[day] = Double(share) }
            }
            for i in 0..<gymDays where sets(week) > 0 {
                let day = WeeklyDigestEngine.addDays(today, -(7 * week + 2 * i + 1))
                guard day >= from, let number = PlannedWeek.dayNumber(day) else { continue }
                let start = number * 86_400 + 18 * 3_600, each = sets(week) / gymDays / 2
                let sets = (0..<each).map {
                    HevySet(index: $0, type: .normal, weightKg: kg(week), reps: 5, distanceM: nil, durationS: nil, rpe: nil, customMetric: nil)
                }
                let exercises = ["a", "b"].map { HevyExercise(index: 0, title: $0, templateId: $0, supersetId: nil, notes: nil, sets: sets) }
                workouts.append(HevyWorkout(id: day, title: "Gym", routineId: nil, notes: nil, startTs: start, endTs: start + 3_600,
                                            updatedAtTs: start, createdAtTs: start, exercises: exercises))
            }
        }
        let cardio = TrainingLoadLanes.CardioSeries(byDay: load, unknownDays: [], measured: true, activity: LaneActivity(sessionsByDay: [:]))
        let start = LaneHistoryStart(strength: workouts.isEmpty ? nil : from, cardio: load.isEmpty ? nil : from)
        return TrainingLoadScaleReader.build(.init(
            today: today, options: options, minutes: count, from: from, sessions: [], resolution: TrainingCardioLoadResolution(),
            strength: ResolvedStrengthHistory(sessions: [], workouts: workouts, templates: [:]), cardioSeries: cardio,
            history: .init(whoMinutesByDay: nil, start: start, declaredAway: away), nights: nights, apple: [], cardioFocus: focus,
            strengthFocus: focus, offset: 0), book: book)
    }

    func testThePhotoFitsTheWeekAndTheWearer() {
        XCTAssertEqual(TrainingLoadScaleText.photo(scale(minutes: { _ in 42 }).scale, person: .man), "little_m")
        XCTAssertEqual(TrainingLoadScaleText.photo(scale(minutes: { _ in 180 }, sets: { _ in 24 }).scale, person: .woman), "good_f")
        XCTAssertEqual(TrainingLoadScaleText.photo(scale(minutes: { _ in 420 }, sets: { _ in 90 }).scale, person: .man), "alot_m")
        XCTAssertEqual(TrainingLoadScaleText.photo(scale(minutes: { $0 == 0 ? 30 : 180 }).scale, person: nil).hasSuffix("_m"), false,
                       "without a sex the pictures take turns")
    }

    func testLittleIsTooLittleEvenWhenItIsNormal() {
        let (scale, book) = scale(minutes: { _ in 42 })
        XCTAssertEqual(scale.cardio?.reading.word, .tooLittle)
        XCTAssertEqual(scale.cardio?.usual, 42)
        XCTAssertEqual(scale.cardio?.mark, LoadMark(kind: .step, value: 70))
        XCTAssertEqual(book.cardio?.step.value, 70)
        XCTAssertEqual(scale.strength?.reading.word, .tooLittle, "never having lifted may be said")
        XCTAssertEqual(scale.strain, .none)
        XCTAssertFalse(scale.asksFeeling)
        XCTAssertEqual(scale.cardio?.points.count, AmountScale.courseDays)
    }

    func testThreeTimesTheGuidelineIsALotAndNeverTooMuch() {
        let (scale, _) = scale(minutes: { _ in 450 }, sets: { _ in 90 }, gymDays: 3)
        XCTAssertEqual(scale.cardio?.reading.word, .aLot)
        XCTAssertEqual(scale.strength?.reading.word, .aLot)
        XCTAssertFalse(scale.strain.holdsBack)
        XCTAssertEqual(scale.strength?.performance, .held)
    }

    func testDoublingAsksHowItFeelsAndNothingMore() {
        let steady = scale(minutes: { $0 == 0 ? 400 : 180 })
        XCTAssertEqual(steady.scale.strain.message, .bigStep)
        XCTAssertTrue(steady.scale.asksFeeling)
        XCTAssertFalse(steady.scale.strain.holdsBack)
        var worn = LoadBook()
        worn.answer(.wornOut, on: today)
        let tired = scale(minutes: { $0 == 0 ? 400 : 180 }, book: worn, nights: .strained)
        XCTAssertEqual(tired.scale.strain.message, .littleRecovery)
        XCTAssertFalse(tired.scale.asksFeeling)
    }

    func testStrengthThatFellInAHardPhaseIsTooMuch() {
        let (scale, _) = scale(minutes: { _ in 180 }, sets: { $0 < 2 ? 72 : 36 }, kg: { $0 < 2 ? 85 : 100 })
        XCTAssertEqual(scale.strain.message, .tooMuchNow)
        XCTAssertEqual(scale.strain.lanes, [.strength])
    }

    func testAnOwnGoalAndTheFocusAreMarksAndMoveNoWord() {
        let lose = scale(minutes: { _ in 180 }, focus: .loseWeight).scale
        XCTAssertEqual(lose.cardio?.reading.word, .good)
        XCTAssertEqual(lose.cardio?.mark, LoadMark(kind: .goal, value: 250))
        let small = scale(minutes: { _ in 60 }, options: { $0.ownWeeklyMinutes = 60 }).scale
        XCTAssertEqual(small.cardio?.reading.word, .tooLittle)
        XCTAssertEqual(small.cardio?.mark, LoadMark(kind: .step, value: 60))
    }

    func testABreakRatesNothingAndUnderEighteenHasNoScale() {
        XCTAssertEqual(scale(minutes: { _ in 180 }, away: true).scale.cardio?.reading.word, .resting)
        XCTAssertNil(scale(minutes: { _ in 180 }, options: { $0.age = 16 }).scale.cardio)
    }

    func testABandInADrawerIsNoLazyWeek() {
        let gaps = Set((1...6).map { WeeklyDigestEngine.addDays(today, -$0) })
        let (scale, book) = scale(minutes: { $0 == 0 ? 0 : 40 }, unmeasured: gaps)
        XCTAssertEqual(scale.cardio?.reading.word, .notMeasured)
        XCTAssertNotNil(TrainingLoadScaleText.gap(scale.cardio!))
        XCTAssertEqual(book.cardio?.step.missed, 0)
    }
}
