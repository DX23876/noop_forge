import Foundation
import StrandCore
import StrandTraining
import WhoopStore

// What the strength round's cards say, worded once for both phones (the core on Android compiles this file). The
// screens draw these values; they decide nothing and form no sentence of their own.
//
// Analysis migration required: no.

/// The offers of today as cards, with what is in force and can be taken back.
struct StrengthRoundCards: Encodable, Equatable {
    struct Way: Encodable, Equatable, Identifiable {
        let choice: StrengthAdjustments.DayChoice
        let title: String
        let detail: String
        var id: String { choice.rawValue }
    }
    struct Day: Encodable, Equatable {
        let offerId: String
        let title: String
        let line: String
        /// The suggested way first.
        let ways: [Way]
    }
    struct Taken: Encodable, Equatable {
        let title: String
        let line: String
    }
    struct Stall: Encodable, Equatable, Identifiable {
        let offerId: String
        let exerciseId: String
        let title: String
        let line: String
        var id: String { offerId }
    }
    struct Eased: Encodable, Equatable, Identifiable {
        let exerciseId: String
        let title: String
        let line: String
        var id: String { exerciseId }
    }
    struct Dose: Encodable, Equatable, Identifiable {
        let offer: MuscleDoseOffer
        let title: String
        let line: String
        var id: String { offer.id }
    }
    struct ChangedDose: Encodable, Equatable, Identifiable {
        let programId: UUID
        let muscleId: String
        let title: String
        let line: String
        var id: String { "\(programId.uuidString)|\(muscleId)" }
    }
    struct WeekRow: Encodable, Equatable, Identifiable {
        let muscleId: String
        let title: String
        /// Weekly sets in the plan and in this week.
        let baseSets: Int
        let sets: Int
        let reason: String
        let isLighter: Bool
        var id: String { muscleId }
    }
    struct Week: Encodable, Equatable {
        let title: String
        let line: String
        let isLighter: Bool
        let rows: [WeekRow]
    }

    var day: Day?
    var taken: Taken?
    var stalls: [Stall]
    var eased: [Eased]
    var doses: [Dose]
    var changedDoses: [ChangedDose]
    var week: Week?

    /// Nothing to answer and nothing to take back.
    var hasNoOffer: Bool {
        day == nil && taken == nil && stalls.isEmpty && eased.isEmpty && doses.isEmpty && changedDoses.isEmpty
    }

    init(_ offers: StrengthRound.Offers, exercise: (String) -> String) {
        typealias T = StrengthRoundText
        day = offers.day.map { day in
            Day(offerId: day.id, title: String(localized: "An easier session today?"), line: T.reason(day.reason),
                ways: day.ways.map { Way(choice: $0.choice, title: T.way($0.choice), detail: T.detail($0)) })
        }
        taken = offers.dayTaken.map { Taken(title: String(localized: "Easier session today"), line: T.way($0)) }
        stalls = offers.stalls.map {
            Stall(offerId: $0.id, exerciseId: $0.exerciseId,
                  title: String(localized: "\(exercise($0.exerciseId)) stands still"),
                  line: String(localized: "No new best in \($0.sessions) sessions. Take it easier for a week, only here?"))
        }
        eased = offers.eased.map {
            Eased(exerciseId: $0.exerciseId, title: exercise($0.exerciseId),
                  line: String(localized: "Easier until \(T.dayText($0.through))"))
        }
        doses = offers.doses.map(T.dose)
        changedDoses = offers.changedDoses.map {
            ChangedDose(programId: $0.programId, muscleId: $0.muscleId, title: TrainingDisplayNames.muscle($0.muscleId),
                        line: String(localized: "Sets a week against your plan: \(T.signed($0.sets))"))
        }
        week = offers.week.map { week in
            Week(title: week.isLighter ? String(localized: "A lighter week") : String(localized: "Your sets this week"),
                 line: week.isLighter
                    ? String(localized: "About half the sets at the same weights. Then it starts again from your plan.")
                    : String(localized: "A muscle that coped last week gets one set more."),
                 isLighter: week.isLighter,
                 rows: week.doses.map {
                     WeekRow(muscleId: $0.muscleId, title: TrainingDisplayNames.muscle($0.muscleId), baseSets: $0.baseSets,
                             sets: $0.sets, reason: T.reason($0.reason), isLighter: $0.isLighter)
                 })
        }
    }
}

