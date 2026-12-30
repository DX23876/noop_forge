import Foundation
import StrandCore
import StrandTraining

/// The record day as both phones show it, in finished words: the card on Today and on the Training tab, the page with the
/// reasons and the list of attempts. Android gets it as JSON (`studio.record.today`).
///
/// Analysis migration required: no.
struct RecordDayPage: Codable, Equatable {
    struct Reason: Codable, Equatable, Identifiable {
        /// `RecordCall.Why`.
        var id: String
        var text: String
    }

    struct Card: Codable, Equatable {
        var day: String
        /// The exercise of a lift; nil for a run.
        var exercise: String?
        /// "5 km under 25:00", "7 × 80 kg".
        var goal: String
        /// The large figure of the goal and what stands above it: "25:00" and "5 km under".
        var figure: String
        var figureLead: String
        /// The best so far in the same shape, "25:07": the card rolls from it to the goal once.
        var figureFrom: String
        /// `even`, `good`, `strong`.
        var chance: String
        var chanceText: String
        /// 1 to 3, for the marks beside the words.
        var chanceLevel: Int
        var reasons: [Reason]
        var best: String
        var isRun: Bool
        /// `run`, `lift`, `body` with `_f` or `_m`; `_done` before it once it was reached.
        var photo: String
        var care: String
        /// What came of it; nil while it is open.
        var outcome: String?
        var outcomeHead: String?
        var outcomeLine: String?
    }

    struct Attempt: Codable, Equatable, Identifiable {
        var id: String
        var date: String
        var goal: String
        var exercise: String?
        var word: String
        var outcome: String?
        var result: String?
    }

    var title: String
    /// The card, when today is a record day and the wearer has not put it away.
    var card: Card?
    /// The same on the page, also once it was put away.
    var pageCard: Card?
    /// Why there is none today.
    var quiet: String?
    var quietKey: String?
    /// The picture above that sentence.
    var quietPhoto: String?
    var when: String
    var whenTitle: String
    var startText: String
    var notTodayText: String
    var listTitle: String
    var listEmpty: String
    var listNote: String
    var tally: String?
    var attempts: [Attempt]
    var wantsWeather: Bool

    static func make(_ a: RecordDayAnswer, today: String, person: MedalSeries.Person?, exerciseName: (String) -> String) -> RecordDayPage {
        var page = RecordDayPage(title: RecordDayText.title.words, card: nil, pageCard: nil, quiet: nil, quietKey: nil, quietPhoto: nil, when: RecordDayText.when.words,
                                 whenTitle: RecordDayText.whenTitle.words, startText: RecordDayText.start.words,
                                 notTodayText: RecordDayText.notToday.words, listTitle: RecordDayText.listTitle.words, listEmpty: RecordDayText.listEmpty.words,
                                 listNote: RecordDayText.listNote.words, tally: nil, attempts: [], wantsWeather: a.wantsWeather)
        switch a.day {
        case .quiet(let q):
            page.quiet = RecordDayText.quiet(q).words
            page.quietKey = q.rawValue
            page.quietPhoto = "run_" + (person ?? turn(today)).rawValue
        case .call(let c):
            let card = Self.card(c, today: today, person: person, exerciseName: exerciseName)
            page.pageCard = card
            if c.declined != true { page.card = card }
        }
        let past = a.calls.filter { $0.day != today || $0.outcome != nil }
        page.attempts = past.prefix(50).map { c in
            Attempt(id: c.id, date: StudioDateText.dayOfMonth(c.day), goal: goal(c.goal), exercise: name(c.goal, exerciseName), word: RecordDayText.word(c.outcome).words,
                    outcome: c.outcome?.rawValue, result: c.result.map { value($0, c.goal) })
        }
        let t = RecordDay.tally(past)
        if t.tried > 0 { page.tally = RecordDayText.tally(reached: t.reached, tried: t.tried).words }
        return page
    }

    static func card(_ c: RecordCall, today: String, person: MedalSeries.Person?, exerciseName: (String) -> String) -> Card {
        let parts = figure(c.goal)
        // A weekday names one day only within the last week.
        let ago = c.evidenceDay.flatMap { StudioDay.days(from: $0, to: c.day) }
        let weekday = ago.map { (1...6).contains($0) } == true ? c.evidenceDay.map(StudioDateText.fullWeekday) : nil
        let said = c.result.flatMap { RecordDayText.outcome(c, value: value($0, c.goal)) }
        return Card(day: c.day, exercise: name(c.goal, exerciseName), goal: goal(c.goal), figure: parts.figure, figureLead: parts.lead, figureFrom: from(c), chance: c.chance.rawValue,
                    chanceText: RecordDayText.chance(c.chance).words, chanceLevel: c.chance == .strong ? 3 : (c.chance == .good ? 2 : 1),
                    reasons: c.why.prefix(2).map { Reason(id: $0.rawValue, text: RecordDayText.why($0, weekday: weekday).words) },
                    best: RecordDayText.best(value(c.best, c.goal)).words, isRun: c.goal.isRun, photo: photo(c, person: person),
                    care: (c.goal.isLift ? RecordDayText.careLift : RecordDayText.care).words, outcome: c.outcome?.rawValue,
                    outcomeHead: said?.head.words, outcomeLine: said?.line.words)
    }

    static func photo(_ c: RecordCall, person: MedalSeries.Person?) -> String {
        let kind: String
        switch c.goal {
        case .run: kind = "run"
        case .lift: kind = "lift"
        case .bodyweight: kind = "body"
        }
        return (c.outcome == .reached ? "done" : kind) + "_" + (person ?? turn(c.day)).rawValue
    }

    /// Without a word about the wearer the pictures take turns by the day.
    private static func turn(_ day: String) -> MedalSeries.Person { (StudioDay.days(from: "2026-01-01", to: day) ?? 0) % 2 == 0 ? .woman : .man }

    static func goal(_ g: RecordGoal) -> String { RecordDayText.goal(g, distance: distance(g), weight: weight(g)).words }

    static func value(_ v: Double, _ g: RecordGoal) -> String { RecordDayText.reps(v, of: g)?.words ?? RunningText.clock(v) }

    /// The figure that is set large, and the words before it.
    private static func figure(_ g: RecordGoal) -> (figure: String, lead: String) {
        switch g {
        case .run(_, let under): return (RunningText.clock(under), RecordDayText.under(distance(g)).words)
        case .lift(_, _, let reps): return ("\(reps) × " + weight(g), RecordDayText.today.words)
        case .bodyweight(_, let reps): return ("\(reps)", RecordDayText.repsToday.words)
        }
    }

    private static func from(_ c: RecordCall) -> String {
        switch c.goal {
        case .run: return RunningText.clock(c.best)
        case .lift: return "\(Int(c.best)) × " + weight(c.goal)
        case .bodyweight: return "\(Int(c.best))"
        }
    }

    private static func name(_ g: RecordGoal, _ exerciseName: (String) -> String) -> String? {
        switch g {
        case .run: return nil
        case .lift(let id, _, _), .bodyweight(let id, _): return exerciseName(id)
        }
    }

    private static func distance(_ g: RecordGoal) -> String { if case .run(let m, _) = g { return RouteText.distance(m).words } else { return "" } }
    private static func weight(_ g: RecordGoal) -> String {
        if case .lift(_, let kg, _) = g { return LiftFormat.weight(kg, system: TrainingPreferences.weightUnit.system) } else { return "" }
    }
}
