import Foundation
import StrandCore

// MedalShelf.swift: medals and the suggestion for the week as the pages show them, for both phones. `Medals` and `Quests`
// decide what is earned and what may be suggested; here it gets its words, its units and its order. The phones only draw.
// Shared with the core (`NoopCoreJNI/Sources/NoopCore/Shared`), so Android says the same.
//
// Nothing here counts down, warns or compares with anybody: a medal says what was done and when, a suggestion can be left.
//
// Analysis migration required: no.

struct MedalShelf: Equatable, Encodable {
    struct Entry: Equatable, Encodable, Identifiable {
        let id: String
        /// What it is about where it is about something ("Bench press"), else the medal's own name ("25 weeks of training").
        let title: String
        /// The best itself, in the wearer's units ("100 kg").
        let value: String?
        /// "New best weight", its day, the best before it.
        let detail: String
        /// How it is earned.
        let line: String
        let isNew: Bool
    }
    /// The next count with a medal. Never a date and never a deadline.
    struct Next: Equatable, Encodable, Identifiable { let id: String, title: String, progress: String, have: Int, need: Int }
    struct Shelf: Equatable, Encodable, Identifiable {
        let id: String
        let title: String
        /// While it holds nothing: what will stand there.
        let empty: String
        let medals: [Entry]
        let ahead: [Next]
    }

    let shelves: [Shelf]
    /// The latest one, for the head of the page; nil before the first medal.
    let newest: Entry?
    let count: Int
    let countText: String
    /// Not seen yet: marked as seen once they were shown.
    let newIds: [String]
    /// The picture at the head, by the name both phones have it under.
    let photo: String

    /// `medals` newest first, as `Medals.sync` gives them.
    init(_ medals: [Medals.Medal], ahead: [Medals.Ahead], sex: String?) {
        // The weeks stand among the growing medals of the page (`MedalSeries.activeWeeks`, `.strengthWeeks`), counted the same way.
        // Shown there counts as seen, so theirs are among the new ones too.
        newIds = medals.filter(\.isNew).map(\.id)
        let medals = medals.filter { $0.group != .weeks }
        shelves = Medals.Group.allCases.filter { $0 != .weeks }.map { group in
            Shelf(id: group.rawValue, title: MedalText.group(group).words, empty: Self.empty(group),
                  medals: medals.filter { $0.group == group }.map(Self.entry),
                  ahead: ahead.filter { $0.group == group }.map(Self.next))
        }.filter { !$0.medals.isEmpty || !$0.ahead.isEmpty }
        newest = (medals.first(where: \.isNew) ?? medals.first).map(Self.entry)
        count = medals.count
        countText = medals.count == 1 ? String(localized: "One medal") : String(localized: "\(medals.count) medals")
        photo = sex == "male" ? "msg_medal_hook_m" : "msg_medal_hook_f"
    }

    static func empty(_ group: Medals.Group) -> String {
        switch group {
        case .records: return String(localized: "A medal comes with a weight or a distance you never reached before. The first three workouts of each kind only find your level.")
        case .goals: return String(localized: "Every goal you reach leaves a medal here.")
        case .weeks: return String(localized: "The first medal comes with a week that has training on two days.")
        }
    }

    static func entry(_ m: Medals.Medal) -> Entry {
        let name = MedalText.title(m).words, subject = subject(m)
        var detail: [String] = subject == nil ? [] : [name]
        detail.append(DayWords.full(m.latestDay ?? m.earnedDay))
        if let reps = m.reps, m.kind == .weight { detail.append(String(localized: "\(reps) reps")) }
        if let before = m.before.flatMap({ amount($0, m.kind) }) { detail.append(String(localized: "Before: \(before)")) }
        return Entry(id: m.id, title: subject ?? name, value: m.value.flatMap { amount($0, m.kind) }, detail: detail.joined(separator: " · "),
                     line: MedalText.line(m.kind).words, isNew: m.isNew)
    }

    static func subject(_ m: Medals.Medal) -> String? {
        guard let raw = m.subject, !raw.isEmpty else { return nil }
        switch m.kind {
        case .distance: return WorkoutSource.localizedDisplaySport(raw)
        case .weight: return ExerciseWords.title(raw)
        default: return raw
        }
    }

    /// Only what a record is measured in: a count stands in its title, and a goal's target is in the goal's own unit.
    static func amount(_ v: Double, _ kind: Medals.Kind) -> String? {
        switch kind {
        case .weight: return LiftWords.weight(v)
        case .distance: return UnitFormatter.distanceFromKilometers(v, system: RaceUnits.distanceSystem)
        default: return nil
        }
    }