/// The page after a session: one question per muscle, what follows, and what the routine could keep.
struct StrengthAfterSession: Encodable, Equatable {
    struct Muscle: Encodable, Equatable, Identifiable {
        let muscleId: String
        let title: String
        /// How it went against the last sessions, from the log. Nil without earlier sessions.
        let measured: String?
        let measuredValue: MuscleFeedback.Performance?
        /// What is stored, or an empty answer to fill in.
        let answer: MuscleSessionFeedback
        var id: String { muscleId }
    }
    struct Change: Encodable, Equatable, Identifiable {
        let id: String
        let text: String
        let isSuggested: Bool
    }
    struct Follow: Encodable, Equatable, Identifiable {
        let muscleId: String
        let text: String
        var id: String { muscleId }
    }

    let muscles: [Muscle]
    let changes: [Change]
    /// Next week's sets of the muscles just trained, for a plan whose sets rise.
    let follows: [Follow]
    /// A set more or less, offered for any other plan.
    let doses: [StrengthRoundCards.Dose]

    init(workout: NativeWorkout, day: String, questions: [StrengthRound.Question], structure: RoutineStructureUpdate,
         offers: StrengthRound.Offers, exercise: (String) -> String) {
        typealias T = StrengthRoundText
        muscles = questions.map {
            Muscle(muscleId: $0.muscleId, title: TrainingDisplayNames.muscle($0.muscleId), measured: $0.measured.map(T.measured),
                   measuredValue: $0.measured,
                   answer: $0.answer ?? MuscleSessionFeedback(workoutId: workout.id, day: day, muscleId: $0.muscleId))
        }
        changes = structure.changes.map { Change(id: $0.id, text: T.change($0, exercise: exercise), isSuggested: $0.isSuggested) }
        let asked = Set(questions.map(\.muscleId))
        follows = questions.compactMap { question in
            guard let next = offers.nextWeek?.dose(question.muscleId) else { return nil }
            return Follow(muscleId: question.muscleId, text: T.follow(next, now: offers.week?.dose(question.muscleId)))
        }
        doses = offers.doses.filter { asked.contains($0.muscleId) }.map(T.dose)
    }
}

/// A change that can be taken back, as the list shows it.
struct TrainingChangeRow: Encodable, Equatable, Identifiable {
    let id: String
    let at: Int
    let title: String
    let line: String

    init(_ change: TrainingChange) {
        id = change.id.uuidString
        at = change.at
        switch change.source {
        case .workout: title = String(localized: "After a workout")
        case .coach: title = String(localized: "By the coach")
        case .offer: title = String(localized: "An offer you took")
        }
        let names = (change.routinesAfter.isEmpty ? change.routinesBefore : change.routinesAfter).map(\.title)
            .filter { !$0.isEmpty }
        let shown = names.prefix(3).joined(separator: ", ")
        line = names.isEmpty ? String(localized: "Your training plan") : names.count > 3 ? shown + " …" : shown
    }
}

enum StrengthRoundText {
    static func exercise(_ id: String, in library: [String: TrainingExercise]) -> String {
        library[id].map { ExerciseTitles.title($0) } ?? id
    }

    static func way(_ choice: StrengthAdjustments.DayChoice) -> String {
        switch choice {
        case .fewerSets: return String(localized: "Fewer sets")
        case .lighterWeight: return String(localized: "Lighter weights")
        case .both: return String(localized: "Fewer sets with lighter weights")
        }
    }

    static func detail(_ way: StrengthDayOffer.Way) -> String {
        let lighter = Int(((1 - way.loadShare) * 100).rounded())
        switch way.choice {
        case .fewerSets: return String(localized: "\(way.setsThen) instead of \(way.setsNow) sets")
        case .lighterWeight: return String(localized: "Same sets, about \(lighter) % lighter")
        case .both: return String(localized: "\(way.setsThen) instead of \(way.setsNow) sets, about \(lighter) % lighter")
        }
    }

