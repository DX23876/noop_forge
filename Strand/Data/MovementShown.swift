import Foundation
import StrandCore
import StrandTraining

// The ready programmes and the movement check as a page shows them, for both phones: finished words, pictures and values in the
// wearer's units. The catalogue, the timing and what a check says are the core's (`MovementProgrammes`, `MovementCheckup`).
//
// Analysis migration required: no.

enum MovementShown {
    /// One programme in a list.
    struct Card: Encodable, Equatable, Identifiable {
        var id: String, kind: String, title: String, summary: String
        /// "5 min · Mobility".
        var line: String
        var photo: String
        /// The lengths of the filter it answers to (`MovementProgrammes.Length`).
        var lengths: [String]
    }

    struct Choice: Encodable, Equatable, Identifiable { var id: String, title: String }

    /// One of the ready strength plans.
    struct Strength: Encodable, Equatable, Identifiable { var id: String, title: String, summary: String, line: String }

    /// The page with every ready programme.
    struct Page: Encodable, Equatable {
        var kinds: [Choice]
        var lengths: [Choice]
        var cards: [Card]
        var strength: [Strength]
        /// Lengths the strength plans answer to.
        var strengthLengths: [String]
        var suggestionTitle: String
        var suggestion: Card?
        var checkTitle: String
        var checkLine: String
        var nothing: String
    }

    /// A programme kept for today, as a row on the Training tab.
    struct Row: Encodable, Equatable, Identifiable { var id: String, title: String, line: String }

    struct Weekday: Encodable, Equatable, Identifiable {
        var id: Int
        var short: String, name: String
        var isOn: Bool
    }

    /// One exercise of a programme.
    struct Drill: Encodable, Equatable, Identifiable {
        var id: String, name: String, dose: String
        var steps: [String]
    }

    struct Detail: Encodable, Equatable {
        var card: Card
        var weekdays: [Weekday]
        var daysTitle: String, daysNote: String
        var start: String, exercises: String
        var needs: String?
        var care: String
        var drills: [Drill]
    }

    struct Value: Encodable, Equatable {
        var side: String?
        var text: String
        var change: String?
    }

    /// One test of the last check beside the wearer's own earlier value.
    struct TestRow: Encodable, Equatable, Identifiable {
        var id: String, title: String
        var values: [Value]
        var note: String?
    }

    // MARK: Exercises

