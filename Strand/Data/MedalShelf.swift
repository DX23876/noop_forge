import Foundation
import StrandCore

// MedalShelf.swift: medals and the suggestion for the week as the pages show them, for both phones. `Medals` and `Quests`
// decide what is earned and what may be suggested; here it gets its words, its units and its order. The phones only draw.
// Shared with the core (`NoopCoreJNI/Sources/NoopCore/Shared`), so Android says the same.
//
// Nothing here counts down, warns or compares with anybody: a medal says what was done and when, a suggestion can be left.
//
// Analysis migration required: no.

/// The words of one best or one reached goal. `MedalCollection` puts them behind the growing medal that counts them.
enum MedalShelf {
    struct Entry: Equatable, Identifiable {
        let id: String
        /// What it is about where it is about something ("Bench press"), else its own name.
        let title: String
        /// The best itself, in the wearer's units ("100 kg").
        let value: String?
        /// "New best weight", its day, the best before it.
        let detail: String
    }

    static func entry(_ m: Medals.Medal) -> Entry {
        let name = MedalText.title(m).words, subject = subject(m)
        var detail: [String] = subject == nil ? [] : [name]
        detail.append(DayWords.full(m.latestDay ?? m.earnedDay))
        if let reps = m.reps, m.kind == .weight { detail.append(String(localized: "\(reps) reps")) }
        if let before = m.before.flatMap({ amount($0, m.kind) }) { detail.append(String(localized: "Before: \(before)")) }
        return Entry(id: m.id, title: subject ?? name, value: m.value.flatMap { amount($0, m.kind) }, detail: detail.joined(separator: " · "))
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
}

/// The good news of a workout just saved, as one line on its closing page (`AfterWorkout`). Nil without news, and while the app
/// asks whether the stop was forgotten: until that is answered, a time or a distance may be wrong.
struct AfterWorkoutNews: Equatable, Encodable {
    let title: String
    let detail: String
    /// The medal it brought, drawn beside the words.
    let medal: MedalCollection.Series?

    init?(_ a: AfterWorkout.Answer, earned: MedalCollection.Series?) {
        guard a.card != .stop else { return nil }
        let record = a.medals.first { $0.kind == .weight || $0.kind == .distance }
        let named = earned.map { String(localized: "New medal: \($0.name)") }
        medal = earned
        if a.card == .bestTime, let best = a.bests.first {
            title = String(localized: "Best time: \(RouteText.distance(best.distanceM).words) in \(RaceUnits.clock(best.seconds))")
            // A best time that is a medal too is one piece of news.
            detail = named ?? record.map(Self.words) ?? String(localized: "Your fastest so far.")
        } else if let earned, let named {
            title = named
            detail = record.map(Self.words) ?? "\(earned.title): \(earned.have)"
        } else if let record {
            title = Self.words(record)
            detail = MedalText.line(record.kind).words
        } else {
            return nil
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