    private static func next(_ a: Medals.Ahead) -> Next {
        Next(id: a.id, title: MedalText.title(a.kind, count: a.need).words, progress: String(localized: "\(a.have) of \(a.need)"), have: a.have, need: a.need)
    }
}

/// The good news of a workout just saved, as one line on its closing page (`AfterWorkout`). Nil without news, and while the app
/// asks whether the stop was forgotten: until that is answered, a time or a distance may be wrong.
struct AfterWorkoutNews: Equatable, Encodable {
    let title: String
    let detail: String

    init?(_ a: AfterWorkout.Answer) {
        let medal = a.medals.first
        switch a.card {
        case .bestTime:
            guard let best = a.bests.first else { return nil }
            title = String(localized: "Best time: \(RouteText.distance(best.distanceM).words) in \(RaceUnits.clock(best.seconds))")
            // A best time that is a medal too is one piece of news.
            detail = medal.map(Self.words) ?? String(localized: "Your fastest so far.")
        case .medal:
            guard let medal else { return nil }
            title = Self.words(medal)
            detail = MedalText.line(medal.kind).words
        case .stop, nil: return nil
        }
    }

    /// "New best weight: Bench press, 100 kg".
    private static func words(_ m: Medals.Medal) -> String {
        let name = MedalText.title(m).words
        let what = [MedalShelf.subject(m), m.value.flatMap { MedalShelf.amount($0, m.kind) }].compactMap { $0 }.joined(separator: ", ")
        return what.isEmpty ? name : "\(name): \(what)"
    }
}

/// The one card on My goals (`Quests.card`): offered, taken, or why there is none this week.
struct WeekSuggestion: Equatable, Encodable {
    enum Stage: String, Encodable { case offer, taken, rest, learning }
    struct Quest: Equatable, Encodable, Identifiable {
        /// The kind, which is what an answer names.
        let id: String
        /// "A little farther: Running".
        let title: String
        /// "13.5 km", and once it is taken "8 of 13.5 km".
        let value: String
        /// "Your usual week: 12.5 km".
        let usual: String
        /// "So far this week: 4 km", only on an offer and only when there is something.
        let soFar: String?
        let share: Double
        let done: Bool
    }

    let state: Stage
    let title: String
    let quests: [Quest]
    /// Under it: what it is, or why there is none.
    let text: String?
    let have: Int
    let need: Int
    let photo: String

    init?(_ board: Quests.Board) {
        guard let card = Quests.card(board) else { return nil }
        photo = "msg_quest_stones"
        switch card {
        case .offer(let q):
            (state, title, quests) = (.offer, String(localized: "A suggestion for this week"), [Self.quest(q, taken: false)])
            (text, have, need) = (MedalText.scope.words, 0, 0)
        case .taken(let taken, let rest):
            (state, title, quests) = (.taken, String(localized: "Your suggestion for this week"), taken.map { Self.quest($0, taken: true) })
            (text, have, need) = (rest.map { MedalText.rest($0).words }, 0, 0)
        case .rest(let rest):
            (state, title, quests) = (.rest, String(localized: "No suggestion this week"), [])
            (text, have, need) = (MedalText.rest(rest).words, 0, 0)
        case .learning(let seen, let of):
            (state, title, quests) = (.learning, String(localized: "Suggestions for your week"), [])
            (text, have, need) = (MedalText.rest(.learning).words, seen, of)
        }
    }

    private static func quest(_ q: Quests.Quest, taken: Bool) -> Quest {
        let name = MedalText.title(q.kind).words
        return Quest(id: q.kind.rawValue, title: q.subject.map { "\(name): \(WorkoutSource.localizedDisplaySport($0))" } ?? name,
                     value: taken ? String(localized: "\(amount(q.have, q.kind)) of \(amount(q.target, q.kind))") : amount(q.target, q.kind),
                     usual: String(localized: "Your usual week: \(amount(q.usual, q.kind))"),
                     soFar: !taken && q.have > 0 ? String(localized: "So far this week: \(amount(q.have, q.kind))") : nil,
                     share: q.target > 0 ? min(1, q.have / q.target) : 0, done: q.state == .done)
    }

    private static func amount(_ v: Double, _ kind: Quests.Kind) -> String {
        switch kind {
        case .trainingMinutes: return DurationText.words(v)
        case .distance: return UnitFormatter.distanceFromKilometers(v, system: RaceUnits.distanceSystem)
        case .strengthSets: return String(localized: "\(Int(v.rounded())) sets")
        }
    }
}