    private static let exercises: [String: TrainingExercise] =
        Dictionary(BundledExerciseCatalog.exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

    /// The library's exercise of a drill. The engine's mobility set has names of its own; the one that is also in the library
    /// is found there, the others have no figure.
    static func exercise(_ id: String) -> TrainingExercise? { exercises[id == "worlds-greatest-stretch" ? "exdb:1604" : id] }

    /// The name of a drill: the engine's own keys first, then the exercise library.
    static func name(_ id: String) -> String {
        if let own = StudioDrillText.keyName(id) { return own }
        return exercises[id].map { ExerciseNameText.title($0) } ?? ExerciseNameText.title(id: id, fallback: id)
    }

    static func steps(_ id: String) -> [String] { exercise(id).map { ExerciseInstructions.steps($0) } ?? [] }

    // MARK: Pictures

    /// Assets `movementPhoto_<name>_<f|m>`, on Android `movement_photo_<name>_<f|m>`. Without a sex that says it the people take turns.
    static func photo(_ p: MovementProgramme, person: MedalSeries.Person?) -> String {
        let place = MovementProgrammes.all.firstIndex(of: p) ?? 0
        return picture(p.id.replacingOccurrences(of: "-", with: "_"), place: place, person: person)
    }

    static func photo(_ t: MovementTest, person: MedalSeries.Person?) -> String {
        picture("test_" + t.rawValue, place: MovementTest.allCases.firstIndex(of: t) ?? 0, person: person)
    }

    /// The wearer's sex as the profile has it, for the people in the pictures. `d` is the phone's own settings.
    static func person(_ d: UserDefaults = .standard) -> MedalSeries.Person? {
        MedalSeries.Person(sex: d.string(forKey: "profile.sex") ?? "", bodyFormulaSex: d.string(forKey: "profile.bodyFormulaSex") ?? "")
    }

    private static func picture(_ name: String, place: Int, person: MedalSeries.Person?) -> String {
        let turn: MedalSeries.Person = place.isMultiple(of: 2) ? .woman : .man
        let wanted = person ?? turn
        let other: MedalSeries.Person = wanted == .woman ? .man : .woman
        // Not every picture exists with both people; the other one shows the same movement.
        let found = [wanted, other].map { "\(name)_\($0.rawValue)" }.first { photos.contains($0) }
        return found.map { "movementPhoto_" + $0 } ?? "studioPhoto_mobility"
    }

    /// The pictures in the app. `Tools/test_movement_photos.py` holds this list against both phones' files.
    static let photos: Set<String> = [
        "after_lifting_f", "after_lifting_m", "after_run_f", "after_run_m",
        "after_sitting_f", "after_sitting_m", "before_bed_f", "before_bed_m",
        "before_lifting_f", "before_lifting_m", "before_run_f", "before_run_m",
        "core_gentle_f", "core_gentle_m", "core_short_f", "core_short_m",
        "core_strong_f", "core_strong_m", "core_ten_f", "core_ten_m",
        "desk_f", "desk_m", "hips_ankles_f", "hips_ankles_m",
        "legs_f", "legs_m", "morning_f", "morning_m",
        "shoulders_f", "shoulders_m", "test_armsOverhead_f", "test_armsOverhead_m",
        "test_deepSquat_f", "test_deepSquat_m", "test_kneeToWall_f", "test_kneeToWall_m",
        "test_legRaise_f", "test_legRaise_m", "warm_up_f", "warm_up_m",
        "whole_body_mobility_f", "whole_body_mobility_m", "whole_body_stretch_f", "whole_body_stretch_m",
    ]

    // MARK: Programmes

    static func card(_ p: MovementProgramme, person: MedalSeries.Person?) -> Card {
        let line = MovementText.minutes(p.minutes).words + " · " + MovementText.kind(p.kind).words
        return Card(id: p.id, kind: p.kind.rawValue, title: MovementText.title(p).words, summary: MovementText.summary(p).words, line: line,
                    photo: photo(p, person: person), lengths: MovementProgrammes.Length.allCases.filter { $0.holds(p.minutes) }.map(\.rawValue))
    }

    static func page(_ book: MovementBook, today: String, person: MedalSeries.Person?) -> Page {
        let kinds = [Choice(id: "", title: MovementText.allKinds.words), Choice(id: "strength", title: MovementText.strength.words)]
            + MovementProgramme.Kind.allCases.map { Choice(id: $0.rawValue, title: MovementText.kind($0).words) }
        let strength = TrainingProgramCatalog.templates(exercises: BundledExerciseCatalog.exercises).map {
            Strength(id: $0.id, title: $0.title.localizedCatalogValue, summary: $0.summary.localizedCatalogValue,
                     line: String(localized: "\($0.daysPerWeek) days a week"))
        }
        let checkLine: String
        if MovementCheckup.isDue(book.checks, today: today) { checkLine = MovementText.checkDue.words } else { checkLine = lastLine(book) ?? MovementText.checkIntro.words }
        return Page(kinds: kinds, lengths: MovementProgrammes.Length.allCases.map { Choice(id: $0.rawValue, title: MovementText.length($0).words) },
                    cards: MovementProgrammes.all.map { card($0, person: person) }, strength: strength,
                    strengthLengths: [MovementProgrammes.Length.any.rawValue, MovementProgrammes.Length.longer.rawValue],
                    suggestionTitle: MovementText.checkFits.words,
                    suggestion: MovementFocus.suggestion(book.checks).map { card($0, person: person) },
                    checkTitle: AppPages.title(.movementCheck), checkLine: checkLine, nothing: MovementText.nothingFits.words)
    }

    /// What waits today, for the Training tab.
    static func today(_ book: MovementBook, today: String) -> [Row] {
        book.week.on(today).map { Row(id: $0.id, title: MovementText.title($0).words, line: MovementText.today(minutes: $0.minutes).words) }
    }

    static func detail(_ p: MovementProgramme, week: MovementWeek, weekStart: TrainingWeekStart, person: MedalSeries.Person?) -> Detail {
        let kept = Set(week.weekdays(p.id))
        let weekdays = weekStart.weekdays.map {
            Weekday(id: $0.rawValue, short: StudioWeekdayText.short($0), name: StudioWeekdayText.name($0), isOn: kept.contains($0))
        }
        let drills = p.drills.compactMap { d -> Drill? in
            guard let id = d.exerciseId else { return nil }
            return Drill(id: id, name: name(id), dose: MovementText.dose(d).words, steps: steps(id))
        }
        return Detail(card: card(p, person: person), weekdays: weekdays, daysTitle: MovementText.days.words, daysNote: MovementText.daysNote.words,
                      start: MovementText.start.words, exercises: MovementText.exercises.words, needs: MovementText.needs(p)?.words, care: MovementText.care(p).words, drills: drills)
    }

    // MARK: The check

    static func value(_ v: Double, _ test: MovementTest, system: UnitSystem) -> String {
        if let level = MovementText.level(Int(v), test) { return level.words }
        return UnitFormatter.lengthText(v, system: system)
    }

    /// The last check, test by test. Empty without one.
    static func rows(_ book: MovementBook, system: UnitSystem) -> [TestRow] {
        guard let last = book.checks.last else { return [] }
        return last.results.map { r in
            let title = MovementText.title(r.test).words
            guard !r.hurt else { return TestRow(id: r.test.rawValue, title: title, values: [], note: MovementText.hurtLine.words) }
            let c = MovementCheckup.compare(r.test, in: last, history: book.checks)
            func shown(_ one: MovementCheckup.Comparison?, side: CatalogPhrase?) -> Value? {
                guard let one else { return nil }
                return Value(side: side?.words, text: value(one.now, r.test, system: system),
                             change: (one.change.map(MovementText.change) ?? MovementText.first).words)
            }
            let sides = r.test.perSide
            let values = [shown(c.left, side: sides ? MovementText.left : nil), shown(c.right, side: sides ? MovementText.right : nil)]
            return TestRow(id: r.test.rawValue, title: title, values: values.compactMap { $0 },
                           note: MovementFocus.uneven(r) ? MovementText.uneven.words : nil)
        }
    }

    /// One test as the page asks it. A test without `levels` is measured with a ruler, in centimetres.
    struct Test: Encodable, Equatable, Identifiable {
        var id: String, title: String, question: String, photo: String
        var steps: [String]
        var perSide: Bool
        var levels: [String]
        var lowest: Double, highest: Double
        /// Where the first tap on the ruler starts, left and right.
        var starts: [Double]
    }

    struct CheckPage: Encodable, Equatable {
        var intro: String, care: String, start: String
        var last: String?, lastDay: String?, due: String?
        var rows: [TestRow]
        var suggestionTitle: String
        var suggestion: Card?
        var tests: [Test]
        /// What the ruler's buttons add, in centimetres.
        var step: Double
        var left: String, right: String, hurts: String, hurtLine: String
    }

    static func checkPage(_ book: MovementBook, today: String, person: MedalSeries.Person?, system: UnitSystem) -> CheckPage {
        CheckPage(intro: MovementText.checkIntro.words, care: MovementText.checkCare.words,
                  start: (book.checks.isEmpty ? MovementText.checkStart : MovementText.checkAgain).words,
                  last: lastLine(book), lastDay: book.checks.last?.day,
                  due: MovementCheckup.isDue(book.checks, today: today) ? MovementText.checkDue.words : nil,
                  rows: rows(book, system: system), suggestionTitle: MovementText.checkFits.words,
                  suggestion: MovementFocus.suggestion(book.checks).map { card($0, person: person) },
                  tests: MovementTest.allCases.map { test($0, book: book, person: person, system: system) }, step: rulerStep(system),
                  left: MovementText.left.words, right: MovementText.right.words, hurts: MovementText.hurts.words, hurtLine: MovementText.hurtLine.words)
    }

    private static func test(_ t: MovementTest, book: MovementBook, person: MedalSeries.Person?, system: UnitSystem) -> Test {
        var range: ClosedRange<Double> = 1...3
        if case .centimetres(let r, _) = t.measure { range = r }
        return Test(id: t.rawValue, title: MovementText.title(t).words, question: MovementText.question(t).words, photo: photo(t, person: person),
                    steps: MovementText.steps(t).map(\.words), perSide: t.perSide, levels: (1...3).compactMap { MovementText.level($0, t)?.words },
                    lowest: range.lowerBound, highest: range.upperBound,
                    starts: [rulerStart(t, right: false, book: book, system: system), rulerStart(t, right: true, book: book, system: system)])
    }

    /// "Last check: Mon 28 Dec"; nil before the first.
    static func lastLine(_ book: MovementBook) -> String? {
        book.checks.last.map { MovementText.last("\(StudioDateText.weekday($0.day)) \(StudioDateText.dayOfMonth($0.day))").words }
    }

    /// What the ruler's buttons add, in centimetres: half a centimetre, a quarter of an inch.
    static func rulerStep(_ system: UnitSystem) -> Double { system == .imperial ? 0.635 : 0.5 }

    /// Where the first tap on the ruler starts: the wearer's last value of that side, else a value in the middle.
    static func rulerStart(_ test: MovementTest, right: Bool, book: MovementBook, system: UnitSystem) -> Double {
        for check in book.checks.reversed() {
            guard let r = check.result(test) else { continue }
            if let v = right ? r.right : r.left { return v }
        }
        return system == .imperial ? 10.16 : 10
    }

    // MARK: A photo round

    /// `--demo-movement checked | due | none`, on Android the extra `demo_movement`.
    static func demo(_ name: String?, today: String) -> MovementBook? {
        func check(_ day: String, _ wall: (Double, Double), _ leg: (Double, Double), _ arms: Double, _ squat: Double) -> MovementCheck {
            MovementCheck(day: day, results: [
                MovementResult(test: .kneeToWall, left: wall.0, right: wall.1), MovementResult(test: .legRaise, left: leg.0, right: leg.1),
                MovementResult(test: .armsOverhead, left: arms), MovementResult(test: .deepSquat, left: squat),
            ])
        }
        var week = MovementWeek()
        let weekday = StudioDay.weekday(today) ?? .monday
        switch name {
        case "none": return MovementBook()
        case "checked":
            week.set("before-bed", [weekday])
            return MovementBook(checks: [check(StudioDay.add(today, -33), (8, 8.5), (2, 2), 9, 2), check(StudioDay.add(today, -3), (10.5, 9), (2, 3), 8, 2)],
                                week: week)
        case "due":
            return MovementBook(checks: [check(StudioDay.add(today, -30), (8, 8.5), (2, 2), 9, 2)], week: week)
        default: return nil
        }
    }
}
