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
        /// Weekdays it is kept on, Monday 1.
        var days: [Int]
    }

    /// One exercise of a programme.
    struct Drill: Encodable, Equatable, Identifiable {
        var id: String, name: String, dose: String
        var steps: [String]
    }

    struct Detail: Encodable, Equatable {
        var card: Card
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

    private static func picture(_ name: String, place: Int, person: MedalSeries.Person?) -> String {
        let turn: MedalSeries.Person = place.isMultiple(of: 2) ? .woman : .man
        return "movementPhoto_\(name)_\((person ?? turn).rawValue)"
    }

    // MARK: Programmes

    static func card(_ p: MovementProgramme, week: MovementWeek, person: MedalSeries.Person?) -> Card {
        let line = MovementText.minutes(p.minutes).words + " · " + MovementText.kind(p.kind).words
        return Card(id: p.id, kind: p.kind.rawValue, title: MovementText.title(p).words, summary: MovementText.summary(p).words, line: line,
                    photo: photo(p, person: person), days: week.weekdays(p.id).map(\.rawValue))
    }

    static func detail(_ p: MovementProgramme, week: MovementWeek, person: MedalSeries.Person?) -> Detail {
        let drills = p.drills.compactMap { d -> Drill? in
            guard let id = d.exerciseId else { return nil }
            return Drill(id: id, name: name(id), dose: MovementText.dose(d).words, steps: steps(id))
        }
        return Detail(card: card(p, week: week, person: person), needs: MovementText.needs(p)?.words, care: MovementText.care(p).words, drills: drills)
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