    static func reason(_ reason: StrengthDayOffer.Reason) -> String {
        switch reason {
        case .adviceEasy: return String(localized: "Today's advice is to go easy. Your routine stays as it is.")
        case .adviceRest: return String(localized: "Today's advice is to rest. If you train anyway, this is gentler.")
        }
    }

    static func reason(_ reason: VolumeRamp.Reason) -> String {
        switch reason {
        case .start: return String(localized: "As in your plan")
        case .rising: return String(localized: "Last week went well")
        case .held: return String(localized: "Same as last week")
        case .reduced: return String(localized: "Last week was too much once")
        case .lighterAtUpperBound: return String(localized: "Lighter after the highest week")
        case .lighterAfterSignals: return String(localized: "Lighter because it was too much twice")
        case .lighterWithPlan: return String(localized: "Lighter together with the others")
        }
    }

    static func dose(_ offer: MuscleDoseOffer) -> StrengthRoundCards.Dose {
        let muscle = TrainingDisplayNames.muscle(offer.muscleId)
        return offer.sets > 0
            ? .init(offer: offer, title: String(localized: "\(muscle): one set more a week?"),
                    line: String(localized: "You had more in you two sessions in a row."))
            : .init(offer: offer, title: String(localized: "\(muscle): one set less a week?"),
                    line: String(localized: "The last session was too much."))
    }

    static func follow(_ next: VolumeRamp.Dose, now: VolumeRamp.Dose?) -> String {
        let muscle = TrainingDisplayNames.muscle(next.muscleId)
        if next.isLighter { return String(localized: "\(muscle): a lighter week next, \(next.sets) sets") }
        guard let now, now.sets != next.sets else { return String(localized: "\(muscle): \(next.sets) sets next week, as now") }
        return String(localized: "\(muscle): \(next.sets) sets next week instead of \(now.sets)")
    }

    static func measured(_ performance: MuscleFeedback.Performance) -> String {
        switch performance {
        case .better: return String(localized: "Stronger than your last sessions")
        case .same: return String(localized: "Like your last sessions")
        case .worse: return String(localized: "Weaker than your last sessions")
        }
    }

    static func change(_ change: RoutineStructureUpdate.Change, exercise: (String) -> String) -> String {
        let old = change.exerciseId.map(exercise) ?? "", new = change.newExerciseId.map(exercise) ?? ""
        switch change.kind {
        case .swapped: return String(localized: "\(new) instead of \(old)")
        case .added: return String(localized: "Add \(new)")
        case .removed: return String(localized: "Leave out \(old)")
        case .sets: return String(localized: "\(old): \(change.setsAfter ?? 0) sets instead of \(change.setsBefore ?? 0)")
        case .order: return String(localized: "The order of today")
        }
    }

    static func signed(_ value: Int) -> String { value.formatted(.number.sign(strategy: .always())) }

    /// A stored day as "Fri 2 Jan" in the reader's language.
    static func dayText(_ day: String) -> String {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, let date = Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
        else { return day }
        return date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(AppLanguage.activeLocale))
    }

    // MARK: Endurance

    static func phase(_ phase: EnduranceStrength.Phase) -> String {
        switch phase {
        case .transition: return String(localized: "Getting used to it")
        case .base: return String(localized: "Far from a race")
        case .build: return String(localized: "Building up to a race")
        case .specific: return String(localized: "Last weeks before a race")
        case .taper: return String(localized: "Two weeks before a race")
        case .raceWeek: return String(localized: "Race week")
        }
    }

    /// The prescription in two short lines, one for the week without strength training.
    static func prescription(_ p: EnduranceStrength.Prescription) -> [String] {
        guard p.sessionsPerWeek > 0 else {
            return [String(localized: "No strength training this week. Your legs belong to the race.")]
        }
        let week = p.sessionsPerWeek == 1 ? String(localized: "One session a week")
            : String(localized: "\(p.sessionsPerWeek) sessions a week")
        return [week + " · " + String(localized: "\(p.sets) sets of \(p.repsMin) to \(p.repsMax)"),
                String(localized: "Stop with about \(Int(p.reserve)) repetitions left. The last session is \(p.daysBeforeRace) days before the race.")]
    }
}
